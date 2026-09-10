import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import 'formatters.dart';

/// THB-formatted amount. Expenses render as neutral dark text by default;
/// pass [negative] to show it in the red "spend" tone with a leading minus.
class AmountText extends StatelessWidget {
  const AmountText(
    this.amount, {
    super.key,
    this.negative = false,
    this.style,
    this.color,
  });

  final double amount;
  final bool negative;
  final TextStyle? style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = negative
        ? '-${Formatters.currency(amount)}'
        : Formatters.currency(amount);
    return Text(
      text,
      style: (style ?? const TextStyle()).copyWith(
        color: color ?? (negative ? context.palette.error : context.palette.textPrimary),
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
