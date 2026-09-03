import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/receipt.dart';
import '../../providers/repository_providers.dart';

enum ProcessingStage { extracting, categorizing }

const _extractingStages = ['Reading receipt…', 'Extracting items…'];
const _categorizingStages = ['Matching products…', 'Categorizing…'];

class ProcessingScreen extends ConsumerStatefulWidget {
  const ProcessingScreen({
    super.key,
    required this.stage,
    this.sampleIds,
    this.mode,
    this.imagePaths,
    this.draft,
  });

  final ProcessingStage stage;

  /// Required when [stage] is [ProcessingStage.extracting].
  final List<String>? sampleIds;
  final ReceiptMode? mode;
  final List<String?>? imagePaths;

  /// Required when [stage] is [ProcessingStage.categorizing].
  final ExtractionDraft? draft;

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen> {
  int _stageIndex = 0;
  Timer? _stageTimer;
  bool _cancelled = false;

  List<String> get _stages =>
      widget.stage == ProcessingStage.extracting ? _extractingStages : _categorizingStages;

  @override
  void initState() {
    super.initState();
    _stageTimer = Timer.periodic(const Duration(milliseconds: 900), (t) {
      if (!mounted) return;
      setState(() => _stageIndex = (_stageIndex + 1) % _stages.length);
    });
    _run();
  }

  Future<void> _run() async {
    final repo = ref.read(repositoryProvider);
    if (widget.stage == ProcessingStage.extracting) {
      final draft = await repo.extractReceipt(
        sampleIds: widget.sampleIds!,
        mode: widget.mode!,
        imagePaths: widget.imagePaths,
      );
      // The mock delay may still resolve after the user cancels and pops
      // this screen — guard so it can't navigate forward from underneath.
      if (!mounted || _cancelled) return;
      context.pushReplacement('/capture/extraction-review', extra: draft);
    } else {
      final receipt = await repo.categorizeReceipt(widget.draft!);
      if (!mounted || _cancelled) return;
      context.pushReplacement('/review/${receipt.id}');
    }
  }

  void _cancel() {
    _cancelled = true;
    context.pop();
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: _cancel,
        ),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
            ),
            const SizedBox(height: 28),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _stages[_stageIndex],
                key: ValueKey(_stageIndex),
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.stage == ProcessingStage.extracting
                  ? 'MyCents is scanning your receipt'
                  : 'MyCents is sorting your items into categories',
              style: const TextStyle(color: Colors.white54, fontSize: 12.5),
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: _cancel,
              child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
      ),
    );
  }
}
