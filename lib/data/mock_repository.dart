import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/bill_split.dart';
import '../models/category.dart';
import '../models/date_range.dart';
import '../models/expense_item.dart';
import '../models/friend.dart';
import '../models/health_score.dart';
import '../models/rag_insight.dart';
import '../models/receipt.dart';
import 'mock_scan.dart';
import 'repository.dart';
import 'seed_data.dart';

const _uuid = Uuid();

/// In-memory implementation of [MyCentsRepository]. Everything lives in
/// plain Dart fields and is seeded once at construction; nothing touches
/// the network, a database, or any ML pipeline.
class MockRepository implements MyCentsRepository {
  MockRepository() {
    final now = DateTime.now();
    _friends = SeedData.buildFriends();
    _insights = SeedData.buildInsights();
    _notifications = SeedData.buildNotifications(now);
    _receipts = SeedData.buildReceipts(now);
    _items = [
      ...SeedData.buildStandaloneItems(now),
      for (final r in _receipts) ...r.items,
    ];

    final (incomingSplit, incomingNotification) = SeedData.buildIncomingShare(now);
    _splits.add(incomingSplit);
    _notifications.insert(0, incomingNotification);
  }

  /// Fixed mock UID — `login`/`register` always resolve to this user, so
  /// it doubles as "who am I" when deciding which side of an assignment
  /// (assignee vs. original sharer) the current session represents.
  static const _myId = 'user-1';

  AppUser? _currentUser;
  late List<Friend> _friends;
  late List<RagInsight> _insights;
  late List<AppNotification> _notifications;
  late List<Receipt> _receipts;
  late List<ExpenseItem> _items;
  final List<BillSplit> _splits = [];

  static const _delay = Duration(milliseconds: 350);

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Future<AppUser> signInWithGoogleAccount({
    required String email,
    required String? displayName,
    required String? avatarUrl,
  }) async {
    await Future.delayed(_delay);
    final seeded = SeedData.buildUser();
    _currentUser = AppUser(
      uid: _myId,
      email: email,
      displayName: (displayName == null || displayName.trim().isEmpty)
          ? seeded.displayName
          : displayName,
      avatarUrl: avatarUrl,
      monthlyBudget: seeded.monthlyBudget,
    );
    return _currentUser!;
  }

  @override
  Future<void> logout() async {
    await Future.delayed(_delay);
    _currentUser = null;
  }

