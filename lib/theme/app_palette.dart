import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The semantic palette, resolved per brightness.
///
/// [AppColors] holds raw hex tokens and stays the light source of truth;
/// this is the layer widgets actually read, so the same call site paints
/// correctly in either theme. Registered as a [ThemeExtension] rather than
/// looked up from a provider so it travels with `Theme.of`, which means
/// dialogs, bottom sheets and any other screen pushed onto a fresh route
/// inherit it without being told about it.
///
/// Read it as `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.primary,
    required this.primaryDark,
    required this.success,
    required this.warning,
    required this.error,
    required this.catFoodDining,
    required this.catGroceries,
    required this.catTransport,
    required this.catShopping,
    required this.catHealthWellness,
    required this.catBillsUtilities,
    required this.catEntertainment,
    required this.catEducation,
  });

  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color primary;
  final Color primaryDark;
  final Color success;
  final Color warning;
  final Color error;

  final Color catFoodDining;
  final Color catGroceries;
  final Color catTransport;
  final Color catShopping;
  final Color catHealthWellness;
  final Color catBillsUtilities;
  final Color catEntertainment;
  final Color catEducation;

  static const light = AppPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    divider: AppColors.divider,
    primary: AppColors.primary,
    primaryDark: AppColors.primaryDark,
    success: AppColors.success,
    warning: AppColors.warning,
    error: AppColors.error,
    catFoodDining: AppColors.catFoodDining,
    catGroceries: AppColors.catGroceries,
    catTransport: AppColors.catTransport,
    catShopping: AppColors.catShopping,
    catHealthWellness: AppColors.catHealthWellness,
    catBillsUtilities: AppColors.catBillsUtilities,
    catEntertainment: AppColors.catEntertainment,
    catEducation: AppColors.catEducation,
  );

  /// The dark palette.
  ///
  /// Surfaces are a desaturated navy rather than black, so the brand blue
  /// still reads as blue against them. Every accent is *lifted* from its
  /// light counterpart: the light values are tuned for contrast against a
  /// near-white background and go muddy on a dark one — the mid-tone blue
  /// and the grey used for Education are the worst of them.
  static const dark = AppPalette(
    background: Color(0xFF0E1420),
    surface: Color(0xFF172033),
    textPrimary: Color(0xFFE7ECF5),
    textSecondary: Color(0xFF99A5BA),
    divider: Color(0xFF263148),
    primary: Color(0xFF7C9BFF),
    primaryDark: Color(0xFF5B7BE8),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    error: Color(0xFFF87171),
    catFoodDining: Color(0xFF7C9BFF),
    catGroceries: Color(0xFF4ADE80),
    catTransport: Color(0xFFFBBF24),
    catShopping: Color(0xFFF472B6),
    catHealthWellness: Color(0xFF2DD4BF),
    catBillsUtilities: Color(0xFFA5B4FC),
    catEntertainment: Color(0xFFFB923C),
    catEducation: Color(0xFFA9B2C1),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? primary,
    Color? primaryDark,
    Color? success,
    Color? warning,
    Color? error,
    Color? catFoodDining,
    Color? catGroceries,
    Color? catTransport,
    Color? catShopping,
    Color? catHealthWellness,
    Color? catBillsUtilities,
    Color? catEntertainment,
    Color? catEducation,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      catFoodDining: catFoodDining ?? this.catFoodDining,
      catGroceries: catGroceries ?? this.catGroceries,
      catTransport: catTransport ?? this.catTransport,
      catShopping: catShopping ?? this.catShopping,
      catHealthWellness: catHealthWellness ?? this.catHealthWellness,
      catBillsUtilities: catBillsUtilities ?? this.catBillsUtilities,
      catEntertainment: catEntertainment ?? this.catEntertainment,
      catEducation: catEducation ?? this.catEducation,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      catFoodDining: Color.lerp(catFoodDining, other.catFoodDining, t)!,
      catGroceries: Color.lerp(catGroceries, other.catGroceries, t)!,
      catTransport: Color.lerp(catTransport, other.catTransport, t)!,
      catShopping: Color.lerp(catShopping, other.catShopping, t)!,
      catHealthWellness:
          Color.lerp(catHealthWellness, other.catHealthWellness, t)!,
      catBillsUtilities:
          Color.lerp(catBillsUtilities, other.catBillsUtilities, t)!,
      catEntertainment: Color.lerp(catEntertainment, other.catEntertainment, t)!,
      catEducation: Color.lerp(catEducation, other.catEducation, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  /// The palette for the active theme.
  ///
  /// Falls back to [AppPalette.light] rather than throwing, so a widget
  /// pumped in a test without the app's ThemeData still builds.
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
