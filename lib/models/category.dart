import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_palette.dart';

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

  /// The light-theme accent. Prefer [colorIn], which adapts to the active
  /// theme — these mid-tone values go muddy against a dark background.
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

  /// This category's accent for the active theme — badges, chart slices and
  /// the icon on a history row.
  Color colorIn(BuildContext context) {
    final palette = context.palette;
    switch (this) {
      case Category.foodDining:
        return palette.catFoodDining;
      case Category.groceries:
        return palette.catGroceries;
      case Category.transport:
        return palette.catTransport;
      case Category.shopping:
        return palette.catShopping;
      case Category.healthWellness:
        return palette.catHealthWellness;
      case Category.billsUtilities:
        return palette.catBillsUtilities;
      case Category.entertainment:
        return palette.catEntertainment;
      case Category.education:
        return palette.catEducation;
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
          // Also a Groceries subcategory: raw shrimp from the market is
          // Groceries, a shrimp dish at a food court is Food & Dining.
          'Meat & seafood',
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
