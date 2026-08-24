import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

class _BillSplitScreenState extends ConsumerState<BillSplitScreen> {
  final List<Friend> _members = [];
  final Map<String, Set<String>> _itemAssignments = {}; // itemId -> memberIds
  bool _creating = false;

  Future<void> _addMember() async {
    final controller = TextEditingController();
    final repo = ref.read(repositoryProvider);
    List<Friend> results = await repo.searchUsers('');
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
                        for (final f in results)
                          ListTile(
                            leading: CircleAvatar(child: Text(f.displayName[0])),
                            title: Text(f.displayName),
                            subtitle: Text(f.email),
                            enabled: !_members.any((m) => m.id == f.id),
                            onTap: () => Navigator.pop(ctx, f),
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
    final selected = Set<String>.from(_itemAssignments[item.id] ?? {});
    final result = await showModalBottomSheet<Set<String>>(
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
              for (final m in _members)
                CheckboxListTile(
                  value: selected.contains(m.id),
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
                padding: const EdgeInsets.all(16),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, selected),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (result != null) {
      setState(() {
        if (result.isEmpty) {
          _itemAssignments.remove(item.id);
        } else {
          _itemAssignments[item.id] = result;
        }
      });
    }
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
      final split = await repo.createSplit(widget.receiptId, _members);
      for (final item in items) {
        final memberIds = _itemAssignments[item.id];
        if (memberIds == null || memberIds.isEmpty) continue;
        final share = item.price / memberIds.length;
        final assignments = [
          for (final id in memberIds)
            Assignment(itemId: item.id, memberId: id, shareAmount: share),
        ];
        await repo.assignItem(split.id, item.id, assignments);
      }
      ref.read(dataRevisionProvider.notifier).state++;
      if (mounted) context.pushReplacement('/bill-split/summary/${split.id}');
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
                                      _itemAssignments[item.id]?.isNotEmpty == true
                                          ? _itemAssignments[item.id]!
                                              .map((id) => _members.firstWhere((m) => m.id == id).displayName)
                                              .join(', ')
                                          : 'Not assigned',
                                      style: TextStyle(
                                        color: _itemAssignments[item.id]?.isNotEmpty == true
                                            ? AppColors.primary
                                            : AppColors.textSecondary,
                                        fontSize: 12.5,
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
