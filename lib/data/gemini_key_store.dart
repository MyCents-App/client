import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The user's own Gemini API key, kept on this phone only.
///
/// Optional. With a key, scans can go to Google Gemini on the user's own
/// free quota instead of the project's scanners, which will not be free to
/// everyone after D-Day. The backend never stores it: [EngineClient] sends
/// it with each scan as `X-Gemini-Key`, and the server uses it for that one
/// request. Over its quota, Gemini answers "busy" and the server moves on to
/// the next scanner, so a key can only ever add capacity.
///
/// Secure storage (Android Keystore), not SharedPreferences: it is a
/// credential that can spend the user's quota.
class GeminiKeyStore {
  GeminiKeyStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _keyName = 'gemini_api_key';
  static const _primaryName = 'gemini_primary';

  final FlutterSecureStorage _storage;
  Future<void>? _loading;
  String? _key;
  bool _primary = false;

  Future<void> _load() => _loading ??= () async {
        try {
          _key = await _storage.read(key: _keyName);
          _primary = await _storage.read(key: _primaryName) == '1';
        } catch (_) {
          // A Keystore that cannot be read (restored backup, new device)
          // means no key, not a broken scan.
          _key = null;
        }
      }();

  Future<String?> key() async {
    await _load();
    return _key;
  }

  /// Whether Gemini goes first. Otherwise it serves only when the
  /// project's GPU engine cannot.
  Future<bool> primary() async {
    await _load();
    return _key != null && _primary;
  }

  /// The headers a scan request carries. Empty without a key.
  Future<Map<String, String>> headers() async {
    await _load();
    final key = _key;
    if (key == null) return const {};
    return {
      'X-Gemini-Key': key,
      if (_primary) 'X-Gemini-Primary': '1',
    };
  }

  Future<void> save(String key, {required bool primary}) async {
    await _storage.write(key: _keyName, value: key);
    await _storage.write(key: _primaryName, value: primary ? '1' : '0');
    _loading = Future.value();
    _key = key;
    _primary = primary;
  }

  Future<void> setPrimary(bool primary) async {
    await _storage.write(key: _primaryName, value: primary ? '1' : '0');
    _primary = primary;
  }

  Future<void> clear() async {
    await _storage.delete(key: _keyName);
    await _storage.delete(key: _primaryName);
    _loading = Future.value();
    _key = null;
    _primary = false;
  }
}
