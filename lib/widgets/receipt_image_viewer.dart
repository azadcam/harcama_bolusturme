import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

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
    final isRemote =
        imagePath.startsWith('http://') || imagePath.startsWith('https://');
    final file = isRemote ? null : File(imagePath);
    final localExists = file != null && file.existsSync();

    final appColors = context.appColors;

    return Dialog.fullscreen(
      child: Scaffold(
        backgroundColor: appColors.viewerBackground,
        appBar: AppBar(
          backgroundColor: appColors.viewerBackground,
          foregroundColor: appColors.viewerForeground,
          title: Text(title ?? 'Fiş Görseli'),
        ),
        body: Center(
          child: isRemote
              ? InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Image.network(
                    imagePath,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return CircularProgressIndicator(
                        color: appColors.viewerForeground,
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return const _MissingImageMessage();
                    },
                  ),
                )
              : localExists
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
    final appColors = context.appColors;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 64,
            color: appColors.viewerMuted,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Fiş fotoğrafı görüntülenemedi.',
            style: TextStyle(color: appColors.viewerForeground, fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
