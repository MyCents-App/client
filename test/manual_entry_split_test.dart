import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mycents/data/mock_repository.dart';
import 'package:mycents/features/manual_entry/manual_entry_screen.dart';
import 'package:mycents/models/bill_split.dart';
import 'package:mycents/providers/repository_providers.dart';

/// Splitting a hand-typed expense.
///
/// The bug these pin: sharing a ฿100 expense with one friend sent no amount,
/// and the server divides a blank share only among the people it is SENT to
/// — never the payer — so the friend was asked for all ฿100.
class _RecordingRepository extends MockRepository {
  List<ItemShare>? shared;

  @override
  Future<BillSplit> shareItems({
    String? receiptId,
    required List<ItemShare> shares,
  }) {
    shared = shares;
    return super.shareItems(receiptId: receiptId, shares: shares);
  }
}

void main() {
  late _RecordingRepository repo;

  setUp(() => repo = _RecordingRepository());

  Future<void> pumpNewExpense(WidgetTester tester) async {
    await tester.runAsync(() => repo.signInWithGoogleAccount(
          email: 'tester@example.com',
          displayName: 'Tester',
          avatarUrl: null,
        ));
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
      GoRoute(path: '/new', builder: (_, _) => const ManualEntryScreen()),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    router.push('/new');
    await tester.pumpAndSettle();
  }

  Future<void> tapInForm(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 120,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  test('an even share counts everyone and rounds like the server', () {
    expect(evenShare(100, 2), 50);
    expect(evenShare(100, 3), 33.33);
    expect(evenShare(0.05, 2), 0.03); // half-up, as Decimal ROUND_HALF_UP
  });

  testWidgets('one friend and a blank share is half, not all of it',
      (tester) async {
    await pumpNewExpense(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Dinner');
    await tester.enterText(find.byType(TextFormField).at(1), '100');
    await tester.pumpAndSettle();

    await tapInForm(tester, find.widgetWithText(FilterChip, 'Ploy Suwannaphum'));
    expect(find.textContaining('You keep ฿50.00'), findsOneWidget);

    await tapInForm(tester, find.widgetWithText(ElevatedButton, 'Add Expense'));

    expect(repo.shared, hasLength(1));
    expect(repo.shared!.single.assigneeEmail, 'ploy@example.com');
    expect(repo.shared!.single.shareAmount, 50);
  });

  testWidgets('a typed share is sent as typed', (tester) async {
    await pumpNewExpense(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Dinner');
    await tester.enterText(find.byType(TextFormField).at(1), '100');
    await tester.pumpAndSettle();

    await tapInForm(tester, find.widgetWithText(FilterChip, 'Ploy Suwannaphum'));
    await tester.enterText(
        find.byKey(const ValueKey('share-f1')), '30');
    await tester.pumpAndSettle();
    expect(find.textContaining('You keep ฿70.00'), findsOneWidget);

    await tapInForm(tester, find.widgetWithText(ElevatedButton, 'Add Expense'));

    expect(repo.shared!.single.shareAmount, 30);
  });

  testWidgets('shares over the total are refused before saving',
      (tester) async {
    await pumpNewExpense(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Dinner');
    await tester.enterText(find.byType(TextFormField).at(1), '100');
    await tester.pumpAndSettle();

    await tapInForm(tester, find.widgetWithText(FilterChip, 'Ploy Suwannaphum'));
    await tester.enterText(
        find.byKey(const ValueKey('share-f1')), '150');
    await tester.pumpAndSettle();

    await tapInForm(tester, find.widgetWithText(ElevatedButton, 'Add Expense'));

    expect(repo.shared, isNull);
    expect(find.text('The shares add up to more than the amount.'),
        findsOneWidget);
  });
}
