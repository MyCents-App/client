import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Thai → English on the phone, for item and shop names the backend does
/// not already know in English.
///
/// This is the LAST resort in the layering, not the first: the backend
/// serves `nameEn` from the product catalog whenever the item is a known
/// product, and that name was written by a retailer or corrected by a user.
/// ML Kit's 30 MB model is good on ordinary words and literal on receipt
/// shorthand, so it only fills the gaps — and what it produces is posted
/// back with the draft, so the same gap is filled from the catalog next time.
///
/// Free, offline after a one-time ~30 MB pack download, no key. Android and
/// iOS only, which is every platform this app ships on.
abstract class Translator {
  /// Whether the language packs are on the device. Translation before this
  /// is true throws inside the plugin.
  Future<bool> isReady();

  /// Download the Thai and English packs. Idempotent. Returns whether they
  /// are present afterwards.
  Future<bool> ensureModel({bool wifiOnly = true});

  /// Thai text in, English out. Throws if the packs are missing.
  Future<String> translateThai(String text);

  Future<void> close();
}

/// One character of Thai script is enough: "นม UHT 250 มล." still needs the
/// Thai read. Same rule as the backend's `needs_translation`, so both sides
/// agree on what counts as already-English.
final RegExp thaiScript = RegExp(r'[฀-๿]');

bool needsTranslation(String? text) =>
    text != null && thaiScript.hasMatch(text);

/// The service the screens use. Memoizes per string so a rebuild, or the
/// same item on the extraction and review screens, translates once.
class TranslationService {
  TranslationService(this._translator);

  final Translator _translator;
  final Map<String, String> _cache = {};
  bool? _ready;

  Future<bool> get isReady async => _ready ??= await _translator.isReady();

  /// Best-effort pack download at startup. Never throws: a phone on mobile
  /// data without the pack simply shows Thai until it gets Wi-Fi.
  Future<bool> ensureModel({bool wifiOnly = true}) async {
    try {
      _ready = await _translator.ensureModel(wifiOnly: wifiOnly);
    } catch (_) {
      _ready = false;
    }
    return _ready!;
  }

  /// English for [text], or null when [text] has no Thai in it, the packs
  /// are missing, or translation failed. Null means "show the original" —
  /// never an error the user has to deal with on a review screen.
  Future<String?> translate(String? text) async {
    if (!needsTranslation(text)) return null;
    final key = text!.trim();
    final hit = _cache[key];
    if (hit != null) return hit;
    if (!await isReady) return null;
    try {
      final out = (await _translator.translateThai(key)).trim();
      if (out.isEmpty || out == key) return null;
      return _cache[key] = out;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() => _translator.close();
}

/// The real thing, over ML Kit.
class MlKitTranslator implements Translator {
  MlKitTranslator()
      : _translator = OnDeviceTranslator(
          sourceLanguage: TranslateLanguage.thai,
          targetLanguage: TranslateLanguage.english,
        );

  final OnDeviceTranslator _translator;
  final _models = OnDeviceTranslatorModelManager();

  static final _thai = TranslateLanguage.thai.bcpCode;
  static final _english = TranslateLanguage.english.bcpCode;

  @override
  Future<bool> isReady() async =>
      await _models.isModelDownloaded(_thai) &&
      await _models.isModelDownloaded(_english);

  @override
  Future<bool> ensureModel({bool wifiOnly = true}) async {
    for (final lang in [_thai, _english]) {
      if (!await _models.isModelDownloaded(lang)) {
        await _models.downloadModel(lang, isWifiRequired: wifiOnly);
      }
    }
    return isReady();
  }

  @override
  Future<String> translateThai(String text) => _translator.translateText(text);

  @override
  Future<void> close() => _translator.close();
}
