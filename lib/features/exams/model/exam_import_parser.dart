import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';

import 'exam_ai_inference_service.dart';
import 'exam_import_validator.dart';
import 'pdf_ocr_service.dart';

export 'exam_import_validator.dart' show ImportedExamRecord, ExamImportDataValidator;

sealed class ExamImportParseResult {
  const ExamImportParseResult();
}

class ExamImportUnsupportedFormat extends ExamImportParseResult {
  const ExamImportUnsupportedFormat(this.message);
  final String message;
}

class ExamImportValidationFailed extends ExamImportParseResult {
  const ExamImportValidationFailed(this.message);
  final String message;
}

class ExamImportSuccess extends ExamImportParseResult {
  const ExamImportSuccess({
    required this.fileName,
    required this.formatLabel,
    required this.exams,
  });

  final String fileName;
  final String formatLabel;
  final List<ImportedExamRecord> exams;
}

/// Multi-format AI exam schedule import pipeline:
/// - Accepts CSV, Excel (`.xlsx`), and PDF (rejects JSON).
/// - Sends CSV, XLSX, and digital PDFs directly to Gemini (`firebase_ai`).
/// - Renders and OCRs scanned PDFs locally before sending text to Gemini.
/// - Validates and normalizes all extracted rows with [ExamImportDataValidator].
abstract final class ExamImportParser {
  static const supportedExtensions = {'csv', 'xlsx', 'pdf'};

