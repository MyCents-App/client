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
import '../../theme/app_palette.dart';
import '../../widgets/formatters.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/confidence_tag.dart';
import '../../widgets/item_name_text.dart';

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

  /// itemId -> memberId -> share amount, where null means "no explicit
  /// amount, let the server divide the item evenly". Keeping null distinct
  /// from a computed number matters: the even-split arithmetic lives on the
  /// server, and duplicating it here would fork the rounding rule.
  final Map<String, Map<String, double?>> _itemShares = {};

  Map<String, double?> _sharesFor(String itemId) =>
      _itemShares[itemId] ?? {_meId: null};

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  /// Your friends, up front.
  ///
  /// The picker used to start empty and fill only from `searchUsers`, which
  /// is exact-email-only by design (a directory answering prefixes would let
  /// any account enumerate the user base) — so an existing friend did not
  /// appear until their whole address was typed. The friends list is the
  /// right source for people you already know.
  Future<void> _loadFriends() async {
    try {
      final friends = await ref.read(repositoryProvider).getFriends();
      if (!mounted) return;
      setState(() {
        for (final f in friends) {
          if (!_members.any((m) => m.id == f.id)) _members.add(f);
        }
      });
    } catch (_) {
      // Not fatal: 'Add someone' still resolves a person by email.
    }
  }

  Future<void> _addMember(
      void Function(void Function()) setSheetState,
      Map<String, double?> selected) async {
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
      // null = no explicit amount yet; the row's field starts blank.
      selected[chosen.id] = null;
      setSheetState(() {});
    }
  }

  Future<void> _assignItem(ExpenseItem item) async {
    // Working copy, committed only on Done, so Cancel really cancels.
    final selected = Map<String, double?>.from(_sharesFor(item.id));
    // Seeded separately from `selected` because a TextFormField's
    // initialValue is read once: rebuilding it from the live value on every
    // keystroke would fight the cursor.
    final seeded = <String, String>{
      for (final e in selected.entries)
        if (e.value != null) e.key: e.value!.toStringAsFixed(2),
    };

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          // What the payer is handing to other people. The payer's own line
          // is `price - sum(shares)` with nothing clamping it server-side, so
          // over-assigning would give them a NEGATIVE line and corrupt every
          // total the item touches. The server 422s; catching it here says so
          // before the user has confirmed the whole receipt.
          final assignedAway = selected.entries
              .where((e) => e.key != _meId)
              .fold(0.0, (sum, e) => sum + (e.value ?? 0));
          final over = assignedAway > item.price + 0.001;

          Widget amountField(String id, String who) => Padding(
                padding: const EdgeInsets.fromLTRB(56, 0, 20, 12),
                child: TextFormField(
                  key: ValueKey('share-${item.id}-$id'),
                  initialValue: seeded[id],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixText: '฿ ',
                    labelText: "$who's share",
                    hintText: 'even split',
                    helperText: selected[id] == null
                        ? 'Blank = an even slice of the item'
                        : null,
                  ),
                  onChanged: (v) => setSheetState(() {
                    final t = v.trim();
                    selected[id] = t.isEmpty ? null : double.tryParse(t);
                  }),
                ),
              );

          return SafeArea(
            child: Padding(
              // Lift the sheet above the keyboard while an amount is typed.
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Who shares "${item.name}"?',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text(
                            'Item costs ฿${item.price.toStringAsFixed(2)}. '
                            'Leave an amount blank to split evenly.',
                            style: TextStyle(
                                color: context.palette.textSecondary,
                                fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        CheckboxListTile(
                          value: selected.containsKey(_meId),
                          secondary: const CircleAvatar(
                              child: Icon(Icons.person, size: 18)),
                          title: const Text('Me'),
                          onChanged: (v) => setSheetState(() {
                            if (v == true) {
                              selected[_meId] = null;
                            } else {
                              selected.remove(_meId);
                            }
                          }),
                        ),
                        // Present for the same reason it is on the split
                        // screen: a receipt routinely carries a line that is
                        // not yours, and without this the only escape was
                        // deleting the whole item.
                        CheckboxListTile(
                          value: selected.containsKey(nobodyMemberId),
                          secondary: const CircleAvatar(
                              child: Icon(Icons.block, size: 18)),
                          title: const Text('No one'),
                          subtitle: const Text(
                            "Not yours — the amount leaves your spending and "
                            "is counted as nobody's.",
                          ),
                          onChanged: (v) => setSheetState(() {
                            if (v == true) {
                              selected[nobodyMemberId] = null;
                            } else {
                              selected.remove(nobodyMemberId);
                              seeded.remove(nobodyMemberId);
                            }
                          }),
                        ),
                        if (selected.containsKey(nobodyMemberId))
                          amountField(nobodyMemberId, 'No one'),
                        for (final m
                            in _members.where((m) => m.id != nobodyMemberId))
                          Column(
                            children: [
                              CheckboxListTile(
                                value: selected.containsKey(m.id),
                                secondary:
                                    CircleAvatar(child: Text(m.displayName[0])),
                                title: Text(m.displayName),
                                subtitle: Text(m.email),
                                onChanged: (v) => setSheetState(() {
                                  if (v == true) {
                                    selected[m.id] = null;
                                  } else {
                                    selected.remove(m.id);
                                    seeded.remove(m.id);
                                  }
                                }),
                              ),
                              if (selected.containsKey(m.id))
                                amountField(m.id, m.displayName),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (over)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline,
                              size: 16, color: context.palette.error),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Shares add up to ฿${assignedAway.toStringAsFixed(2)}, '
                              'more than the item costs.',
                              style: TextStyle(
                                  color: context.palette.error, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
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
                      onPressed: over ? null : () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    setState(() {
      _itemShares[item.id] =
          selected.isEmpty ? {_meId: null} : selected;
    });
  }

  String _displayNameFor(String id) {
    if (id == nobodyMemberId) return nobodyMember.displayName;
    return _members.where((m) => m.id == id).firstOrNull?.displayName ?? 'Someone';
  }

  /// Names the lines a multi-photo capture may have doubled.
  Widget _duplicateWarning(BuildContext context, List<ExpenseItem> items) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.palette.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: context.palette.warning.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.copy_all_outlined,
                    size: 18, color: context.palette.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${items.length} lines may be the same purchase twice',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Your photos overlapped and these came back with matching names '
              'but different prices, so one of them is probably wrong. Check '
              'them against the receipt and delete the wrong one.',
              style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 12.5,
                  height: 1.35),
            ),
            const SizedBox(height: 10),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(Icons.chevron_right,
                        size: 15, color: context.palette.textSecondary),
                    Expanded(
                      child: ItemNameText(
                          original: item.name,
                          english: item.nameEn,
                          asPrinted: true,
                          style: const TextStyle(fontSize: 12.5)),
                    ),
                    Text(Formatters.currency(item.price),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 12.5)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// A badge on the row itself, so the warning above can be matched to a line.
  Widget _duplicateBadge(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.palette.warning.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'possible duplicate',
        style: TextStyle(
            color: context.palette.warning,
            fontSize: 10,
            fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _sharedWithRow(ExpenseItem item) {
    final shares = _sharesFor(item.id).keys.toSet();
    final others = shares.where((id) => id != _meId).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        onTap: () => _assignItem(item),
        borderRadius: BorderRadius.circular(20),
        // mainAxisSize.min keeps the + next to the names instead of pushed
        // to the far edge by an Expanded, so the control reads as one thing.
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline, size: 15, color: context.palette.textSecondary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                shares.contains(_meId) && others.isEmpty
                    ? 'Just me'
                    : [
                        if (shares.contains(_meId)) 'Me',
                        for (final id in others) _displayNameFor(id),
                      ].join(', '),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.palette.textSecondary, fontSize: 12),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.add_circle_outline, size: 16, color: context.palette.primary),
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
                leading: Icon(cat.icon, color: cat.colorIn(context)),
                title: Text(cat.label),
                trailing: item.category == cat ? Icon(Icons.check, color: context.palette.primary) : null,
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
                    item.subCategory == sub ? Icon(Icons.check, color: context.palette.primary) : null,
                onTap: () => Navigator.pop(ctx, sub),
              ),
            ListTile(
              title: const Text(otherSubcategory),
              trailing: item.subCategory == otherSubcategory
                  ? Icon(Icons.check, color: context.palette.primary)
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
    // A blank amount is an even slice of the item among everyone on it. When
    // the payer kept a share it is worked out HERE: the server divides only
    // among the people a share is sent to, and the payer is never sent, so
    // "me and Alice, blank" used to hand Alice the whole item. When the payer
    // kept nothing, the server's division among the assignees is right and
    // the amount is still omitted.
    final shares = <ItemShare>[];
    for (final item in widget.receipt.items) {
      final everyone = _sharesFor(item.id);
      final keptByMe = everyone.containsKey(_meId);
      final assigned = Map<String, double?>.from(everyone)..remove(_meId);
      for (final entry in assigned.entries) {
        final id = entry.key;
        final amount = entry.value ??
            (keptByMe ? evenShare(item.price, everyone.length) : null);
        // Null email is the wire form of "belongs to nobody" — the server
        // reads the absence and stores the share already discarded, with
        // nobody to notify and no answer to wait for.
        // Omitting shareAmount is the signal for "divide this item evenly
        // among the people it is sent to" — see above for when that is right.
        if (id == nobodyMemberId) {
          shares.add(ItemShare(itemId: item.id, shareAmount: amount));
          continue;
        }
        final friend = _members.where((m) => m.id == id).firstOrNull;
        if (friend != null) {
          shares.add(ItemShare(
            itemId: item.id,
            assigneeEmail: friend.email,
            shareAmount: amount,
          ));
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

    // Read through the container captured BEFORE the awaits above. Signing
    // out (or any pop) during the confirm disposes this widget, and touching
    // `ref` afterwards throws "Cannot use ref after the widget was disposed"
    // — which is exactly what happened here.
    if (!mounted) return;
    ref.read(dataRevisionProvider.notifier).state++;
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final receipt = widget.receipt;
    final auto = receipt.items.where((i) => i.isAutoCategorized || i.isUserSet).toList();
    final needsInput = receipt.items.where((i) => i.needsInput).toList();
    final duplicates =
        receipt.items.where((i) => i.isDuplicateSuspect).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              // The whole point of the flag: say which lines to look at, so
              // the user checks two rows against the paper rather than
              // re-reading a 23-line receipt.
              if (duplicates.isNotEmpty) _duplicateWarning(context, duplicates),
              AppCard(
                child: Row(
                  children: [
                    Icon(Icons.store, color: context.palette.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(receipt.shopName,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text('${receipt.items.length} items extracted',
                              style: TextStyle(color: context.palette.textSecondary, fontSize: 12.5)),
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
                    Icon(Icons.error_outline, color: context.palette.warning, size: 18),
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
                    Icon(Icons.check_circle_outline, color: context.palette.success, size: 18),
                    const SizedBox(width: 6),
                    const Text('Categorized',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Tap a dimmed category to switch, or the selected one for every option.',
                    style: TextStyle(color: context.palette.textSecondary, fontSize: 12)),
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
              icon: Icon(Icons.remove_circle_outline,
                  size: 19, color: context.palette.textSecondary),
              onPressed: () => _removeItem(item),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: ItemNameText(
                            original: item.name,
                            english: item.nameEn,
                            asPrinted: true,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      if (item.isDuplicateSuspect) _duplicateBadge(context),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (item.suggestions.isEmpty)
                        InkWell(
                          onTap: () => _pickCategory(item),
                          borderRadius: BorderRadius.circular(20),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CategoryBadge(item.category, dense: true),
                              Icon(Icons.edit,
                                  size: 12, color: context.palette.textSecondary),
                            ],
                          ),
                        )
                      else
                        ..._suggestionChips(item),
                      if (item.subCategory != otherSubcategory)
                        Text(item.subCategory,
                            style: TextStyle(color: context.palette.textSecondary, fontSize: 11)),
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
                  Icon(Icons.edit, size: 14, color: context.palette.textSecondary),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The pipeline's answer, selected, and the next most likely categories
  /// beside it, dimmed, in a fixed order so nothing jumps when one is tapped.
  /// The selected chip opens the full picker, as the single badge did; a
  /// category picked there that is not one of the suggestions leads the row.
  List<Widget> _suggestionChips(ExpenseItem item) {
    final offered = item.suggestions.any((o) => o.category == item.category);
    return [
      if (!offered)
        _CategoryChoiceChip(
            category: item.category,
            selected: true,
            onTap: () => _pickCategory(item)),
      for (var i = 0; i < item.suggestions.length; i++)
        _CategoryChoiceChip(
          category: item.suggestions[i].category,
          selected: item.suggestions[i].category == item.category,
          onTap: item.suggestions[i].category == item.category
              ? () => _pickCategory(item)
              : () => _chooseSuggestion(item, i),
        ),
    ];
  }

  void _chooseSuggestion(ExpenseItem item, int index) {
    final option = item.suggestions[index];
    setState(() {
      item.category = option.category;
      item.subCategory = option.subCategory;
      // Back to what the pipeline chose is not a correction, and must not
      // reach the learning loop as one: only isUserSet items are PATCHed on
      // confirm, and a PATCH writes the item into the shared catalog.
      item.isCorrected = index != 0;
    });
  }

  Widget _needsInputRow(ExpenseItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        color: context.palette.warning.withValues(alpha: 0.06),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: ItemNameText(
                            original: item.name,
                            english: item.nameEn,
                            asPrinted: true,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      if (item.isDuplicateSuspect) _duplicateBadge(context),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => _editPrice(item),
                  child: Row(
                    children: [
                      AmountText(item.price, negative: true),
                      const SizedBox(width: 2),
                      Icon(Icons.edit, size: 14, color: context.palette.textSecondary),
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
                  border: Border.all(color: context.palette.warning),
                ),
                child: Row(
                  children: [
                    Icon(Icons.category_outlined, size: 18, color: context.palette.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Select Category',
                          style: TextStyle(color: context.palette.warning, fontWeight: FontWeight.w600)),
                    ),
                    Icon(Icons.arrow_drop_down, color: context.palette.warning),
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

/// One category on the review screen's suggestion row: filled when it is the
/// item's category, dimmed otherwise. No percentage — the backend ranks these
/// with a margin, not a probability, and does not send the number.
class _CategoryChoiceChip extends StatelessWidget {
  const _CategoryChoiceChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = category.colorIn(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Opacity(
        opacity: selected ? 1 : 0.45,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? color.withValues(alpha: 0.12) : null,
              border: Border.all(color: color.withValues(alpha: selected ? 0.6 : 0.5)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(category.icon, color: color, size: 13),
                const SizedBox(width: 5),
                Text(category.label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 11)),
                if (selected) ...[
                  const SizedBox(width: 3),
                  Icon(Icons.edit, size: 11, color: context.palette.textSecondary),
                ],
              ],
            ),
          ),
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
        color: context.palette.textSecondary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person, size: 12, color: context.palette.textSecondary),
          const SizedBox(width: 4),
          Text('Set by you',
              style: TextStyle(
                  color: context.palette.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
