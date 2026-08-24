import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The 8 fixed spending categories. Do not add others.
enum Category {
  foodDining,
  groceries,
  transport,
  shopping,
  healthWellness,
  billsUtilities,
  entertainment,
  education,
}

extension CategoryX on Category {
  String get label {
    switch (this) {
      case Category.foodDining:
        return 'Food & Dining';
      case Category.groceries:
        return 'Groceries';
      case Category.transport:
        return 'Transport';
      case Category.shopping:
        return 'Shopping';
      case Category.healthWellness:
        return 'Health & Wellness';
      case Category.billsUtilities:
        return 'Bills & Utilities';
      case Category.entertainment:
        return 'Entertainment';
      case Category.education:
        return 'Education';
    }
  }

  IconData get icon {
    switch (this) {
      case Category.foodDining:
        return Icons.restaurant;
      case Category.groceries:
        return Icons.shopping_basket;
      case Category.transport:
        return Icons.commute;
      case Category.shopping:
        return Icons.shopping_bag;
      case Category.healthWellness:
        return Icons.favorite;
      case Category.billsUtilities:
        return Icons.receipt_long;
      case Category.entertainment:
        return Icons.movie;
      case Category.education:
        return Icons.school;
    }
  }

  Color get color {
    switch (this) {
      case Category.foodDining:
        return AppColors.catFoodDining;
      case Category.groceries:
        return AppColors.catGroceries;
      case Category.transport:
        return AppColors.catTransport;
      case Category.shopping:
        return AppColors.catShopping;
      case Category.healthWellness:
        return AppColors.catHealthWellness;
      case Category.billsUtilities:
        return AppColors.catBillsUtilities;
      case Category.entertainment:
        return AppColors.catEntertainment;
      case Category.education:
        return AppColors.catEducation;
    }
  }

  /// Second-level breakdown shown when drilling into a category on the
  /// Analytics donut chart. Every item's `subCategory` should be one of
  /// these (or 'Other').
  List<String> get subcategories {
    switch (this) {
      case Category.foodDining:
        return const [
          'Restaurants',
          'Fast food',
          'Coffee & café',
          'Street food',
          'Food delivery',
          'Bakery & desserts',
          'Drinks & beverages',
        ];
      case Category.groceries:
        return const [
          'Fresh produce',
          'Meat & seafood',
          'Dairy & eggs',
          'Snacks & sweets',
          'Instant & frozen',
          'Condiments & cooking',
          'Household supplies',
        ];
      case Category.transport:
        return const [
          'Public transit',
          'Ride-hailing',
          'Fuel & parking',
          'Vehicle maintenance',
          'Tolls & expressway',
        ];
      case Category.shopping:
        return const [
          'Clothing & shoes',
          'Electronics & gadgets',
          'Beauty & cosmetics',
          'Home & furniture',
          'Books & stationery',
          'Gifts',
        ];
      case Category.healthWellness:
        return const [
          'Pharmacy & medicine',
          'Personal care',
          'Doctor & clinic',
          'Dental',
          'Fitness & gym',
          'Supplements & vitamins',
        ];
      case Category.billsUtilities:
        return const [
          'Electricity',
          'Water',
          'Internet & phone',
          'Rent & housing',
          'Insurance',
          'Subscriptions',
        ];
      case Category.entertainment:
        return const [
          'Movies & cinema',
          'Streaming services',
          'Games & gaming',
          'Events & concerts',
          'Hobbies',
          'Social & nightlife',
        ];
      case Category.education:
        return const [
          'Tuition & fees',
          'Courses & workshops',
          'Books & materials',
          'Software & tools',
        ];
    }
  }
}

/// Fallback subcategory for items that don't have a specific one assigned
/// (e.g. quick manual entries).
const otherSubcategory = 'Other';
