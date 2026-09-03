import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api/api_exception.dart';
import '../../models/bill_split.dart';
import '../../models/expense_item.dart';
import '../../models/friend.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_colors.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';

class BillSplitScreen extends ConsumerStatefulWidget {
  const BillSplitScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  ConsumerState<BillSplitScreen> createState() => _BillSplitScreenState();
}

/// The stand-in for "this person does not use MyCents".
///
/// A share given to them is sent with no assigneeEmail, which the server
/// stores as an assignment belonging to nobody — already `discarded`, since
/// there is no account to notify and no answer to wait for. The amount still
/// comes off the payer, which is the entire reason the option exists: the
/// alternative was carrying a cost you did not incur, or deleting a line that
/// is partly yours.
final nobodyMember = Friend(
  id: nobodyMemberId,
  displayName: 'No one',
  email: '',
);

class _BillSplitScreenState extends ConsumerState<BillSplitScreen> {
  final List<Friend> _members = [];

  /// itemId -> memberId -> that person's share.
  ///
  /// A null value means "no explicit amount, let the server divide the item
  /// evenly among everyone on it". That distinction is load-bearing: the even
  /// split is computed server-side (`_even_share`) so the rounding rule lives
  /// in one place, and sending a number the UI computed would fork it.
  final Map<String, Map<String, double?>> _itemAssignments = {};

  /// Shares that already exist on the server, as itemId -> memberId -> amount.
  ///
  /// This screen used to start empty every time, so a receipt that had already
  /// been split showed "Not assigned" for every line and offered to split it
  /// again. `GET /receipts/{id}/split` existed for this from the start and was
  /// simply never called.
  final Map<String, Map<String, double?>> _existing = {};

  /// Status of each existing share, so the sheet can show why a row is locked.
  final Map<String, ResponseStatus> _existingStatus = {};

  /// (itemId|memberId) -> assignment id, so an edited share can be PATCHed.
  final Map<String, String> _existingId = {};

  /// Existing shares whose amount the user changed in this session, keyed the
  /// same way. Applied on save via PATCH, not via a new split.
  final Map<String, double?> _pendingEdits = {};

  bool _creating = false;
  bool _loadingExisting = true;

  @override
  void initState() {
    super.initState();
    _loadExistingSplit();
  }

  /// True only when this exact (item, person) share already exists on the
  /// server. The `?? false` matters: for an item that was never shared,
  /// `_existing[itemId]` is null, and defaulting to true locked every row on
  /// every unshared item — nothing could be assigned at all.
  bool _isExisting(String itemId, String memberId) =>
      _existing[itemId]?.containsKey(memberId) ?? false;

  /// An accepted share has already moved into the other person's history.
  /// Changing the amount would rewrite their totals behind their back, so it
  /// is the one state that stays locked.
  bool _isLocked(String itemId, String memberId) =>
      _existingStatus['$itemId|$memberId'] == ResponseStatus.accepted;

