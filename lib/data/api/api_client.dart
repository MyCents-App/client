import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../iden_auth.dart';
import 'api_exception.dart';

/// Thin HTTP layer over the MyCents backend.
///
/// Every request carries the caller's Firebase ID token. The backend verifies
/// it on each call and `users.id` IS the Firebase UID, so there is no
/// separate session to manage here — the token is the session.
class ApiClient {
  ApiClient({http.Client? client, fb.FirebaseAuth? auth, IdenAuth? iden})
      : _client = client ?? http.Client(),
        _auth = auth ?? fb.FirebaseAuth.instance,
        _iden = iden ?? IdenAuth.instance;

  final http.Client _client;
  final fb.FirebaseAuth _auth;
  final IdenAuth _iden;

  String get _base => AppConfig.apiBaseUrl;

  /// Firebase ID tokens expire after an hour. `getIdToken()` refreshes
  /// automatically when it is close to expiry, so this is fetched per request
  /// rather than cached — caching it is how you get sporadic 401s an hour
  /// into a session.
  /// Public so [EngineClient] can sign its requests the same way: the engine
  /// is reached through the backend and needs the same bearer token.
  Future<String> token() => _token();

  Future<String> _token() async {
    // Signed in with IDEN instead of Google: send IDEN's access token, which
    // the backend verifies against IDEN. No IDEN session = Firebase, as before.
    if (await _iden.hasSession()) {
      final token = await _iden.accessToken();
      if (token == null) {
        throw ApiException('Your IDEN session has ended — sign in again.', statusCode: 401);
      }
      return token;
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw ApiException('Not signed in.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw ApiException('Could not obtain an auth token.', statusCode: 401);
    }
    return token;
  }

  Future<Map<String, String>> _headers({bool json = true}) async => {
        'Authorization': 'Bearer ${await _token()}',
        if (json) 'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    // Values may be a scalar or a list. A list becomes a REPEATED key
    // (?category=A&category=B), which is what FastAPI parses into a list —
    // sending Dart's "[A, B]" toString would arrive as one nonsense value.
    final cleaned = <String, dynamic>{};
    query?.forEach((key, value) {
      if (value == null) return; // never send the literal string "null"
      if (value is Iterable) {
        final items = value.map((v) => '$v').toList();
        if (items.isNotEmpty) cleaned[key] = items;
      } else {
        cleaned[key] = '$value';
      }
    });
    return Uri.parse('$_base$path').replace(
      queryParameters: cleaned.isEmpty ? null : cleaned,
    );
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body}) =>
      _send('POST', path, body: body);

  Future<dynamic> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body);

  Future<dynamic> put(String path, {Object? body}) =>
      _send('PUT', path, body: body);

  Future<dynamic> delete(String path, {Object? body}) =>
      _send('DELETE', path, body: body);

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
  }) async {
    final uri = _uri(path, query);
    final headers = await _headers();
    final encoded = body == null ? null : jsonEncode(body);

    http.Response response;
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (encoded != null) request.body = encoded;
      final streamed = await _client.send(request).timeout(AppConfig.apiTimeout);
      response = await http.Response.fromStream(streamed);
    } on SocketException catch (e) {
      throw NetworkException(e.message, endpoint: path);
    } on http.ClientException catch (e) {
      throw NetworkException(e.message, endpoint: path);
    }

    return _decode(response, path);
  }

  static dynamic _decode(http.Response response, String path) {
    if (response.statusCode == 204 || response.body.isEmpty) {
      return null;
    }

    dynamic payload;
    try {
      payload = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // An HTML error page from a proxy, or a truncated body.
      if (response.statusCode >= 400) {
        throw ApiException(
          'Unexpected response (${response.statusCode}).',
          statusCode: response.statusCode,
          endpoint: path,
        );
      }
      rethrow;
    }

    if (response.statusCode >= 400) {
      throw ApiException(
        _detail(payload) ?? 'Request failed (${response.statusCode}).',
        statusCode: response.statusCode,
        endpoint: path,
      );
    }
    return payload;
  }

  /// FastAPI puts the message in `detail`, but a 422 makes it a LIST of
  /// per-field validation errors rather than a string. Flatten both so the
  /// UI never shows `[{loc: [body, price], msg: ...}]` to a user.
  static String? _detail(dynamic payload) {
    if (payload is! Map) return null;
    final detail = payload['detail'];
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty) {
      return detail
          .map((e) => e is Map ? (e['msg'] ?? e.toString()) : e.toString())
          .join('; ');
    }
    return null;
  }

  void close() => _client.close();
}
