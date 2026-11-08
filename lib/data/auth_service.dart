import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:google_sign_in/google_sign_in.dart';

import 'iden_auth.dart';

/// Real Google sign-in via Firebase Auth. The rest of the app (receipts,
/// friends, splits, notifications) still runs entirely on [MockRepository]
/// in-memory data until the real backend exists — this service only owns
/// the identity/session, not app data.
///
/// "Continue with IDEN" is a second, optional way in ([IdenAuth]); it only
/// exists when the app is built with IDEN_CLIENT_ID. Google is untouched.
class AuthService {
  AuthService({fb.FirebaseAuth? auth, GoogleSignIn? googleSignIn, IdenAuth? iden})
      : _auth = auth ?? fb.FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn(),
        _iden = iden ?? IdenAuth.instance;

  final fb.FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;
  final IdenAuth _iden;

  fb.User? get currentFirebaseUser => _auth.currentUser;

  Stream<fb.User?> get authStateChanges => _auth.authStateChanges();

  /// Whether the "Continue with IDEN" button should be offered at all.
  bool get idenAvailable => _iden.isConfigured;

  /// Returns the signed-in Firebase [User], or null if the user cancelled
  /// the Google account picker.
  Future<fb.User?> signInWithGoogle() async {
    final account = await _googleSignIn.signIn();
    if (account == null) return null;
    // A leftover IDEN session would win in ApiClient; one account at a time.
    // No-op when IDEN is not configured.
    if (await _iden.hasSession()) await _iden.signOut();
    final googleAuth = await account.authentication;
    final credential = fb.GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
    final userCredential = await _auth.signInWithCredential(credential);
    return userCredential.user;
  }

  /// Opens IDEN's sign-in in the system browser. Null if the person closed it.
  Future<IdenProfile?> signInWithIden() async {
    final profile = await _iden.signIn();
    if (profile != null && _auth.currentUser != null) {
      await Future.wait([_auth.signOut(), _googleSignIn.signOut()]);
    }
    return profile;
  }

  /// The stored IDEN session's profile, or null when there is none — used to
  /// restore the session on launch the way [currentFirebaseUser] is.
  Future<IdenProfile?> currentIdenProfile() async =>
      await _iden.hasSession() ? _iden.profile() : null;

  Future<void> signOut() async {
    await Future.wait([_auth.signOut(), _googleSignIn.signOut(), _iden.signOut()]);
  }
}
