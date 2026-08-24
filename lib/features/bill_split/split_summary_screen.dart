import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/bill_split.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_colors.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';

final _splitProvider = FutureProvider.autoDispose.family<BillSplit, String>((ref, id) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(repositoryProvider).getSplit(id);
});

class SplitSummaryScreen extends ConsumerWidget {
  const SplitSummaryScreen({super.key, required this.splitId});

  final String splitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splitAsync = ref.watch(_splitProvider(splitId));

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
                          ? AppColors.success
                          : AppColors.warning,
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
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  "MyCents tracks who owes what for visibility only — it doesn't "
                  'handle payments or settlement.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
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
                                      style: const TextStyle(
                                          color: AppColors.textSecondary, fontSize: 12)),
                                ],
                              ),
                            ),
                            AmountText(split.totalFor(member.id), negative: true),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final a in split.assignmentsFor(member.id))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('Item #${a.itemId.substring(0, 6)}',
                                      style: const TextStyle(fontSize: 12.5)),
                                ),
                                _StatusChip(status: a.responseStatus),
                              ],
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final ResponseStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      ResponseStatus.pending => (AppColors.warning, 'Pending'),
      ResponseStatus.accepted => (AppColors.success, 'Accepted'),
      ResponseStatus.rejected => (AppColors.error, 'Rejected'),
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
