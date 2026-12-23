import 'dart:io';

import 'package:material_ui/material_ui.dart';

class ReceiptImageViewer extends StatelessWidget {
  const ReceiptImageViewer({super.key, required this.imagePath, this.title});

  final String imagePath;
  final String? title;

  static Future<void> show(
    BuildContext context, {
    required String imagePath,
    String? title,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => ReceiptImageViewer(imagePath: imagePath, title: title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final file = File(imagePath);
    final exists = file.existsSync();

    return Dialog.fullscreen(
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(title ?? 'Fiş Görseli'),
        ),
        body: Center(
          child: exists
              ? InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Image.file(
                    file,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const _MissingImageMessage();
                    },
                  ),
                )
              : const _MissingImageMessage(),
        ),
      ),
    );
  }
}

class _MissingImageMessage extends StatelessWidget {
  const _MissingImageMessage();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, size: 64, color: Colors.white70),
          SizedBox(height: 12),
          Text(
            'Fiş fotoğrafı cihazda bulunamadı.',
            style: TextStyle(color: Colors.white, fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
