import 'package:uuid/uuid.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/bill_split.dart';
import '../models/category.dart';
import '../models/expense_item.dart';
import '../models/friend.dart';
import '../models/rag_insight.dart';
import '../models/receipt.dart';

const _uuid = Uuid();

/// In-memory seed data. Resets whenever the app restarts — that's fine for
/// the prototype.
class SeedData {
  SeedData._();

  static AppUser buildUser() => AppUser(
        uid: 'user-1',
        email: 'nan@example.com',
        displayName: 'Nan',
        monthlyBudget: 15000,
      );

  static List<Friend> buildFriends() => [
        Friend(id: 'f1', displayName: 'Ploy Suwannaphum', email: 'ploy@example.com'),
        Friend(id: 'f2', displayName: 'Tan Kittipong', email: 'tan@example.com'),
        Friend(id: 'f3', displayName: 'Mai Chaiyaporn', email: 'mai@example.com'),
        Friend(id: 'f4', displayName: 'Beam Sathaporn', email: 'beam@example.com'),
        Friend(id: 'f5', displayName: 'Ice Woraphon', email: 'ice@example.com'),
      ];

  static List<RagInsight> buildInsights() => [
        RagInsight(
          id: 'insight-week',
          period: 'week',
          text:
              "Food spending is slightly higher than usual this week, but "
              "Entertainment is lower. You're balancing well.",
        ),
        RagInsight(
          id: 'insight-month',
          period: 'month',
          text:
              "You're on track with your monthly budget. Transport costs "
              "rose 12% — mostly Grab rides in the last two weeks.",
        ),
        RagInsight(
          id: 'insight-year',
          period: 'year',
          text:
              'Groceries and Food & Dining together make up over half of '
              'your spending this year. Bills & Utilities has stayed flat '
              'month to month — nice and predictable.',
        ),
      ];

  /// 3-4 full receipts tied to the sample images in assets/receipts, plus
  /// their itemized breakdown. Dates spread across the last ~3 weeks.
  static List<Receipt> buildReceipts(DateTime now) {
    DateTime daysAgo(int d, {int h = 12, int m = 0}) =>
        DateTime(now.year, now.month, now.day - d, h, m);

    final mcdId = _uuid.v4();
    final mcd = Receipt(
      id: mcdId,
      shopName: "McDonald's",
      date: daysAgo(2, h: 13, m: 42),
      status: ReceiptStatus.confirmed,
      subtotal: 358.00,
      tax: 25.06,
      total: 383.06,
      imageAssetPaths: const ['assets/receipts/receipt_mcdonalds.png'],
      items: [
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: mcdId,
          name: 'Big Mac Meal',
          price: 175.00,
          category: Category.foodDining,
          subCategory: 'Fast food',
          date: daysAgo(2, h: 13, m: 42),
          matchStep: 1,
          confidence: 0.97,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: mcdId,
          name: 'Chicken McNuggets (6pc)',
          price: 89.00,
          category: Category.foodDining,
          subCategory: 'Fast food',
          date: daysAgo(2, h: 13, m: 42),
          matchStep: 2,
          confidence: 0.93,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: mcdId,
          name: 'Iced Coffee',
          price: 55.00,
          category: Category.foodDining,
          subCategory: 'Coffee & café',
          date: daysAgo(2, h: 13, m: 42),
          matchStep: 3,
          confidence: 0.88,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: mcdId,
          name: 'Apple Pie x2',
          price: 39.00,
          category: Category.foodDining,
          subCategory: 'Bakery & desserts',
          date: daysAgo(2, h: 13, m: 42),
          matchStep: 3,
          confidence: 0.86,
        ),
      ],
    );

