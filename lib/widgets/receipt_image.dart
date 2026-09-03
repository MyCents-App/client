import 'dart:io';

import 'package:flutter/material.dart';

/// Renders a receipt page from either a bundled demo asset
/// (`assets/receipts/...`) or a real captured/picked photo file path,
/// picking the right `Image` constructor based on the path shape.
class ReceiptImage extends StatelessWidget {
  const ReceiptImage(this.path, {super.key, this.fit = BoxFit.contain});

  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (path.startsWith('assets/')) {
      return Image.asset(path, fit: fit);
    }
    return Image.file(File(path), fit: fit);
  }
}