  @override
  Future<void> updateBudget(double monthlyBudget) async {
    await Future.delayed(_delay);
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(monthlyBudget: monthlyBudget);
    }
  }

  @override
  Future<AppUser> updateProfile({String? displayName, String? avatarUrl}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _currentUser = _currentUser?.copyWith(
      displayName: displayName,
      avatarUrl: avatarUrl,
    );
    return _currentUser!;
  }

  // Nothing pushes to a mock account, so there is nowhere to register.
  @override
  Future<void> registerDeviceToken(String token) async {}

  @override
  Future<void> unregisterDeviceToken(String token) async {}

  @override
  Future<List<Receipt>> getReceipts() async {
    await Future.delayed(_delay);
    return List.unmodifiable(_receipts..sort((a, b) => b.date.compareTo(a.date)));
  }

  @override
  Future<Receipt> getReceipt(String id) async {
    await Future.delayed(_delay);
    return _receipts.firstWhere((r) => r.id == id);
  }

  @override
  Future<List<ExpenseItem>> getExpenseItems({DateRange? range, Set<Category>? cats}) async {
    await Future.delayed(_delay);
    return _items.where((i) {
      if (range != null && !range.contains(i.date)) return false;
      if (cats != null && cats.isNotEmpty && !cats.contains(i.category)) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  @override
  Future<ExpenseItem> addManualExpense(ExpenseItem item) async {
    await Future.delayed(_delay);
    _items.add(item);    return item;
  }


  @override
  Future<void> updateExpenseItem(ExpenseItem item) async {
    await Future.delayed(_delay);
    // Replace wholesale rather than copying field by field. The only caller
    // passes a full copyWith of the stored item, and the field-by-field
    // version silently dropped whatever it forgot to list — which is exactly
    // how an edited date used to be lost.
    final index = _items.indexWhere((i) => i.id == item.id);
    if (index == -1) return;
    _items[index] = item;
  }

  @override
  Future<void> updateShareCategory(
    String lineId, {
    required Category category,
    String? subCategory,
  }) async {
    await Future.delayed(_delay);
    final index = _items.indexWhere((i) => i.id == lineId);
    if (index == -1) return;
    _items[index] = _items[index]
        .copyWith(category: category, subCategory: subCategory);
  }

  @override
  Future<bool> engineReady() async => true;

  // No backend to ask; scanning is mocked anyway.
  @override
  Future<String?> checkGeminiKey(String key) async => null;

  @override
  Future<void> deleteExpenseItem(String id) async {
    await Future.delayed(_delay);
    _items.removeWhere((i) => i.id == id);
    for (final r in _receipts) {
      r.items.removeWhere((i) => i.id == id);
    }
  }

  @override
  Future<ExtractionDraft> extractReceipt({
    required List<String> sampleIds,
    required ReceiptMode mode,
    List<String?>? imagePaths,
  }) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    return MockScan.buildDraft(sampleIds: sampleIds, mode: mode, imagePaths: imagePaths);
  }

  @override
  Future<Receipt> categorizeReceipt(ExtractionDraft draft) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    final receipt = MockScan.buildFromDraft(draft);
    _receipts.add(receipt);
    return receipt;
  }

  @override
  Future<void> confirmReceipt(Receipt receipt) async {
    await Future.delayed(_delay);
    receipt.status = ReceiptStatus.confirmed;
    for (final item in receipt.items) {
      if (!_items.any((i) => i.id == item.id)) {
        _items.add(item);
      }
    }
  }

  @override
  Future<Map<Category, double>> spendingByCategory(DateRange range) async {
    await Future.delayed(_delay);
    final result = {for (final c in Category.values) c: 0.0};
    for (final item in _items) {
      if (range.contains(item.date)) {
        result[item.category] = (result[item.category] ?? 0) + item.price;
      }
    }
    return result;
  }

  @override
  Future<Map<String, double>> spendingBySubcategory(
      DateRange range, Category category) async {
    await Future.delayed(_delay);
    final result = <String, double>{};
    for (final item in _items) {
      if (item.category == category && range.contains(item.date)) {
        result[item.subCategory] = (result[item.subCategory] ?? 0) + item.price;
      }
    }
    return result;
  }

  @override
  Future<List<DailyTotal>> spendingTrend(DateRange range) async {
    await Future.delayed(_delay);
    final byDay = <DateTime, double>{};
    var cursor = DateTime(range.start.year, range.start.month, range.start.day);
    final end = DateTime(range.end.year, range.end.month, range.end.day);
    while (!cursor.isAfter(end)) {
      byDay[cursor] = 0.0;
      cursor = cursor.add(const Duration(days: 1));
    }
    for (final item in _items) {
      final day = DateTime(item.date.year, item.date.month, item.date.day);
      if (byDay.containsKey(day)) {
        byDay[day] = byDay[day]! + item.price;
      }
    }
    final sortedKeys = byDay.keys.toList()..sort();
    return [for (final k in sortedKeys) DailyTotal(k, byDay[k]!)];
  }

  @override
  Future<RagInsight> getInsight(DateRange range) async {
    await Future.delayed(_delay);
    final days = range.end.difference(range.start).inDays;
    String period;
    if (days <= 7) {
      period = 'week';
    } else if (days <= 31) {
      period = 'month';
    } else {
      period = 'year';
    }
    return _insights.firstWhere((i) => i.period == period, orElse: () => _insights.first);
  }

  @override
  Future<FinancialHealthScore> getHealthScore(DateRange range) async {
    await Future.delayed(_delay);

    final periodDays = range.end.difference(range.start).inDays + 1;
    final previousEnd = range.start.subtract(const Duration(days: 1));
    final previousStart = previousEnd.subtract(Duration(days: periodDays - 1));
    final previousRange = DateRange(previousStart, previousEnd);

    final current = _items.where((i) => range.contains(i.date)).toList();
    final previous = _items.where((i) => previousRange.contains(i.date)).toList();

    final total = current.fold(0.0, (s, i) => s + i.price);
    final previousTotal = previous.fold(0.0, (s, i) => s + i.price);

    final budget = _budgetAdherence(total, range);
    final metrics = <HealthScoreMetric>[
      ?budget,
      _categoryBalance(current, total),
      _spendingConsistency(current, range),
      _momentum(total, previousTotal),
    ];

    final overall = metrics.isEmpty
        ? 0.0
        : metrics.fold(0.0, (s, m) => s + m.score) / metrics.length;

    return FinancialHealthScore(overall: overall, metrics: metrics);
  }

  /// Null for a week: it has no budget (see [DateRange.budgetFor]).
  HealthScoreMetric? _budgetAdherence(double total, DateRange range) {
    final budget = _currentUser?.monthlyBudget ?? 0;
    if (budget <= 0) {
      return HealthScoreMetric(
        id: 'budget',
        label: 'Budget Adherence',
        score: 60,
        detail: 'Set a monthly budget in Profile to track this.',
      );
    }
    final periodBudget = range.budgetFor(budget);
    if (periodBudget == null) return null;
    final ratio = total / periodBudget;
    final score = (100 - ((ratio - 0.7).clamp(0, 1.3) / 1.3) * 100).clamp(0, 100);
    final pct = (ratio * 100).round();
    return HealthScoreMetric(
      id: 'budget',
      label: 'Budget Adherence',
      score: score.toDouble(),
      detail: "You've used $pct% of your budget for this period.",
    );
  }

  HealthScoreMetric _categoryBalance(List<ExpenseItem> items, double total) {
    if (total <= 0) {
      return HealthScoreMetric(
        id: 'balance',
        label: 'Category Balance',
        score: 70,
        detail: 'No spending yet this period.',
      );
    }
    final byCategory = <Category, double>{};
    for (final i in items) {
      byCategory[i.category] = (byCategory[i.category] ?? 0) + i.price;
    }
    final herfindahl = byCategory.values.fold(0.0, (s, v) => s + (v / total) * (v / total));
    const minH = 1 / 8; // perfectly spread across all 8 categories
    final normalized = ((herfindahl - minH) / (1 - minH)).clamp(0, 1);
    final score = (100 - normalized * 100).clamp(0, 100);
    final top = byCategory.entries.isEmpty
        ? null
        : (byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first;
    final topPct = top == null ? 0 : (top.value / total * 100).round();
    return HealthScoreMetric(
      id: 'balance',
      label: 'Category Balance',
      score: score.toDouble(),
      detail: top == null
          ? 'No spending yet this period.'
          : '${top.key.label} makes up $topPct% of your spending.',
    );
  }

  HealthScoreMetric _spendingConsistency(List<ExpenseItem> items, DateRange range) {
    final byDay = <DateTime, double>{};
    var cursor = DateTime(range.start.year, range.start.month, range.start.day);
    final end = DateTime(range.end.year, range.end.month, range.end.day);
    while (!cursor.isAfter(end)) {
      byDay[cursor] = 0.0;
      cursor = cursor.add(const Duration(days: 1));
    }
    for (final i in items) {
      final day = DateTime(i.date.year, i.date.month, i.date.day);
      if (byDay.containsKey(day)) byDay[day] = byDay[day]! + i.price;
    }
    final values = byDay.values.toList();
    if (values.length < 2 || values.every((v) => v == 0)) {
      return HealthScoreMetric(
        id: 'consistency',
        label: 'Spending Consistency',
        score: 70,
        detail: 'Not enough data yet to measure day-to-day consistency.',
      );
    }
    final mean = values.fold(0.0, (s, v) => s + v) / values.length;
    final variance =
        values.fold(0.0, (s, v) => s + (v - mean) * (v - mean)) / values.length;
    final stdDev = variance <= 0 ? 0.0 : math.sqrt(variance);
    final cv = mean <= 0 ? 0.0 : stdDev / mean;
    final score = (100 - cv * 60).clamp(0, 100);
    return HealthScoreMetric(
      id: 'consistency',
      label: 'Spending Consistency',
      score: score.toDouble(),
      detail: cv < 0.6
          ? 'Your daily spending is fairly steady.'
          : 'Spending swings a lot day to day — a few large purchases stand out.',
    );
  }

  HealthScoreMetric _momentum(double total, double previousTotal) {
    if (previousTotal <= 0) {
      return HealthScoreMetric(
        id: 'momentum',
        label: 'Spending Trend',
        score: 70,
        detail: 'No prior period to compare against yet.',
      );
    }
    final change = (total - previousTotal) / previousTotal;
    double score;
    if (change <= 0) {
      score = (80 + (-change).clamp(0, 0.2) / 0.2 * 20).clamp(0, 100);
    } else {
      score = (80 - (change.clamp(0, 0.5) / 0.5) * 80).clamp(0, 100);
    }
    final pct = (change * 100).round();
    return HealthScoreMetric(
      id: 'momentum',
      label: 'Spending Trend',
      score: score.toDouble(),
      detail: change <= 0
          ? 'Spending is down ${pct.abs()}% vs the previous period.'
          : 'Spending is up $pct% vs the previous period.',
    );
  }

  @override
  Future<BillSplit> createSplit(String receiptId, List<Friend> members) async {
    await Future.delayed(_delay);
    final split = BillSplit(
      id: _uuid.v4(),
      receiptId: receiptId,
      creatorId: _currentUser?.uid ?? 'user-1',
      members: members,
      itemAssignments: [],
      status: SplitStatus.pending,
    );
    _splits.add(split);

    _notifications.insert(
      0,
      AppNotification(
        id: _uuid.v4(),
        type: NotificationType.splitCreated,
        text: 'You created a bill split with ${members.length} member(s).',
        refId: split.id,
        createdAt: DateTime.now(),
      ),
    );
    return split;
  }

  @override
  Future<void> assignItem(
      String splitId, String itemId, List<Assignment> shares) async {
    await Future.delayed(_delay);
    final split = _splits.firstWhere((s) => s.id == splitId);
    split.itemAssignments.removeWhere((a) => a.itemId == itemId);
    split.itemAssignments.addAll(shares);

    // Give the demo some life: mock a couple of members responding already.
    for (var i = 0; i < split.itemAssignments.length; i++) {
      final a = split.itemAssignments[i];
      if (a.memberId == _myId) continue; // never auto-respond on the user's behalf
      if (i % 3 == 1) {
        _applyResponse(split, a, true, isSecondRound: false);
      } else if (i % 5 == 4) {
        _applyResponse(split, a, false, isSecondRound: false);
      }
    }
  }

  @override
  Future<BillSplit> getSplit(String splitId) async {
    await Future.delayed(_delay);
    return _splits.firstWhere((s) => s.id == splitId);
  }

  @override
  Future<BillSplit?> getSplitForReceipt(String receiptId) async {
    await Future.delayed(_delay);
    try {
      return _splits.firstWhere((s) => s.receiptId == receiptId);
    } catch (_) {
      return null;
    }
  }

  BillSplit _splitForAssignment(String assignmentId) =>
      _splits.firstWhere((s) => s.itemAssignments.any((a) => a.id == assignmentId));

  @override
  Future<Assignment> getAssignment(String assignmentId) async {
    await Future.delayed(_delay);
    final split = _splitForAssignment(assignmentId);
    return split.itemAssignments.firstWhere((a) => a.id == assignmentId);
  }

  @override
  Future<void> respondToAssignment(String assignmentId, bool accept) async {
    await Future.delayed(_delay);
    final split = _splitForAssignment(assignmentId);
    final assignment = split.itemAssignments.firstWhere((a) => a.id == assignmentId);
    final isSecondRound = assignment.responseStatus == ResponseStatus.insisted;
    _applyResponse(split, assignment, accept, isSecondRound: isSecondRound);
  }

  @override
  Future<void> reassignAssignment(
    String assignmentId, {
    required String email,
    double? shareAmount,
  }) async {
    await Future.delayed(_delay);
    final split = _splitForAssignment(assignmentId);
    final assignment = split.itemAssignments.firstWhere((a) => a.id == assignmentId);
    final friend = _friends.where((f) => f.email == email).firstOrNull;
    assignment.memberId = friend?.id ?? email;
    if (friend != null && !split.members.any((m) => m.id == friend.id)) {
      split.members.add(friend);
    }
    if (shareAmount != null) assignment.shareAmount = shareAmount;
    assignment.responseStatus = ResponseStatus.pending;
    if (split.status == SplitStatus.settled) {
      split.status = SplitStatus.pending;
    }
  }

  @override
  Future<void> insistAssignment(String assignmentId) async {
    await Future.delayed(_delay);
    final split = _splitForAssignment(assignmentId);
    final assignment = split.itemAssignments.firstWhere((a) => a.id == assignmentId);
    assignment.responseStatus = ResponseStatus.insisted;
    // Mock the assignee's second look — a real backend would wait for their
    // actual response and notify them instead of deciding on their behalf.
    final accept = assignment.id.hashCode.isEven;
    _applyResponse(split, assignment, accept, isSecondRound: true);
  }

  @override
  Future<void> discardAssignment(String assignmentId) async {
    await Future.delayed(_delay);
    final split = _splitForAssignment(assignmentId);
    final assignment =
        split.itemAssignments.firstWhere((a) => a.id == assignmentId);
    assignment.responseStatus = ResponseStatus.discarded;
    if (split.itemAssignments.every((a) =>
        a.responseStatus == ResponseStatus.accepted ||
        a.responseStatus == ResponseStatus.rejectedTwice ||
        a.responseStatus == ResponseStatus.discarded)) {
      split.status = SplitStatus.settled;
    }
  }

  @override
  Future<void> updateShareAmount(String assignmentId, double shareAmount) async {
    await Future.delayed(_delay);
    final split = _splitForAssignment(assignmentId);
    final assignment =
        split.itemAssignments.firstWhere((a) => a.id == assignmentId);
    assignment.shareAmount = shareAmount;
    if (assignment.responseStatus != ResponseStatus.discarded) {
      assignment.responseStatus = ResponseStatus.pending;
      split.status = SplitStatus.pending;
    }
  }

  String _otherPartyName(BillSplit split, String memberId) {
    if (memberId == _myId) return 'You';
    final member = split.members.firstWhere(
      (m) => m.id == memberId,
      orElse: () => Friend(id: memberId, displayName: 'A friend', email: ''),
    );
    return member.displayName;
  }

  /// Applies one accept/reject decision to [assignment] and generates the
  /// matching reciprocal notification, per the state machine documented on
  /// [ResponseStatus].
  void _applyResponse(
    BillSplit split,
    Assignment assignment,
    bool accept, {
    required bool isSecondRound,
  }) {
    final iAmAssignee = assignment.memberId == _myId;

    void notify(NotificationType type, String text) {
      _notifications.insert(
        0,
        AppNotification(
          id: _uuid.v4(),
          type: type,
          text: text,
          refId: split.id,
          assignmentId: assignment.id,
          merchantName: assignment.merchantName,
          itemSummary: assignment.itemName,
          amount: assignment.shareAmount,
          fromName: _otherPartyName(split, iAmAssignee ? split.creatorId : assignment.memberId),
          createdAt: DateTime.now(),
        ),
      );
    }

    if (accept) {
      assignment.responseStatus = ResponseStatus.accepted;
      if (iAmAssignee) {
        _items.add(ExpenseItem(
          id: _uuid.v4(),
          name: assignment.itemName,
          price: assignment.shareAmount,
          category: Category.foodDining,
          date: DateTime.now(),
          matchStep: 1,
          confidence: 1.0,
        ));
      } else {
        final name = _otherPartyName(split, assignment.memberId);
        notify(NotificationType.splitAccepted, '$name accepted ${assignment.itemName} from ${assignment.merchantName}.');
      }
    } else if (!isSecondRound) {
      if (iAmAssignee) {
        // I rejected a friend's share; mock the friend insisting right away
        // since there's no second device here to show them the notification.
        assignment.responseStatus = ResponseStatus.insisted;
        final originator = _otherPartyName(split, split.creatorId);
        notify(NotificationType.splitInsisted,
            '$originator thinks this is correct — please take another look.');
      } else {
        assignment.responseStatus = ResponseStatus.rejectedOnce;
        final name = _otherPartyName(split, assignment.memberId);
        notify(NotificationType.splitRejectedOnce,
            "$name didn't accept ${assignment.itemName} from ${assignment.merchantName}.");
      }
    } else {
      assignment.responseStatus = ResponseStatus.rejectedTwice;
      notify(NotificationType.splitUnresolved,
          "No agreement on ${assignment.itemName} from ${assignment.merchantName} — it won't be added to either expense history.");
    }

    if (split.allResponded) {
      split.status = SplitStatus.settled;
    }
  }

  @override
  Future<List<Friend>> searchUsers(String query) async {
    await Future.delayed(_delay);
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _friends;
    return _friends
        .where((f) =>
            f.displayName.toLowerCase().contains(q) ||
            f.email.toLowerCase().contains(q))
        .toList();
  }

  @override
Future<List<Friend>> getFriends() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    return List.unmodifiable(_friends);
  }

  @override
  Future<void> removeFriend(String friendId) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    _friends.removeWhere((f) => f.id == friendId || f.friendshipId == friendId);
  }

  @override
  Future<BillSplit> shareItems({
    String? receiptId,
    required List<ItemShare> shares,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final split = BillSplit(
      id: _uuid.v4(),
      receiptId: receiptId ?? '',
      creatorId: _currentUser?.uid ?? 'user-1',
      members: [
        // A null email is a "No one" share; it has no member to list.
        for (final email
            in shares.map((s) => s.assigneeEmail).nonNulls.toSet())
          _friends.firstWhere(
            (f) => f.email == email,
            orElse: () => Friend(id: email, displayName: email, email: email),
          ),
      ],
      itemAssignments: [
        for (final s in shares)
          Assignment(
            id: _uuid.v4(),
            splitId: '',
            itemId: s.itemId,
            itemName: '',
            merchantName: '',
            memberId: s.assigneeEmail == null
                ? ''
                : _friends
                    .firstWhere((f) => f.email == s.assigneeEmail,
                        orElse: () => Friend(
                            id: s.assigneeEmail!,
                            displayName: s.assigneeEmail!,
                            email: s.assigneeEmail!))
                    .id,
            shareAmount: s.shareAmount ?? 0,
            responseStatus: s.assigneeEmail == null
                ? ResponseStatus.discarded
                : ResponseStatus.pending,
          ),
      ],
      status: SplitStatus.pending,
    );
    _splits.add(split);
    return split;
  }

  @override
    Future<Friend> addFriend(String email) async {
    await Future.delayed(_delay);
    final trimmed = email.trim();
    final existing = _friends.where((f) => f.email.toLowerCase() == trimmed.toLowerCase());
    if (existing.isNotEmpty) return existing.first;
    final namePart = trimmed.split('@').first.replaceAll(RegExp(r'[._]'), ' ').trim();
    final displayName = namePart.isEmpty
        ? trimmed
        : namePart
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => w[0].toUpperCase() + w.substring(1))
            .join(' ');
    final friend = Friend(id: _uuid.v4(), displayName: displayName.isEmpty ? trimmed : displayName, email: trimmed);
    _friends.add(friend);
    return friend;
  }

  @override
  Future<List<AppNotification>> getNotifications() async {
    await Future.delayed(_delay);
    return List.unmodifiable(
      _notifications..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
    );
  }

  @override
  Future<void> markNotificationRead(String id) async {
    await Future.delayed(_delay);
    final n = _notifications.firstWhere((n) => n.id == id);
    n.isRead = true;
  }
}
