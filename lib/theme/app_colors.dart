import 'package:flutter/material.dart';

/// Palette tokens.
///
/// Base tokens (primary blue, dark navy text, light bg) are pulled from the
/// team's prototype.html loading-screen assets. `prototype.html` bundles its
/// full design via a client-side JS unpacker that can't be statically parsed,
/// so category accents below use the report's Categories.png swatches
/// (re-tuned for a light theme) plus the instructions.md fallback table.
class AppColors {
  AppColors._();

  static const primary = Color(0xFF2E5BE8);
  static const primaryDark = Color(0xFF1F42B0);
  static const background = Color(0xFFF6F7FB);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF1A2332);
  static const textSecondary = Color(0xFF6B7280);
  static const success = Color(0xFF22C55E);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFEF4444);
  static const divider = Color(0xFFE5E7EB);

  // Category accents (icon/badge/chart color per category).
  static const catFoodDining = Color(0xFF2E5BE8);
  static const catGroceries = Color(0xFF16A34A);
  static const catTransport = Color(0xFFD97706);
  static const catShopping = Color(0xFFDB2777);
  static const catHealthWellness = Color(0xFF0D9488);
  static const catBillsUtilities = Color(0xFF4F46E5);
  static const catEntertainment = Color(0xFFEA580C);
  static const catEducation = Color(0xFF6B7280);
}
