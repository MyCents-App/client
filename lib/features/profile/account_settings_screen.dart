import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_exception.dart';
import '../../providers/repository_providers.dart';
import '../../providers/translation_providers.dart';
import '../../theme/app_palette.dart';
import 'gemini_key_section.dart';

/// Edit the profile fields the user owns.
///
/// Display name only. Email is the addressable identity — it is how a friend
/// finds you to share an expense — and it comes from the Google account, so
/// it is shown but never editable here.
class AccountSettingsScreen extends ConsumerStatefulWidget {
  const AccountSettingsScreen({super.key});

  @override
  ConsumerState<AccountSettingsScreen> createState() =>
      _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends ConsumerState<AccountSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: ref.read(currentUserProvider)?.displayName ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final name = _nameController.text.trim();
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(repositoryProvider)
          .updateProfile(displayName: name);
      ref.read(currentUserProvider.notifier).state = updated;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
      Navigator.of(context).maybePop();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.userMessage)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final unchanged = _nameController.text.trim() == (user?.displayName ?? '');
    final language = ref.watch(displayLanguageProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Account Settings')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Display name',
                helperText: 'Shown on your profile and to people you split with.',
              ),
              // Rebuild so the Save button enables as soon as it differs.
              onChanged: (_) => setState(() {}),
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty) return 'Enter a display name.';
                if (text.length > 200) return 'That name is too long.';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: user?.email,
              decoration: const InputDecoration(
                labelText: 'Email',
                helperText: 'From your Google account. Friends use this to '
                    'find you, so it cannot be changed here.',
              ),
              enabled: false,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: (_saving || unchanged) ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save changes'),
            ),
            const SizedBox(height: 28),
            // A phone-level preference like the theme, so it lives outside
            // the form and needs no Save.
            const Text('Item names',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              'Receipts are read as printed. Show them that way, or in '
              'English where a translation is known.',
              style: TextStyle(color: context.palette.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            SegmentedButton<DisplayLanguage>(
              segments: const [
                ButtonSegment(
                  value: DisplayLanguage.original,
                  label: Text('As printed'),
                  icon: Icon(Icons.receipt_long_outlined),
                ),
                ButtonSegment(
                  value: DisplayLanguage.english,
                  label: Text('English'),
                  icon: Icon(Icons.translate),
                ),
              ],
              selected: {language},
              onSelectionChanged: (chosen) =>
                  ref.read(displayLanguageProvider.notifier).set(chosen.first),
            ),
            const SizedBox(height: 28),
            const GeminiKeySection(),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.palette.textSecondary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 18, color: context.palette.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your display name is a label, not an identity — changing '
                      'it never affects who can share expenses with you.',
                      style: TextStyle(
                          color: context.palette.textSecondary, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