  Future<void> _loadExistingSplit() async {
    try {
      final split =
          await ref.read(repositoryProvider).getSplitForReceipt(widget.receiptId);
      if (!mounted) return;
      if (split != null) {
        setState(() {
          for (final m in split.members) {
            if (!_members.any((x) => x.id == m.id)) {
              _members.add(m.id == nobodyMemberId ? nobodyMember : m);
            }
          }
          for (final a in split.itemAssignments) {
            if (a.itemId.isEmpty) continue;
            (_existing[a.itemId] ??= {})[a.memberId] = a.shareAmount;
            (_itemAssignments[a.itemId] ??= {})[a.memberId] = a.shareAmount;
            _existingStatus['${a.itemId}|${a.memberId}'] = a.responseStatus;
            _existingId['${a.itemId}|${a.memberId}'] = a.id;
          }
        });
      }
    } catch (_) {
      // A receipt with no split 404s, which is not an error here.
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  /// What the payer keeps on an item, given the shares set so far.
  /// Null shares consume an even slice of whatever is left.
  double _payerRemainder(ExpenseItem item) {
    final shares = _itemAssignments[item.id];
    if (shares == null || shares.isEmpty) return item.price;
    final explicit = shares.values.whereType<double>().fold(0.0, (a, b) => a + b);
    final evenCount = shares.values.where((v) => v == null).length;
    if (evenCount == 0) return item.price - explicit;
    // Mirrors the server: the un-priced people divide the item evenly among
    // everyone assigned to it, not merely among themselves.
    return item.price - explicit - (item.price / shares.length) * evenCount;
  }

  Future<void> _addMember() async {
    final controller = TextEditingController();
    final repo = ref.read(repositoryProvider);
    // Start from the user's friends. searchUsers('') returns nothing by
    // design — lookup is exact-email only, so an empty query matches nobody.
    List<Friend> results = await repo.getFriends();
    if (!mounted) return;

    final chosen = await showModalBottomSheet<Friend>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              padding: const EdgeInsets.all(16),
              height: MediaQuery.of(ctx).size.height * 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Add member',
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
                      setSheetState(() => results = r);
                    },
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        if (!_members.any((m) => m.id == nobodyMember.id))
                          ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_off_outlined),
                            ),
                            title: const Text('No one'),
                            subtitle: const Text(
                              "This person doesn't use MyCents. Their share "
                              "leaves your spending and is counted as nobody's.",
                            ),
                            isThreeLine: true,
                            onTap: () => Navigator.pop(ctx, nobodyMember),
                          ),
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
                                'Saves them to your friends list and assigns this split to them.'),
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
    if (chosen != null && !_members.any((m) => m.id == chosen.id)) {
      setState(() => _members.add(chosen));
    }
  }

  Future<void> _assignItem(ExpenseItem item) async {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one member first.')),
      );
      return;
    }

    // Working copy, committed only on Done so Cancel really cancels.
    final selected = Map<String, double?>.from(_itemAssignments[item.id] ?? {});

    // Seeded with initialValue rather than a TextEditingController on
    // purpose. `showModalBottomSheet` completes the moment the route is
    // popped, but the sheet keeps rebuilding through its exit animation, so
    // disposing controllers right after the await throws "A
    // TextEditingController was used after being disposed" and red-screens.
    // Nothing here reads the controller — onChanged carries the value — so
    // there is no reason to own one.
    final seeded = {
      for (final e in selected.entries)
        if (e.value != null) e.key: e.value!.toStringAsFixed(2),
    };
    // Remember what each existing share was, so only genuinely changed
    // amounts are sent — re-asking someone about an unchanged number would
    // reset their answer for nothing.
    final before = Map<String, double?>.from(selected);

    double remainderFor(Map<String, double?> shares) {
      if (shares.isEmpty) return item.price;
      final explicit = shares.values.whereType<double>().fold(0.0, (a, b) => a + b);
      final evenCount = shares.values.where((v) => v == null).length;
      if (evenCount == 0) return item.price - explicit;
      return item.price - explicit - (item.price / shares.length) * evenCount;
    }

    final result = await showModalBottomSheet<Map<String, double?>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final remainder = remainderFor(selected);
          final over = remainder < -0.005;
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SafeArea(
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
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in _members)
                          Column(
                            children: [
                              CheckboxListTile(
                                value: selected.containsKey(m.id),
                                title: Text(m.displayName),
                                // An existing share cannot be edited or taken
                                // back from here: the API has no "change the
                                // amount" or "unshare" call, and pretending
                                // otherwise would silently drop the change.
                                subtitle: Text(
                                  _isExisting(item.id, m.id)
                                      ? 'Shared — ${_statusWord(item.id, m.id)}'
                                          '${_isLocked(item.id, m.id) ? ", locked" : ""}'
                                      : m.email,
                                ),
                                enabled: !_isLocked(item.id, m.id),
                                onChanged: (v) => setSheetState(() {
                                  if (v == true) {
                                    selected[m.id] = null;
                                  } else {
                                    selected.remove(m.id);
                                    seeded.remove(m.id);
                                  }
                                }),
                              ),
                              if (selected.containsKey(m.id) &&
                                  !_isLocked(item.id, m.id))
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(56, 0, 20, 12),
                                  child: TextFormField(
                                    key: ValueKey('share-${item.id}-${m.id}'),
                                    initialValue: seeded[m.id],
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      prefixText: '฿ ',
                                      labelText: "${m.displayName}'s share",
                                      hintText: 'even split',
                                helperText: selected[m.id] == null
                                            ? 'Blank = an even slice of the item'
                                            : null,
                                    ),
                                    onChanged: (v) => setSheetState(() {
                                      final t = v.trim();
                                      selected[m.id] =
                                          t.isEmpty ? null : double.tryParse(t);
                                    }),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(over ? 'Over-assigned by' : 'Your share',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: over ? AppColors.error : null,
                            )),
                        Text(
                          '฿${(over ? -remainder : remainder).toStringAsFixed(2)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: over ? AppColors.error : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (over)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Text(
                        'Shares add up to more than the item costs. The server '
                        'rejects this, because it would make your own spending '
                        'total go negative.',
                        style: TextStyle(color: AppColors.error, fontSize: 12),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: ElevatedButton(
                      onPressed: over
                          ? null
                          : () => Navigator.pop(ctx, selected),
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

    if (result != null) {
      setState(() {
        if (result.isEmpty) {
          _itemAssignments.remove(item.id);
        } else {
          _itemAssignments[item.id] = result;
        }
        for (final e in result.entries) {
          if (_isExisting(item.id, e.key) && before[e.key] != e.value) {
            _pendingEdits['${item.id}|${e.key}'] = e.value;
          }
        }
      });
    }
  }

  String _statusWord(String itemId, String memberId) =>
      switch (_existingStatus['$itemId|$memberId']) {
        ResponseStatus.accepted => 'accepted',
        ResponseStatus.rejectedOnce => 'declined',
        ResponseStatus.rejectedTwice => 'declined twice',
        ResponseStatus.insisted => 'asked again',
        ResponseStatus.discarded => "nobody's",
        _ => 'waiting',
      };

  /// "Milo ฿40.00, Ann (even)" — so the split is readable without opening
  /// the sheet again.
  String _assignmentSummary(ExpenseItem item) {
    final shares = _itemAssignments[item.id];
    if (shares == null || shares.isEmpty) return 'Not assigned';
    return shares.entries.map((e) {
      final member = _members.where((m) => m.id == e.key).firstOrNull;
      final name = member?.displayName ?? 'Someone';
      return e.value == null ? '$name (even)' : '$name ฿${e.value!.toStringAsFixed(2)}';
    }).join(', ');
  }

  Future<void> _createSplit(List<ExpenseItem> items) async {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one member.')),
      );
      return;
    }
    if (_itemAssignments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assign at least one item.')),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final repo = ref.read(repositoryProvider);

      // One call. The backend creates the split together with its
      // assignments — there is no empty-split state, because a split with
      // nobody assigned to anything cannot be acted on.
      //
      // shareAmount is sent only when the user typed one. Omitting it is the
      // signal to divide that item evenly among everyone assigned to it,
      // which keeps the rounding rule in exactly one place (server-side
      // `_even_share`) rather than duplicating it here and drifting.
      final shares = <ItemShare>[];
      for (final item in items) {
        final assigned = _itemAssignments[item.id];
        if (assigned == null || assigned.isEmpty) continue;
        for (final entry in assigned.entries) {
          // Already on the server — re-sending it would create a second
          // assignment for the same pair and double-count the amount.
          if (_isExisting(item.id, entry.key)) continue;
          final member = _members.where((m) => m.id == entry.key).firstOrNull;
          if (member != null) {
            shares.add(ItemShare(
              itemId: item.id,
              // Null for "No one" — the server reads the absence as
              // "belongs to nobody" and stores the share already discarded.
              assigneeEmail:
                  member.id == nobodyMember.id ? null : member.email,
              // Null is sent as an omitted shareAmount, which is the signal
              // for "divide this item evenly" — the server owns that rounding.
              shareAmount: entry.value,
            ));
          }
        }
      }

      if (shares.isEmpty && _pendingEdits.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Nothing new to share — these are already split.'),
            ),
          );
        }
        return;
      }

      // Changed amounts on shares that already exist are PATCHed, not
      // re-POSTed: POST /splits would create a SECOND assignment for the same
      // pair and the item would be double-counted.
      for (final entry in _pendingEdits.entries) {
        final id = _existingId[entry.key];
        final amount = entry.value;
        if (id == null || amount == null) continue;
        await repo.updateShareAmount(id, amount);
      }
      _pendingEdits.clear();

      if (shares.isEmpty) {
        ref.read(dataRevisionProvider.notifier).state++;
        if (mounted) {
          context.pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Shares updated.')),
          );
        }
        return;
      }

      final split =
          await repo.shareItems(receiptId: widget.receiptId, shares: shares);
      ref.read(dataRevisionProvider.notifier).state++;
      if (!mounted) return;

      // A split made only of "No one" shares has nobody to hear from: every
      // row is born discarded. Sending the user to a summary headed "Pending
      // responses" would promise an exchange that will never happen, so go
      // back to the receipt and say what changed instead.
      final awaitingSomeone = split.itemAssignments
          .any((a) => a.responseStatus != ResponseStatus.discarded);
      if (awaitingSomeone) {
        context.pushReplacement('/bill-split/summary/${split.id}');
      } else {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Discarded — those shares now count as nobody's spending.",
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.userMessage)));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receiptAsync = ref.watch(receiptByIdProvider(widget.receiptId));

    return Scaffold(
      appBar: AppBar(title: const Text('Split This Bill')),
      body: receiptAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (receipt) {
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Members', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        TextButton.icon(
                          onPressed: _addMember,
                          icon: const Icon(Icons.person_add_alt, size: 18),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                    if (_members.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('No members added yet. Friendship not required — search by name or email.',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in _members)
                            Chip(
                              avatar: CircleAvatar(child: Text(m.displayName[0])),
                              label: Text(m.displayName),
                              onDeleted: () => setState(() => _members.remove(m)),
                            ),
                        ],
                      ),
                    const SizedBox(height: 20),
                    const Text('Assign Items', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap an item to assign it to one member, or share it across several.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    // Until the existing split has loaded, every item would
                    // render as "Not assigned" — the exact wrong impression.
                    if (_loadingExisting)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                        ),
                      )
                    else
                      for (final item in receipt.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          onTap: () => _assignItem(item),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    Text(
                                      _assignmentSummary(item),
                                      style: TextStyle(
                                        color: _itemAssignments[item.id]?.isNotEmpty == true
                                            ? AppColors.primary
                                            : AppColors.textSecondary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    if (_itemAssignments[item.id]?.isNotEmpty == true)
                                      Text(
                                        'You keep ฿${_payerRemainder(item).toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              AmountText(item.price, negative: true),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: ElevatedButton(
                    onPressed: _creating ? null : () => _createSplit(receipt.items),
                    child: _creating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                          )
                        : const Text('Create Split'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
