import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';

/// Result of inspecting a PDF to decide whether it is digital or scanned.
class PdfInspectionResult {
  const PdfInspectionResult({
    required this.isScannedPdf,
    required this.embeddedText,
    required this.pageCount,
  });

  /// True when the PDF contains little/no embedded text and requires rendering + OCR.
  final bool isScannedPdf;
  final String embeddedText;
  final int pageCount;
}

/// Handles PDF inspection (digital vs scanned) and local OCR via PDF renderer
/// (`pdfrx`) + on-device text recognition (`google_mlkit_text_recognition`).
abstract class PdfDocumentProcessor {
  Future<PdfInspectionResult> inspectPdf(Uint8List pdfBytes);
  Future<String> renderAndRecognizeText(Uint8List pdfBytes);
}

class PdfrxMlKitDocumentProcessor implements PdfDocumentProcessor {
  const PdfrxMlKitDocumentProcessor();

  /// Minimum alphanumeric characters across the PDF to classify it as digital.
  static const int minDigitalTextChars = 40;
  static const int maxOcrPages = 20;

  Future<void> _ensureInitialized() => pdfrxFlutterInitialize();

  @override
  Future<PdfInspectionResult> inspectPdf(Uint8List pdfBytes) async {
    await _ensureInitialized();
    final doc = await PdfDocument.openData(pdfBytes);
    try {
      final pageCount = doc.pages.length;
      final buffer = StringBuffer();
      var alphaNumCount = 0;

      for (final page in doc.pages) {
        final rawText = await page.loadText();
        final text = rawText?.fullText ?? '';
        if (text.isNotEmpty) {
          if (buffer.isNotEmpty) buffer.writeln();
          buffer.write(text);
          alphaNumCount += RegExp(r'[A-Za-z0-9]').allMatches(text).length;
          if (alphaNumCount >= minDigitalTextChars) {
            break;
          }
        }
      }

      return PdfInspectionResult(
        isScannedPdf: alphaNumCount < minDigitalTextChars,
        embeddedText: buffer.toString().trim(),
        pageCount: pageCount,
      );
    } finally {
      await doc.dispose();
    }
  }

  @override
  Future<String> renderAndRecognizeText(Uint8List pdfBytes) async {
    await _ensureInitialized();
    final doc = await PdfDocument.openData(pdfBytes);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final combined = StringBuffer();
    try {
      final count = doc.pages.length < maxOcrPages ? doc.pages.length : maxOcrPages;
      for (var i = 0; i < count; i++) {
        final page = doc.pages[i];
        final targetWidth = (page.width * 2).round().clamp(1, 2400);
        final targetHeight = (page.height * 2).round().clamp(1, 3400);
        final rendered = await page.render(
          width: targetWidth,
          height: targetHeight,
          backgroundColor: 0xFFFFFFFF,
        );
        if (rendered == null) continue;

        ui.Image? uiImage;
        File? tempFile;
        try {
          uiImage = await rendered.createImage();
          final pngData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
          if (pngData == null) continue;

          final tempDir = Pdfrx.cacheDirectoryPath ?? Directory.systemTemp.path;
          tempFile = File(
            '$tempDir${Platform.pathSeparator}'
            'seattap_ocr_${DateTime.now().microsecondsSinceEpoch}_p$i.png',
          );
          await tempFile.writeAsBytes(pngData.buffer.asUint8List(), flush: true);

          final inputImage = InputImage.fromFilePath(tempFile.path);
          final recognized = await recognizer.processImage(inputImage);
          final text = recognized.text.trim();
          if (text.isNotEmpty) {
            if (combined.isNotEmpty) combined.writeln();
            combined.write('--- PAGE ${i + 1} ---\n$text');
          }
        } finally {
          uiImage?.dispose();
          rendered.dispose();
          if (tempFile != null && await tempFile.exists()) {
            await tempFile.delete();
          }
        }
      }
      return combined.toString().trim();
    } finally {
      await recognizer.close();
      await doc.dispose();
    }
  }
}

final pdfDocumentProcessorProvider = Provider<PdfDocumentProcessor>(
  (_) => const PdfrxMlKitDocumentProcessor(),
);
