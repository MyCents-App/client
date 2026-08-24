import 'package:flutter/material.dart';

import '../../models/category.dart';
import '../../widgets/category_badge.dart';

class CategoryTagsScreen extends StatelessWidget {
  const CategoryTagsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Category Tags')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: Category.values.length,
        separatorBuilder: (_, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final cat = Category.values[i];
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                CategoryIcon(cat, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(cat.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                ),
                CategoryBadge(cat, dense: true),
              ],
            ),
          );
        },
      ),
    );
  }
}
