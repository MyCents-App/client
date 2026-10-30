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
import '../../theme/app_palette.dart';
import '../../widgets/formatters.dart';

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
  late String _subCategory;
  late DateTime _date;
  bool _saving = false;

  /// People this expense is shared with. Splitting a manual expense works the
  /// same as splitting a scanned one — a split is over ITEMS, and an item
  /// typed in by hand is still an item.
  final List<Friend> _sharedWith = [];
  List<Friend>? _friends;

  /// What each friend in [_sharedWith] pays, by friend id. Blank means an
  /// even slice of the whole amount, the payer included.
  final Map<String, TextEditingController> _shareControllers = {};

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _amountController = TextEditingController(text: e != null ? e.price.toStringAsFixed(2) : '');
    _category = e?.category ?? Category.foodDining;
    _subCategory = e?.subCategory ?? otherSubcategory;
    _date = e?.date ?? DateTime.now();
    _loadFriends();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    for (final c in _shareControllers.values) {
      c.dispose();
    }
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
            color: context.palette.textSecondary.withValues(alpha: 0.9),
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
        Text(
          'They get a notification and can accept or decline. '
          'An accepted share moves to their spending, not yours.',
          style: TextStyle(color: context.palette.textSecondary, fontSize: 12),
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
                    _shareControllers.remove(f.id)?.dispose();
                  }
                }),
              ),
          ],
        ),
        if (_sharedWith.isNotEmpty) ..._shareAmounts(),
      ],
    );
  }

  /// The amount field's value, or null while it is empty or not a number.
  double? get _total => double.tryParse(_amountController.text.trim());

  /// What each friend pays, by friend id: what was typed, else an even slice
  /// of the whole amount with the payer counted as one of the ways.
  Map<String, double> _shares(double total) {
    final even = evenShare(total, _sharedWith.length + 1);
    return {
      for (final f in _sharedWith)
        f.id: double.tryParse(_shareControllers[f.id]?.text.trim() ?? '') ??
            even,
    };
  }

  List<Widget> _shareAmounts() {
    final total = _total;
    final shares = total == null ? null : _shares(total);
    final given = shares?.values.fold(0.0, (s, v) => s + v) ?? 0.0;
    final over = total != null && given > total + 0.001;
    final even = total == null ? null : evenShare(total, _sharedWith.length + 1);

    return [
      const SizedBox(height: 4),
      for (final f in _sharedWith)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextFormField(
            key: ValueKey('share-${f.id}'),
            controller: _shareControllers.putIfAbsent(
                f.id, () => TextEditingController()),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              isDense: true,
              prefixText: '฿ ',
              labelText: "${f.displayName}'s share",
              hintText: even == null
                  ? 'even split'
                  : '${even.toStringAsFixed(2)} (even split)',
            ),
            onChanged: (_) => setState(() {}),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return null;
              final n = double.tryParse(t);
              if (n == null || n < 0) return 'Enter a valid amount';
              return null;
            },
          ),
        ),
      const SizedBox(height: 8),
      Text(
        total == null
            ? 'Enter the amount to see everyone\'s share.'
            : over
                ? 'Shares add up to ${Formatters.currency(given)}, more than '
                    'the ${Formatters.currency(total)} total.'
                : 'You keep ${Formatters.currency(total - given)}. '
                    'Blank shares are an even split, you included.',
        style: TextStyle(
          color: over ? context.palette.error : context.palette.textSecondary,
          fontSize: 12.5,
        ),
      ),
    ];
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final price = double.parse(_amountController.text);
    final shares = _shares(price);
    if (shares.values.fold(0.0, (s, v) => s + v) > price + 0.001) {
      // The server would refuse it too (over-assigned), but only after the
      // expense itself had been saved.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The shares add up to more than the amount.')),
      );
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    try {
      if (_isEdit && widget.existing!.isShare) {
        // Only the category is this user's to set; everything else on the
        // line belongs to the payer's receipt.
        await repo.updateShareCategory(
          widget.existing!.id,
          category: _category,
          subCategory: _subCategory,
        );
      } else if (_isEdit) {
        final updated = widget.existing!.copyWith(
          name: _nameController.text.trim(),
          price: price,
          category: _category,
          subCategory: _subCategory,
          date: _date,
        );
        await repo.updateExpenseItem(updated);
      } else {
        final saved = await repo.addManualExpense(
          ExpenseItem(
            id: _uuid.v4(),
            name: _nameController.text.trim(),
            price: price,
            category: _category,
            subCategory: _subCategory,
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
                // Always an explicit amount. Left to the server, a blank
                // share is divided among the people it is SENT to — the payer
                // is not one of them — so one friend got the whole bill.
                for (final f in _sharedWith)
                  ItemShare(
                    itemId: saved.id,
                    assigneeEmail: f.email,
                    shareAmount: shares[f.id],
                  ),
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
    } on ApiException catch (e) {
      // Without this the exception escaped unhandled and the button simply
      // looked dead — the tap fired, the request 404'd, and nothing on screen
      // said so.
      if (!mounted) return;
      // A 404 means the row is gone from the server while this screen still
      // holds it. Bumping the revision drops the stale row from the lists
      // that are showing it, so the user is not left staring at something
      // they cannot edit.
      if (e.isNotFound) {
        // Deliberately does NOT claim the row is gone. A 404 here usually
        // means the line is not this user's to edit — a share belongs to
        // whoever paid — and it will still be in their history afterwards,
        // correctly. Saying "no longer exists" contradicts what they see.
        ref.read(dataRevisionProvider.notifier).state++;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "This expense can't be edited here. It may belong to someone "
              "else's receipt, or have changed since this screen opened.",
            ),
          ),
        );
        context.pop();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.userMessage)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Please try again.')),
      );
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
            child: Text('Delete', style: TextStyle(color: context.palette.error)),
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

  /// Explains what an assignee may and may not change on a shared line.
  ///
  /// The category is theirs — it is a budgeting opinion about their own
  /// money, and migration 0009 stores it per assignment. The name, price and
  /// date describe the payer's receipt and stay read-only, because editing
  /// them here would rewrite another person's records.
  Widget _shareBanner(BuildContext context, ExpenseItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.palette.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.people_outline,
                size: 18, color: context.palette.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your share: ${Formatters.currency(item.price)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Someone shared this with you. Choose your own category '
                    'for it — the name, amount and date belong to their '
                    'receipt and only they can change those.',
                    style: TextStyle(
                        color: context.palette.textSecondary,
                        fontSize: 12.5,
                        height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final isShare = existing != null && existing.isShare;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Expense' : 'Add Expense'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (isShare) _shareBanner(context, existing),
            TextFormField(
              controller: _nameController,
              readOnly: isShare,
              decoration: const InputDecoration(labelText: 'Item name'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              readOnly: isShare,
              decoration: const InputDecoration(
                  labelText: 'Amount (THB)', prefixText: '฿ '),
              // The share fields show even splits and "you keep" from it.
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                if (n == null || n <= 0) return 'Enter a valid amount';
                return null;
              },
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: isShare ? null : _pickDate,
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
                        size: 16, color: _category == cat ? Colors.white : cat.colorIn(context)),
                    selected: _category == cat,
                    selectedColor: cat.colorIn(context),
                    labelStyle: TextStyle(
                      color: _category == cat ? Colors.white : context.palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() {
                      _category = cat;
                      // Subcategory lists do not overlap between
                      // categories, so a stale one would be nonsense —
                      // 'Coffee & café' filed under Transport.
                      _subCategory = otherSubcategory;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Subcategory',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              'What the Analytics drill-down groups by.',
              style: TextStyle(
                  fontSize: 12.5, color: context.palette.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                // 'Other' last and always present: it is the stored default,
                // and an expense that fits none of the listed subcategories
                // still needs somewhere to sit.
                for (final sub in [
                  ..._category.subcategories,
                  otherSubcategory,
                ])
                  ChoiceChip(
                    label: Text(sub),
                    selected: _subCategory == sub,
                    selectedColor: _category.colorIn(context),
                    labelStyle: TextStyle(
                      color: _subCategory == sub
                          ? Colors.white
                          : context.palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _subCategory = sub),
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
                  : Text(isShare
                      ? 'Save Category'
                      : _isEdit
                          ? 'Save Changes'
                          : 'Add Expense'),
            ),
            if (_isEdit && !isShare) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Delete Expense'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.palette.error,
                  side: BorderSide(color: context.palette.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
