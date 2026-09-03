/// Runtime endpoints, supplied at build time.
///
/// Everything here comes from `--dart-define`, never a checked-in constant:
/// the engine URL is an ngrok domain that changes, and the engine key is a
/// shared secret that must not sit in the repository.
///
///     flutter run \
///       --dart-define=API_BASE_URL=http://192.168.1.20:8080 \
///       --dart-define=ENGINE_BASE_URL=https://mycents-engine.ngrok.app \
///       --dart-define=ENGINE_API_KEY=xxxxx
///
/// With no defines the app falls back to [MockRepository], so a teammate can
/// still run the UI with no backend at all.
class AppConfig {
  const AppConfig._();

  /// The MyCents FastAPI backend.
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  /// The extraction engine (OCR + model), typically behind an ngrok tunnel.
  static const String engineBaseUrl =
      String.fromEnvironment('ENGINE_BASE_URL', defaultValue: '');

  /// Shared secret sent to the engine as `X-API-Key`.
  ///
  /// NOTE: anything compiled into a mobile binary is extractable — this is a
  /// deployment convenience, not a security boundary. It keeps a stranger who
  /// stumbles on the tunnel URL from burning GPU time; it does not protect
  /// against someone who has the APK. If the engine is ever exposed beyond a
  /// demo, put it behind the backend instead of calling it from the client.
  static const String engineApiKey =
      String.fromEnvironment('ENGINE_API_KEY', defaultValue: '');

  /// Surya is slow (~3.5s/page on GPU, ~20s on CPU) and generation follows,
  /// so the engine call needs a far longer budget than a normal API call.
  static const Duration engineTimeout = Duration(seconds: 180);
  static const Duration apiTimeout = Duration(seconds: 30);

  /// True when the backend is configured. The engine is NOT required: the
  /// backend alone covers sign-in, history, analytics, splits and manual
  /// entry, so the integration can be tested before the GPU host is up.
  /// Scanning fails with a clear message until [hasEngine] is also true.
  static bool get useRealBackend => apiBaseUrl.isNotEmpty;

  /// The backend alone is enough for everything except scanning.
  static bool get hasApi => apiBaseUrl.isNotEmpty;
  static bool get hasEngine => engineBaseUrl.isNotEmpty;

  static String describe() => 'api=${apiBaseUrl.isEmpty ? "(mock)" : apiBaseUrl} '
      'engine=${engineBaseUrl.isEmpty ? "(mock)" : engineBaseUrl} '
      'engineKey=${engineApiKey.isEmpty ? "(none)" : "set"}';
}
