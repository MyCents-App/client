import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/receipt.dart';
import '../../data/api/api_exception.dart';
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

  /// Set when the run fails. Until this existed, any failure — a busy engine
  /// answering 503, a dropped tunnel, a photo the OCR could not read — threw
  /// out of _run() unhandled and left the spinner turning forever, with the
  /// close button as the only escape and nothing on screen to say why.
  String? _error;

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
    try {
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
    } on ApiException catch (e) {
      debugPrint('extraction failed: $e');
      if (!mounted || _cancelled) return;
      setState(() {
        _error = e.userMessage;
        _stageTimer?.cancel();
      });
    } catch (e) {
      debugPrint('extraction failed (unexpected): $e');
      if (!mounted || _cancelled) return;
      setState(() {
        _error = 'Something went wrong reading that receipt. Please try again.';
        _stageTimer?.cancel();
      });
    }
  }

  void _retry() {
    setState(() {
      _error = null;
      _stageIndex = 0;
      _stageTimer?.cancel();
      _stageTimer = Timer.periodic(const Duration(milliseconds: 900), (t) {
        if (!mounted) return;
        setState(() => _stageIndex = (_stageIndex + 1) % _stages.length);
      });
    });
    _run();
  }

  /// Shown in place of the spinner once a run has failed.
  Widget _errorBody(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 56),
          const SizedBox(height: 20),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your photos are still here — nothing was lost.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _cancel,
            child: const Text('Back',
                style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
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
        child: _error != null
            ? _errorBody(context)
            : Column(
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
