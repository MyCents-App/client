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
  // Auth (mocked: any non-empty email/password succeeds)
  Future<AppUser> login(String email, String password);
  Future<AppUser> register(String email, String password, String displayName);
  Future<void> logout();
  AppUser? get currentUser;
  Future<void> updateBudget(double monthlyBudget);

  // Expenses / receipts
  Future<List<Receipt>> getReceipts();
  Future<Receipt> getReceipt(String id);
  Future<List<ExpenseItem>> getExpenseItems({DateRange? range, Category? cat});
  Future<void> addManualExpense(ExpenseItem item);
  Future<void> updateExpenseItem(ExpenseItem item);
  Future<void> deleteExpenseItem(String id);

  // The faked scan pipeline — returns pre-baked extraction after a delay.
  Future<Receipt> processReceipt({String? sampleId});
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
  Future<List<Friend>> searchUsers(String query);

  // Social / notifications
  Future<List<AppNotification>> getNotifications();
  Future<void> markNotificationRead(String id);
}
