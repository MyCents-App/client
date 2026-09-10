import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mycents/data/mock_repository.dart';
import 'package:mycents/features/manual_entry/manual_entry_screen.dart';
import 'package:mycents/models/category.dart';
import 'package:mycents/models/expense_item.dart';
import 'package:mycents/providers/repository_providers.dart';

/// Screen-level tests for the expense editor.
///
/// These exist because the editor's bugs have all been of one kind: a field
/// the user changes on screen that never reaches the repository. Nothing
/// below the widget layer catches that — the date bug passed `flutter
/// analyze` and every unit test, because the screen simply did not pass the
/// value on.
///
/// MockRepository needs no network, so driving the real screen is cheap —
/// but every one of its methods opens with a 350ms `Future.delayed`, and
/// inside `testWidgets` timers only fire while the tester pumps. Awaiting one
/// directly hangs forever, so all repository calls made outside the widget
/// tree go through `tester.runAsync`, which runs them on the real clock.
void main() {
  late MockRepository repo;

  /// The editor pops on save, so it cannot be the root route.
  Future<void> pumpEditor(WidgetTester tester, ExpenseItem item) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/edit',
          builder: (_, _) => ManualEntryScreen(existing: item),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/edit');
    await tester.pumpAndSettle();
  }

  /// Signs in and stores the item under test, on the real clock.
  Future<ExpenseItem> seedItem(WidgetTester tester) async {
    late ExpenseItem seeded;
    await tester.runAsync(() async {
      await repo.signInWithGoogleAccount(
        email: 'tester@example.com',
        displayName: 'Tester',
        avatarUrl: null,
      );
      seeded = await repo.addManualExpense(
        ExpenseItem(
          id: 'edit-me',
          name: 'Latte',
          price: 60,
          category: Category.foodDining,
          // A past month, so every day cell in the picker is selectable —
          // the picker's lastDate is today.
          date: DateTime(2026, 7, 10),
          isManual: true,
          matchStep: 0,
          confidence: 1,
        ),
      );
    });
    return seeded;
  }

  /// Taps something in the editor's form.
  ///
  /// The form is a lazy ListView, so anything below the fold is not built at
  /// all and `find.text` returns nothing — which is not the same as absent.
  /// Scroll it into view first.
  Future<void> tapInForm(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.scrollUntilVisible(
      target,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<ExpenseItem> reread(WidgetTester tester, String id) async {
    late ExpenseItem found;
    await tester.runAsync(() async {
      found = (await repo.getExpenseItems()).firstWhere((i) => i.id == id);
    });
    return found;
  }

  setUp(() {
    repo = MockRepository();
  });

  testWidgets('a changed date reaches the repository', (tester) async {
    final item = await seedItem(tester);
    await pumpEditor(tester, item);

    expect(find.text('10 Jul 2026'), findsOneWidget);

    await tapInForm(tester, '10 Jul 2026');
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // The field reflects the pick...
    expect(find.text('15 Jul 2026'), findsOneWidget);

    await tapInForm(tester, 'Save Changes');

    // ...and so does the stored item. This is the half that used to fail.
    expect((await reread(tester, item.id)).date, DateTime(2026, 7, 15));
  });

  testWidgets('a chosen subcategory reaches the repository', (tester) async {
    final item = await seedItem(tester);
    await pumpEditor(tester, item);

    await tapInForm(tester, 'Coffee & café');
    await tapInForm(tester, 'Save Changes');

    expect((await reread(tester, item.id)).subCategory, 'Coffee & café');
  });

  testWidgets('changing the category clears a now-invalid subcategory',
      (tester) async {
    final item = await seedItem(tester);
    await pumpEditor(tester, item);

    await tapInForm(tester, 'Coffee & café');

    // Transport has no 'Coffee & café'; keeping it would file a bus fare
    // under a coffee shop.
    await tapInForm(tester, 'Transport');

    // Not `findsNothing` on the old value: an unbuilt off-screen widget
    // would satisfy that without the reset ever happening. Scrolling to the
    // new category's own subcategory proves the list actually rebuilt.
    await tester.scrollUntilVisible(
      find.text('Public transit'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Public transit'), findsOneWidget);

    await tapInForm(tester, 'Save Changes');

    final saved = await reread(tester, item.id);
    expect(saved.category, Category.transport);
    expect(saved.subCategory, otherSubcategory);
  });

  testWidgets('an edited name and price still reach the repository',
      (tester) async {
    final item = await seedItem(tester);
    await pumpEditor(tester, item);

    await tester.enterText(find.byType(TextFormField).first, 'Flat white');
    await tester.enterText(find.byType(TextFormField).at(1), '75.50');
    await tester.pumpAndSettle();
    await tapInForm(tester, 'Save Changes');

    final saved = await reread(tester, item.id);
    expect(saved.name, 'Flat white');
    expect(saved.price, 75.50);
  });
}
