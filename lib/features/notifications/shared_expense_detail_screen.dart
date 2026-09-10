import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/bill_split.dart';
import '../../models/friend.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';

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
    final choice = await showModalBottomSheet<Friend>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Reassign to', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ),
            for (final m in split.members.where((m) => m.id != widget.assignment.memberId))
              ListTile(
                leading: CircleAvatar(child: Text(m.displayName[0])),
                title: Text(m.displayName),
                subtitle: Text(m.email),
                onTap: () => Navigator.pop(ctx, m),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).reassignAssignment(widget.assignment.id, choice.id);
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pop();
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
