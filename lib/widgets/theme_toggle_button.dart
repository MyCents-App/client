import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/theme_provider.dart';

/// One-tap light/dark flip for the app bar.
///
/// Shows the theme you would get by tapping, not the one you are in — the
/// icon is an action, not a status. From `system` it commits to the explicit
/// opposite of whatever is on screen, so the first tap always visibly does
/// something.
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
      ),
      onPressed: () =>
          ref.read(themeModeProvider.notifier).toggle(isDarkNow: isDark),
    );
  }
}

/// The settings-side control: the full three-way choice, including
/// following the system, which a two-state switch cannot express.
class AppearanceTile extends ConsumerWidget {
  const AppearanceTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return ListTile(
      leading: Icon(
        Icons.brightness_6_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: const Text('Appearance'),
      subtitle: Text(_label(mode)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _pick(context, ref),
    );
  }

  static String _label(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'Follow system',
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
      };

  Future<void> _pick(BuildContext context, WidgetRef ref) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Appearance',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ),
            // Watched inside the sheet so the radio updates as it is tapped;
            // the sheet is its own route and would not rebuild otherwise.
            Consumer(
              builder: (context, ref, _) {
                final selected = ref.watch(themeModeProvider);
                return RadioGroup<ThemeMode>(
                  groupValue: selected,
                  onChanged: (picked) {
                    if (picked != null) {
                      ref.read(themeModeProvider.notifier).set(picked);
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final mode in ThemeMode.values)
                        RadioListTile<ThemeMode>(
                          value: mode,
                          title: Text(_label(mode)),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
