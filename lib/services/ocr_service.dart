import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'receipt_parser.dart';

class OcrException implements Exception {
  const OcrException(this.message);

  final String message;

  @override
  String toString() => message;
}

class OcrScanResult {
  const OcrScanResult({required this.imagePath, required this.parsedReceipt});

  final String imagePath;
  final ParsedReceipt parsedReceipt;
}

class OcrService {
  OcrService({ImagePicker? imagePicker, this._textExtractor})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;
  final Future<String> Function(String imagePath)? _textExtractor;

  Future<OcrScanResult?> scanReceipt(ImageSource source) async {
    try {
      final pickedFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
      );
      if (pickedFile == null) {
        return null;
      }

      final rawText = await _extractText(pickedFile.path);
      final parsed = ReceiptParser.parse(rawText);
      return OcrScanResult(imagePath: pickedFile.path, parsedReceipt: parsed);
    } on PlatformException catch (e) {
      throw OcrException(_mapPlatformError(e));
    } on OcrException {
      rethrow;
    } catch (_) {
      throw const OcrException(
        'Fiş taranırken beklenmeyen bir hata oluştu. Lütfen tekrar deneyin veya bilgileri elle girin.',
      );
    }
  }

  Future<String> _extractText(String imagePath) async {
    final extractor = _textExtractor;
    if (extractor != null) {
      return extractor(imagePath);
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final recognized = await recognizer.processImage(inputImage);
      return recognized.text;
    } finally {
      await recognizer.close();
    }
  }

  String _mapPlatformError(PlatformException exception) {
    final code = exception.code.toLowerCase();
    if (code.contains('camera_access_denied')) {
      return 'Kamera izni verilmedi. Ayarlardan kamera erişimini açın.';
    }
    if (code.contains('photo_access_denied')) {
      return 'Galeri izni verilmedi. Ayarlardan fotoğraf erişimini açın.';
    }
    if (code.contains('no_available_camera')) {
      return 'Bu cihazda kullanılabilir kamera bulunamadı.';
    }
    return 'Görüntü alınırken bir sorun oluştu. Lütfen tekrar deneyin.';
  }
}
