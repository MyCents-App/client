import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/receipt.dart';
import '../../providers/capture_session_provider.dart';
import '../../widgets/receipt_image.dart';

class ConfirmPhotoScreen extends ConsumerWidget {
  const ConfirmPhotoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(captureSessionProvider);
    if (session == null || session.sampleIds.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white),
        body: const Center(
          child: Text('No photo captured yet.', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    final isLong = session.mode == ReceiptMode.long;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(isLong ? 'Confirm Pages (${session.sampleIds.length})' : 'Confirm Photo'),
      ),
      body: Column(
        children: [
          if (isLong)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'One receipt per session. Add another page if this receipt continues, '
                  "then tap Done once you've captured every page.",
                  style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4),
                ),
              ),
            ),
          Expanded(
            child: isLong
                ? ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.all(20),
                    itemCount: session.sampleIds.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (ctx, i) => _PageThumbnail(
                      sampleId: session.sampleIds[i],
                      imagePath: session.imagePaths[i],
                      pageNumber: i + 1,
                      onRemove: session.sampleIds.length > 1
                          ? () {
                              final sampleIds = List<String>.from(session.sampleIds)..removeAt(i);
                              final imagePaths = List<String?>.from(session.imagePaths)..removeAt(i);
                              ref.read(captureSessionProvider.notifier).state = session.copyWith(
                                sampleIds: sampleIds,
                                imagePaths: imagePaths,
                              );
                            }
                          : null,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(20),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ReceiptImage(
                        session.imagePaths.first ??
                            'assets/receipts/receipt_${session.sampleIds.first}.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            child: Column(
              children: [
                if (isLong)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        onPressed: () => context.push('/capture/camera', extra: true),
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: const Text('Add another page'),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        onPressed: () {
                          ref.read(captureSessionProvider.notifier).state =
                              session.copyWith(sampleIds: []);
                          context.pop();
                        },
                        child: Text(isLong ? 'Start over' : 'Retake'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => context.push('/capture/processing', extra: session),
                        child: Text(isLong ? 'Done — Process receipt' : 'Submit'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PageThumbnail extends StatelessWidget {
  const _PageThumbnail({
    required this.sampleId,
    required this.imagePath,
    required this.pageNumber,
    this.onRemove,
  });

  final String sampleId;
  final String? imagePath;
  final int pageNumber;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 160,
            height: double.infinity,
            child: ReceiptImage(
              imagePath ?? 'assets/receipts/receipt_$sampleId.png',
              fit: BoxFit.cover,
            ),
          ),
        ),
        Positioned(
          bottom: 6,
          left: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
            child: Text('Page $pageNumber', style: const TextStyle(color: Colors.white, fontSize: 10)),
          ),
        ),
        if (onRemove != null)
          Positioned(
            top: 6,
            right: 6,
            child: GestureDetector(
              onTap: onRemove,
              child: const CircleAvatar(
                radius: 12,
                backgroundColor: Colors.black87,
                child: Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}
