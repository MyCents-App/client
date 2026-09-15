import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/translation_service.dart';

/// On-device translation. The service is created once and shared; the
/// memo cache inside it is what makes the same item translate only once
/// across the extraction and review screens.
///
/// Tests override this with a [TranslationService] wrapped around a fake
/// [Translator]; the widget tree never touches ML Kit directly.
final translationServiceProvider = Provider<TranslationService>((ref) {
  final service = TranslationService(
    kIsWeb ? _NoTranslator() : MlKitTranslator(),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Which name the user wants to read. A property of this phone, like the
/// theme — it is not sent to the server and survives sign-out.
enum DisplayLanguage {
  /// What the receipt printed.
  original,

  /// The English name when one is known, otherwise the original.
  english,
}

class DisplayLanguageNotifier extends StateNotifier<DisplayLanguage> {
  DisplayLanguageNotifier() : super(_defaultForDevice()) {
    _restore();
  }

  static const _key = 'displayLanguage';

  /// A phone set to Thai reads the receipt as printed; every other locale
  /// gets English. The user can flip it either way in Account settings.
  static DisplayLanguage _defaultForDevice() {
    final locale = PlatformDispatcher.instance.locale;
    return locale.languageCode == 'th'
        ? DisplayLanguage.original
        : DisplayLanguage.english;
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_key);
      if (stored != null) {
        state = DisplayLanguage.values.firstWhere(
          (v) => v.name == stored,
          orElse: () => state,
        );
      }
    } catch (_) {
      // Same stance as the theme: an unreadable preference is not worth
      // failing a launch over.
    }
  }

  Future<void> set(DisplayLanguage value) async {
    if (value == state) return;
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {}
  }
}

final displayLanguageProvider =
    StateNotifierProvider<DisplayLanguageNotifier, DisplayLanguage>(
  (ref) => DisplayLanguageNotifier(),
);

/// The name to show for something with an original and an optional English
/// rendering, under the current preference. One rule, used everywhere a
/// name is rendered, so the toggle cannot half-apply.
String displayName(DisplayLanguage pref, String original, String? english) {
  if (pref == DisplayLanguage.english && english != null && english.isNotEmpty) {
    return english;
  }
  return original;
}

/// Web has no ML Kit. The app does not ship there, but the mock build
/// compiles for it, so translation simply declines rather than crashes.
class _NoTranslator implements Translator {
  @override
  Future<bool> isReady() async => false;
  @override
  Future<bool> ensureModel({bool wifiOnly = true}) async => false;
  @override
  Future<String> translateThai(String text) async => text;
  @override
  Future<void> close() async {}
}
