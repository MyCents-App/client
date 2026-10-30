import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';

/// "Bring your own Gemini key" — see [GeminiKeyStore] for how it is used.
///
/// A phone-level setting like the theme: it never reaches the profile on
/// the server, so it needs no Save changes and lives outside the form.
class GeminiKeySection extends ConsumerStatefulWidget {
  const GeminiKeySection({super.key});

  @override
  ConsumerState<GeminiKeySection> createState() => _GeminiKeySectionState();
}

class _GeminiKeySectionState extends ConsumerState<GeminiKeySection> {
  final _controller = TextEditingController();
  bool _loaded = false;
  String? _savedKey;
  bool _primary = true;
  bool _obscure = true;
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = ref.read(geminiKeyStoreProvider);
    final key = await store.key();
    final primary = await store.primary();
    if (!mounted) return;
    setState(() {
      _savedKey = key;
      // A new key defaults to "main": a user who bothers to paste one wants
      // it used.
      _primary = key == null ? true : primary;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _controller.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Paste a key first.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    // Checked before it is kept: a typo saved silently would only surface
    // as every scan quietly going to the fallback.
    final problem = await ref.read(repositoryProvider).checkGeminiKey(key);
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _checking = false;
        _error = problem;
      });
      return;
    }
    await ref.read(geminiKeyStoreProvider).save(key, primary: _primary);
    if (!mounted) return;
    _controller.clear();
    setState(() {
      _checking = false;
      _savedKey = key;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Gemini key saved.')),
    );
  }

  Future<void> _remove() async {
    await ref.read(geminiKeyStoreProvider).clear();
    if (!mounted) return;
    setState(() {
      _savedKey = null;
      _primary = true;
    });
  }

  Future<void> _setPrimary(bool value) async {
    setState(() => _primary = value);
    if (_savedKey != null) {
      await ref.read(geminiKeyStoreProvider).setPrimary(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: context.palette.textSecondary, fontSize: 12.5);
    final saved = _savedKey;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Your own Gemini key',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 4),
        Text(
          'Optional. Paste a free API key from Google AI Studio '
          '(aistudio.google.com/apikey) and receipts are read by Gemini on '
          'your own quota. When it runs out, the MyCents scanner takes over.',
          style: secondary,
        ),
        const SizedBox(height: 8),
        Text(
          "On Gemini's free tier, Google may use your receipt photos to "
          'improve its products, and people may review them.',
          style: secondary.copyWith(fontStyle: FontStyle.italic),
        ),
        const SizedBox(height: 10),
        if (!_loaded)
          const LinearProgressIndicator()
        else if (saved != null)
          Row(
            children: [
              Icon(Icons.key_rounded, size: 18, color: context.palette.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  // The last four are enough to tell two keys apart and
                  // useless to anyone looking over a shoulder.
                  'Key saved  ••••${saved.substring(saved.length - 4)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(onPressed: _remove, child: const Text('Remove')),
            ],
          )
        else
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Gemini API key',
              errorText: _error,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        if (_loaded)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use Gemini as my main scanner'),
            subtitle: Text(
              _primary
                  ? 'Every scan tries Gemini first.'
                  : 'Gemini is used only when the MyCents scanner is offline.',
              style: secondary,
            ),
            value: _primary,
            onChanged: _setPrimary,
          ),
        if (_loaded && saved == null)
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: _checking ? null : _save,
              child: _checking
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Check and save'),
            ),
          ),
      ],
    );
  }
}
