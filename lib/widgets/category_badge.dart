import 'package:flutter/material.dart';

import '../models/category.dart';

/// Icon-in-a-circle for a category, used on list rows and detail screens.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.category, {super.key, this.size = 40});

  final Category category;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: category.colorIn(context).withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(category.icon, color: category.colorIn(context), size: size * 0.5),
    );
  }
}

/// Icon + label pill badge (used on the review screen, filters, etc.).
class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {super.key, this.dense = false});

  final Category category;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 12,
        vertical: dense ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: category.colorIn(context).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(category.icon, color: category.colorIn(context), size: dense ? 13 : 15),
          const SizedBox(width: 5),
          Text(
            category.label,
            style: TextStyle(
              color: category.colorIn(context),
              fontWeight: FontWeight.w600,
              fontSize: dense ? 11 : 12.5,
            ),
          ),
        ],
      ),
    );
  }
}
