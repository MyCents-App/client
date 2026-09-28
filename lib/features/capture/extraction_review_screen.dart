import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/translation_service.dart';
import '../../models/receipt.dart';
import '../../providers/capture_session_provider.dart';
import '../../providers/translation_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_card.dart';

class ExtractionReviewScreen extends ConsumerStatefulWidget {
  const ExtractionReviewScreen({super.key, required this.draft});

  final ExtractionDraft draft;

  @override
  ConsumerState<ExtractionReviewScreen> createState() => _ExtractionReviewScreenState();
}

class _ExtractionReviewScreenState extends ConsumerState<ExtractionReviewScreen> {
  late final TextEditingController _shopController;
  late final TextEditingController _totalController;

  /// Which day the expense is filed under, and therefore which month's
  /// spending it counts towards. The engine reads it off the receipt; a
  /// receipt kept in a wallet for a week is genuinely last month's expense.
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _shopController = TextEditingController(text: widget.draft.shopName);
    _totalController = TextEditingController(text: widget.draft.total.toStringAsFixed(2));
    _date = widget.draft.date;
    WidgetsBinding.instance.addPostFrameCallback((_) => _translateDraft());
  }

  /// Fill `nameEn` for every Thai name the engine returned, on the phone.
  ///
  /// Happens here, before categorization, so the user sees and can fix the
  /// English on the same screen where they fix the Thai, and so the draft
  /// carries it to the backend — which keeps it for items the catalog does
  /// not know and swaps in the catalog's own English for items it does.
  /// A missing language pack just leaves `nameEn` null; nothing here can
  /// block confirming the receipt.
  Future<void> _translateDraft() async {
    final service = ref.read(translationServiceProvider);
    if (!await service.isReady) return;
    final draft = widget.draft;
    draft.shopNameEn ??= await service.translate(draft.shopName);
    for (final item in draft.items) {
      item.nameEn ??= await service.translate(item.name);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _shopController.dispose();
    _totalController.dispose();
    super.dispose();
  }

  Future<void> _editItem(DraftItem item) async {
    final nameController = TextEditingController(text: item.name);
    final nameEnController = TextEditingController(text: item.nameEn ?? '');
    final qtyController = TextEditingController(text: item.quantity.toString());
    final priceController = TextEditingController(text: item.price.toStringAsFixed(2));
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Item name'),
            ),
            // Only offered when the printed name is Thai: an English item
            // has nothing to translate.
            if (needsTranslation(item.name)) ...[
              const SizedBox(height: 8),
              TextField(
                controller: nameEnController,
                decoration: const InputDecoration(
                  labelText: 'In English',
                  helperText: 'Auto-translated — fix it if it reads wrong',
                ),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: qtyController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Quantity'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Price', prefixText: '฿ '),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (saved == true) {
      setState(() {
        final name = nameController.text.trim();
        if (name.isNotEmpty && name != item.name) {
          item.name = name;
          // The model's category was for the text it read. Once the user
          // rewrites the name, that label is about a different item, so drop
          // it rather than forward a guess about something else — the
          // backend's lookups get a cleaner name to work with anyway.
          item.category = null;
          item.subcategory = null;
        }
        final nameEn = nameEnController.text.trim();
        final typed = nameEn.isEmpty ? null : nameEn;
        if (typed != item.nameEn) {
          // Theirs now, not the machine's — which is what lets it reach the
          // shared catalog.
          item.nameEn = typed;
          item.nameEnEdited = typed != null;
        }
        item.quantity = int.tryParse(qtyController.text) ?? item.quantity;
        item.price = double.tryParse(priceController.text) ?? item.price;
      });
    }
  }

  void _removeItem(DraftItem item) {
    setState(() => widget.draft.items.remove(item));
  }

  String _dateHelper() {
    final now = DateTime.now();
    if (_date.year == now.year && _date.month == now.month) {
      return 'Counts towards this month.';
    }
    return 'This receipt is from ${DateFormat('MMMM').format(_date)} — it will '
        "count towards that month, not this one.";
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(DateTime.now().year - 3),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _discard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this scan?'),
        content: const Text(
          'The photo and everything read from it will be thrown away. '
          'Nothing has been saved yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Clear the capture session so the next scan does not inherit these
    // photos, then leave the flow entirely.
    ref.read(captureSessionProvider.notifier).state = null;
    if (mounted) context.go('/home');
  }

  void _confirm() {
    final shopName = _shopController.text.trim();
    if (shopName.isNotEmpty) widget.draft.shopName = shopName;
    widget.draft.total = double.tryParse(_totalController.text) ?? widget.draft.total;
    widget.draft.date = _date;
    context.push('/capture/processing', extra: widget.draft);
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Extracted Details')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                // Stated plainly rather than softened. On held-out receipts
                // the model gets every line exactly right 67.6% of the time,
                // so roughly one receipt in three needs a correction — and a
                // wrong number the user waved through is worse than a slow
                // review.
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.palette.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: context.palette.primary.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.fact_check_outlined,
                              size: 18, color: context.palette.primary),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Please check every line before continuing',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'This was read automatically from your photo, and it '
                        'is not always right. Tap anything to fix it:',
                        style: TextStyle(
                            color: context.palette.textSecondary,
                            fontSize: 12.5,
                            height: 1.35),
                      ),
                      const SizedBox(height: 8),
                      for (final line in const [
                        'Item names — Thai text is easily misread',
                        'Prices — check the ones that look surprising',
                        'The date — it defaults to today if none was found',
                        'The shop name and total',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('•  ',
                                  style: TextStyle(
                                      color: context.palette.textSecondary,
                                      fontSize: 12.5)),
                              Expanded(
                                child: Text(line,
                                    style: TextStyle(
                                        color: context.palette.textSecondary,
                                        fontSize: 12.5,
                                        height: 1.3)),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        "It's far easier to fix a name or price now than "
                        'after categorization.',
                        style: TextStyle(
                            color: context.palette.textSecondary,
                            fontSize: 12.5,
                            height: 1.35),
                      ),
                    ],
                  ),
                ),
                if (!draft.reconciles) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.palette.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            size: 18, color: context.palette.warning),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            // The engine computed this; passing it along costs
                            // nothing and points the user at the one thing
                            // most likely to be wrong.
                            "The items don't add up to the total. A line may "
                            'have been missed or misread — please check.',
                            style: TextStyle(fontSize: 12.5, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _shopController,
                  decoration: InputDecoration(
                    labelText: 'Merchant name',
                    helperText: draft.shopNameEn,
                  ),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(8),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Receipt date',
                      suffixIcon: const Icon(Icons.calendar_today, size: 18),
                      // Spell out the consequence: this decides which month
                      // the expense counts towards, and a receipt kept for a
                      // week is not this month's spending.
                      helperText: _dateHelper(),
                      helperMaxLines: 2,
                    ),
                    child: Text(DateFormat('d MMM yyyy').format(_date)),
                  ),
                ),
                const SizedBox(height: 20),
                Text('Items (${draft.items.length})',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 8),
                for (final item in draft.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      onTap: () => _editItem(item),
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    // The row has been tappable all along,
                                    // but nothing said so. Extraction is only
                                    // ~68% exactly right, so noticing that a
                                    // misread name can be fixed is the whole
                                    // point of this screen.
                                    Icon(Icons.edit_outlined,
                                        size: 13,
                                        color: context.palette.textSecondary),
                                  ],
                                ),
                                if (item.nameEn != null) ...[
                                  const SizedBox(height: 1),
                                  Text(item.nameEn!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: context.palette.textSecondary,
                                          fontSize: 12.5)),
                                ],
                                const SizedBox(height: 2),
                                Text('Qty ${item.quantity} · tap to edit',
                                    style: TextStyle(
                                        color: context.palette.textSecondary,
                                        fontSize: 12)),
                              ],
                            ),
                          ),
                          AmountText(item.price, negative: true),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => _removeItem(item),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: _totalController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Receipt total', prefixText: '฿ '),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  // A visible way out. The system back gesture exists, but on
                  // a screen that just spent 5-8s of OCR and GPU time the user
                  // needs an explicit "this is wrong, start over" — discovering
                  // that back works is not the same as being offered the
                  // choice.
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _discard,
                      child: const Text('Discard'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: draft.items.isEmpty ? null : _confirm,
                      child: const Text('Looks good — Categorize'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
