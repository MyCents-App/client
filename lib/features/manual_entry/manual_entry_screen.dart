import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../data/api/api_exception.dart';
import '../../models/bill_split.dart';
import '../../models/category.dart';
import '../../models/expense_item.dart';
import '../../models/friend.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_colors.dart';

const _uuid = Uuid();

class ManualEntryScreen extends ConsumerStatefulWidget {
  const ManualEntryScreen({super.key, this.existing});

  final ExpenseItem? existing;

  @override
  ConsumerState<ManualEntryScreen> createState() => _ManualEntryScreenState();
}

class _ManualEntryScreenState extends ConsumerState<ManualEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late Category _category;
  late DateTime _date;
  bool _saving = false;

  /// People this expense is shared with. Splitting a manual expense works the
  /// same as splitting a scanned one — a split is over ITEMS, and an item
  /// typed in by hand is still an item.
  final List<Friend> _sharedWith = [];
  List<Friend>? _friends;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _amountController = TextEditingController(text: e != null ? e.price.toStringAsFixed(2) : '');
    _category = e?.category ?? Category.foodDining;
    _date = e?.date ?? DateTime.now();
    _loadFriends();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await ref.read(repositoryProvider).getFriends();
      if (mounted) setState(() => _friends = friends);
    } catch (_) {
      // A failed friends fetch must not block expense entry — the share
      // section simply does not appear.
      if (mounted) setState(() => _friends = const []);
    }
  }

  Widget _shareSection() {
    // Editing an existing expense does not offer sharing: the split would
    // point at an item that may already be part of one, and reconciling that
    // is a different flow (the split summary screen).
    if (_isEdit) return const SizedBox.shrink();

    final friends = _friends;
    if (friends == null) return const SizedBox.shrink();

    if (friends.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text(
          'Add friends to split an expense with them.',
          style: TextStyle(
            color: AppColors.textSecondary.withValues(alpha: 0.9),
            fontSize: 12.5,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        const Text('Split with',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        const SizedBox(height: 4),
        const Text(
          'They get a notification and can accept or decline. '
          'An accepted share moves to their spending, not yours.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in friends)
              FilterChip(
                label: Text(f.displayName),
                selected: _sharedWith.any((s) => s.id == f.id),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _sharedWith.add(f);
                  } else {
                    _sharedWith.removeWhere((s) => s.id == f.id);
                  }
                }),
              ),
          ],
        ),
        if (_sharedWith.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            // The server divides evenly when no explicit share is sent.
            'Split ${_sharedWith.length + 1} ways, including you.',
            style: const TextStyle(
                color: AppColors.textSecondary, fontSize: 12.5),
          ),
        ],
      ],
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    final price = double.parse(_amountController.text);
    try {
      if (_isEdit) {
        final updated = widget.existing!.copyWith(
          name: _nameController.text.trim(),
          price: price,
          category: _category,
        );
        await repo.updateExpenseItem(updated);
      } else {
        final saved = await repo.addManualExpense(
          ExpenseItem(
            id: _uuid.v4(),
            name: _nameController.text.trim(),
            price: price,
            category: _category,
            date: _date,
            isManual: true,
            matchStep: 0,
            confidence: 1.0,
          ),
        );

        // Share it only after it exists: the split points at the stored
        // item's id, which the server assigns.
        if (_sharedWith.isNotEmpty) {
          try {
            await repo.shareItems(
              shares: [
                for (final f in _sharedWith)
                  ItemShare(itemId: saved.id, assigneeEmail: f.email),
              ],
            );
          } on ApiException catch (e) {
            // The expense is already saved — losing it because sharing
            // failed would be worse than telling the user to retry the share.
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Saved, but sharing failed: '
                    '${e.userMessage}')),
              );
            }
          }
        }
      }
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete expense?'),
        // Name the row. A confirm dialog that does not say WHAT it is about
        // trains people to tap through it.
        content: Text(
          '"${widget.existing!.name}" (฿${widget.existing!.price.toStringAsFixed(2)}) '
          'will be removed from your history. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(repositoryProvider).deleteExpenseItem(widget.existing!.id);
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Expense' : 'Add Expense'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Item name'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (THB)', prefixText: '฿ '),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                if (n == null || n <= 0) return 'Enter a valid amount';
                return null;
              },
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(14),
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Date'),
                child: Text(DateFormat('d MMM yyyy').format(_date)),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Category', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final cat in Category.values)
                  ChoiceChip(
                    label: Text(cat.label),
                    avatar: Icon(cat.icon,
                        size: 16, color: _category == cat ? Colors.white : cat.color),
                    selected: _category == cat,
                    selectedColor: cat.color,
                    labelStyle: TextStyle(
                      color: _category == cat ? Colors.white : AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _category = cat),
                  ),
              ],
            ),
            // A scanned expense still belongs to a receipt — offer the way
            // back to it rather than making the editor a dead end.
            if (widget.existing?.receiptId != null) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () =>
                    context.push('/receipt/${widget.existing!.receiptId}'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('View the receipt this came from'),
              ),
            ],
            _shareSection(),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                    )
                  : Text(_isEdit ? 'Save Changes' : 'Add Expense'),
            ),
            if (_isEdit) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Delete Expense'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
