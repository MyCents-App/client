import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_palette.dart';

/// The four steps of a scan, on the home screen.
///
/// Dismissible and remembered, because a walkthrough that will not go away is
/// worse than no walkthrough: after the second receipt the user knows this,
/// and the space belongs to their spending.
///
/// Deliberately says what the app does to their receipt AND what it asks of
/// them. The review step is not a formality — extraction is right about
/// two-thirds of the time, so "check it" is load-bearing, not politeness.
class GettingStartedCard extends ConsumerStatefulWidget {
  const GettingStartedCard({super.key});

  @override
  ConsumerState<GettingStartedCard> createState() => _GettingStartedCardState();
}

class _GettingStartedCardState extends ConsumerState<GettingStartedCard> {
  static const _key = 'gettingStartedDismissed';

  /// null while unknown — the card must not flash in and back out on launch.
  bool? _dismissed;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() => _dismissed = prefs.getBool(_key) ?? false);
      }
    } catch (_) {
      // A preference that cannot be read is not worth hiding the card over.
      if (mounted) setState(() => _dismissed = false);
    }
  }

  Future<void> _dismiss() async {
    setState(() => _dismissed = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {
      // It stays dismissed for this session either way.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed != false) return const SizedBox.shrink();

    // One line each, no second sentence. A walkthrough people actually read
    // is one they can finish at a glance; the detail belongs on the screen
    // where it applies — the capture tips and the review notice both say more,
    // at the moment it matters.
    const steps = <(IconData, String)>[
      (Icons.photo_camera_outlined, 'Photograph your receipt'),
      (
        Icons.fact_check_outlined,
        'Check what we read from your receipt and fix any mistakes',
      ),
      (Icons.sell_outlined, 'Confirm the categories'),
      (Icons.people_outline, "Share anything that wasn't yours"),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
        decoration: BoxDecoration(
          color: context.palette.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: context.palette.primary.withValues(alpha: 0.22),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'How MyCents works',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: context.palette.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close,
                      size: 18, color: context.palette.textSecondary),
                  onPressed: _dismiss,
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10, right: 4),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: context.palette.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(steps[i].$1, size: 16, color: context.palette.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        steps[i].$2,
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => context.push('/capture'),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('Scan my first receipt'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
