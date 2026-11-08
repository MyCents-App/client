import 'dart:async';
import 'dart:convert';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Who signed in with IDEN, read from the ID token at sign-in.
class IdenProfile {
  const IdenProfile({required this.sub, this.email, this.name, this.picture});

  final String sub;
  final String? email;
  final String? name;
  final String? picture;

  static IdenProfile? fromIdToken(String? idToken) {
    final claims = decodeJwtPayload(idToken);
    final sub = claims?['sub'];
    if (claims == null || sub is! String) return null;
    return IdenProfile(
      sub: sub,
      email: claims['email'] as String?,
      name: (claims['name'] ?? claims['preferred_username']) as String?,
      picture: claims['picture'] as String?,
    );
  }
}

/// Reads a JWT's payload WITHOUT verifying it. Only for display (name, email)
/// on the phone — the backend verifies every token it is actually given.
Map<String, dynamic>? decodeJwtPayload(String? jwt) {
  if (jwt == null) return null;
  final parts = jwt.split('.');
  if (parts.length != 3) return null;
  try {
    final decoded = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    return jsonDecode(decoded) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// "Continue with IDEN": OpenID Connect against [AppConfig.idenIssuer], a
/// public client with PKCE in the system browser (AppAuth), as IDEN's own
/// guide for mobile apps prescribes.
///
/// This sits beside Firebase, not in place of it. When an IDEN session
/// exists, [ApiClient] sends its access token instead of a Firebase ID token
/// and the backend verifies it with IDEN's keys; otherwise nothing changes.
///
/// IDEN access tokens live 10 minutes; the refresh token (30 days, rotating on
/// every use) is kept in the platform keystore and swapped for a new access
/// token shortly before expiry.
class IdenAuth {
  IdenAuth({
    FlutterAppAuth? appAuth,
    FlutterSecureStorage? storage,
    http.Client? client,
    bool? configured,
  })  : _appAuth = appAuth ?? const FlutterAppAuth(),
        _storage = storage ?? const FlutterSecureStorage(),
        _client = client ?? http.Client(),
        _configured = configured ?? AppConfig.hasIden;

  /// One session per app: the API client, the login screen and sign-out all
  /// have to see the same tokens.
  static final IdenAuth instance = IdenAuth();

  static const _scopes = ['openid', 'profile', 'email', 'offline_access'];
  static const _kAccess = 'iden.access_token';
  static const _kRefresh = 'iden.refresh_token';
  static const _kId = 'iden.id_token';
  static const _kExpiry = 'iden.expires_at';

  final FlutterAppAuth _appAuth;
  final FlutterSecureStorage _storage;
  final http.Client _client;
  final bool _configured;

  bool _loaded = false;
  String? _accessToken;
  String? _refreshToken;
  String? _idToken;
  DateTime? _expiresAt;
  Future<String?>? _refreshing;

  bool get isConfigured => _configured;

  Future<void> _load() async {
    if (_loaded) return;
    try {
      final all = await _storage.readAll();
      _accessToken = all[_kAccess];
      _refreshToken = all[_kRefresh];
      _idToken = all[_kId];
      _expiresAt = DateTime.tryParse(all[_kExpiry] ?? '');
    } catch (_) {
      // A keystore that cannot be read (e.g. after a restore to a new phone)
      // is the same as no session: the person signs in again.
    }
    _loaded = true;
  }

  /// True when a stored IDEN session exists. Cheap after the first call.
  Future<bool> hasSession() async {
    if (!isConfigured) return false;
    await _load();
    return _refreshToken != null || _accessToken != null;
  }

  Future<IdenProfile?> profile() async {
    await _load();
    return IdenProfile.fromIdToken(_idToken);
  }

  /// Opens IDEN's sign-in page in the system browser. Returns null when the
  /// person closes it without signing in.
  Future<IdenProfile?> signIn() async {
    final AuthorizationTokenResponse result;
    try {
      result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          AppConfig.idenClientId,
          AppConfig.idenRedirectUri,
          issuer: AppConfig.idenIssuer,
          scopes: _scopes,
        ),
      );
    } on FlutterAppAuthUserCancelledException {
      return null;
    }
    await _save(result);
    return IdenProfile.fromIdToken(_idToken);
  }

  /// A valid access token for the backend, refreshed when it is within a
  /// minute of expiry. Null when there is no session (or IDEN has ended it).
  Future<String?> accessToken() async {
    if (!await hasSession()) return null;
    final fresh = _expiresAt != null &&
        _expiresAt!.isAfter(DateTime.now().add(const Duration(seconds: 60)));
    if (_accessToken != null && fresh) return _accessToken;
    if (_refreshToken == null) return null;
    // Refresh tokens rotate: two concurrent refreshes would spend the same
    // token twice. Every caller waits on the one in flight instead.
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _refresh() async {
    try {
      final result = await _appAuth.token(TokenRequest(
        AppConfig.idenClientId,
        AppConfig.idenRedirectUri,
        issuer: AppConfig.idenIssuer,
        refreshToken: _refreshToken,
        scopes: _scopes,
      ));
      await _save(result);
      return _accessToken;
    } on FlutterAppAuthPlatformException catch (e) {
      // invalid_grant: IDEN no longer honours this session (signed out
      // elsewhere, revoked, or 30 days idle). Anything else — no network —
      // keeps the session so the next call can retry.
      if (e.platformErrorDetails.error == 'invalid_grant') {
        await _clear();
        return null;
      }
      rethrow;
    }
  }

  Future<void> _save(TokenResponse r) async {
    _accessToken = r.accessToken;
    // A refresh response may omit either; keep what we had.
    _refreshToken = r.refreshToken ?? _refreshToken;
    _idToken = r.idToken ?? _idToken;
    _expiresAt = r.accessTokenExpirationDateTime ??
        DateTime.now().add(const Duration(minutes: 5));
    _loaded = true;
    await _storage.write(key: _kAccess, value: _accessToken);
    await _storage.write(key: _kRefresh, value: _refreshToken);
    await _storage.write(key: _kId, value: _idToken);
    await _storage.write(key: _kExpiry, value: _expiresAt!.toIso8601String());
  }

  Future<void> _clear() async {
    _accessToken = _refreshToken = _idToken = null;
    _expiresAt = null;
    _loaded = true;
    for (final k in [_kAccess, _kRefresh, _kId, _kExpiry]) {
      await _storage.delete(key: k);
    }
  }

  /// Ends MyCents' IDEN access, not the person's IDEN session: forgets the
  /// tokens and revokes this app's refresh token at IDEN (best effort —
  /// offline sign-out still signs out). The sign-in at iden.live and every
  /// other IDEN app stay signed in; that would need /oauth2/logout, which is
  /// deliberately not called. So the next Continue with IDEN usually comes
  /// straight back without a password — single sign-on, as with Google.
  Future<void> signOut() async {
    await _load();
    final refresh = _refreshToken;
    await _clear();
    if (refresh == null || !isConfigured) return;
    try {
      await _client
          .post(
            Uri.parse('${AppConfig.idenIssuer}/oauth2/revoke'),
            body: {
              'token': refresh,
              'token_type_hint': 'refresh_token',
              'client_id': AppConfig.idenClientId,
            },
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }
}
