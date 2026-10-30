import '../../config/app_config.dart';
import '../../models/app_notification.dart';
import '../../models/app_user.dart';
import '../../models/bill_split.dart';
import '../../models/category.dart';
import '../../models/date_range.dart';
import '../../models/expense_item.dart';
import '../../models/friend.dart';
import '../../models/health_score.dart';
import '../../models/rag_insight.dart';
import '../../models/receipt.dart';
import '../insight_builder.dart';
import '../gemini_key_store.dart';
import '../repository.dart';
import 'api_client.dart';
import 'api_exception.dart';
import 'engine_client.dart';
import 'mappers.dart';

/// [MyCentsRepository] against the real services.
///
/// One host — the backend (FastAPI + Postgres) — for everything. The
/// extraction engine (GPU host, over a tunnel) does OCR + extraction, but
/// the app reaches it through `/api/v1/engine/*` on the backend, which holds
/// the engine's key; see [EngineClient].
///
/// The scan flow: `extractReceipt` goes to the engine via the backend,
/// `categorizeReceipt` to the backend with what the user confirmed.
class RestApiRepository implements MyCentsRepository {
  RestApiRepository({
    ApiClient? api,
    EngineClient? engine,
    GeminiKeyStore? geminiKey,
  })  : _api = api ?? ApiClient(),
        _engine = engine ??
            EngineClient(
              token: (api ?? ApiClient()).token,
              geminiKey: geminiKey,
            );

  final ApiClient _api;
  final EngineClient _engine;

  AppUser? _currentUser;

  @override
  AppUser? get currentUser => _currentUser;

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  // --- identity -----------------------------------------------------------

  @override
  Future<AppUser> signInWithGoogleAccount({
    required String email,
    required String? displayName,
    required String? avatarUrl,
  }) async {
    // GET /me upserts: the first authenticated call after a Google sign-in
    // creates the row. The profile comes back from the server rather than
    // from the Google account, so a display name the user has edited in
    // Account Settings is not overwritten on every launch.
    final json = await _api.get('/api/v1/me') as Map<String, dynamic>;
    return _currentUser = Mappers.user(json);
  }

  @override
  Future<void> logout() async {
    _currentUser = null;
  }

  @override
  Future<void> updateBudget(double monthlyBudget) async {
    final json = await _api.patch('/api/v1/me',
        body: {'monthlyBudget': monthlyBudget}) as Map<String, dynamic>;
    _currentUser = Mappers.user(json);
  }

  @override
  Future<AppUser> updateProfile({String? displayName, String? avatarUrl}) async {
    final json = await _api.patch('/api/v1/me', body: {
      // Null-aware entries: an omitted key means "leave unchanged"
      // server-side, which is not the same as sending null.
      'displayName': ?displayName,
      'avatarUrl': ?avatarUrl,
    }) as Map<String, dynamic>;
    return _currentUser = Mappers.user(json);
  }

  @override
  Future<void> registerDeviceToken(String token) =>
      _api.put('/api/v1/me/device-token', body: {'token': token});

  @override
  Future<void> unregisterDeviceToken(String token) =>
      _api.delete('/api/v1/me/device-token', body: {'token': token});

  // --- expenses & receipts ------------------------------------------------

