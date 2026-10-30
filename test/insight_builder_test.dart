import 'package:flutter_test/flutter_test.dart';
import 'package:mycents/data/insight_builder.dart';
import 'package:mycents/models/category.dart';
import 'package:mycents/models/date_range.dart';

/// The insight card states facts about the user's own figures, so every
/// branch here is checkable against the numbers fed in. These tests exist
/// mostly to stop it ever claiming something the data does not support.
void main() {
  // 10 September, ten days into a thirty-day month.
  final september = DateRange(DateTime(2026, 9, 1), DateTime(2026, 9, 30));
  final tenthOfSeptember = DateTime(2026, 9, 10);

  InsightFacts facts({
    DateRange? range,
    DateTime? now,
    double total = 1000,
    double previousTotal = 0,
    double budget = 0,
    Map<Category, double> byCategory = const {},
    Map<Category, double> previousByCategory = const {},
  }) =>
      InsightFacts(
        range: range ?? september,
        now: now ?? tenthOfSeptember,
        total: total,
        previousTotal: previousTotal,
        budget: budget,
        byCategory: byCategory,
        previousByCategory: previousByCategory,
      );

  group('nothing to say', () {
    test('an empty period says so rather than inventing a trend', () {
      expect(buildInsightText(facts(total: 0)),
          'No spending recorded for this period yet.');
    });
  });

  group('budget pace', () {
    test('spending faster than the month is elapsing is called out', () {
      // 80% of the budget, 33% through the month.
      final text = buildInsightText(facts(total: 8000, budget: 10000));

      expect(text, contains('80%'));
      expect(text, contains('฿10,000'));
      expect(text, contains('฿2,000 left'));
      expect(text, contains('20 days'));
    });

    test('being comfortably within pace reads calmly', () {
      final text = buildInsightText(facts(total: 1500, budget: 10000));

      expect(text, contains('฿8,500 of your ฿10,000 budget left'));
      expect(text, isNot(contains('%')));
    });

    test('over budget states the overspend, not a percentage', () {
      final text = buildInsightText(facts(total: 11000, budget: 10000));

      expect(text, contains('฿1,000 over your ฿10,000 budget'));
    });

    test('a finished month is reported in the past tense', () {
      final text = buildInsightText(facts(
        range: DateRange(DateTime(2026, 8, 1), DateTime(2026, 8, 31)),
        total: 12000,
        budget: 10000,
      ));

      expect(text, contains('finished'));
      expect(text, contains('฿2,000 over'));
    });

    test('no budget set means no budget sentence', () {
      final text = buildInsightText(facts(total: 8000, previousTotal: 4000));

      expect(text, isNot(contains('budget')));
      expect(text, contains('100% more'));
    });

    test('a year is paced against exactly twelve months of budget', () {
      final text = buildInsightText(facts(
        range: DateRange(DateTime(2026, 1, 1), DateTime(2026, 12, 31)),
        now: DateTime(2026, 9, 10),
        total: 60000,
        budget: 10000,
      ));

      expect(text, contains('฿120,000'));
      expect(text, contains('year'));
    });
  });

  group('DateRange.budgetFor', () {
    test('a month is the monthly figure, a year twelve of it', () {
      expect(DateRange.thisMonth(DateTime(2026, 2, 10)).budgetFor(12000), 12000);
      expect(DateRange.thisYear(DateTime(2026, 2, 10)).budgetFor(12000), 144000);
    });

    test('a week has no budget, and neither does an unset one', () {
      expect(DateRange.thisWeek(DateTime(2026, 2, 10)).budgetFor(12000), isNull);
      expect(DateRange.thisMonth(DateTime(2026, 2, 10)).budgetFor(0), isNull);
    });

  });

  group('a week says nothing', () {
    // A single rent or utility payment lands inside one week and none of the
    // next, so any pace or week-on-week comparison reports a spike that says
    // nothing about how the person actually spends.
    test('is empty even with a budget and a comparison available', () {
      final text = buildInsightText(facts(
        range: DateRange(DateTime(2026, 9, 7), DateTime(2026, 9, 13)),
        now: DateTime(2026, 9, 9),
        total: 2000,
        previousTotal: 500,
        budget: 10000,
        byCategory: {Category.foodDining: 2000},
        previousByCategory: {Category.foodDining: 500},
      ));

      expect(text, isEmpty);
    });

    test('is empty even when the week has no spending at all', () {
      final text = buildInsightText(facts(
        range: DateRange(DateTime(2026, 9, 7), DateTime(2026, 9, 13)),
        now: DateTime(2026, 9, 9),
        total: 0,
        budget: 10000,
      ));

      expect(text, isEmpty);
    });
  });

  group('comparison with the previous period', () {
    test('a rise is stated with its direction and the old figure', () {
      final text = buildInsightText(facts(total: 1200, previousTotal: 1000));

      expect(text, contains('20% more'));
      expect(text, contains('the same point last month'));
      expect(text, contains('฿1,000'));
    });

    test('a fall is stated as less', () {
      final text = buildInsightText(facts(total: 800, previousTotal: 1000));

      expect(text, contains('20% less'));
    });

    test('a small change is not dressed up as a trend', () {
      final text = buildInsightText(facts(total: 1020, previousTotal: 1000));

      expect(text, contains('about the same'));
    });

    test('no previous spending means no comparison', () {
      final text = buildInsightText(facts(
        total: 1000,
        byCategory: {Category.foodDining: 1000},
      ));

      expect(text, isNot(contains('last month')));
    });
  });

  group('category movement', () {
    test('names the category that moved most in MONEY, not percentage', () {
      final text = buildInsightText(facts(
        total: 3000,
        previousTotal: 2000,
        byCategory: {
          Category.foodDining: 2400, // +900
          Category.transport: 600, // +500 in %, but only ฿500
        },
        previousByCategory: {
          Category.foodDining: 1500,
          Category.transport: 100,
        },
      ));

      expect(text, contains('Food & Dining is up ฿900'));
      expect(text, isNot(contains('Transport')));
    });

    test('a fall is reported as down', () {
      final text = buildInsightText(facts(
        total: 1000,
        previousTotal: 1000,
        byCategory: {Category.shopping: 200},
        previousByCategory: {Category.shopping: 900},
      ));

      expect(text, contains('Shopping is down ฿700'));
    });
  });

  test('budget and comparison appear together when both are known', () {
    final text = buildInsightText(facts(
      total: 8000,
      previousTotal: 4000,
      budget: 10000,
    ));

    expect(text, contains('budget'));
    expect(text, contains('100% more'));
  });
}
