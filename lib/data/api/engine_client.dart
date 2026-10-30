import 'dart:async';
import 'package:flutter/foundation.dart' show debugPrint;
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../gemini_key_store.dart';
import 'api_exception.dart';

/// Client for the extraction engine (Surya OCR + the fine-tuned model),
/// reached THROUGH the backend at `/api/v1/engine/*`.
///
/// It used to talk to the GPU host directly, carrying the engine's API key
/// compiled into the APK — which meant anyone who unzipped the app owned
/// the GPU. Now the backend holds the key and forwards the request behind
/// the same Firebase token every other call uses, rate limited per account.
/// The photo crosses the network twice; receipts are a few MB and the
/// engine takes 3-6 s, so it does not show.
///
/// Bodies and status codes come back exactly as the engine produced them
/// (the backend forwards, it does not interpret), so the response is still
/// shaped like `POST /api/v1/receipts/categorize` and the error handling
/// below is unchanged. Two statuses are the backend's own: 503 when no
/// engine is configured, 502 when it cannot be reached.
class EngineClient {
  EngineClient({
    http.Client? client,
    required Future<String> Function() token,
    GeminiKeyStore? geminiKey,
  })  : _client = client ?? http.Client(),
        _token = token, // ignore: prefer_initializing_formals
        _geminiKey = geminiKey; // ignore: prefer_initializing_formals

  final http.Client _client;
  final Future<String> Function() _token;
  final GeminiKeyStore? _geminiKey;

  String get _base => '${AppConfig.apiBaseUrl}/api/v1/engine';

  /// Every engine call carries the user's own Gemini key when they have
  /// one, so the backend can put it in the chain (see [GeminiKeyStore]).
  Future<Map<String, String>> _authHeaders() async => {
        'Authorization': 'Bearer ${await _token()}',
        'Accept': 'application/json',
        ...?await _geminiKey?.headers(),
      };

  /// Whether Gemini accepts [key], asked through the backend without
  /// spending any quota. Null when it does; otherwise why not.
  Future<String?> checkGeminiKey(String key) async {
    try {
      final response = await _client.get(
        Uri.parse('$_base/ready'),
        headers: {
          'Authorization': 'Bearer ${await _token()}',
          'Accept': 'application/json',
          'X-Gemini-Key': key,
        },
      ).timeout(const Duration(seconds: 30));
      final body = jsonDecode(response.body);
      final own = body is Map ? body['own'] : null;
      if (own is Map && own['ok'] == true) return null;
      if (own is Map && own['reason'] is String) return own['reason'] as String;
      return 'The server could not check the key (HTTP ${response.statusCode}).';
    } catch (e) {
      return 'Could not reach the server to check the key.';
    }
  }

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

    final request = http.MultipartRequest('POST', Uri.parse('$_base/extract'))
      ..headers.addAll(await _authHeaders());

    for (final path in imagePaths) {
      final file = File(path);
      if (!await file.exists()) {
        throw ApiException('Photo is no longer available: $path');
      }
      request.files.add(await http.MultipartFile.fromPath('files', path));
    }

    return _send(request, '/engine/extract');
  }

  /// Same model path with caller-supplied OCR text — no photo, no OCR cost.
  /// Useful for reproducing a result without re-shooting the receipt.
  Future<Map<String, dynamic>> extractText(String text) async {
    final request = http.Request('POST', Uri.parse('$_base/extract-text'))
      ..headers.addAll({
        ...await _authHeaders(),
        'Content-Type': 'application/json',
      })
      ..body = jsonEncode({'text': text});
    return _send(request, '/engine/extract-text');
  }

  /// Whether the engine can actually serve a receipt right now.
  ///
  /// The backend asks the engine's `/ready`, not `/health`: the process
  /// answers `/health` while the model is still loading into VRAM, which on
  /// a cold start takes tens of seconds. It never errors — `ok: false` with a
  /// `reason` is the answer when the GPU box is off or unconfigured.
  Future<bool> ready() async {
    try {
      final response = await _client
          .get(Uri.parse('$_base/ready'), headers: await _authHeaders())
          // The backend waits up to 20 s on the tunnel; give it that plus
          // the hop from the phone.
          .timeout(const Duration(seconds: 30));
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
      // Not JSON. The backend forwards the engine's body verbatim, so this
      // is the tunnel answering instead of the engine — ngrok serves an HTML
      // page when no agent is connected (ERR_NGROK_3200) — and means
      // offline, not malformed.
      throw EngineUnreachableException(
        'The engine returned a non-JSON response (${response.statusCode}).',
        statusCode: response.statusCode,
        endpoint: endpoint,
      );
    }

    // The engine refused the photo before reading it: not a receipt. A
    // structured `detail` rather than a header, because the backend proxies
    // the body and status but not headers.
    final detail = payload is Map ? payload['detail'] : null;
    if (detail is Map && detail['reason'] == 'not_a_receipt') {
      throw NotAReceiptException(
        detail['message'] as String? ??
            'That photo does not look like a receipt.',
        endpoint: endpoint,
      );
    }

    if (response.statusCode == 502 || response.statusCode == 503) {
      // The backend's own verdicts: unreachable, or not configured.
      throw EngineUnreachableException(
        detail is String ? detail : 'The extraction engine is unavailable.',
        statusCode: response.statusCode,
        endpoint: endpoint,
      );
    }
    if (response.statusCode >= 400) {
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
