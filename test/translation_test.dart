import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycents/data/api/mappers.dart';
import 'package:mycents/data/translation_service.dart';
import 'package:mycents/models/receipt.dart';
import 'package:mycents/providers/translation_providers.dart';
import 'package:mycents/widgets/item_name_text.dart';

/// Scripted stand-in for ML Kit. Records what was asked so the memo cache
/// and the Thai short-circuit can be asserted on call counts.
class _FakeTranslator implements Translator {
  _FakeTranslator({this.ready = true, this.answers = const {}});

  bool ready;
  final Map<String, String> answers;
  final List<String> calls = [];

  @override
  Future<bool> isReady() async => ready;
  @override
  Future<bool> ensureModel({bool wifiOnly = true}) async => ready;
  @override
  Future<String> translateThai(String text) async {
    calls.add(text);
    return answers[text] ?? 'EN($text)';
  }

  @override
  Future<void> close() async {}
}

void main() {
  group('needsTranslation', () {
    test('any Thai character counts', () {
      expect(needsTranslation('ชีสโรลไส้กรอก'), isTrue);
      expect(needsTranslation('H UHT นมยูเอชิ ด.16'), isTrue);
    });

    test('Latin-only and empty do not', () {
      expect(needsTranslation('ARO Chicken Egg no.2'), isFalse);
      expect(needsTranslation('7-ELEVEN'), isFalse);
      expect(needsTranslation(''), isFalse);
      expect(needsTranslation(null), isFalse);
    });
  });

  group('TranslationService', () {
    test('Latin text never reaches the translator', () async {
      final fake = _FakeTranslator();
      final service = TranslationService(fake);
      expect(await service.translate('Coca-Cola 325ml'), isNull);
      expect(fake.calls, isEmpty);
    });

    test('translates Thai once and memoizes', () async {
      final fake = _FakeTranslator(answers: {'ไข่ไก่': 'Chicken egg'});
      final service = TranslationService(fake);
      expect(await service.translate('ไข่ไก่'), 'Chicken egg');
      expect(await service.translate(' ไข่ไก่ '), 'Chicken egg');
      expect(fake.calls, ['ไข่ไก่']);
    });

    test('missing packs yield null, not an error', () async {
      final fake = _FakeTranslator(ready: false);
      final service = TranslationService(fake);
      expect(await service.translate('ไข่ไก่'), isNull);
      expect(fake.calls, isEmpty);
    });

    test('an unchanged answer is treated as no translation', () async {
      final fake = _FakeTranslator(answers: {'ไข่': 'ไข่'});
      expect(await TranslationService(fake).translate('ไข่'), isNull);
    });
  });

  group('displayName', () {
    test('english preference falls back to the original when none is known', () {
      expect(displayName(DisplayLanguage.english, 'ไข่ไก่', 'Chicken egg'), 'Chicken egg');
      expect(displayName(DisplayLanguage.english, 'ไข่ไก่', null), 'ไข่ไก่');
      expect(displayName(DisplayLanguage.english, 'ไข่ไก่', ''), 'ไข่ไก่');
      expect(displayName(DisplayLanguage.original, 'ไข่ไก่', 'Chicken egg'), 'ไข่ไก่');
    });
  });

  group('Mappers', () {
    test('read nameEn and shopNameEn, treating blank as absent', () {
      final item = Mappers.reviewItem({
        'id': 'x', 'name': 'ไข่ไก่', 'nameEn': 'Chicken egg', 'price': '10.00',
        'category': 'Groceries', 'pipelineStep': 1, 'pipelineConfidence': '0.95',
      }, DateTime(2026, 9, 16));
      expect(item.nameEn, 'Chicken egg');

      final blank = Mappers.expenseItem({
        'id': 'y', 'name': 'ไข่', 'nameEn': '  ', 'price': '1.00',
        'category': 'Groceries', 'createdAt': '2026-09-16T00:00:00Z',
      });
      expect(blank.nameEn, isNull);

      final receipt = Mappers.receipt({
        'id': 'r', 'shopName': 'ร้านล่าติ', 'shopNameEn': 'Lati', 'status': 'confirmed',
        'createdAt': '2026-09-16T00:00:00Z', 'totalAmount': '0', 'items': [],
      });
      expect(receipt.shopNameEn, 'Lati');
    });
  });

  _draftCategoryTests();

  group('ItemNameText', () {
    // A fresh key per pump: a ProviderScope at the same tree position
    // keeps its container, and overrides are fixed at creation.
    Widget host(DisplayLanguage pref, Widget child) => ProviderScope(
          key: UniqueKey(),
          overrides: [
            displayLanguageProvider.overrideWith(
                (ref) => _FixedLanguage(pref)),
          ],
          child: MaterialApp(home: Scaffold(body: child)),
        );

    testWidgets('shows English under the preference, original otherwise',
        (tester) async {
      await tester.pumpWidget(host(DisplayLanguage.english,
          const ItemNameText(original: 'ไข่ไก่', english: 'Chicken egg')));
      expect(find.text('Chicken egg'), findsOneWidget);
      expect(find.text('ไข่ไก่'), findsNothing);

      await tester.pumpWidget(host(DisplayLanguage.original,
          const ItemNameText(original: 'ไข่ไก่', english: 'Chicken egg')));
      expect(find.text('ไข่ไก่'), findsOneWidget);
      expect(find.text('Chicken egg'), findsNothing);
    });

    testWidgets('falls back to the original when no English is known',
        (tester) async {
      await tester.pumpWidget(host(DisplayLanguage.english,
          const ItemNameText(original: 'ไข่ไก่', showSecondary: true)));
      expect(find.text('ไข่ไก่'), findsOneWidget);
    });

    testWidgets('asPrinted keeps the original on top whatever the preference',
        (tester) async {
      await tester.pumpWidget(host(
          DisplayLanguage.english,
          const ItemNameText(
              original: 'ไข่ไก่', english: 'Chicken egg', asPrinted: true)));
      final thai = tester.getTopLeft(find.text('ไข่ไก่'));
      final english = tester.getTopLeft(find.text('Chicken egg'));
      expect(thai.dy, lessThan(english.dy));
    });

    testWidgets('showSecondary renders the other language underneath',
        (tester) async {
      await tester.pumpWidget(host(
          DisplayLanguage.english,
          const ItemNameText(
              original: 'ไข่ไก่', english: 'Chicken egg', showSecondary: true)));
      expect(find.text('Chicken egg'), findsOneWidget);
      expect(find.text('ไข่ไก่'), findsOneWidget);
    });
  });
}

class _FixedLanguage extends DisplayLanguageNotifier {
  _FixedLanguage(DisplayLanguage value) {
    state = value;
  }
}

// --- the joint model's category rides along in the draft --------------------

void _draftCategoryTests() {
  group('DraftItem.category', () {
    test('defaults to null so an older engine changes nothing', () {
      final item = DraftItem(id: 'd0', name: 'ไข่ไก่', price: 10);
      expect(item.category, isNull);
      expect(item.subcategory, isNull);
    });

    test('carries what the engine wrote', () {
      final item = DraftItem(
          id: 'd1', name: 'ชีสโรลไส้กรอก', price: 26, category: 'Food & Dining');
      expect(item.category, 'Food & Dining');
    });
  });
}