  static String? extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot + 1 >= fileName.length) return null;
    return fileName.substring(dot + 1).trim().toLowerCase();
  }

  static Future<ExamImportParseResult> parseFile({
    required String fileName,
    required Uint8List bytes,
    required PdfDocumentProcessor pdfProcessor,
    required ExamScheduleAiService aiService,
    void Function(String status)? onProgress,
  }) async {
    final ext = extensionOf(fileName);
    if (ext == 'json') {
      return const ExamImportUnsupportedFormat(
        'JSON format is not supported. Please upload a CSV, Excel (.xlsx), or PDF file.',
      );
    }
    if (ext == null || !supportedExtensions.contains(ext)) {
      return const ExamImportUnsupportedFormat(
        'Unsupported file format. Please upload a CSV, Excel (.xlsx), or PDF file.',
      );
    }
    if (bytes.length > FirebaseAiExamScheduleService.maxInlinePdfBytes) {
      return const ExamImportValidationFailed(
        'File exceeds the 20 MB limit. Please upload a smaller schedule file.',
      );
    }

    try {
      final ExamScheduleInput aiInput;
      final String formatLabel;

      switch (ext) {
        case 'csv':
          onProgress?.call('Preparing CSV schedule…');
          final text = utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
          final List<List<dynamic>> rows;
          try {
            rows = csv.decode(text);
          } catch (e) {
            return ExamImportValidationFailed(
              'Could not decode CSV file $fileName: $e',
            );
          }
          final hasContent = rows.any(
            (r) => r.any((cell) => cell != null && cell.toString().trim().isNotEmpty),
          );
          if (rows.isEmpty || !hasContent) {
            return const ExamImportValidationFailed('The selected CSV file is empty.');
          }
          formatLabel = 'CSV';
          aiInput = DirectCsvScheduleInput(
            fileName: fileName,
            csvBytes: bytes,
            csvText: text,
            rowCount: rows.length,
          );

        case 'xlsx':
          onProgress?.call('Preparing Excel workbook…');
          final String summary;
          try {
            final workbook = Excel.decodeBytes(bytes);
            summary = _summarizeWorkbook(workbook);
          } catch (_) {
            return ExamImportValidationFailed(
              'Could not read Excel (.xlsx) file $fileName. Ensure it is a valid .xlsx workbook (not legacy .xls).',
            );
          }
          if (summary.isEmpty) {
            return const ExamImportValidationFailed(
              'No readable worksheet data was found in this Excel (.xlsx) file.',
            );
          }
          formatLabel = 'Excel (.xlsx)';
          aiInput = DirectXlsxScheduleInput(
            fileName: fileName,
            xlsxBytes: bytes,
            sheetsSummary: summary,
          );

        case 'pdf':
          onProgress?.call('Inspecting PDF…');
          final inspection = await pdfProcessor.inspectPdf(bytes);
          if (!inspection.isScannedPdf) {
            // Digital PDF goes straight to the model without rendering or OCR.
            formatLabel = 'PDF';
            aiInput = DirectDigitalPdfScheduleInput(
              fileName: fileName,
              pdfBytes: bytes,
            );
          } else {
            // Scanned PDF needs rendering + local OCR before model extraction.
            onProgress?.call('Running OCR on scanned PDF…');
            final ocrText = await pdfProcessor.renderAndRecognizeText(bytes);
            if (ocrText.trim().isEmpty) {
              return const ExamImportValidationFailed(
                'No readable text could be recognized from this scanned PDF.',
              );
            }
            formatLabel = 'PDF (Scanned OCR)';
            aiInput = ScannedPdfOcrScheduleInput(
              fileName: fileName,
              ocrText: ocrText,
            );
          }

        default:
          return const ExamImportUnsupportedFormat(
            'Unsupported file format. Please upload a CSV, Excel (.xlsx), or PDF file.',
          );
      }

      onProgress?.call('Extracting exam schedule with AI…');
      final rawItems = aiService is ExamScheduleProgressAiService
          ? await aiService.extractRawSchedulesWithProgress(
              aiInput,
              onProgress: onProgress,
            )
          : await aiService.extractRawSchedules(aiInput);
      onProgress?.call('Validating extracted exams…');
      final validated = ExamImportDataValidator.validateRecords(rawItems);

      if (validated.isEmpty) {
        return ExamImportValidationFailed(
          'No valid exam records could be extracted from $fileName. Check that dates, times, course codes, and venues are clear.',
        );
      }

      return ExamImportSuccess(
        fileName: fileName,
        formatLabel: formatLabel,
        exams: validated,
      );
    } on FormatException catch (e) {
      return ExamImportValidationFailed('Could not read $fileName: ${e.message}');
    } on TimeoutException {
      return ExamImportValidationFailed(
        'AI schedule extraction timed out for $fileName. Check your connection or split large multi-page files and try again.',
      );
    } on ServiceApiNotEnabled catch (e) {
      return ExamImportValidationFailed(
        'Firebase AI Logic is not enabled for this project yet. ${e.message}',
      );
    } on InvalidApiKey {
      return const ExamImportValidationFailed(
        'Firebase API key rejected the AI request. Check Google Cloud API key restrictions for Firebase AI Logic.',
      );
    } on UnsupportedUserLocation {
      return const ExamImportValidationFailed(
        'Gemini API is unavailable in your current network region. Disable any restricted VPN/proxy and try again.',
      );
    } on QuotaExceeded catch (e) {
      final lower = e.message.toLowerCase();
      if (lower.contains('per day') || lower.contains('free_tier')) {
        return const ExamImportValidationFailed(
          'Gemini free-tier daily quota is exhausted across available models for this Firebase project. Link Blaze billing or wait for the daily quota reset.',
        );
      }
      return const ExamImportValidationFailed(
        'Gemini API rate limit reached across available models. Please wait a minute and try again.',
      );
    } on ServerException catch (e) {
      final lower = e.message.toLowerCase();
      if (lower.contains('overloaded') || lower.contains('503')) {
        return const ExamImportValidationFailed(
          'Gemini AI is temporarily overloaded. Please wait a moment and try again.',
        );
      }
      return ExamImportValidationFailed(
        'AI extraction failed for $fileName: ${e.message}',
      );
    } on FirebaseAIException catch (e) {
      final lower = e.message.toLowerCase();
      if (lower.contains('overloaded') || lower.contains('503')) {
        return const ExamImportValidationFailed(
          'Gemini AI is temporarily overloaded. Please wait a moment and try again.',
        );
      }
      return ExamImportValidationFailed(
        'AI extraction failed for $fileName: ${e.message}',
      );
    } on FirebaseAISdkException catch (e) {
      return ExamImportValidationFailed(
        'Unexpected AI response format for $fileName: ${e.message}',
      );
    } on FirebaseException catch (e) {
      return ExamImportValidationFailed(
        'Firebase service error (${e.code}): ${e.message ?? 'Please check your connection and try again.'}',
      );
    } on HandshakeException {
      return const ExamImportValidationFailed(
        'Secure TLS connection to Gemini AI failed. Check your Wi-Fi/campus firewall or network date/time settings.',
      );
    } on SocketException {
      return const ExamImportValidationFailed(
        'Network connection to Gemini AI failed or dropped. Check your internet connection and try again.',
      );
    } catch (e) {
      final typeName = e.runtimeType.toString();
      final detail = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (typeName == 'ClientException' || detail.contains('Connection closed')) {
        return const ExamImportValidationFailed(
          'Connection to Gemini AI was interrupted before completion. Keep SeatTap in the foreground on a stable connection and try again.',
        );
      }
      final shortDetail = detail.length > 180 ? '${detail.substring(0, 180)}...' : detail;
      return ExamImportValidationFailed(
        'Could not process $fileName ($typeName): $shortDetail',
      );
    }
  }

  static String _summarizeWorkbook(Excel workbook) {
    final buf = StringBuffer();
    for (final entry in workbook.tables.entries) {
      final sheet = entry.value;
      if (sheet.rows.isEmpty) continue;
      final sheetBuf = StringBuffer();
      for (final row in sheet.rows) {
        final cells = row.map(_cellToString).toList();
        if (cells.any((c) => c.isNotEmpty)) {
          sheetBuf.writeln(cells.join(' | '));
        }
      }
      if (sheetBuf.isNotEmpty) {
        buf.writeln('=== SHEET: ${entry.key} ===');
        buf.write(sheetBuf);
      }
    }
    return buf.toString().trim();
  }

  static String _cellToString(Data? cell) {
    final value = cell?.value;
    if (value == null) return '';
    return switch (value) {
      TextCellValue(:final value) => value.toString().trim(),
      IntCellValue(:final value) => value.toString(),
      DoubleCellValue(:final value) => value.toString(),
      BoolCellValue(:final value) => value.toString(),
      DateCellValue() =>
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}',
      TimeCellValue() =>
        '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
      DateTimeCellValue() =>
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')} '
            '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
      FormulaCellValue(:final formula) => formula.trim(),
    };
  }
}
