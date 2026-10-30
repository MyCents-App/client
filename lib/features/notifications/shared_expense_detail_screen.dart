import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api/api_exception.dart';
import '../../models/bill_split.dart';
import '../../models/friend.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';
import '../../widgets/formatters.dart';

class SharedExpenseDetailScreen extends ConsumerWidget {
  const SharedExpenseDetailScreen({super.key, required this.assignmentId});

  final String assignmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assignmentAsync = ref.watch(assignmentProvider(assignmentId));
    return Scaffold(
      appBar: AppBar(title: const Text('Shared Expense')),
      body: assignmentAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (assignment) => _DetailBody(assignment: assignment),
      ),
    );
  }
}

class _DetailBody extends ConsumerStatefulWidget {
  const _DetailBody({required this.assignment});

  final Assignment assignment;

  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  bool _busy = false;

  String get _myId => ref.read(currentUserProvider)?.uid ?? 'user-1';

  String _otherPartyName(BillSplit split, String memberId) {
    if (memberId == _myId) return 'You';
    final member = split.members.firstWhere(
      (m) => m.id == memberId,
      orElse: () => Friend(id: memberId, displayName: 'A friend', email: ''),
    );
    return member.displayName;
  }

  Future<void> _respond(bool accept) async {
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).respondToAssignment(widget.assignment.id, accept);
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _open(Assignment x) =>
      x.responseStatus == ResponseStatus.pending ||
      x.responseStatus == ResponseStatus.insisted;

  /// Answer some of the items listed by [_allMyItems]. Leaves the screen
  /// once nothing is left to answer.
  Future<void> _answer(List<Assignment> items, bool accept,
      {required int stillOpen}) async {
    setState(() => _busy = true);
    try {
      for (final x in items) {
        await ref.read(repositoryProvider).respondToAssignment(x.id, accept);
      }
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted && stillOpen - items.length <= 0) context.pop();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.userMessage)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _allMyItems(List<Assignment> mine, String otherName) {
    final open = mine.where(_open).toList();
    final total = mine.fold(0.0, (s, x) => s + x.shareAmount);
    final secondary =
        TextStyle(color: context.palette.textSecondary, fontSize: 13);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Icon(Icons.store, color: context.palette.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(mine.first.merchantName,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Shared with you by $otherName · ${mine.length} items, '
          '${Formatters.currency(total)} in total',
          style: secondary,
        ),
        const SizedBox(height: 16),
        for (final x in mine) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(x.itemName,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 15)),
                    ),
                    AmountText(x.shareAmount, negative: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(_statusLabel(x.responseStatus), style: secondary),
                if (_open(x)) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _answer([x], false,
                                  stillOpen: open.length),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _busy
                              ? null
                              : () => _answer([x], true,
                                  stillOpen: open.length),
                          child: const Text('Accept'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_busy)
          const Center(child: CircularProgressIndicator())
        else if (open.length > 1)
          ElevatedButton(
            onPressed: () => _answer(open, true, stillOpen: open.length),
            child: Text('Accept all ${open.length}'),
          ),
      ],
    );
  }

  Future<void> _discard() async {
    final a = widget.assignment;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this share?'),
        content: Text(
          '฿${a.shareAmount.toStringAsFixed(2)} of "${a.itemName}" will be '
          'counted as nobody\'s spending — it leaves your history and never '
          'enters theirs. The rest of the item stays yours.\n\n'
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Discard',
                style: TextStyle(color: context.palette.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).discardAssignment(a.id);
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _insist() async {
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).insistAssignment(widget.assignment.id);
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reassign(BillSplit split) async {
    final a = widget.assignment;
    final result = await showModalBottomSheet<_Reassignment>(
      context: context,
      isScrollControlled: true,
      // Every friend, not just this split's members: a split with one friend
      // left nobody to pick once the person who declined was excluded, and
      // the sheet showed only its title.
      builder: (ctx) => _ReassignSheet(
        assignment: a,
        exclude: {a.memberId, _myId},
      ),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).reassignAssignment(
            a.id,
            email: result.friend.email,
            shareAmount:
                (result.amount - a.shareAmount).abs() < 0.005 ? null : result.amount,
          );
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Sent to ${result.friend.displayName}.')));
        context.pop();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.userMessage)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusLabel(ResponseStatus status) => switch (status) {
        ResponseStatus.pending => 'Waiting for a response',
        ResponseStatus.accepted => 'Accepted',
        ResponseStatus.rejectedOnce => "Didn't accept",
        ResponseStatus.insisted => 'Asked to take another look',
        ResponseStatus.rejectedTwice => 'Unresolved — still counted as yours',
        ResponseStatus.discarded =>
          "Discarded — counted as nobody's spending",
      };

  @override
  Widget build(BuildContext context) {
    final a = widget.assignment;
    final splitAsync = ref.watch(splitByIdProvider(a.splitId));
    return splitAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) => Center(child: Text('Error: $e')),
      data: (split) {
        final iAmAssignee = a.memberId == _myId;
        final iAmOriginal = split.creatorId == _myId;
        final otherName =
            iAmAssignee ? _otherPartyName(split, split.creatorId) : _otherPartyName(split, a.memberId);

        // One notification covers every item of a split shared with you, so
        // the screen it opens has to show them all — it used to show only the
        // first, and the rest could never be answered.
        final mine = split.itemAssignments
            .where((x) => x.memberId == _myId)
            .toList();
        if (iAmAssignee && mine.length > 1) {
          return _allMyItems(mine, otherName);
        }

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.store, color: context.palette.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(a.merchantName,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(a.itemName, style: const TextStyle(fontSize: 15)),
                    const SizedBox(height: 6),
                    AmountText(a.shareAmount, negative: true),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                iAmAssignee ? 'Shared with you by $otherName' : 'Shared with $otherName',
                style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(_statusLabel(a.responseStatus),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 28),
              if (_busy)
                const Center(child: CircularProgressIndicator())
              else if (iAmAssignee &&
                  (a.responseStatus == ResponseStatus.pending ||
                      a.responseStatus == ResponseStatus.insisted))
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _respond(false),
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _respond(true),
                        child: const Text('Accept'),
                      ),
                    ),
                  ],
                )
              else if (iAmOriginal && a.responseStatus == ResponseStatus.rejectedOnce)
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _reassign(split),
                            child: const Text('Reassign'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _insist,
                            child: const Text("I'm confident"),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : _discard,
                      style: TextButton.styleFrom(
                          foregroundColor: context.palette.error),
                      child: const Text("It isn't mine either — discard"),
                    ),
                    Text(
                      "Reassign if you picked the wrong person, or ask them to take another "
                      "look if you're confident this is right. Discard if it is "
                      "neither of yours — the amount then counts for nobody.",
                      style: TextStyle(color: context.palette.textSecondary, fontSize: 11.5),
                    ),
                  ],
                )
              // Twice-rejected: the exchange is over, but the payer should not
              // be forced to carry a cost they say is not theirs.
              else if (iAmOriginal &&
                  a.responseStatus == ResponseStatus.rejectedTwice)
                Column(
                  children: [
                    OutlinedButton(
                      onPressed: _busy ? null : _discard,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.palette.error,
                        side: BorderSide(color: context.palette.error),
                      ),
                      child: const Text("It isn't mine either — discard"),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'They declined twice, so this share is currently counted '
                      'as yours. Discard it if it was never your spending — it '
                      'will then count for nobody, and the rest of the item '
                      'stays yours.',
                      style: TextStyle(
                          color: context.palette.textSecondary, fontSize: 11.5),
                    ),
                  ],
                )
              else
                Text('No action needed right now.',
                    style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
            ],
          ),
        );
      },
    );
  }
}


