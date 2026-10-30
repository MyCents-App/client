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

/// The single seam between the UI and the backend. `MockRepository` backs
/// the prototype now; a `RestApiRepository` implementing the same contract
/// against the real FastAPI backend can be swapped in later without
/// touching any widget.
abstract class MyCentsRepository {
  // Auth: identity comes from a real Google/Firebase sign-in (see
  // AuthService); the repository just links that identity to the app's
  // (still mocked) data — the returned AppUser keeps a fixed mock uid so
  // seeded receipts/splits/notifications stay attributed correctly until a
  // real backend with real per-user data exists.
  Future<AppUser> signInWithGoogleAccount({
    required String email,
    required String? displayName,
    required String? avatarUrl,
  });
  Future<void> logout();
  AppUser? get currentUser;
  Future<void> updateBudget(double monthlyBudget);

  /// Edit the profile fields the user owns.
  ///
  /// The display name is a free label, NOT an identity: it is not unique and
  /// nothing resolves a person by it. Email stays the addressable identity
  /// (it is how a friend finds you to share an expense) and is fixed by the
  /// Google account, so it is not editable here.
  ///
  /// Null means "leave unchanged", not "clear".
  Future<AppUser> updateProfile({String? displayName, String? avatarUrl});

  /// Tell the backend where to push this account's notifications, and stop.
  /// [token] is this install's FCM registration token.
  Future<void> registerDeviceToken(String token);
  Future<void> unregisterDeviceToken(String token);

  // Expenses / receipts
  Future<List<Receipt>> getReceipts();
  Future<Receipt> getReceipt(String id);
  /// [cats] filters to ANY of the given categories. Null or empty means no
  /// category filter — an empty set is "the user cleared it", not "match
  /// nothing".
  Future<List<ExpenseItem>> getExpenseItems({
    DateRange? range,
    Set<Category>? cats,
  });
  /// Returns the STORED item — the server assigns its id, and sharing the
  /// expense straight afterwards needs that id.
  Future<ExpenseItem> addManualExpense(ExpenseItem item);
  Future<void> updateExpenseItem(ExpenseItem item);
  Future<void> deleteExpenseItem(String id);

  /// Whether the extraction engine can serve a scan right now.
  ///
  /// Cheap and non-authenticated. Worth asking BEFORE the camera opens: the
  /// engine lives on a GPU workstation behind a tunnel that is often off, and
  /// finding out afterwards costs the user two photos and a wait.
  Future<bool> engineReady();

  /// Whether Gemini accepts the user's own API key. Null when it does;
  /// otherwise a sentence saying why not. Spends none of the key's quota.
  Future<String?> checkGeminiKey(String key);

  /// Set YOUR category on a share accepted from someone else's receipt.
  ///
  /// Separate from [updateExpenseItem] because that sends name, price and
  /// date too, and the server refuses those on a share — they describe the
  /// payer's receipt. Only the category is the assignee's to choose.
  Future<void> updateShareCategory(
    String lineId, {
    required Category category,
    String? subCategory,
  });

  // The faked scan pipeline, split into two confirmable steps: extraction
  // (OCR reading) first, then categorization once the user confirms the
  // extracted data is correct.
  Future<ExtractionDraft> extractReceipt({
    required List<String> sampleIds,
    required ReceiptMode mode,
    List<String?>? imagePaths,
  });
  Future<Receipt> categorizeReceipt(ExtractionDraft draft);
  Future<void> confirmReceipt(Receipt receipt);

  // Analytics
  Future<Map<Category, double>> spendingByCategory(DateRange range);
  Future<Map<String, double>> spendingBySubcategory(DateRange range, Category category);
  Future<List<DailyTotal>> spendingTrend(DateRange range);
  Future<RagInsight> getInsight(DateRange range);
  Future<FinancialHealthScore> getHealthScore(DateRange range);

  // Bill splitting
  Future<BillSplit> createSplit(String receiptId, List<Friend> members);
  Future<void> assignItem(String splitId, String itemId, List<Assignment> shares);
  Future<BillSplit> getSplit(String splitId);
  Future<BillSplit?> getSplitForReceipt(String receiptId);
  Future<Assignment> getAssignment(String assignmentId);
  Future<void> respondToAssignment(String assignmentId, bool accept);
  /// Hand a declined share to someone else. [email] is who — email is the
  /// only thing that resolves a person. [shareAmount], when given, changes
  /// what they are asked for in the same step.
  Future<void> reassignAssignment(
    String assignmentId, {
    required String email,
    double? shareAmount,
  });
  Future<void> insistAssignment(String assignmentId);

  /// Owner's "not theirs, and not mine either" after a rejection.
  ///
  /// The share leaves the payer's spending and lands in nobody's. Only valid
  /// once the assignee has rejected — while an assignment is still pending
  /// they have not answered, and writing it off then would turn a question
  /// into an assertion.
  Future<void> discardAssignment(String assignmentId);

  /// Owner changes what someone's share of an item is.
  ///
  /// The exchange restarts: the assignment goes back to pending and the
  /// assignee is asked again, because declining ฿40 is not declining ฿25.
  /// Refused once they have accepted — that amount is already in their
  /// history.
  Future<void> updateShareAmount(String assignmentId, double shareAmount);
  Future<List<Friend>> searchUsers(String query);

  /// The caller's friends — a shortlist for sharing, not a gate on it.
  /// Anyone with a MyCents account can be assigned an item by email.
  Future<List<Friend>> getFriends();
  Future<Friend> addFriend(String email);
  Future<void> removeFriend(String friendId);

  /// Share expense items with people, creating the split and its assignments
  /// in one step.
  ///
  /// [receiptId] is optional: a split is over ITEMS, and a manually entered
  /// expense has no receipt. Omitting a share amount divides the item's price
  /// evenly among everyone assigned to it.
  Future<BillSplit> shareItems({
    String? receiptId,
    required List<ItemShare> shares,
  });

  // Social / notifications
  Future<List<AppNotification>> getNotifications();
  Future<void> markNotificationRead(String id);
}
