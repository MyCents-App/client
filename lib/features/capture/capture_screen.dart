import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/app_config.dart';
import '../../models/receipt.dart';
import '../../providers/repository_providers.dart';
import '../../providers/translation_providers.dart';
import '../../theme/app_palette.dart';
import '../../providers/capture_session_provider.dart';

const sampleReceipts = [
  ('mcdonalds', "McDonald's"),
  ('7eleven', '7-Eleven'),
  ('lotus', "Lotus's"),
  ('cafeamazon', 'Cafe Amazon'),
];

class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key, this.addingPage = false, this.source});

  /// 'gallery' opens the photo picker instead of the camera.
  final String? source;

  /// True when this screen was pushed from "Add another page" on the
  /// confirm screen, rather than as the first photo of a new receipt.
  final bool addingPage;

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  /// True once the camera has been opened automatically. Cancelling it must
  /// land on the options below rather than reopening it, or the user is
  /// trapped in a camera they cannot dismiss.
  bool _autoOpened = false;

  bool get addingPage => widget.addingPage;

  /// null while unknown, false once the engine has failed to answer /ready.
  ///
  /// Asked here rather than discovered after the shutter: the engine is a GPU
  /// box behind a tunnel that is often off, and the old behaviour let someone
  /// frame two pages of a long receipt before telling them nothing could read
  /// it.
  bool? _engineReady;

  Future<void> _checkEngine() async {
    try {
      final ready = await ref.read(repositoryProvider).engineReady();
      if (mounted) setState(() => _engineReady = ready);
    } catch (_) {
      if (mounted) setState(() => _engineReady = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _checkEngine();
    // Fetch the Thai/English packs (~30 MB each, once, Wi-Fi only) while
    // the user is still framing the photo, so the extraction review screen
    // can translate offline. Fire-and-forget: nothing about scanning waits
    // on it, and a phone on mobile data just shows Thai until it has Wi-Fi.
    ref.read(translationServiceProvider).ensureModel();
    // Go straight to the camera.
    //
    // The frame below is a mock viewfinder — it never showed a live preview,
    // because the photo is taken by the system camera via ImagePicker. Making
    // the user tap a fake shutter to reach the real camera was an extra step
    // that showed them a picture of a camera instead of a camera. It stays as
    // the fallback surface for gallery/retry once the camera is dismissed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _autoOpened) return;
      setState(() => _autoOpened = true);
      _pickFromPicker(
        context,
        ref,
        widget.source == 'gallery'
            ? ImageSource.gallery
            : ImageSource.camera,
      );
    });
  }

  Future<void> _afterPick(
    BuildContext context,
    WidgetRef ref,
    String sampleId, {
    String? imagePath,
  }) async {
    final session = ref.read(captureSessionProvider) ?? CaptureSession(mode: ReceiptMode.short);
    ref.read(captureSessionProvider.notifier).state = session.copyWith(
      sampleIds: [...session.sampleIds, sampleId],
      imagePaths: [...session.imagePaths, imagePath],
    );
    if (!context.mounted) return;
    if (addingPage) {
      context.pop();
    } else {
      context.push('/capture/confirm');
    }
  }

  Future<void> _pickFromPicker(BuildContext context, WidgetRef ref, ImageSource source) async {
    // A real photo is captured/picked and carried through the flow for
    // display, but there's no real OCR backend yet — the item/price data
    // shown later is still a plausible simulated result, not read from
    // this photo.
    XFile? photo;
    try {
      photo = await ImagePicker().pickImage(source: source, imageQuality: 85);
    } catch (_) {
      // No camera/gallery available on this emulator/device — fall back to
      // a canned sample so the flow can still be exercised.
    }
    if (!context.mounted) return;
    if (photo == null) return; // user cancelled the picker/camera
    final sampleId = sampleReceipts[Random().nextInt(sampleReceipts.length)].$1;
    await _afterPick(context, ref, sampleId, imagePath: photo.path);
  }

  Future<void> _chooseSample(BuildContext context, WidgetRef ref) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(12),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Choose a sample receipt',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                  for (final s in sampleReceipts)
                    ListTile(
                      leading: const Icon(Icons.receipt_long),
                      title: Text(s.$2),
                      onTap: () => Navigator.pop(ctx, s.$1),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (chosen != null && context.mounted) {
      await _afterPick(context, ref, chosen);
    }
  }

  /// How to photograph a receipt so it reads well.
  ///
  /// Every line here comes from a real failure, not from general advice. The
  /// overlap rules in particular: a capture that ended between a product's
  /// name and its price line made the model invent a price, and one that
  /// stopped short of the bottom made it invent the total.
  Widget _captureGuide(BuildContext context, {required bool addingPage}) {
    final tips = addingPage
        ? const [
            'Start this photo a few lines ABOVE where the last one ended',
            'Never cut between an item and its price — they print on '
                'separate lines',
            'Keep the same order, top to bottom. Do not shuffle pages',
            'On the last page, include the total at the bottom',
          ]
        : const [
            'Lay the receipt flat and fill the frame',
            'Straight on, not at an angle, with even light and no shadow',
            'Include the shop name at the top and the total at the bottom',
            'Too long for one shot? Take it as pages — overlap a few lines '
                'between them',
          ];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tips_and_updates_outlined,
                  size: 18, color: context.palette.primary),
              const SizedBox(width: 8),
              Text(
                addingPage ? 'Photographing the next page' : 'For a good scan',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final tip in tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check, size: 14, color: context.palette.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(tip,
                        style: TextStyle(
                            color: context.palette.textSecondary,
                            fontSize: 12.5,
                            height: 1.3)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // No fake viewfinder.
    //
    // The old screen drew corner markers on a black rectangle to look like a
    // camera, but it never showed a live preview — the photo is taken by the
    // system camera. Once the camera opens automatically, that mock is just a
    // confusing thing to come back to. This is an honest chooser instead:
    // it says what it is, and it is what you land on when you dismiss the
    // camera or come back from the confirm screen.
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        title: Text(addingPage ? 'Add Another Page' : 'Add a Receipt'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_engineReady == false) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.palette.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.cloud_off_rounded,
                          size: 18, color: context.palette.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'The receipt scanner is offline',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Photos will not be read right now. You can add '
                              'this expense by hand instead.',
                              style: TextStyle(
                                  color: context.palette.textSecondary,
                                  fontSize: 12.5,
                                  height: 1.35),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => context.push('/manual-entry'),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Add by hand'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              _captureGuide(context, addingPage: addingPage),
              Icon(Icons.receipt_long_outlined,
                  size: 64, color: context.palette.primary.withValues(alpha: 0.5)),
              const SizedBox(height: 16),
              Text(
                addingPage
                    ? 'Photograph the next part of the receipt.'
                    : 'Take a photo of your receipt, or pick one you already have.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: context.palette.textSecondary, fontSize: 13.5, height: 1.4),
              ),
              if (addingPage) ...[
                const SizedBox(height: 8),
                Text(
                  // Order is load-bearing: pages are OCR'd separately and
                  // joined in the order sent, so an item split across the
                  // tear rejoins only if they arrive in sequence.
                  'Keep the pages in order — top of the receipt first.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: context.palette.textSecondary, fontSize: 12.5),
                ),
              ],
              const Spacer(),
              ElevatedButton.icon(
                onPressed: () =>
                    _pickFromPicker(context, ref, ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take a photo'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () =>
                    _pickFromPicker(context, ref, ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Upload from gallery'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              // Sample receipts only make sense without a real engine: they
              // are bundled assets with no photo behind them, so the real
              // extraction path has nothing to send.
              if (!AppConfig.hasEngine) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => _chooseSample(context, ref),
                  child: const Text('Use a sample receipt'),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
