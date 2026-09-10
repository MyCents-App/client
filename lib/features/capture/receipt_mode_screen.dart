import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/receipt.dart';
import '../../providers/capture_session_provider.dart';
import '../../theme/app_palette.dart';
import '../../widgets/app_card.dart';

class ReceiptModeScreen extends ConsumerWidget {
  const ReceiptModeScreen({super.key, this.source});

  /// 'gallery' when the user chose Upload rather than Scan.
  final String? source;

  void _choose(BuildContext context, WidgetRef ref, ReceiptMode mode) {
    ref.read(captureSessionProvider.notifier).state = CaptureSession(mode: mode);
    final query = source == null ? '' : '?source=$source';
    context.push('/capture/camera$query');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Receipt')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'One receipt per scan',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              "Scan one receipt at a time — don't mix items from different receipts "
              'into a single scan. Tell us how long this one is so we know how many '
              "photos you'll need.",
              style: TextStyle(color: context.palette.textSecondary, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 24),
            _ModeCard(
              icon: Icons.receipt_outlined,
              title: 'Short receipt',
              subtitle: 'Fits in one photo. Most receipts are this.',
              onTap: () => _choose(context, ref, ReceiptMode.short),
            ),
            const SizedBox(height: 12),
            _ModeCard(
              icon: Icons.receipt_long,
              title: 'Long receipt',
              subtitle: "Runs longer than one photo can capture. You'll be able to take "
                  "2-3 photos (one per section) and we'll combine them into one receipt "
                  'automatically.',
              onTap: () => _choose(context, ref, ReceiptMode.long),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.palette.primary, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style: TextStyle(color: context.palette.textSecondary, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.palette.textSecondary),
        ],
      ),
    );
  }
}
