import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

/// AI/confidence tag shown on the review screen. Step 5 (the ML fallback
/// match) gets the "AI" chip called out in the spec; steps 1-4 read as a
/// plain "Auto" tag; anything lower shows the raw confidence.
class ConfidenceTag extends StatelessWidget {
  const ConfidenceTag({super.key, required this.matchStep, required this.confidence});

  final int matchStep;
  final double confidence;

  @override
  Widget build(BuildContext context) {
    final isAi = matchStep == 5;
    final label = isAi
        ? 'AI · ${(confidence * 100).round()}%'
        : 'Auto · ${(confidence * 100).round()}%';
    final color = isAi ? context.palette.primary : context.palette.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isAi ? Icons.auto_awesome : Icons.check_circle, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Small scanned-vs-manual indicator shown on transaction rows.
class CaptureModeIndicator extends StatelessWidget {
  const CaptureModeIndicator({super.key, required this.isManual});

  final bool isManual;

  @override
  Widget build(BuildContext context) {
    return Icon(
      isManual ? Icons.edit_outlined : Icons.document_scanner_outlined,
      size: 14,
      color: context.palette.textSecondary,
    );
  }
}
