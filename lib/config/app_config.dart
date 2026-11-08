/// Runtime endpoints, supplied at build time.
///
/// One define, never a checked-in constant:
///
///     flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080
///
/// With no defines the app falls back to [MockRepository], so a teammate can
/// still run the UI with no backend at all.
class AppConfig {
  const AppConfig._();

  /// The MyCents FastAPI backend.
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  // There is deliberately no ENGINE_BASE_URL or ENGINE_API_KEY here any
  // more. The app reaches the extraction engine through the backend
  // (`/api/v1/engine/*`), signed with the same Firebase token as everything
  // else. The engine's own key lives in server/.env and never ships in an
  // APK, where anyone could unzip it out and use the GPU box for free.

  /// "Continue with IDEN" — optional, off unless IDEN_CLIENT_ID is defined:
  ///
  ///     --dart-define=IDEN_CLIENT_ID=<client id from the IDEN dashboard>
  ///
  /// Without it the login screen is exactly as before (Google only).
  static const String idenIssuer =
      String.fromEnvironment('IDEN_ISSUER', defaultValue: 'https://iden.live');
  static const String idenClientId =
      String.fromEnvironment('IDEN_CLIENT_ID', defaultValue: '');

  /// Must be registered, character for character, on the IDEN client. The
  /// scheme is wired up in android/app/build.gradle.kts and ios Info.plist.
  static const String idenRedirectUri = 'com.mycents.mycents:/oauthredirect';

  static bool get hasIden => idenClientId.isNotEmpty;

  static const Duration engineTimeout = Duration(seconds: 180);
  static const Duration apiTimeout = Duration(seconds: 30);

  /// True when the backend is configured. Whether the engine is up is the
  /// backend's business now: `/api/v1/engine/ready` answers `ok: false`
  /// with a reason when the GPU box is off or unconfigured, and the capture
  /// screen shows that. Everything except scanning works regardless.
  static bool get useRealBackend => apiBaseUrl.isNotEmpty;

  static bool get hasApi => apiBaseUrl.isNotEmpty;

  /// Scanning is possible whenever the backend is — the engine sits behind
  /// it. Kept as a name so the capture flow reads the same as before.
  static bool get hasEngine => hasApi;

  static String describe() =>
      'api=${apiBaseUrl.isEmpty ? "(mock)" : apiBaseUrl} (engine via backend)';
}
