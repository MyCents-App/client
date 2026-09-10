import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's theme choice, persisted on the device.
///
/// Deliberately NOT stored on the server: it is a property of this phone,
/// not of the account. `PATCH /api/v1/me` carries displayName, avatarUrl and
/// monthlyBudget only, and adding a column so a preference could follow the
/// user between devices is a bigger decision than a display toggle warrants.
/// It therefore also survives a sign-out, unlike anything in
/// `resetSessionCaches`.
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _restore();
  }

  static const _key = 'themeMode';

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_key);
      if (stored != null) state = _decode(stored);
    } catch (_) {
      // A preference that cannot be read is not worth failing a launch over;
      // the app opens following the system setting.
    }
  }

  Future<void> set(ThemeMode mode) async {
    if (mode == state) return;
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, mode.name);
    } catch (_) {
      // The choice still applies for this session even if it cannot be saved.
    }
  }

  /// What the top-bar button does: flip to the opposite of what is on screen
  /// right now. From `system` that means committing to the explicit opposite
  /// of whatever the system currently resolves to, which is why this needs to
  /// be told [isDarkNow] rather than reading [state] alone.
  Future<void> toggle({required bool isDarkNow}) =>
      set(isDarkNow ? ThemeMode.light : ThemeMode.dark);

  static ThemeMode _decode(String name) => ThemeMode.values.firstWhere(
        (m) => m.name == name,
        orElse: () => ThemeMode.system,
      );
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(),
);
