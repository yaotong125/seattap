import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:material_ui/material_ui.dart';

enum ExamChatMessageKind {
  text,
  image,
  file;

  static ExamChatMessageKind fromRaw(Object? raw) => switch (raw) {
        'image' => ExamChatMessageKind.image,
        'file' => ExamChatMessageKind.file,
        _ => ExamChatMessageKind.text,
      };
}

/// Rich invigilator chat message payload supporting text, image, and file attachments.
class RichExamChatMessage {
  const RichExamChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.sentAt,
    this.senderPhotoUrl,
    this.kind = ExamChatMessageKind.text,
    this.text = '',
    this.attachmentUrl,
    this.fileName,
    this.fileSize,
    this.mimeType,
    this.width,
    this.height,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String? senderPhotoUrl;
  final DateTime sentAt;
  final ExamChatMessageKind kind;
  final String text;
  final String? attachmentUrl;
  final String? fileName;
  final int? fileSize;
  final String? mimeType;
  final double? width;
  final double? height;

  factory RichExamChatMessage.fromFirestoreMap(
    String id,
    Map<String, dynamic> data, {
    DateTime? fallbackTime,
  }) {
    final rawKind = ExamChatMessageKind.fromRaw(data['type']);
    final url = (data['attachmentUrl'] as String?)?.trim();
    final name = (data['fileName'] as String?)?.trim();
    final photo = (data['senderPhotoUrl'] as String?)?.trim();
    return RichExamChatMessage(
      id: id,
      senderId: ((data['senderId'] as String?) ?? '').trim(),
      senderName: ((data['senderName'] as String?) ?? 'Invigilator').trim(),
      senderPhotoUrl: (photo == null || photo.isEmpty) ? null : photo,
      sentAt: fallbackTime ?? DateTime.now(),
      kind: rawKind,
      text: ((data['text'] as String?) ?? '').trim(),
      attachmentUrl: (url == null || url.isEmpty) ? null : url,
      fileName: (name == null || name.isEmpty) ? null : name,
      fileSize: (data['fileSize'] as num?)?.toInt(),
      mimeType: (data['mimeType'] as String?)?.trim(),
      width: (data['width'] as num?)?.toDouble(),
      height: (data['height'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toFirestoreFields() => {
        'senderId': senderId,
        'senderName': senderName,
        if (senderPhotoUrl != null && senderPhotoUrl!.isNotEmpty)
          'senderPhotoUrl': senderPhotoUrl,
        'type': kind.name,
        'text': text,
        if (attachmentUrl != null) 'attachmentUrl': attachmentUrl,
        if (fileName != null) 'fileName': fileName,
        if (fileSize != null) 'fileSize': fileSize,
        if (mimeType != null) 'mimeType': mimeType,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };
}

/// Converts SeatTap domain chat entities into Flyer Chat SDK v2 (`flutter_chat_core`)
/// models ([TextMessage], [ImageMessage], [FileMessage], and [User]).
abstract final class FlyerChatMapper {
  static Message toFlyerMessage(RichExamChatMessage msg) {
    final ts = msg.sentAt.toUtc();
    final meta = <String, dynamic>{
      'senderName': msg.senderName,
      if (msg.senderPhotoUrl != null && msg.senderPhotoUrl!.isNotEmpty)
        'senderPhotoUrl': msg.senderPhotoUrl,
      if (msg.fileName != null && msg.fileName!.isNotEmpty) 'fileName': msg.fileName,
      if (msg.mimeType != null && msg.mimeType!.isNotEmpty) 'mimeType': msg.mimeType,
    };

    switch (msg.kind) {
      case ExamChatMessageKind.image:
        final source = msg.attachmentUrl ?? '';
        if (source.isNotEmpty) {
          return Message.image(
            id: msg.id,
            authorId: msg.senderId,
            createdAt: ts,
            sentAt: ts,
            source: source,
            text: msg.text.isEmpty ? null : msg.text,
            size: msg.fileSize,
            width: msg.width,
            height: msg.height,
            metadata: meta,
          );
        }
        return Message.text(
          id: msg.id,
          authorId: msg.senderId,
          createdAt: ts,
          sentAt: ts,
          text: msg.text.isEmpty ? '[Image]' : msg.text,
          metadata: meta,
        );

      case ExamChatMessageKind.file:
        final source = msg.attachmentUrl ?? '';
        if (source.isNotEmpty) {
          return Message.file(
            id: msg.id,
            authorId: msg.senderId,
            createdAt: ts,
            sentAt: ts,
            source: source,
            name: msg.fileName ?? 'Attachment',
            size: msg.fileSize,
            mimeType: msg.mimeType,
            metadata: meta,
          );
        }
        return Message.text(
          id: msg.id,
          authorId: msg.senderId,
          createdAt: ts,
          sentAt: ts,
          text: msg.text.isEmpty ? (msg.fileName ?? '[File]') : msg.text,
          metadata: meta,
        );

      case ExamChatMessageKind.text:
        return Message.text(
          id: msg.id,
          authorId: msg.senderId,
          createdAt: ts,
          sentAt: ts,
          text: msg.text,
          metadata: meta,
        );
    }
  }

  static User toFlyerUser({
    required String userId,
    required String displayName,
    String? photoUrl,
  }) {
    return User(
      id: userId,
      name: displayName.trim().isEmpty ? 'Invigilator' : displayName.trim(),
      imageSource: (photoUrl == null || photoUrl.trim().isEmpty) ? null : photoUrl.trim(),
    );
  }

  /// Resolves inline `data:image/...;base64,...` sources into a [MemoryImage]
  /// so `FlyerChatImageMessage` works seamlessly in offline demo mode and widget tests,
  /// while returning `null` for `https://` URLs so `cross_cache` handles network caching.
  static ImageProvider? resolveCustomImageProvider(String source) {
    if (!source.startsWith('data:image/')) return null;
    final commaIdx = source.indexOf(',');
    if (commaIdx == -1 || commaIdx + 1 >= source.length) return null;
    try {
      final Uint8List bytes = base64Decode(source.substring(commaIdx + 1));
      return MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }
}
