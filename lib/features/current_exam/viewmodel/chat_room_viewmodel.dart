import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/sound_effect_service.dart';
import '../../auth/model/user_repository.dart';
import '../model/chat_attachment_repository.dart';
import '../model/current_exam_repository.dart';
import '../model/flyer_chat_mapper.dart';
import '../model/sprint2_models.dart';

const int kChatPageSize = 30;

final examMessagesStreamProvider =
    StreamProvider.autoDispose.family<List<ChatMessage>, String>((ref, examId) {
  return ref
      .watch(currentExamRepositoryProvider)
      .watchMessages(examId, limit: kChatPageSize);
});

class ChatRoomState {
  const ChatRoomState({
    this.isSending = false,
    this.isUploadingAttachment = false,
    this.isLoadingOlder = false,
    this.hasMoreOlder = true,
    this.olderMessages = const [],
    this.error,
  });

  final bool isSending;
  final bool isUploadingAttachment;
  final bool isLoadingOlder;
  final bool hasMoreOlder;
  final List<ChatMessage> olderMessages;
  final String? error;

  ChatRoomState copyWith({
    bool? isSending,
    bool? isUploadingAttachment,
    bool? isLoadingOlder,
    bool? hasMoreOlder,
    List<ChatMessage>? olderMessages,
    String? error,
    bool clearError = false,
  }) {
    return ChatRoomState(
      isSending: isSending ?? this.isSending,
      isUploadingAttachment: isUploadingAttachment ?? this.isUploadingAttachment,
      isLoadingOlder: isLoadingOlder ?? this.isLoadingOlder,
      hasMoreOlder: hasMoreOlder ?? this.hasMoreOlder,
      olderMessages: olderMessages ?? this.olderMessages,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class ChatRoomViewModel extends Notifier<ChatRoomState> {
  ChatRoomViewModel(this.examId);
  final String examId;

  @override
  ChatRoomState build() => const ChatRoomState();

  /// Merges paginated older messages with the live latest-30 stream chronologically.
  List<ChatMessage> mergeMessages(List<ChatMessage> latest) {
    if (state.olderMessages.isEmpty) return latest;
    final byId = <String, ChatMessage>{
      for (final m in state.olderMessages) m.id: m,
      for (final m in latest) m.id: m,
    };
    final merged = byId.values.toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    return merged;
  }

  Future<void> loadOlderMessages(List<ChatMessage> currentlyShown) async {
    if (state.isLoadingOlder || !state.hasMoreOlder || currentlyShown.isEmpty) {
      return;
    }
    state = state.copyWith(isLoadingOlder: true, clearError: true);
    try {
      final oldestTime = currentlyShown.first.sentAt;
      final fetched = await ref
          .read(currentExamRepositoryProvider)
          .fetchOlderMessages(
            examId: examId,
            beforeSentAt: oldestTime,
            limit: kChatPageSize,
          );
      if (!ref.mounted) return;
      final existingIds = {
        for (final m in state.olderMessages) m.id,
        for (final m in currentlyShown) m.id,
      };
      final additions = fetched.where((m) => existingIds.add(m.id)).toList();
      final nextOlder = [...additions, ...state.olderMessages]
        ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      state = state.copyWith(
        isLoadingOlder: false,
        hasMoreOlder: fetched.length >= kChatPageSize,
        olderMessages: nextOlder,
      );
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(isLoadingOlder: false);
      }
    }
  }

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
    state = state.copyWith(isSending: true, clearError: true);
    try {
      await ref.read(currentExamRepositoryProvider).sendMessage(
            examId: examId,
            senderId: senderId,
            senderName: senderName,
            senderPhotoUrl: senderPhotoUrl,
            text: text,
          );
      await _playSendCue();
      if (ref.mounted) state = state.copyWith(isSending: false, clearError: true);
      return true;
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          isSending: false,
          error: 'Could not send message. Check your connection.',
        );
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
    state = state.copyWith(isUploadingAttachment: true, clearError: true);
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
      await _playSendCue();
      if (ref.mounted) {
        state = state.copyWith(isUploadingAttachment: false, clearError: true);
      }
      return true;
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          isUploadingAttachment: false,
          error: 'Could not upload attachment. Check size or connection.',
        );
      }
      return false;
    }
  }

  Future<void> _playSendCue() async {
    final enabled = ref.read(soundEffectsEnabledProvider);
    await ref.read(soundEffectServiceProvider).play(SoundCue.chatSend, enabled: enabled);
  }
}

final chatRoomViewModelProvider =
    NotifierProvider.autoDispose.family<ChatRoomViewModel, ChatRoomState, String>(
  ChatRoomViewModel.new,
);
