import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/expense_item.dart';
import '../../models/receipt.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/formatters.dart';
import '../../widgets/item_name_text.dart';
import '../../widgets/receipt_image.dart';

class ReceiptDetailScreen extends ConsumerWidget {
  const ReceiptDetailScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receiptAsync = ref.watch(receiptByIdProvider(receiptId));

    return Scaffold(
      appBar: AppBar(title: const Text('Receipt Detail')),
      body: receiptAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (receipt) => _DetailBody(receipt: receipt),
      ),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.receipt});

  final Receipt receipt;

  Future<void> _deleteItem(BuildContext context, WidgetRef ref, ExpenseItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete item?'),
        content: Text('Remove "${item.name}" from this receipt.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: context.palette.error)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(repositoryProvider).deleteExpenseItem(item.id);
      ref.read(dataRevisionProvider.notifier).state++;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // A receipt loaded from the API carries NO image paths: those are
        // local file paths on the device that took the photo, and the server
        // stores the image itself nowhere yet. `.first` on that empty list is
        // what produced "Bad state: No element" when opening a scanned
        // receipt from history.
        if (receipt.imageAssetPaths.isEmpty)
          Container(
            height: 120,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.palette.textSecondary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.image_not_supported_outlined,
                    color: context.palette.textSecondary),
                const SizedBox(height: 6),
                Text('Photo not stored on this device',
                    style: TextStyle(
                        color: context.palette.textSecondary, fontSize: 12.5)),
              ],
            ),
          )
        else if (receipt.imageAssetPaths.length > 1)
          SizedBox(
            height: 260,
            child: PageView(
              children: [
                for (final path in receipt.imageAssetPaths)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ReceiptImage(path, fit: BoxFit.cover),
                  ),
              ],
            ),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: ReceiptImage(receipt.imageAssetPaths.first, fit: BoxFit.cover),
          ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: ItemNameText(
                        original: receipt.shopName,
                        english: receipt.shopNameEn,
                        showSecondary: true,
                        maxLines: 2,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: context.palette.success.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('Scanned',
                        style: TextStyle(
                            color: context.palette.success, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(Formatters.dateTime(receipt.date),
                  style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
              Text('OCR: ${receipt.ocrEngine}',
                  style: TextStyle(color: context.palette.textSecondary, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Items', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            children: [
              for (final item in receipt.items)
                Dismissible(
                  key: ValueKey(item.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 16),
                    color: context.palette.error.withValues(alpha: 0.1),
                    child: Icon(Icons.delete, color: context.palette.error),
                  ),
                  confirmDismiss: (_) async {
                    await _deleteItem(context, ref, item);
                    return false;
                  },
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: CategoryIcon(item.category, size: 36),
                    title: ItemNameText(
                        original: item.name,
                        english: item.nameEn,
                        showSecondary: true,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: CategoryBadge(item.category, dense: true),
                    trailing: AmountText(item.price, negative: true),
                    onTap: () => context.push('/manual-entry', extra: item),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            children: [
              _totalsRow('Subtotal', receipt.subtotal),
              _totalsRow('VAT (7%)', receipt.tax),
              const Divider(height: 20),
              _totalsRow('Total', receipt.total, bold: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => context.push('/bill-split/${receipt.id}'),
          icon: const Icon(Icons.call_split),
          label: const Text('Split this bill'),
        ),
      ],
    );
  }

  Widget _totalsRow(String label, double amount, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  fontSize: bold ? 16 : 14)),
          AmountText(amount, style: TextStyle(fontSize: bold ? 17 : 14)),
        ],
      ),
    );
  }
}
