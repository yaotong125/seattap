import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PickedImportFile {
  const PickedImportFile({
    required this.name,
    required this.bytes,
  });

  final String name;
  final Uint8List bytes;
}

abstract class ExamImportFilePicker {
  /// Opens the platform file chooser. Returns `null` when the user cancels.
  /// Throws if reading the chosen file fails.
  Future<PickedImportFile?> pickFile();
}

class DeviceExamImportFilePicker implements ExamImportFilePicker {
  const DeviceExamImportFilePicker();

  @override
  Future<PickedImportFile?> pickFile() async {
    const typeGroup = XTypeGroup(
      label: 'Exam Schedules',
      extensions: ['csv', 'xlsx', 'pdf'],
      mimeTypes: [
        'text/csv',
        'text/comma-separated-values',
        'application/csv',
        'text/x-csv',
        'application/x-csv',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/pdf',
      ],
    );
    final file = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw StateError('The selected file is empty.');
    }
    final resolvedName = normalizePickedFileName(
      rawName: file.name,
      mimeType: file.mimeType,
      bytes: bytes,
    );
    return PickedImportFile(name: resolvedName, bytes: bytes);
  }

  /// Restores `.csv`, `.xlsx`, or `.pdf` extensions when Android's
  /// `FileSelector` temp-cache copy rewrites the extension based on provider
  /// MIME metadata (e.g. `schedule.txt` or `schedule.bin` for a CSV/XLSX/PDF),
  /// while never altering explicit `.json` files.
  static String normalizePickedFileName({
    required String rawName,
    required String? mimeType,
    required Uint8List bytes,
  }) {
    final trimmed = rawName.trim().isEmpty ? 'schedule' : rawName.trim();
    final dot = trimmed.lastIndexOf('.');
    final currentExt = (dot > 0 && dot + 1 < trimmed.length)
        ? trimmed.substring(dot + 1).toLowerCase()
        : '';
    if (currentExt == 'csv' ||
        currentExt == 'xlsx' ||
        currentExt == 'pdf' ||
        currentExt == 'json') {
      return trimmed;
    }

    final baseName = dot > 0 ? trimmed.substring(0, dot) : trimmed;
    final mime = (mimeType ?? '').trim().toLowerCase();

    String? inferredExt;
    if (mime == 'application/pdf' || _startsWithPdfHeader(bytes)) {
      inferredExt = 'pdf';
    } else if (mime ==
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ||
        _startsWithZipHeader(bytes)) {
      inferredExt = 'xlsx';
    } else if (mime.contains('csv') || mime == 'text/comma-separated-values') {
      inferredExt = 'csv';
    }

    return inferredExt != null ? '$baseName.$inferredExt' : trimmed;
  }

  static bool _startsWithPdfHeader(Uint8List bytes) =>
      bytes.length >= 5 &&
      bytes[0] == 0x25 && // %
      bytes[1] == 0x50 && // P
      bytes[2] == 0x44 && // D
      bytes[3] == 0x46 && // F
      bytes[4] == 0x2D; // -

  static bool _startsWithZipHeader(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 && // P
      bytes[1] == 0x4B && // K
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;
}

final examImportFilePickerProvider = Provider<ExamImportFilePicker>(
  (_) => const DeviceExamImportFilePicker(),
);
