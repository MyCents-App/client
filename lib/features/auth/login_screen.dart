import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  Future<void> _restoreSession() async {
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

  @override
  Widget build(BuildContext context) {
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
                  onPressed: _loading ? null : _signIn,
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
            ],
          ),
        ),
      ),
    );
  }
}
