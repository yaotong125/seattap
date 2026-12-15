import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DownloadOutcome {
  const DownloadOutcome({
    required this.saved,
    required this.fileName,
    this.contentUri,
    this.displayLocation,
    this.error,
  });

  final bool saved;
  final String fileName;
  final String? contentUri;
  final String? displayLocation;
  final String? error;
}

/// Downloads chat images and file attachments directly to device storage
/// (`Pictures/SeatTap` for images, `Downloads/SeatTap` for documents).
abstract class ChatDownloadService {
  Future<DownloadOutcome> saveImage({
    required String source,
    required String fileName,
    String? mimeType,
  });

  Future<DownloadOutcome> saveFile({
    required String source,
    required String fileName,
    String? mimeType,
  });

  Future<bool> openSavedUri(String contentUri, {String? mimeType});
}

class DeviceChatDownloadService implements ChatDownloadService {
  const DeviceChatDownloadService();

  static const _channel = MethodChannel('com.utm.seattap/media_downloader');

  /// Extracts raw bytes from either an inline `data:...;base64,...` URI or an `https://` URL.
  static Future<Uint8List> resolveBytes(String source) async {
    final trimmed = source.trim();
    if (trimmed.isEmpty) {
      throw StateError('Attachment source is empty.');
    }
    if (trimmed.startsWith('data:')) {
      final commaIdx = trimmed.indexOf(',');
      if (commaIdx == -1 || commaIdx + 1 >= trimmed.length) {
        throw const FormatException('Malformed inline attachment data URI.');
      }
      return base64Decode(trimmed.substring(commaIdx + 1));
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw FormatException('Unsupported download URL: $trimmed');
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Download failed (HTTP ${response.statusCode})', uri: uri);
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.isEmpty) {
        throw StateError('Downloaded file was empty.');
      }
      return bytes;
    } finally {
      client.close(force: true);
    }
  }

  static String inferFileName({
    required String rawName,
    required String source,
    required bool isImage,
    String? mimeType,
  }) {
    final cleaned = rawName.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isNotEmpty && cleaned.contains('.')) return cleaned;

    final ext = _extensionForMime(mimeType) ?? _extensionFromSource(source) ?? (isImage ? 'jpg' : 'bin');
    final stem = cleaned.isNotEmpty
        ? cleaned
        : '${isImage ? 'seattap_image' : 'seattap_file'}_${DateTime.now().millisecondsSinceEpoch}';
    return '$stem.$ext';
  }

  static String? _extensionForMime(String? mime) {
    final norm = mime?.trim().toLowerCase() ?? '';
    return switch (norm) {
      'image/jpeg' || 'image/jpg' => 'jpg',
      'image/png' => 'png',
      'image/gif' => 'gif',
      'image/webp' => 'webp',
      'image/heic' => 'heic',
      'application/pdf' => 'pdf',
      'text/plain' => 'txt',
      'text/csv' => 'csv',
      'application/msword' => 'doc',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document' => 'docx',
      'application/vnd.ms-excel' => 'xls',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' => 'xlsx',
      _ => null,
    };
  }

  static String? _extensionFromSource(String source) {
    if (source.startsWith('data:')) {
      final semi = source.indexOf(';');
      if (semi > 5) {
        return _extensionForMime(source.substring(5, semi));
      }
      return null;
    }
    final uri = Uri.tryParse(source);
    final last = uri?.pathSegments.isNotEmpty == true ? uri!.pathSegments.last : '';
    final dot = last.lastIndexOf('.');
    if (dot > 0 && dot + 1 < last.length) {
      final ext = last.substring(dot + 1).toLowerCase();
      if (RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext)) return ext;
    }
    return null;
  }

  @override
  Future<DownloadOutcome> saveImage({
    required String source,
    required String fileName,
    String? mimeType,
  }) =>
      _save(source: source, fileName: fileName, mimeType: mimeType ?? 'image/jpeg', isImage: true);

  @override
  Future<DownloadOutcome> saveFile({
    required String source,
    required String fileName,
    String? mimeType,
  }) =>
      _save(
        source: source,
        fileName: fileName,
        mimeType: mimeType ?? 'application/octet-stream',
        isImage: false,
      );

  Future<DownloadOutcome> _save({
    required String source,
    required String fileName,
    required String mimeType,
    required bool isImage,
  }) async {
    final resolvedName = inferFileName(
      rawName: fileName,
      source: source,
      isImage: isImage,
      mimeType: mimeType,
    );
    try {
      final bytes = await resolveBytes(source);
      final response = await _channel.invokeMapMethod<String, dynamic>('saveMedia', {
        'bytes': bytes,
        'fileName': resolvedName,
        'mimeType': mimeType,
        'isImage': isImage,
      });

      if (response == null || response['saved'] != true) {
        return DownloadOutcome(
          saved: false,
          fileName: resolvedName,
          error: (response?['error'] as String?) ?? 'Could not save $resolvedName.',
        );
      }

      return DownloadOutcome(
        saved: true,
        fileName: (response['fileName'] as String?) ?? resolvedName,
        contentUri: response['uri'] as String?,
        displayLocation: (response['displayLocation'] as String?) ??
            (isImage ? 'Pictures/SeatTap' : 'Downloads/SeatTap'),
      );
    } catch (e) {
      return DownloadOutcome(
        saved: false,
        fileName: resolvedName,
        error: 'Could not download $resolvedName.',
      );
    }
  }

  @override
  Future<bool> openSavedUri(String contentUri, {String? mimeType}) async {
    try {
      final opened = await _channel.invokeMethod<bool>('openContentUri', {
        'uri': contentUri,
        'mimeType': mimeType ?? '*/*',
      });
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }
}

final chatDownloadServiceProvider = Provider<ChatDownloadService>(
  (_) => const DeviceChatDownloadService(),
);