    final sevId = _uuid.v4();
    final sev = Receipt(
      id: sevId,
      shopName: '7-Eleven',
      date: daysAgo(6, h: 9, m: 15),
      status: ReceiptStatus.confirmed,
      subtotal: 113.50,
      tax: 7.95,
      total: 121.45,
      imageAssetPaths: const ['assets/receipts/receipt_7eleven.png'],
      items: [
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: sevId,
          name: 'มาม่า ต้มยำกุ้ง x3',
          price: 19.50,
          category: Category.foodDining,
          subCategory: 'Street food',
          date: daysAgo(6, h: 9, m: 15),
          matchStep: 1,
          confidence: 0.95,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: sevId,
          name: 'Bottled Water 600ml x2',
          price: 20.00,
          category: Category.foodDining,
          subCategory: 'Drinks & beverages',
          date: daysAgo(6, h: 9, m: 15),
          matchStep: 2,
          confidence: 0.9,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: sevId,
          name: 'Dish Soap Refill',
          price: 45.00,
          category: Category.groceries,
          subCategory: 'Household supplies',
          date: daysAgo(6, h: 9, m: 15),
          matchStep: 3,
          confidence: 0.81,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: sevId,
          name: 'Paper Towels',
          price: 39.00,
          category: Category.groceries,
          subCategory: 'Household supplies',
          date: daysAgo(6, h: 9, m: 15),
          matchStep: 4,
          confidence: 0.72,
        ),
      ],
    );

    final lotusId = _uuid.v4();
    final lotus = Receipt(
      id: lotusId,
      shopName: "Lotus's",
      date: daysAgo(13, h: 18, m: 7),
      status: ReceiptStatus.confirmed,
      subtotal: 495.00,
      tax: 34.65,
      total: 529.65,
      imageAssetPaths: const ['assets/receipts/receipt_lotus.png'],
      items: [
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: lotusId,
          name: 'Fresh Pork Belly 500g',
          price: 89.00,
          category: Category.foodDining,
          subCategory: 'Street food',
          date: daysAgo(13, h: 18, m: 7),
          matchStep: 1,
          confidence: 0.94,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: lotusId,
          name: 'Eggs (10pcs)',
          price: 52.00,
          category: Category.foodDining,
          subCategory: 'Street food',
          date: daysAgo(13, h: 18, m: 7),
          matchStep: 2,
          confidence: 0.9,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: lotusId,
          name: 'Laundry Detergent',
          price: 129.00,
          category: Category.groceries,
          subCategory: 'Household supplies',
          date: daysAgo(13, h: 18, m: 7),
          matchStep: 3,
          confidence: 0.85,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: lotusId,
          name: 'Instant Noodles Pack',
          price: 65.00,
          category: Category.foodDining,
          subCategory: 'Street food',
          date: daysAgo(13, h: 18, m: 7),
          matchStep: 4,
          confidence: 0.7,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: lotusId,
          name: 'Dishwashing Liquid',
          price: 42.00,
          category: Category.groceries,
          subCategory: 'Household supplies',
          date: daysAgo(13, h: 18, m: 7),
          matchStep: 5,
          confidence: 0.6,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: lotusId,
          name: 'Fresh Milk 1L x2',
          price: 118.00,
          category: Category.foodDining,
          subCategory: 'Drinks & beverages',
          date: daysAgo(13, h: 18, m: 7),
          matchStep: 3,
          confidence: 0.83,
        ),
      ],
    );

    final cafeId = _uuid.v4();
    final cafe = Receipt(
      id: cafeId,
      shopName: 'Cafe Amazon',
      date: daysAgo(20, h: 8, m: 30),
      status: ReceiptStatus.confirmed,
      subtotal: 100.00,
      tax: 7.00,
      total: 107.00,
      imageAssetPaths: const ['assets/receipts/receipt_cafeamazon.png'],
      items: [
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: cafeId,
          name: 'Americano (Hot)',
          price: 55.00,
          category: Category.foodDining,
          subCategory: 'Coffee & café',
          date: daysAgo(20, h: 8, m: 30),
          matchStep: 1,
          confidence: 0.96,
        ),
        ExpenseItem(
          id: _uuid.v4(),
          receiptId: cafeId,
          name: 'Croissant',
          price: 45.00,
          category: Category.foodDining,
          subCategory: 'Bakery & desserts',
          date: daysAgo(20, h: 8, m: 30),
          matchStep: 2,
          confidence: 0.89,
        ),
      ],
    );

    return [mcd, sev, lotus, cafe];
  }

  /// ~20-30 standalone (mostly manual) items spread across the last ~60
  /// days and all 8 categories, on top of the receipt items above.
  static List<ExpenseItem> buildStandaloneItems(DateTime now) {
    DateTime daysAgo(int d, {int h = 12, int m = 0}) =>
        DateTime(now.year, now.month, now.day - d, h, m);

    ExpenseItem item(
      int daysBack,
      String name,
      double price,
      Category cat,
      String subCat, {
      bool isManual = true,
      int hour = 12,
    }) {
      return ExpenseItem(
        id: _uuid.v4(),
        name: name,
        price: price,
        category: cat,
        subCategory: subCat,
        date: daysAgo(daysBack, h: hour),
        matchStep: isManual ? 6 : 1,
        confidence: isManual ? 1.0 : 0.9,
        isManual: isManual,
      );
    }

    return [
      item(1, 'Grab ride to office', 89.0, Category.transport, 'Ride-hailing', hour: 8),
      item(1, 'BTS top-up', 300.0, Category.transport, 'Public transit', hour: 8),
      item(3, 'Café Amazon iced latte', 65.0, Category.foodDining, 'Coffee & café', hour: 15),
      item(3, 'Netflix subscription', 349.0, Category.entertainment, 'Streaming services'),
      item(4, 'Fuel - PTT station', 500.0, Category.transport, 'Fuel & parking', hour: 18),
      item(5, 'Watsons - vitamins', 320.0, Category.healthWellness, 'Supplements & vitamins'),
      item(5, 'หมูกระทะ dinner with friends', 640.0, Category.foodDining, 'Restaurants', hour: 19),
      item(7, 'Electricity bill', 1180.0, Category.billsUtilities, 'Electricity'),
      item(7, 'Water bill', 220.0, Category.billsUtilities, 'Water'),
      item(8, 'Chatuchak market - t-shirt', 290.0, Category.shopping, 'Clothing & shoes'),
      item(9, 'Dentist check-up', 1500.0, Category.healthWellness, 'Dental'),
      item(10, 'Movie tickets - Major Cineplex', 480.0, Category.entertainment, 'Movies & cinema',
          hour: 20),
      item(11, 'Grab ride home', 120.0, Category.transport, 'Ride-hailing', hour: 22),
      item(12, 'Kinokuniya - textbook', 890.0, Category.education, 'Books & materials'),
      item(14, 'Internet bill (AIS Fibre)', 599.0, Category.billsUtilities, 'Internet & phone'),
      item(15, 'Shopee - phone case', 199.0, Category.shopping, 'Electronics & gadgets'),
      item(16, 'Fitness First monthly', 1500.0, Category.healthWellness, 'Fitness & gym'),
      item(18, 'Som tam + rice at street stall', 80.0, Category.foodDining, 'Street food',
          hour: 12),
      item(20, 'Coursera course fee', 1200.0, Category.education, 'Courses & workshops'),
      item(22, 'Uniqlo - jacket', 1290.0, Category.shopping, 'Clothing & shoes'),
      item(24, 'Grab food delivery', 210.0, Category.foodDining, 'Food delivery', hour: 19),
      item(27, 'Mobile phone bill (AIS)', 399.0, Category.billsUtilities, 'Internet & phone'),
      item(30, 'Spotify subscription', 129.0, Category.entertainment, 'Streaming services'),
      item(33, 'IKEA - kitchenware', 650.0, Category.groceries, 'Household supplies'),
      item(36, 'Pharmacy - cold medicine', 150.0, Category.healthWellness, 'Pharmacy & medicine'),
      item(40, 'BTS top-up', 300.0, Category.transport, 'Public transit', hour: 8),
      item(44, 'Central World - concert ticket', 1800.0, Category.entertainment,
          'Events & concerts'),
      item(48, 'University tuition top-up', 3000.0, Category.education, 'Tuition & fees'),
      item(52, 'Big C - cleaning supplies', 380.0, Category.groceries, 'Household supplies'),
      item(58, 'Rent - shared apartment', 6500.0, Category.billsUtilities, 'Rent & housing'),
    ];
  }

  /// One demo "incoming" share: a friend splitting one of their own
  /// receipts and assigning an item to the current user. Lets the
  /// accept/reject flow be exercised from the assignee's side too, since
  /// this is a single-user mock and every other split is one the current
  /// user created themselves.
  static (BillSplit, AppNotification) buildIncomingShare(DateTime now) {
    const currentUserId = 'user-1';
    final friend = Friend(id: 'f2', displayName: 'Tan Kittipong', email: 'tan@example.com');
    final splitId = _uuid.v4();
    final assignmentId = _uuid.v4();
    final itemId = _uuid.v4();
    const merchant = 'Cafe Amazon';
    const item = 'Iced Latte + Croissant (shared)';
    const amount = 145.0;

    final split = BillSplit(
      id: splitId,
      receiptId: 'external-${_uuid.v4()}',
      creatorId: friend.id,
      members: [
        friend,
        Friend(id: currentUserId, displayName: 'Me', email: 'nan@example.com'),
      ],
      itemAssignments: [
        Assignment(
          id: assignmentId,
          splitId: splitId,
          itemId: itemId,
          itemName: item,
          merchantName: merchant,
          memberId: currentUserId,
          shareAmount: amount,
        ),
      ],
      status: SplitStatus.pending,
    );

    final notification = AppNotification(
      id: _uuid.v4(),
      type: NotificationType.splitCreated,
      text: '${friend.displayName} shared an item with you from $merchant.',
      refId: split.id,
      assignmentId: assignmentId,
      merchantName: merchant,
      itemSummary: item,
      amount: amount,
      fromName: friend.displayName,
      createdAt: now.subtract(const Duration(hours: 5)),
    );

    return (split, notification);
  }

  static List<AppNotification> buildNotifications(DateTime now) {
    DateTime hoursAgo(int h) => now.subtract(Duration(hours: h));
    return [
      AppNotification(
        id: _uuid.v4(),
        type: NotificationType.splitAccepted,
        text: 'Ploy accepted your bill split for Lotus\'s.',
        createdAt: hoursAgo(3),
      ),
      AppNotification(
        id: _uuid.v4(),
        type: NotificationType.friendRequest,
        text: 'Tan Kittipong joined MyCents.',
        createdAt: hoursAgo(20),
        isRead: true,
      ),
      AppNotification(
        id: _uuid.v4(),
        type: NotificationType.splitRejected,
        text: 'Mai declined an item in your McDonald\'s split.',
        createdAt: hoursAgo(30),
        isRead: true,
      ),
    ];
  }
}
