import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/model/user_repository.dart';
import '../model/chat_attachment_repository.dart';
import '../model/current_exam_repository.dart';
import '../model/flyer_chat_mapper.dart';
import '../model/sprint2_models.dart';

final examMessagesStreamProvider =
    StreamProvider.autoDispose.family<List<ChatMessage>, String>((ref, examId) {
  return ref.watch(currentExamRepositoryProvider).watchMessages(examId);
});

class ChatRoomState {
  const ChatRoomState({
    this.isSending = false,
    this.isUploadingAttachment = false,
    this.error,
  });

  final bool isSending;
  final bool isUploadingAttachment;
  final String? error;
}

class ChatRoomViewModel extends Notifier<ChatRoomState> {
  ChatRoomViewModel(this.examId);
  final String examId;

  @override
  ChatRoomState build() => const ChatRoomState();

  (String senderId, String senderName, String? senderPhotoUrl) _resolveSender() {
    final user = ref.read(currentUserProvider);
    final senderId = user?.uid ?? 'local-invigilator';
    final senderName = (user != null && user.displayName.trim().isNotEmpty)
        ? user.displayName.trim()
        : 'Invigilator';
    final rawPhoto = user?.photoUrl?.trim();
    final senderPhotoUrl =
        (rawPhoto != null && rawPhoto.isNotEmpty && rawPhoto.length <= 120000) ? rawPhoto : null;
    return (senderId, senderName, senderPhotoUrl);
  }

  Future<bool> sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || state.isSending) return false;

    final (senderId, senderName, senderPhotoUrl) = _resolveSender();
    state = ChatRoomState(
      isSending: true,
      isUploadingAttachment: state.isUploadingAttachment,
    );
    try {
      await ref.read(currentExamRepositoryProvider).sendMessage(
            examId: examId,
            senderId: senderId,
            senderName: senderName,
            senderPhotoUrl: senderPhotoUrl,
            text: text,
          );
      if (ref.mounted) state = const ChatRoomState();
      return true;
    } catch (_) {
      if (ref.mounted) {
        state = const ChatRoomState(error: 'Could not send message. Check your connection.');
      }
      return false;
    }
  }

  Future<bool> sendAttachment({
    required ExamChatMessageKind kind,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    double? width,
    double? height,
  }) async {
    if (bytes.isEmpty || state.isUploadingAttachment) return false;

    final (senderId, senderName, senderPhotoUrl) = _resolveSender();
    state = ChatRoomState(isSending: state.isSending, isUploadingAttachment: true);
    try {
      final uploaded = await ref.read(chatAttachmentRepositoryProvider).uploadAttachment(
            examId: examId,
            fileName: fileName,
            bytes: bytes,
            mimeType: mimeType,
          );
      await ref.read(currentExamRepositoryProvider).sendMessage(
            examId: examId,
            senderId: senderId,
            senderName: senderName,
            senderPhotoUrl: senderPhotoUrl,
            text: '',
            kind: kind,
            attachmentUrl: uploaded.downloadUrl,
            fileName: uploaded.fileName,
            fileSize: uploaded.sizeBytes,
            mimeType: uploaded.mimeType,
            width: width,
            height: height,
          );
      if (ref.mounted) state = const ChatRoomState();
      return true;
    } catch (_) {
      if (ref.mounted) {
        state = const ChatRoomState(
          error: 'Could not upload attachment. Check size or connection.',
        );
      }
      return false;
    }
  }
}

final chatRoomViewModelProvider =
    NotifierProvider.autoDispose.family<ChatRoomViewModel, ChatRoomState, String>(
  ChatRoomViewModel.new,
);
