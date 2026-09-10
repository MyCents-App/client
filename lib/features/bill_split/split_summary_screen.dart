import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/bill_split.dart';
import '../../providers/data_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';

class SplitSummaryScreen extends ConsumerWidget {
  const SplitSummaryScreen({super.key, required this.splitId});

  final String splitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splitAsync = ref.watch(splitByIdProvider(splitId));

    return Scaffold(
      appBar: AppBar(title: const Text('Split Summary')),
      body: splitAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (split) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AppCard(
                child: Row(
                  children: [
                    Icon(
                      split.status == SplitStatus.settled
                          ? Icons.check_circle
                          : Icons.hourglass_top,
                      color: split.status == SplitStatus.settled
                          ? context.palette.success
                          : context.palette.warning,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      split.status == SplitStatus.settled ? 'Settled' : 'Pending responses',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  "MyCents tracks who owes what for visibility only — it doesn't "
                  'handle payments or settlement. Tap an item to see the full '
                  'exchange or act on it.',
                  style: TextStyle(color: context.palette.textSecondary, fontSize: 12),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Items',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 4),
              Text(
                'How each item breaks down. The shares plus your own portion '
                'add up to what the item cost.',
                style: TextStyle(color: context.palette.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              for (final itemId in split.itemIds)
                _ItemBreakdown(split: split, itemId: itemId),
              const SizedBox(height: 20),
              const Text('Members', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 8),
              for (final member in split.members)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(child: Text(member.displayName[0])),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(member.displayName,
                                      style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(member.email,
                                      style: TextStyle(
                                          color: context.palette.textSecondary, fontSize: 12)),
                                ],
                              ),
                            ),
                            AmountText(split.totalFor(member.id), negative: true),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final a in split.assignmentsFor(member.id))
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => context.push('/notifications/assignment/${a.id}'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(a.itemName, style: const TextStyle(fontSize: 12.5)),
                                  ),
                                  _StatusChip(status: a.responseStatus),
                                  const SizedBox(width: 4),
                                  Icon(Icons.chevron_right,
                                      size: 16, color: context.palette.textSecondary),
                                ],
                              ),
                            ),
                          ),
                      ],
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

/// One item, and every satang of it: each person's share, the nobody-share if
/// there is one, and what the payer keeps. Without this the summary showed
/// only the shares given away, so a ฿20 item split ฿5/฿5 looked like ฿10 and
/// the missing half had no explanation.
class _ItemBreakdown extends StatelessWidget {
  const _ItemBreakdown({required this.split, required this.itemId});

  final BillSplit split;
  final String itemId;

  String _nameFor(String memberId) {
    if (memberId == nobodyMemberId) return 'No one';
    final m = split.members.where((m) => m.id == memberId).firstOrNull;
    return m?.displayName ?? 'Someone';
  }

  @override
  Widget build(BuildContext context) {
    final shares = split.assignmentsForItem(itemId);
    if (shares.isEmpty) return const SizedBox.shrink();
    final price = shares.first.itemPrice;
    final mine = split.payerRemainderForItem(itemId);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(shares.first.itemName,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                if (price != null) AmountText(price, negative: true),
              ],
            ),
            const SizedBox(height: 6),
            for (final a in shares)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _nameFor(a.memberId),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    Text('฿${a.shareAmount.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 12.5)),
                    const SizedBox(width: 8),
                    _StatusChip(status: a.responseStatus),
                  ],
                ),
              ),
            if (mine != null && mine > 0.005) ...[
              const Divider(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text('You',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  Text('฿${mine.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final ResponseStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      ResponseStatus.pending => (context.palette.warning, 'Pending'),
      ResponseStatus.accepted => (context.palette.success, 'Accepted'),
      ResponseStatus.rejectedOnce => (context.palette.error, "Didn't accept"),
      ResponseStatus.insisted => (context.palette.warning, 'Asked again'),
      ResponseStatus.rejectedTwice => (context.palette.textSecondary, 'Unresolved'),
      ResponseStatus.discarded => (context.palette.textSecondary, "Nobody's"),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}
