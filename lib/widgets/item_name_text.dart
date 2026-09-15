import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/translation_providers.dart';
import '../theme/app_palette.dart';

/// A name that has an original (as printed on the receipt) and maybe an
/// English rendering, shown according to the display-language preference.
///
/// This is the ONE place that rule is applied to a rendered name, so the
/// toggle in Account settings cannot apply to history but not the review
/// screen. With [showSecondary] the other language appears underneath in
/// smaller text, so a user who reads both never loses the original.
///
/// [asPrinted] ignores the preference: the original is always on top and
/// the English underneath. The two review screens use it, because there the
/// user is checking the app against the paper in their hand, and the paper
/// is in Thai. History and analytics follow the preference.
class ItemNameText extends ConsumerWidget {
  const ItemNameText({
    super.key,
    required this.original,
    this.english,
    this.style,
    this.maxLines = 1,
    this.showSecondary = false,
    this.asPrinted = false,
  });

  final String original;
  final String? english;
  final TextStyle? style;
  final int maxLines;
  final bool showSecondary;
  final bool asPrinted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pref = ref.watch(displayLanguageProvider);
    final primary =
        asPrinted ? original : displayName(pref, original, english);
    final secondary = _secondary(primary);

    final primaryText = Text(
      primary,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (secondary == null) return primaryText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        primaryText,
        Text(
          secondary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: context.palette.textSecondary,
            fontSize: (style?.fontSize ?? 14) - 2,
          ),
        ),
      ],
    );
  }

  /// The language NOT shown as primary, when both exist and differ.
  String? _secondary(String primary) {
    if (!showSecondary && !asPrinted) return null;
    final en = english;
    if (en == null || en.isEmpty || en == original) return null;
    return primary == en ? original : en;
  }
}
