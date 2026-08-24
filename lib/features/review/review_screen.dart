import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/category.dart';
import '../../models/expense_item.dart';
import '../../models/receipt.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_colors.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/confidence_tag.dart';

class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receiptAsync = ref.watch(receiptByIdProvider(receiptId));
    return Scaffold(
      appBar: AppBar(title: const Text('Review & Categorize')),
      body: receiptAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (receipt) => _ReviewBody(receipt: receipt),
      ),
    );
  }
}

class _ReviewBody extends ConsumerStatefulWidget {
  const _ReviewBody({required this.receipt});

  final Receipt receipt;

  @override
  ConsumerState<_ReviewBody> createState() => _ReviewBodyState();
}

class _ReviewBodyState extends ConsumerState<_ReviewBody> {
  Future<void> _editPrice(ExpenseItem item) async {
    final controller = TextEditingController(text: item.price.toStringAsFixed(2));
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit price'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: const InputDecoration(prefixText: '฿ '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result > 0) {
      setState(() => item.price = result);
    }
  }

  Future<void> _pickCategory(ExpenseItem item) async {
    final chosen = await showModalBottomSheet<Category>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final cat in Category.values)
              ListTile(
                leading: Icon(cat.icon, color: cat.color),
                title: Text(cat.label),
                trailing: item.category == cat ? const Icon(Icons.check, color: AppColors.primary) : null,
                onTap: () => Navigator.pop(ctx, cat),
              ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      setState(() {
        if (chosen != item.category) item.isCorrected = true;
        item.category = chosen;
      });
    }
  }

  Future<void> _confirm() async {
    final missing = widget.receipt.items.any((i) => i.needsInput);
    if (missing) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please set a category for every item first.')),
      );
      return;
    }
    await ref.read(repositoryProvider).confirmReceipt(widget.receipt);
    ref.read(dataRevisionProvider.notifier).state++;
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final receipt = widget.receipt;
    final auto = receipt.items.where((i) => i.isAutoCategorized).toList();
    final needsInput = receipt.items.where((i) => i.needsInput).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              AppCard(
                child: Row(
                  children: [
                    const Icon(Icons.store, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(receipt.shopName,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text('${receipt.items.length} items extracted',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (needsInput.isNotEmpty) ...[
                Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppColors.warning, size: 18),
                    const SizedBox(width: 6),
                    const Text('Needs Your Input',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in needsInput) _needsInputRow(item),
                const SizedBox(height: 20),
              ],
              if (auto.isNotEmpty) ...[
                Row(
                  children: [
                    const Icon(Icons.check_circle_outline, color: AppColors.success, size: 18),
                    const SizedBox(width: 6),
                    const Text('Auto-Categorized',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in auto) _autoRow(item),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ElevatedButton(
              onPressed: _confirm,
              child: const Text('Confirm'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _autoRow(ExpenseItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      GestureDetector(
                        onTap: () => _pickCategory(item),
                        child: CategoryBadge(item.category, dense: true),
                      ),
                      ConfidenceTag(matchStep: item.matchStep, confidence: item.confidence),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => _editPrice(item),
              child: Row(
                children: [
                  AmountText(item.price, negative: true),
                  const SizedBox(width: 2),
                  const Icon(Icons.edit, size: 14, color: AppColors.textSecondary),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _needsInputRow(ExpenseItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        color: AppColors.warning.withValues(alpha: 0.06),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                GestureDetector(
                  onTap: () => _editPrice(item),
                  child: Row(
                    children: [
                      AmountText(item.price, negative: true),
                      const SizedBox(width: 2),
                      const Icon(Icons.edit, size: 14, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _pickCategory(item),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warning),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.category_outlined, size: 18, color: AppColors.warning),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('Select Category',
                          style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600)),
                    ),
                    const Icon(Icons.arrow_drop_down, color: AppColors.warning),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
