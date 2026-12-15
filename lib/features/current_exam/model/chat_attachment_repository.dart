import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';

class UploadedChatAttachment {
  const UploadedChatAttachment({
    required this.downloadUrl,
    required this.fileName,
    required this.sizeBytes,
    required this.mimeType,
  });

  final String downloadUrl;
  final String fileName;
  final int sizeBytes;
  final String mimeType;
}

abstract class ChatAttachmentRepository {
  Future<UploadedChatAttachment> uploadAttachment({
    required String examId,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  });
}

class FirebaseChatAttachmentRepository implements ChatAttachmentRepository {
  FirebaseChatAttachmentRepository(this._storage);
  final FirebaseStorage _storage;

  static String sanitizeFileName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'attachment.bin' : cleaned;
  }

  @override
  Future<UploadedChatAttachment> uploadAttachment({
    required String examId,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final safeName = sanitizeFileName(fileName);
    final safeMime = mimeType.trim().isEmpty ? 'application/octet-stream' : mimeType.trim();

    if (!examId.startsWith('mock-')) {
      try {
        _storage.setMaxUploadRetryTime(const Duration(seconds: 4));
        _storage.setMaxOperationRetryTime(const Duration(seconds: 4));
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final ref = _storage.ref('chat_attachments/$examId/${stamp}_$safeName');
        await ref
            .putData(bytes, SettableMetadata(contentType: safeMime))
            .timeout(const Duration(seconds: 6));
        final url = await ref.getDownloadURL().timeout(const Duration(seconds: 4));
        return UploadedChatAttachment(
          downloadUrl: url,
          fileName: safeName,
          sizeBytes: bytes.length,
          mimeType: safeMime,
        );
      } catch (_) {
        // Fall through to compact data URI fallback if Storage isn't provisioned yet.
      }
    }

    // Firestore document limit safety: cap inline fallback data URI at ~650 KB raw bytes.
    if (bytes.length > 650 * 1024) {
      throw StateError('Attachment exceeds inline fallback size limit; enable Firebase Storage.');
    }
    return UploadedChatAttachment(
      downloadUrl: 'data:$safeMime;base64,${base64Encode(bytes)}',
      fileName: safeName,
      sizeBytes: bytes.length,
      mimeType: safeMime,
    );
  }
}

class InMemoryChatAttachmentRepository implements ChatAttachmentRepository {
  @override
  Future<UploadedChatAttachment> uploadAttachment({
    required String examId,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final safeMime = mimeType.trim().isEmpty ? 'application/octet-stream' : mimeType.trim();
    return UploadedChatAttachment(
      downloadUrl: 'data:$safeMime;base64,${base64Encode(bytes)}',
      fileName: FirebaseChatAttachmentRepository.sanitizeFileName(fileName),
      sizeBytes: bytes.length,
      mimeType: safeMime,
    );
  }
}

final chatAttachmentRepositoryProvider = Provider<ChatAttachmentRepository>(
  (ref) => FirebaseChatAttachmentRepository(ref.watch(storageProvider)),
);
