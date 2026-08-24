import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

const sampleReceipts = [
  ('mcdonalds', "McDonald's"),
  ('7eleven', '7-Eleven'),
  ('lotus', "Lotus's"),
  ('cafeamazon', 'Cafe Amazon'),
];

class CaptureScreen extends StatelessWidget {
  const CaptureScreen({super.key});

  Future<void> _pickFromPicker(BuildContext context, ImageSource source) async {
    // The prototype never reads real image bytes — picking (camera or
    // gallery) just advances the flow with a random pre-baked sample.
    try {
      await ImagePicker().pickImage(source: source);
    } catch (_) {
      // No camera/gallery available on this emulator/device — fine, the
      // prototype doesn't need the actual bytes.
    }
    if (!context.mounted) return;
    final sampleId = sampleReceipts[Random().nextInt(sampleReceipts.length)].$1;
    context.push('/capture/confirm', extra: sampleId);
  }

  Future<void> _chooseSample(BuildContext context) async {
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
      context.push('/capture/confirm', extra: chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Scan Receipt'),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(color: const Color(0xFF15151C)),
                Padding(
                  padding: const EdgeInsets.all(36),
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: CustomPaint(painter: _CornerMarkerPainter()),
                  ),
                ),
                const Positioned(
                  bottom: 24,
                  child: Text(
                    'Align the receipt within the frame',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _iconButton(
                      icon: Icons.photo_library_outlined,
                      label: 'Gallery',
                      onTap: () =>
                          _pickFromPicker(context, ImageSource.gallery),
                    ),
                    GestureDetector(
                      onTap: () => _pickFromPicker(context, ImageSource.camera),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: Container(
                          margin: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    _iconButton(
                      icon: Icons.receipt_outlined,
                      label: 'Sample',
                      onTap: () => _chooseSample(context),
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

  Widget _iconButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Column(
      children: [
        IconButton(
          onPressed: onTap,
          icon: Icon(icon, color: Colors.white, size: 28),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ],
    );
  }
}

class _CornerMarkerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 28.0;

    void corner(Offset origin, Offset dx, Offset dy) {
      canvas.drawLine(origin, origin + dx, paint);
      canvas.drawLine(origin, origin + dy, paint);
    }

    corner(const Offset(0, 0), const Offset(len, 0), const Offset(0, len));
    corner(Offset(size.width, 0), Offset(-len, 0), const Offset(0, len));
    corner(Offset(0, size.height), const Offset(len, 0), Offset(0, -len));
    corner(Offset(size.width, size.height), Offset(-len, 0), Offset(0, -len));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