  @override
  Future<List<Receipt>> getReceipts() async {
    final rows = await _api.get('/api/v1/receipts') as List;
    return rows
        .map((e) => Mappers.receipt(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<Receipt> getReceipt(String id) async {
    final json = await _api.get('/api/v1/receipts/$id') as Map<String, dynamic>;
    return Mappers.receipt(json);
  }

  @override
  Future<List<ExpenseItem>> getExpenseItems({
    DateRange? range,
    Set<Category>? cats,
  }) async {
    final json = await _api.get('/api/v1/expenses', query: {
      if (range != null) 'dateFrom': _iso(range.start),
      if (range != null) 'dateTo': _iso(range.end),
      // Repeated key, one per category — the server reads them as a list.
      if (cats != null && cats.isNotEmpty)
        'category': cats.map((c) => c.label).toList(),
      'limit': 500,
    }) as Map<String, dynamic>;
    return (json['items'] as List)
        .map((e) => Mappers.expenseItem(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<ExpenseItem> addManualExpense(ExpenseItem item) async {
    final json = await _api.post('/api/v1/expenses', body: {
      'name': item.name,
      if (item.nameEn != null) 'nameEn': item.nameEn,
      'price': item.price,
      'category': item.category.label,
      'subcategory': item.subCategory,
      'expenseDate': _iso(item.date),
    }) as Map<String, dynamic>;
    return Mappers.expenseItem({...json, 'shopName': null});
  }

  @override
  Future<void> updateExpenseItem(ExpenseItem item) async {
    await _api.patch('/api/v1/expenses/${item.id}', body: {
      'name': item.name,
      if (item.nameEn != null) 'nameEn': item.nameEn,
      'price': item.price,
      'category': item.category.label,
      'subcategory': item.subCategory,
      'expenseDate': _iso(item.date),
    });
  }

  @override
  Future<void> updateShareCategory(
    String lineId, {
    required Category category,
    String? subCategory,
  }) async {
    // Category and subcategory ONLY. Sending name/price/expenseDate would be
    // refused with a 422: on a share those belong to whoever paid.
    await _api.patch('/api/v1/expenses/$lineId', body: {
      'category': category.label,
      'subcategory': subCategory,
    });
  }

  @override
  Future<bool> engineReady() async {
    if (!AppConfig.hasEngine) return false;
    return _engine.ready();
  }

  @override
  Future<String?> checkGeminiKey(String key) => _engine.checkGeminiKey(key);

  @override
  Future<void> deleteExpenseItem(String id) =>
      _api.delete('/api/v1/expenses/$id');

  // --- the scan pipeline --------------------------------------------------

  @override
  Future<ExtractionDraft> extractReceipt({
    required List<String> sampleIds,
    required ReceiptMode mode,
    List<String?>? imagePaths,
  }) async {
    // sampleIds is a MockRepository concept (which canned receipt to fake)
    // and is ignored here — real extraction reads the actual photos.
    final paths = (imagePaths ?? const <String?>[])
        .whereType<String>()
        .where((p) => p.isNotEmpty)
        .toList();
    if (paths.isEmpty) {
      throw ApiException('No photo was captured for this receipt.');
    }
    // Whether the engine is reachable is decided server-side now: the
    // backend answers 503 (not configured) or 502 (unreachable), and
    // EngineClient turns both into EngineUnreachableException.

    final result = await _engine.extract(paths);

    var index = 0;
    final items = (result['items'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .map((e) => DraftItem(
              // The engine has no per-item id — these rows only need to be
              // addressable within this screen, so a positional id suffices.
              id: 'draft-${index++}',
              name: e['name'] as String? ?? '',
              // The joint model writes a category while reading the receipt;
              // it costs no extra call and the backend uses it as stage 5.
              category: e['category'] as String?,
              subcategory: e['subcategory'] as String?,
              // The engine emits LINE TOTALS, not unit prices
              // (engine/task.md rule 5): a "2 x Coke 50.00" line is one item
              // at 50.00. Quantity is therefore always 1 here.
              quantity: 1,
              price: Mappers.money(e['price']),
            ))
        .toList();

    return ExtractionDraft(
      sampleIds: const [],
      mode: mode,
      shopName: result['shopName'] as String? ?? '',
      // The engine returns null when it found no date on the receipt. Today
      // is the honest default — the user can correct it on this very screen.
      date: Mappers.date(result['receiptDate']),
      items: items,
      total: Mappers.money(result['totalAmount']),
      imageAssetPaths: paths,
      taxAmount: Mappers.moneyOrNull(result['taxAmount']),
      basketDiscount: Mappers.moneyOrNull(result['basketDiscount']),
      // False means the numbers do not add up (outside 3%) — usually a
      // dropped or misread line. Surfaced so the confirm screen can point
      // the user at the totals.
      reconciles: result['reconciles'] as bool? ?? true,
      ocrTexts: (result['ocrTexts'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  @override
  Future<Receipt> categorizeReceipt(ExtractionDraft draft) async {
    final json = await _api.post('/api/v1/receipts/categorize', body: {
      'shopName': draft.shopName,
      if (draft.shopNameEn != null) 'shopNameEn': draft.shopNameEn,
      'receiptDate': _iso(draft.date),
      'currency': 'THB',
      'mode': draft.mode == ReceiptMode.long ? 'long' : 'short',
      'totalAmount': draft.total,
      if (draft.taxAmount != null) 'taxAmount': draft.taxAmount,
      if (draft.basketDiscount != null) 'basketDiscount': draft.basketDiscount,
      // The user's edits are already applied to these — this posts what they
      // confirmed, not what the engine originally read.
      // nameEn is the phone's translation; the backend replaces it with the
      // catalog's English when the item is a known product and stores it
      // otherwise, so the next scan of the same item gets it for free.
      'items': [
        for (final i in draft.items)
          {
            'name': i.name,
            if (i.nameEn != null) 'nameEn': i.nameEn,
            if (i.nameEnEdited) 'nameEnEdited': true,
            if (i.category != null) 'category': i.category,
            if (i.subcategory != null) 'subcategory': i.subcategory,
            'price': i.price,
          },
      ],
      'ocrTexts': draft.ocrTexts,
    }) as Map<String, dynamic>;

    return Mappers.receipt(json, imagePaths: draft.imageAssetPaths);
  }

  @override
  Future<void> confirmReceipt(Receipt receipt) async {
    // Push the user's category choices first, then confirm.
    //
    // Only items the user actually SET are patched. An item the pipeline
    // resolved on its own is already correct server-side, and re-sending it
    // would flag it `is_user_corrected` and feed the learning loop a
    // "correction" the user never made — polluting the product table with
    // the pipeline's own guesses.
    for (final item in receipt.items) {
      if (!item.isUserSet) continue;
      await _api.patch('/api/v1/receipts/${receipt.id}/items/${item.id}', body: {
        'category': item.category.label,
        'subcategory': item.subCategory,
        'name': item.name,
        if (item.nameEn != null) 'nameEn': item.nameEn,
        'price': item.price,
      });
    }

    // 409 here means an item still has no category. That is the backend
    // refusing to let an unreviewed guess into the user's spending totals,
    // and it should surface as "you still have items to categorize".
    await _api.post('/api/v1/receipts/${receipt.id}/confirm',
        body: {'learn': true});
  }

  // --- analytics ----------------------------------------------------------

  @override
  Future<Map<Category, double>> spendingByCategory(DateRange range) async {
    final rows = await _api.get('/api/v1/analytics/by-category', query: {
      'dateFrom': _iso(range.start),
      'dateTo': _iso(range.end),
    }) as List;
    final out = <Category, double>{};
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row as Map);
      final category = Mappers.categoryOrNull(map['category']);
      if (category != null) out[category] = Mappers.money(map['total']);
    }
    return out;
  }

  @override
  Future<Map<String, double>> spendingBySubcategory(
      DateRange range, Category category) async {
    final rows = await _api.get('/api/v1/analytics/by-subcategory', query: {
      'category': category.label,
      'dateFrom': _iso(range.start),
      'dateTo': _iso(range.end),
    }) as List;
    return {
      for (final row in rows.cast<Map>())
        (row['subcategory'] as String? ?? otherSubcategory):
            Mappers.money(row['total']),
    };
  }

  @override
  Future<List<DailyTotal>> spendingTrend(DateRange range) async {
    final rows = await _api.get('/api/v1/analytics/trend', query: {
      'dateFrom': _iso(range.start),
      'dateTo': _iso(range.end),
    }) as List;
    return rows.cast<Map>().map((row) {
      return DailyTotal(
        Mappers.date(row['day']),
        Mappers.money(row['total']),
      );
    }).toList();
  }

  @override
  Future<RagInsight> getInsight(DateRange range) async {
    // Not RAG, and deliberately not an LLM: the advisor's "no API in
    // production" rule is the same constraint that drove the self-hosted
    // extraction engine. These are rules over figures the app already has.
    //
    // The comparison window comes from the server's summary rather than being
    // recomputed here — it means "the same stage of the previous period"
    // (on 10 Sep, Aug 1-10, not the preceding ten days), and two different
    // definitions of "last month" in one app would be worse than none.
    final summary = await _api.get('/api/v1/analytics/summary', query: {
      'dateFrom': _iso(range.start),
      'dateTo': _iso(range.end),
    }) as Map<String, dynamic>;

    final previousRange = DateRange(
      DateTime.parse(summary['previousFrom'] as String),
      DateTime.parse(summary['previousTo'] as String),
    );

    final byCategory = await spendingByCategory(range);
    Map<Category, double> previousByCategory = const {};
    try {
      previousByCategory = await spendingByCategory(previousRange);
    } catch (_) {
      // A missing comparison costs one sentence, not the card.
    }

    final facts = InsightFacts(
      range: range,
      now: DateTime.now(),
      total: Mappers.money(summary['total']),
      previousTotal: Mappers.money(summary['previousTotal']),
      budget: _currentUser?.monthlyBudget ?? 0,
      byCategory: byCategory,
      previousByCategory: previousByCategory,
    );

    return RagInsight(
      id: 'insight-${_iso(range.start)}',
      period: '${_iso(range.start)} to ${_iso(range.end)}',
      text: buildInsightText(facts),
    );
  }

  @override
  Future<FinancialHealthScore> getHealthScore(DateRange range) async {
    // Also not server-side. progress.md flags the health score as an addition
    // beyond the written spec, so this computes it locally from real figures
    // instead of inventing a number: budget usage, and how this period
    // compares with the last.
    final summary = await _api.get('/api/v1/analytics/summary', query: {
      'dateFrom': _iso(range.start),
      'dateTo': _iso(range.end),
    }) as Map<String, dynamic>;

    final spent = Mappers.money(summary['total']);
    final previous = Mappers.money(summary['previousTotal']);
    final monthly = _currentUser?.monthlyBudget ?? 0;
    // A month's budget for a month, twelve for a year, none for a week.
    final budget = range.budgetFor(monthly);
    final metrics = <HealthScoreMetric>[];

    double? budgetScore;
    if (budget != null) {
      final used = spent / budget;
      // Full marks at or under budget, falling to zero at double it.
      budgetScore = ((1.0 - (used - 1.0).clamp(0.0, 1.0)) * 100).clamp(0, 100);
      metrics.add(HealthScoreMetric(
        id: 'budget',
        label: 'Budget adherence',
        score: budgetScore,
        detail: '฿${spent.toStringAsFixed(0)} of '
            '฿${budget.toStringAsFixed(0)} (${(used * 100).round()}%)',
      ));
    } else if (monthly > 0) {
      // A budget is set, but this span (a week) has none to measure against.
      // Leaving the row out beats scoring a week against a month.
    } else {
      // No budget set is not a failing grade — it is simply unmeasured.
      budgetScore = 50;
      metrics.add(HealthScoreMetric(
        id: 'budget',
        label: 'Budget adherence',
        score: budgetScore,
        detail: 'Set a monthly budget to track this',
      ));
    }

    double trendScore;
    if (previous > 0) {
      final change = (spent - previous) / previous;
      trendScore = ((1.0 - change.clamp(-1.0, 1.0)) * 50).clamp(0, 100);
      final pct = (change * 100).round().abs();
      metrics.add(HealthScoreMetric(
        id: 'trend',
        label: 'Vs last period',
        score: trendScore,
        detail: change <= 0 ? '$pct% less than last period'
                            : '$pct% more than last period',
      ));
    } else {
      trendScore = 50;
      metrics.add(HealthScoreMetric(
        id: 'trend',
        label: 'Vs last period',
        score: trendScore,
        detail: 'Not enough history to compare yet',
      ));
    }

    return FinancialHealthScore(
      overall: budgetScore == null ? trendScore : (budgetScore + trendScore) / 2,
      metrics: metrics,
    );
  }

  // --- bill splitting -----------------------------------------------------

  @override
  Future<BillSplit> createSplit(String receiptId, List<Friend> members) async {
    // The backend has no "empty split" state: a split is created together
    // with its assignments, because a split with nobody assigned to anything
    // is not a thing the product can act on. Use [shareItems].
    throw ApiException(
      'Pick which items each person shares, then call shareItems.',
    );
  }

  @override
  Future<void> assignItem(
      String splitId, String itemId, List<Assignment> shares) async {
    throw ApiException('Use shareItems, which creates the split in one call.');
  }

  @override
  Future<BillSplit> shareItems({
    String? receiptId,
    required List<ItemShare> shares,
  }) async {
    final json = await _api.post('/api/v1/splits', body: {
      // Omitted entirely for a manual expense, which has no receipt.
      'receiptId': ?receiptId,
      'assignments': [
        for (final s in shares)
          {
            'itemId': s.itemId,
            // Omitted entirely for a "No one" share — that absence is the
            // signal the server reads as "belongs to nobody".
            'assigneeEmail': ?s.assigneeEmail,
            'shareAmount': ?s.shareAmount,
          },
      ],
    }) as Map<String, dynamic>;
    return Mappers.split(json);
  }

  @override
  Future<BillSplit> getSplit(String splitId) async {
    // An empty id would build '/api/v1/splits/', which collapses to the
    // collection route and returns 405 Method Not Allowed — a confusing way
    // to learn that the server omitted `splitId` from an assignment payload.
    if (splitId.isEmpty) {
      throw ApiException(
        'That shared item is missing its split reference.',
        statusCode: 422,
      );
    }
    final json =
        await _api.get('/api/v1/splits/$splitId') as Map<String, dynamic>;
    return Mappers.split(json);
  }

  @override
  Future<BillSplit?> getSplitForReceipt(String receiptId) async {
    try {
      final json = await _api.get('/api/v1/receipts/$receiptId/split')
          as Map<String, dynamic>;
      return Mappers.split(json);
    } on ApiException catch (e) {
      if (e.isNotFound) return null; // no split yet is normal, not an error
      rethrow;
    }
  }

  @override
  Future<Assignment> getAssignment(String assignmentId) async {
    // NOT via /splits/shared-with-me: that lists rows where the caller is the
    // ASSIGNEE, so it is empty for the person who created the share — and the
    // assigner gets notifications (splitAccepted, splitRejectedOnce) pointing
    // at exactly these ids. Scanning it 404'd every time they opened one.
    final json = await _api.get('/api/v1/assignments/$assignmentId')
        as Map<String, dynamic>;
    return Mappers.assignment(json);
  }

  @override
  Future<void> respondToAssignment(String assignmentId, bool accept) =>
      _actOnAssignment(assignmentId, 'respond',
          body: {'action': accept ? 'accept' : 'reject'});

  @override
  Future<void> insistAssignment(String assignmentId) =>
      _actOnAssignment(assignmentId, 'insist');

  @override
  Future<void> discardAssignment(String assignmentId) =>
      _actOnAssignment(assignmentId, 'discard');

  @override
  Future<void> updateShareAmount(String assignmentId, double shareAmount) =>
      _actOnAssignment(assignmentId, 'amount',
          body: {'shareAmount': shareAmount.toStringAsFixed(2)});

  @override
  Future<void> reassignAssignment(
    String assignmentId, {
    required String email,
    double? shareAmount,
  }) =>
      // Email, not a member id: the server resolves people by email only, and
      // sending the id made every reassign fail.
      _actOnAssignment(assignmentId, 'reassign', body: {
        'assigneeEmail': email,
        'shareAmount': ?shareAmount?.toStringAsFixed(2),
      });

  /// The assignment endpoints are nested under their split, but the UI only
  /// ever holds an assignment id (it arrives from a notification). Resolve
  /// the split from the assignment before acting.
  Future<void> _actOnAssignment(String assignmentId, String action,
      {Object? body}) async {
    final splitId = await _splitIdFor(assignmentId);
    await _api.patch(
      '/api/v1/splits/$splitId/assignments/$assignmentId/$action',
      body: body,
    );
  }

  Future<String> _splitIdFor(String assignmentId) async {
    final json = await _api.get('/api/v1/assignments/$assignmentId')
        as Map<String, dynamic>;
    final id = json['splitId'] as String?;
    if (id != null && id.isNotEmpty) return id;
    // The server answered but without a split reference — the assignment
    // exists and we still cannot address it. Distinct from a 404, so say so.
    throw ApiException(
      'That shared item is missing its split reference.',
      statusCode: 422,
    );
  }

  @override
  Future<List<Friend>> searchUsers(String query) async {
    // Email-only, exact match: display names are not unique and are never
    // searchable, and a directory that answered prefixes would let any
    // account enumerate the user base.
    if (!query.contains('@')) return const [];
    try {
      final json = await _api.get('/api/v1/users/search', query: {'email': query})
          as Map<String, dynamic>;
      return [Mappers.friend(json)];
    } on ApiException catch (e) {
      if (e.isNotFound) return const [];
      rethrow;
    }
  }

  @override
  Future<List<Friend>> getFriends() async {
    final rows = await _api.get('/api/v1/friends') as List;
    return rows
        .map((e) => Mappers.friend(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> removeFriend(String friendId) =>
      _api.delete('/api/v1/friends/$friendId');

  @override
  Future<Friend> addFriend(String email) async {
    final json = await _api.post('/api/v1/friends', body: {'email': email})
        as Map<String, dynamic>;
    return Mappers.friend(json);
  }

  // --- notifications ------------------------------------------------------

  @override
  Future<List<AppNotification>> getNotifications() async {
    final rows = await _api.get('/api/v1/notifications') as List;
    return rows
        .map((e) => Mappers.notification(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> markNotificationRead(String id) =>
      _api.patch('/api/v1/notifications/$id/read');

  void dispose() {
    _api.close();
    _engine.close();
  }
}
