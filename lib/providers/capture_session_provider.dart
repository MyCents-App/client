import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/receipt.dart';

/// Tracks the in-progress capture flow (mode + photos taken so far) across
/// the mode-choice, camera, and confirm screens.
class CaptureSession {
  CaptureSession({required this.mode, List<String>? sampleIds, List<String?>? imagePaths})
      : sampleIds = sampleIds ?? [],
        imagePaths = imagePaths ?? [];

  final ReceiptMode mode;
  final List<String> sampleIds;

  /// Real captured/picked photo path per page, parallel to [sampleIds]; a
  /// null entry means that page came from the "Sample" picker and should
  /// fall back to the bundled demo asset instead of a real file.
  final List<String?> imagePaths;

  CaptureSession copyWith({List<String>? sampleIds, List<String?>? imagePaths}) => CaptureSession(
        mode: mode,
        sampleIds: sampleIds ?? this.sampleIds,
        imagePaths: imagePaths ?? this.imagePaths,
      );
}

final captureSessionProvider = StateProvider<CaptureSession?>((ref) => null);
