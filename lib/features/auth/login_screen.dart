import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api/api_exception.dart';
import '../../data/iden_auth.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _loading = false;
  // Separate so the spinner shows on the button that was tapped.
  bool _idenLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  Future<void> _restoreSession() async {
    if (await _restoreIdenSession()) return;
    final fbUser = ref.read(authServiceProvider).currentFirebaseUser;
    if (fbUser == null) return;
    final user = await ref.read(repositoryProvider).signInWithGoogleAccount(
          email: fbUser.email ?? '',
          displayName: fbUser.displayName,
          avatarUrl: fbUser.photoURL,
        );
    ref.read(currentUserProvider.notifier).state = user;
    resetSessionCaches(ref);
    if (mounted) context.go('/home');
  }

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fbUser = await ref.read(authServiceProvider).signInWithGoogle();
      if (fbUser == null) return; // user cancelled the account picker
      final user = await ref.read(repositoryProvider).signInWithGoogleAccount(
            email: fbUser.email ?? '',
            displayName: fbUser.displayName,
            avatarUrl: fbUser.photoURL,
          );
      ref.read(currentUserProvider.notifier).state = user;
    resetSessionCaches(ref);
      if (mounted) context.go('/home');
    } catch (e) {
      setState(() => _error = "Couldn't sign in — please try again.");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // --- Continue with IDEN (only when built with IDEN_CLIENT_ID) -----------

  /// True when a stored IDEN session was restored and we navigated away.
  Future<bool> _restoreIdenSession() async {
    try {
      final profile = await ref.read(authServiceProvider).currentIdenProfile();
      if (profile == null) return false;
      await _enterWithIden(profile);
      return true;
    } catch (_) {
      // Offline or the session ended: stay here and let them sign in.
      return false;
    }
  }

  Future<void> _signInWithIden() async {
    setState(() {
      _idenLoading = true;
      _error = null;
    });
    try {
      final profile = await ref.read(authServiceProvider).signInWithIden();
      if (profile == null) return; // closed the browser without signing in
      await _enterWithIden(profile);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = "Couldn't sign in with IDEN — please try again.");
    } finally {
      if (mounted) setState(() => _idenLoading = false);
    }
  }

  Future<void> _enterWithIden(IdenProfile profile) async {
    // Same entry point as Google: against the real backend this is GET /me
    // (which creates the account on first sight); the arguments only feed
    // the offline mock.
    final user = await ref.read(repositoryProvider).signInWithGoogleAccount(
          email: profile.email ?? '',
          displayName: profile.name,
          avatarUrl: profile.picture,
        );
    ref.read(currentUserProvider.notifier).state = user;
    resetSessionCaches(ref);
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final idenAvailable = ref.read(authServiceProvider).idenAvailable;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: context.palette.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.savings_rounded, color: Colors.white, size: 32),
              ),
              const SizedBox(height: 20),
              Text('Welcome to MyCents',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(
                'Sign in with your Google account to track your spending.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.textSecondary),
              ),
              const SizedBox(height: 32),
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: context.palette.error)),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _loading || _idenLoading ? null : _signIn,
                  icon: _loading
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : const Icon(Icons.g_mobiledata, size: 28),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(_loading ? 'Signing in…' : 'Continue with Google'),
                  ),
                ),
              ),
              if (idenAvailable) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('continue-with-iden'),
                    onPressed: _loading || _idenLoading ? null : _signInWithIden,
                    icon: _idenLoading
                        ? const SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4))
                        : const Icon(Icons.verified_user_outlined, size: 22),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(_idenLoading ? 'Signing in…' : 'Continue with IDEN'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
