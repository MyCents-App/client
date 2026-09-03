import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/bill_split.dart';
import '../../models/category.dart';
import '../../models/expense_item.dart';
import '../../models/friend.dart';
import '../../models/receipt.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_colors.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/confidence_tag.dart';

/// Sentinel id for "me" in an item's assignee set — the confirming user is
/// always an implicit participant and isn't itself a [Friend]/[Assignment].
const _meId = '__me__';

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
  final List<Friend> _members = [];
  final Map<String, Set<String>> _itemShares = {}; // itemId -> {_meId, ...friend ids}

  Set<String> _sharesFor(String itemId) => _itemShares[itemId] ?? {_meId};

  Future<void> _addMember(void Function(void Function()) setSheetState, Set<String> selected) async {
    final controller = TextEditingController();
    final repo = ref.read(repositoryProvider);
    List<Friend> results = await repo.searchUsers('');
    if (!mounted) return;

    final chosen = await showModalBottomSheet<Friend>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInnerState) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              padding: const EdgeInsets.all(16),
              height: MediaQuery.of(ctx).size.height * 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Add someone',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Search by name or email',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (q) async {
                      final r = await repo.searchUsers(q);
                      setInnerState(() => results = r);
                    },
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final f in results)
                          ListTile(
                            leading: CircleAvatar(child: Text(f.displayName[0])),
                            title: Text(f.displayName),
                            subtitle: Text(f.email),
                            enabled: !_members.any((m) => m.id == f.id),
                            onTap: () => Navigator.pop(ctx, f),
                          ),
                        if (controller.text.trim().contains('@') &&
                            !results.any((f) =>
                                f.email.toLowerCase() == controller.text.trim().toLowerCase()))
                          ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.person_add_alt)),
                            title: Text("Add '${controller.text.trim()}' as a new friend"),
                            subtitle: const Text(
                                'Saves them to your friends list and shares this item with them.'),
                            onTap: () async {
                              final newFriend = await repo.addFriend(controller.text.trim());
                              if (ctx.mounted) Navigator.pop(ctx, newFriend);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (chosen != null) {
      if (!_members.any((m) => m.id == chosen.id)) {
        setState(() => _members.add(chosen));
      }
      selected.add(chosen.id);
      setSheetState(() {});
    }
  }

  Future<void> _assignItem(ExpenseItem item) async {
    final selected = _sharesFor(item.id).toSet();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Who shares "${item.name}"?',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              ),
              CheckboxListTile(
                value: selected.contains(_meId),
                secondary: const CircleAvatar(child: Icon(Icons.person, size: 18)),
                title: const Text('Me'),
                onChanged: (v) => setSheetState(() {
                  if (v == true) {
                    selected.add(_meId);
                  } else {
                    selected.remove(_meId);
                  }
                }),
              ),
              for (final m in _members)
                CheckboxListTile(
                  value: selected.contains(m.id),
                  secondary: CircleAvatar(child: Text(m.displayName[0])),
                  title: Text(m.displayName),
                  subtitle: Text(m.email),
                  onChanged: (v) => setSheetState(() {
                    if (v == true) {
                      selected.add(m.id);
                    } else {
                      selected.remove(m.id);
                    }
                  }),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () => _addMember(setSheetState, selected),
                    icon: const Icon(Icons.add),
                    label: const Text('Add someone'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    setState(() {
      _itemShares[item.id] = selected.isEmpty ? {_meId} : selected;
    });
  }

  Widget _sharedWithRow(ExpenseItem item) {
    final shares = _sharesFor(item.id);
    final others = shares.where((id) => id != _meId).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        onTap: () => _assignItem(item),
        borderRadius: BorderRadius.circular(20),
        child: Row(
          children: [
            const Icon(Icons.people_outline, size: 15, color: AppColors.textSecondary),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                shares.contains(_meId) && others.isEmpty
                    ? 'Just me'
                    : [
                        if (shares.contains(_meId)) 'Me',
                        for (final id in others) _members.firstWhere((m) => m.id == id).displayName,
                      ].join(', '),
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ),
            const Icon(Icons.add_circle_outline, size: 16, color: AppColors.primary),
          ],
        ),
      ),
    );
  }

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
    final chosenCategory = await showModalBottomSheet<Category>(
      context: context,
      // Eight categories at ~56px each exceed the default sheet height, which
      // is where the yellow/black overflow stripes came from. isScrollControlled
      // lifts the height cap and the scroll view absorbs whatever is left over
      // on a short screen.
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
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
      ),
    );
    if (chosenCategory == null || !mounted) return;

    final pickedSub = await showModalBottomSheet<String>(
      context: context,
      // Some categories carry a dozen subcategories — same overflow risk.
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Choose a subcategory',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ),
            for (final sub in chosenCategory.subcategories)
              ListTile(
                title: Text(sub),
                trailing:
                    item.subCategory == sub ? const Icon(Icons.check, color: AppColors.primary) : null,
                onTap: () => Navigator.pop(ctx, sub),
              ),
            ListTile(
              title: const Text(otherSubcategory),
              trailing: item.subCategory == otherSubcategory
                  ? const Icon(Icons.check, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.pop(ctx, otherSubcategory),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;

    final chosenSub = pickedSub ?? otherSubcategory;
    setState(() {
      if (chosenCategory != item.category || chosenSub != item.subCategory) {
        item.isCorrected = true;
      }
      item.category = chosenCategory;
      item.subCategory = chosenSub;
    });
  }

  /// Remove a line that is not the user's to pay for.
  ///
  /// This is the answer for a receipt shared with someone who does NOT use
  /// MyCents: there is no account to assign their items to, and leaving them
  /// here would inflate this user's spending forever. Splitting needs a real
  /// account on the other side (an accepted share moves into THEIR history);
  /// deleting needs nobody.
  Future<void> _removeItem(ExpenseItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this item?'),
        content: Text(
          '"${item.name}" will be deleted from this receipt and will not '
          'count towards your spending.\n\nUse this for items someone else '
          'paid for when they do not use MyCents.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(repositoryProvider).deleteExpenseItem(item.id);
      // The receipt total deliberately still shows what was PRINTED — the
      // bill really did come to that amount. Only the user's spending drops.
      setState(() => widget.receipt.items.removeWhere((i) => i.id == item.id));
      ref.read(dataRevisionProvider.notifier).state++;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove that item: $e')),
        );
      }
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
    final repo = ref.read(repositoryProvider);
    await repo.confirmReceipt(widget.receipt);

    // Share whatever the user assigned to someone else. One call creates the
    // split AND its assignments — the backend has no empty-split state, and a
    // split with nobody assigned to anything is not actionable.
    //
    // shareAmount is omitted so the server divides each item evenly among
    // everyone on it (including the payer when they kept a share), keeping
    // that arithmetic in one place.
    final shares = <ItemShare>[];
    for (final item in widget.receipt.items) {
      final friendIds = _sharesFor(item.id).where((id) => id != _meId).toList();
      for (final id in friendIds) {
        final friend = _members.where((m) => m.id == id).firstOrNull;
        if (friend != null) {
          shares.add(ItemShare(itemId: item.id, assigneeEmail: friend.email));
        }
      }
    }

    if (shares.isNotEmpty) {
      try {
        await repo.shareItems(receiptId: widget.receipt.id, shares: shares);
      } catch (e) {
        // The receipt is already confirmed; losing it because sharing failed
        // would be worse than telling the user to retry from the split screen.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Confirmed, but sharing failed: $e')),
          );
        }
      }
    }

    ref.read(dataRevisionProvider.notifier).state++;
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final receipt = widget.receipt;
    final auto = receipt.items.where((i) => i.isAutoCategorized || i.isUserSet).toList();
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
                    const Text('Categorized',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('Tap any category to change it.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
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
            // Same affordance the extraction step offers, repeated here
            // because this is where categories make it obvious an item was
            // somebody else's.
            IconButton(
              tooltip: 'Not mine — remove',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.remove_circle_outline,
                  size: 19, color: AppColors.textSecondary),
              onPressed: () => _removeItem(item),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InkWell(
                        onTap: () => _pickCategory(item),
                        borderRadius: BorderRadius.circular(20),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CategoryBadge(item.category, dense: true),
                            const Icon(Icons.edit,
                                size: 12, color: AppColors.textSecondary),
                          ],
                        ),
                      ),
                      if (item.subCategory != otherSubcategory)
                        Text(item.subCategory,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                      if (item.isUserSet)
                        const _SetByYouTag()
                      else
                        ConfidenceTag(matchStep: item.matchStep, confidence: item.confidence),
                    ],
                  ),
                  _sharedWithRow(item),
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
            _sharedWithRow(item),
          ],
        ),
      ),
    );
  }
}

class _SetByYouTag extends StatelessWidget {
  const _SetByYouTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.textSecondary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person, size: 12, color: AppColors.textSecondary),
          SizedBox(width: 4),
          Text('Set by you',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
