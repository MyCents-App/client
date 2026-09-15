import 'package:flutter/material.dart';

import '../models/category.dart';
import '../models/expense_item.dart';
import '../theme/app_palette.dart';
import 'amount_text.dart';
import 'category_badge.dart';
import 'confidence_tag.dart';
import 'item_name_text.dart';

class ExpenseRow extends StatelessWidget {
  const ExpenseRow({super.key, required this.item, this.onTap});

  final ExpenseItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            CategoryIcon(item.category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ItemNameText(
                    original: item.name,
                    english: item.nameEn,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        item.category.label,
                        style: TextStyle(color: context.palette.textSecondary, fontSize: 12.5),
                      ),
                      const SizedBox(width: 6),
                      CaptureModeIndicator(isManual: item.isManual),
                    ],
                  ),
                ],
              ),
            ),
            AmountText(item.price, negative: true, style: const TextStyle(fontSize: 15)),
            // Every expense is editable — scanned ones as much as manual
            // ones. Only manual rows looked tappable before, so a misread
            // item from a receipt seemed permanent.
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.edit_outlined,
                  size: 15, color: context.palette.textSecondary),
            ],
          ],
        ),
      ),
    );
  }
}