class _Reassignment {
  const _Reassignment(this.friend, this.amount);
  final Friend friend;
  final double amount;
}

/// Pick who a declined share goes to, and for how much — the same shape as
/// the split sheet on the review screen, for one person.
class _ReassignSheet extends ConsumerStatefulWidget {
  const _ReassignSheet({required this.assignment, required this.exclude});

  final Assignment assignment;

  /// The person who declined, and the payer.
  final Set<String> exclude;

  @override
  ConsumerState<_ReassignSheet> createState() => _ReassignSheetState();
}

class _ReassignSheetState extends ConsumerState<_ReassignSheet> {
  List<Friend>? _friends;
  String? _error;
  Friend? _chosen;
  late final TextEditingController _amount = TextEditingController(
      text: widget.assignment.shareAmount.toStringAsFixed(2));

  @override
  void initState() {
    super.initState();
    ref.read(repositoryProvider).getFriends().then((friends) {
      if (mounted) {
        setState(() => _friends = friends
            .where((f) => !widget.exclude.contains(f.id))
            .toList());
      }
    }, onError: (Object _) {
      if (mounted) setState(() => _error = 'Could not load your friends.');
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _value {
    final n = double.tryParse(_amount.text.trim());
    return n == null || n < 0 ? null : n;
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.assignment;
    final friends = _friends;
    final price = a.itemPrice;
    final value = _value;
    // The server checks this against every share on the item; this catches
    // the obvious case before the round trip.
    final tooMuch = value != null && price != null && value > price + 0.001;
    final canSend = _chosen != null && value != null && !tooMuch;

    return SafeArea(
      child: Padding(
        // Lift the sheet above the keyboard while the amount is typed.
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Who should "${a.itemName}" go to?',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(
                    price == null
                        ? 'They get a notification and can accept or decline.'
                        : 'The item cost ${Formatters.currency(price)}. They get '
                            'a notification and can accept or decline.',
                    style: TextStyle(
                        color: context.palette.textSecondary, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(_error!,
                    style: TextStyle(color: context.palette.error)),
              )
            else if (friends == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (friends.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'No other friends to send it to. Add one from Profile → '
                  'Friends, or use "I\'m confident" or discard instead.',
                  style: TextStyle(color: context.palette.textSecondary),
                ),
              )
            else ...[
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.4),
                child: RadioGroup<String>(
                  groupValue: _chosen?.id,
                  onChanged: (id) => setState(() =>
                      _chosen = friends.firstWhere((f) => f.id == id)),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final f in friends)
                        RadioListTile<String>(
                          value: f.id,
                          secondary: CircleAvatar(
                              child: Text(f.displayName.isEmpty
                                  ? '?'
                                  : f.displayName[0].toUpperCase())),
                          title: Text(f.displayName),
                          subtitle: Text(f.email),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: TextField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixText: '฿ ',
                    labelText: _chosen == null
                        ? 'Their share'
                        : "${_chosen!.displayName}'s share",
                    helperText: 'Pre-filled with the amount they declined.',
                    errorText: value == null
                        ? 'Enter a valid amount'
                        : tooMuch
                            ? 'More than the item cost'
                            : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: canSend
                        ? () => Navigator.pop(
                            context, _Reassignment(_chosen!, value))
                        : null,
                    child: Text(_chosen == null
                        ? 'Choose someone'
                        : 'Send to ${_chosen!.displayName}'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
