import 'dart:async';
import 'package:flutter/foundation.dart' show debugPrint;
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import 'api_exception.dart';

/// Client for the extraction engine (Surya OCR + the fine-tuned model).
///
/// The app talks to the engine DIRECTLY rather than through the backend: the
/// engine runs on a GPU host reached over a tunnel, and routing multi-megabyte
/// photos through the backend first would double the upload for no benefit.
///
/// The engine's response is deliberately shaped like the backend's
/// `POST /api/v1/receipts/categorize` body, so the confirmed draft is
/// forwarded with the user's edits applied and no field renaming.
class EngineClient {
  EngineClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _base => AppConfig.engineBaseUrl;

  Map<String, String> get _authHeaders => {
        if (AppConfig.engineApiKey.isNotEmpty)
          'X-API-Key': AppConfig.engineApiKey,
        // The engine is behind a free-plan ngrok tunnel, which intercepts
        // BROWSER requests with an HTML interstitial instead of proxying them.
        // Native Android and iOS are unaffected, but a Flutter-web build would
        // get that HTML back where it expected JSON, so send it everywhere
        // rather than leaving a platform-shaped trap.
        'ngrok-skip-browser-warning': '1',
      };

  /// Extract one receipt from one or more photos.
  ///
  /// [imagePaths] MUST be in capture order. The engine OCRs each page and
  /// concatenates the text in the order received before a single model call,
  /// so an item whose name is cut off at the bottom of page 1 and whose price
  /// appears at the top of page 2 is rejoined. Shuffling the list silently
  /// corrupts long receipts.
  Future<Map<String, dynamic>> extract(List<String> imagePaths) async {
    if (imagePaths.isEmpty) {
      throw ApiException('No photos to extract.');
    }

    final request = http.MultipartRequest('POST', Uri.parse('$_base/v1/extract'))
      ..headers.addAll(_authHeaders);

    for (final path in imagePaths) {
      final file = File(path);
      if (!await file.exists()) {
        throw ApiException('Photo is no longer available: $path');
      }
      request.files.add(await http.MultipartFile.fromPath('files', path));
    }

    return _send(request, '/v1/extract');
  }

  /// Same model path with caller-supplied OCR text — no photo, no OCR cost.
  /// Useful for reproducing a result without re-shooting the receipt.
  Future<Map<String, dynamic>> extractText(String text) async {
    final request = http.Request('POST', Uri.parse('$_base/v1/extract-text'))
      ..headers.addAll({..._authHeaders, 'Content-Type': 'application/json'})
      ..body = jsonEncode({'text': text});
    return _send(request, '/v1/extract-text');
  }

  /// Whether the engine can actually serve a receipt right now.
  ///
  /// Deliberately hits `/ready`, not `/health`: the process answers `/health`
  /// while the model is still loading into VRAM, which on a cold start takes
  /// tens of seconds. Checking liveness would report "fine" and then fail the
  /// user's first scan.
  Future<bool> ready() async {
    try {
      final response = await _client
          // _authHeaders, not a bare GET. This call used to send no headers at
          // all, so it never carried `ngrok-skip-browser-warning` — and an
          // HTML interstitial where JSON was expected made a healthy engine
          // report itself offline.
          .get(Uri.parse('$_base/ready'), headers: _authHeaders)
          // 8s was too tight for a tunnelled call from a phone on mobile
          // data; a slow answer is not the same as no answer.
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        debugPrint('engine /ready: HTTP ${response.statusCode} '
            '${response.body.substring(0, response.body.length.clamp(0, 120))}');
        return false;
      }
      final body = jsonDecode(response.body);
      final ok = body is Map && body['ok'] == true;
      if (!ok) debugPrint('engine /ready: answered but not ready: $body');
      return ok;
    } catch (e) {
      // Never silent. A readiness check that fails without saying why sends
      // the user hunting through their own connection.
      debugPrint('engine /ready failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> _send(
      http.BaseRequest request, String endpoint) async {
    http.Response response;
    try {
      final streamed =
          await _client.send(request).timeout(AppConfig.engineTimeout);
      response = await http.Response.fromStream(streamed);
    } on SocketException catch (e) {
      throw EngineUnreachableException(e.message, endpoint: endpoint);
    } on http.ClientException catch (e) {
      throw EngineUnreachableException(e.message, endpoint: endpoint);
    } on TimeoutException catch (_) {
      throw EngineUnreachableException(
        'The engine did not answer in time.',
        endpoint: endpoint,
      );
    }

    dynamic payload;
    try {
      payload = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // Not JSON. In practice this is the tunnel answering instead of the
      // engine — ngrok serves an HTML page when no agent is connected
      // (ERR_NGROK_3200) — so it means offline, not malformed.
      throw EngineUnreachableException(
        'The engine returned a non-JSON response (${response.statusCode}).',
        statusCode: response.statusCode,
        endpoint: endpoint,
      );
    }

    if (response.statusCode >= 400) {
      final detail = payload is Map ? payload['detail'] : null;
      throw ApiException(
        detail is String ? detail : 'Extraction failed (${response.statusCode}).',
        statusCode: response.statusCode,
        endpoint: endpoint,
      );
    }

    final map = Map<String, dynamic>.from(payload as Map);
    // The engine answers 200 with ok:false when the model produced no valid
    // JSON for this receipt — a bad photo rather than a broken service.
    if (map['ok'] == false) {
      throw ApiException(
        map['error'] as String? ??
            'Could not read that receipt. Try a clearer photo.',
        endpoint: endpoint,
      );
    }
    return map;
  }

  void close() => _client.close();
}
