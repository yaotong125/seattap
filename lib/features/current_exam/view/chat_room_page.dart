import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart' hide ChatMessage;
import 'package:flutter_chat_ui/flutter_chat_ui.dart' as flyer show ChatMessage;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flyer_chat_image_message/flyer_chat_image_message.dart';
import 'package:flyer_chat_text_message/flyer_chat_text_message.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/active_view_tracker.dart';
import '../../../core/services/chat_download_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../../auth/model/user_repository.dart';
import '../model/flyer_chat_mapper.dart';
import '../model/sprint2_models.dart';
import '../viewmodel/chat_room_viewmodel.dart';
import 'widgets/chat_media_viewer.dart';

/// Exam hall group chat with grouped sender avatars, day dividers,
/// zoomable image viewer, and downloadable file attachments.
class ChatRoomPage extends ConsumerStatefulWidget {
  const ChatRoomPage({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends ConsumerState<ChatRoomPage> {
  InMemoryChatController? _chatController;
  final Map<String, String> _senderNamesById = {};
  final Map<String, String?> _senderPhotosById = {};
  final Set<String> _downloadingIds = {};
  final Set<String> _downloadedIds = {};
  final ImagePicker _imagePicker = ImagePicker();
  String _lastSyncSignature = '';
  List<ChatMessage> _latestMerged = const [];

  static final DateFormat _chatTimeFormat = DateFormat('h:mm a');
  static final DateFormat _daySeparatorFormat = DateFormat('d MMM yyyy');

  /// Curated readable member accent palette inspired by WhatsApp group chats.
  static const List<(Color text, Color avatarBg)> _memberPalette = [
    (Color(0xFF006EF5), Color(0xFFE6F0FE)),
    (Color(0xFF0D7A2E), Color(0xFFE3F5E7)),
    (Color(0xFF7B3FE4), Color(0xFFF0E9FD)),
    (Color(0xFFC2410C), Color(0xFFFFEDE5)),
    (Color(0xFF0E7490), Color(0xFFE4F4F8)),
    (Color(0xFF9D174D), Color(0xFFFCE7F0)),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _markChatRead(_latestMerged);
    });
  }

  Future<void> _markChatRead(List<ChatMessage> messages) async {
    final user = ref.read(currentUserProvider);
    final tracker = ref.read(chatReadTrackerProvider);
    if (user == null || tracker == null) return;
    var readAt = DateTime.now();
    if (messages.isNotEmpty && messages.last.sentAt.isAfter(readAt)) {
      readAt = messages.last.sentAt;
    }
    await tracker.markRead(userId: user.uid, examId: widget.examId, readAt: readAt);
    if (mounted) ref.read(chatReadVersionProvider.notifier).bump();
  }

  @override
  void dispose() {
    _chatController?.dispose();
    super.dispose();
  }

  (Color text, Color avatarBg) _colorsForMember(String memberId) {
    var hash = 0;
    for (final unit in memberId.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return _memberPalette[hash % _memberPalette.length];
  }

  String _computeSignature(List<ChatMessage> messages) {
    final buf = StringBuffer('${messages.length}|');
    for (final m in messages) {
      buf
        ..write(m.id)
        ..write(':')
        ..write(m.sentAt.millisecondsSinceEpoch)
        ..write(':')
        ..write(m.senderPhotoUrl ?? '')
        ..write(';');
    }
    return buf.toString();
  }

  List<Message> _convertMessages(List<ChatMessage> domainMessages) {
    final converted = <Message>[];
    final seenIds = <String>{};
    for (final m in domainMessages) {
      if (m.id.isEmpty || !seenIds.add(m.id)) continue;
      _senderNamesById[m.senderId] = m.senderName;
      if (m.senderPhotoUrl != null && m.senderPhotoUrl!.isNotEmpty) {
        _senderPhotosById[m.senderId] = m.senderPhotoUrl;
      }
      converted.add(FlyerChatMapper.toFlyerMessage(m.toRichMessage()));
    }
    return converted;
  }

  InMemoryChatController _ensureControllerSeeded(List<ChatMessage> domainMessages) {
    _latestMerged = domainMessages;
    final sig = _computeSignature(domainMessages);
    if (_chatController == null) {
      _lastSyncSignature = sig;
      _chatController = InMemoryChatController(messages: _convertMessages(domainMessages));
      return _chatController!;
    }
    return _chatController!;
  }

  void _syncControllerMessages(List<ChatMessage> domainMessages) {
    _latestMerged = domainMessages;
    final sig = _computeSignature(domainMessages);
    if (sig == _lastSyncSignature) return;
    _lastSyncSignature = sig;

    final converted = _convertMessages(domainMessages);
    if (_chatController == null) {
      _chatController = InMemoryChatController(messages: converted);
    } else {
      _chatController!.setMessages(converted, animated: false);
    }
  }

  Future<void> _handleLoadOlder() async {
    final vm = ref.read(chatRoomViewModelProvider(widget.examId).notifier);
    await vm.loadOlderMessages(_latestMerged);
    if (!mounted) return;
    final latest = ref.read(examMessagesStreamProvider(widget.examId)).value;
    if (latest != null) {
      _syncControllerMessages(vm.mergeMessages(latest));
    }
  }

  Future<User?> _resolveUser(UserID id) async {
    final me = ref.read(currentUserProvider);
    if (me != null && me.uid == id) {
      return FlyerChatMapper.toFlyerUser(
        userId: me.uid,
        displayName: me.displayName,
        photoUrl: me.photoUrl,
      );
    }
    return FlyerChatMapper.toFlyerUser(
      userId: id,
      displayName: _senderNamesById[id] ?? 'Invigilator',
      photoUrl: _senderPhotosById[id],
    );
  }

  Future<void> _handleSendText(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final ok = await ref
        .read(chatRoomViewModelProvider(widget.examId).notifier)
        .sendMessage(clean);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn\'t send message. Please try again.')),
      );
    }
  }

  Future<void> _handleAttachmentTap() async {
    final choice = await showModalBottomSheet<_AttachmentChoice>(
      context: context,
      backgroundColor: AppColors.white,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 280),
        reverseDuration: Duration(milliseconds: 200),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              Text(
                'Share Attachment',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(color: AppColors.ink),
              ),
              const SizedBox(height: Gap.sm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_library_outlined, color: AppColors.ink),
                title: const Text('Photo from gallery'),
                onTap: () => Navigator.pop(ctx, _AttachmentChoice.galleryImage),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_camera_outlined, color: AppColors.ink),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(ctx, _AttachmentChoice.cameraImage),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.attach_file_rounded, color: AppColors.ink),
                title: const Text('Document or file'),
                onTap: () => Navigator.pop(ctx, _AttachmentChoice.file),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || choice == null) return;
    switch (choice) {
      case _AttachmentChoice.galleryImage:
        await _pickAndSendImage(ImageSource.gallery);
      case _AttachmentChoice.cameraImage:
        await _pickAndSendImage(ImageSource.camera);
      case _AttachmentChoice.file:
        await _pickAndSendFile();
    }
  }

  Future<(double?, double?)> _decodeImageDimensions(Uint8List bytes) async {
    try {
      final decoded = await decodeImageFromList(bytes);
      final dims = (decoded.width.toDouble(), decoded.height.toDouble());
      decoded.dispose();
      return dims;
    } catch (_) {
      return (null, null);
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1440,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final (w, h) = await _decodeImageDimensions(bytes);
      final mime = _inferMimeType(picked.name, fallback: 'image/jpeg');
      final ok = await ref
          .read(chatRoomViewModelProvider(widget.examId).notifier)
          .sendAttachment(
            kind: ExamChatMessageKind.image,
            fileName: picked.name,
            bytes: bytes,
            mimeType: mime,
            width: w,
            height: h,
          );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t upload image. Please try again.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              source == ImageSource.camera
                  ? 'Couldn\'t open camera.'
                  : 'Couldn\'t open image gallery.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _pickAndSendFile() async {
    try {
      final file = await openFile();
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final mime = _inferMimeType(file.name, fallback: 'application/octet-stream');
      final isImage = mime.startsWith('image/');
      final (w, h) = isImage ? await _decodeImageDimensions(bytes) : (null, null);
      final ok = await ref
          .read(chatRoomViewModelProvider(widget.examId).notifier)
          .sendAttachment(
            kind: isImage ? ExamChatMessageKind.image : ExamChatMessageKind.file,
            fileName: file.name,
            bytes: bytes,
            mimeType: mime,
            width: w,
            height: h,
          );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t upload file. Please try again.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t open file picker.')),
        );
      }
    }
  }

  void _openFullScreenImage(ImageMessage message) {
    final senderName = (message.metadata?['senderName'] as String?)?.trim() ??
        _senderNamesById[message.authorId] ??
        'Invigilator';
    final fileName = message.metadata?['fileName'] as String?;
    final mimeType = message.metadata?['mimeType'] as String?;

    Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => FullScreenImageViewerPage(
          heroTag: 'chat-image-${message.id}',
          source: message.source,
          senderName: senderName,
          sentAt: message.resolvedTime,
          fileName: fileName,
          mimeType: mimeType,
          caption: message.text,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  Future<void> _downloadFileMessage(FileMessage message) async {
    if (_downloadingIds.contains(message.id)) return;
    setState(() => _downloadingIds.add(message.id));

    final downloader = ref.read(chatDownloadServiceProvider);
    final outcome = await downloader.saveFile(
      source: message.source,
      fileName: message.name,
      mimeType: message.mimeType,
    );

    if (!mounted) return;
    setState(() {
      _downloadingIds.remove(message.id);
      if (outcome.saved) _downloadedIds.add(message.id);
    });

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (outcome.saved) {
      messenger.showSnackBar(
        SnackBar(
          margin: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 76),
          content: Text('Saved ${outcome.fileName} to ${outcome.displayLocation ?? 'Downloads'}'),
          action: outcome.contentUri == null
              ? null
              : SnackBarAction(
                  label: 'Open',
                  textColor: AppColors.white,
                  onPressed: () {
                    downloader.openSavedUri(
                      outcome.contentUri!,
                      mimeType: message.mimeType ?? '*/*',
                    );
                  },
                ),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          margin: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 76),
          content: Text(outcome.error ?? 'Could not download ${message.name}.'),
        ),
      );
    }
  }

  Future<void> _handleMessageTap(
    BuildContext context,
    Message message, {
    int index = 0,
    TapUpDetails? details,
  }) async {
    if (message is ImageMessage) {
      _openFullScreenImage(message);
    } else if (message is FileMessage) {
      await _downloadFileMessage(message);
    }
  }

  ChatTheme _buildMinimalChatTheme(BuildContext context) {
    final base = ChatTheme.fromThemeData(Theme.of(context));
    return base.copyWith(
      shape: const BorderRadius.all(Radius.circular(14)),
      colors: const ChatColors(
        primary: AppColors.ink,
        onPrimary: AppColors.white,
        surface: AppColors.white,
        onSurface: AppColors.ink,
        surfaceContainerLow: AppColors.white,
        surfaceContainer: AppColors.surfaceMuted,
        surfaceContainerHigh: AppColors.surfaceMuted,
      ),
    );
  }

  /// WhatsApp-style grouped bubble corner radii:
  /// sharp inner edge connects consecutive bubbles from the same member.
  BorderRadius _bubbleRadius({
    required bool isSentByMe,
    required MessageGroupStatus? groupStatus,
  }) {
    const outer = Radius.circular(14);
    const tight = Radius.circular(4);

    if (groupStatus == null) {
      return isSentByMe
          ? const BorderRadius.only(
              topLeft: outer,
              topRight: tight,
              bottomLeft: outer,
              bottomRight: outer,
            )
          : const BorderRadius.only(
              topLeft: tight,
              topRight: outer,
              bottomLeft: outer,
              bottomRight: outer,
            );
    }

    if (groupStatus.isFirst) {
      return isSentByMe
          ? const BorderRadius.only(
              topLeft: outer,
              topRight: outer,
              bottomLeft: outer,
              bottomRight: tight,
            )
          : const BorderRadius.only(
              topLeft: outer,
              topRight: outer,
              bottomLeft: tight,
              bottomRight: outer,
            );
    }

    if (groupStatus.isMiddle) {
      return isSentByMe
          ? const BorderRadius.only(
              topLeft: outer,
              topRight: tight,
              bottomLeft: outer,
              bottomRight: tight,
            )
          : const BorderRadius.only(
              topLeft: tight,
              topRight: outer,
              bottomLeft: tight,
              bottomRight: outer,
            );
    }

    // isLast
    return isSentByMe
        ? const BorderRadius.only(
            topLeft: outer,
            topRight: tight,
            bottomLeft: outer,
            bottomRight: outer,
          )
        : const BorderRadius.only(
            topLeft: tight,
            topRight: outer,
            bottomLeft: outer,
            bottomRight: outer,
          );
  }

  bool _isGroupHead(MessageGroupStatus? groupStatus) =>
      groupStatus == null || groupStatus.isFirst;

  Widget? _senderHeaderIfGroupHead(
    Message message, {
    required bool isSentByMe,
    required MessageGroupStatus? groupStatus,
    EdgeInsetsGeometry padding = const EdgeInsets.only(bottom: 3),
  }) {
    if (isSentByMe || !_isGroupHead(groupStatus)) return null;
    final senderName = (message.metadata?['senderName'] as String?)?.trim() ??
        _senderNamesById[message.authorId];
    if (senderName == null || senderName.isEmpty) return null;
    final (nameColor, _) = _colorsForMember(message.authorId);

    return Padding(
      padding: padding,
      child: Text(
        senderName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: nameColor,
          height: 1.2,
        ),
      ),
    );
  }

  Widget? _dayDividerHeaderIfNeeded(Message message, int index) {
    final messages = _chatController?.messages ?? const <Message>[];
    final currentTime = message.resolvedTime?.toLocal();
    if (currentTime == null) return null;

    if (index > 0 && index < messages.length) {
      final prevTime = messages[index - 1].resolvedTime?.toLocal();
      if (prevTime != null &&
          prevTime.year == currentTime.year &&
          prevTime.month == currentTime.month &&
          prevTime.day == currentTime.day) {
        return null;
      }
    }

    final now = DateTime.now();
    final dayOnly = DateTime(currentTime.year, currentTime.month, currentTime.day);
    final todayOnly = DateTime(now.year, now.month, now.day);
    final diff = dayOnly.difference(todayOnly).inDays;
    final label = switch (diff) {
      0 => 'Today',
      -1 => 'Yesterday',
      _ => _daySeparatorFormat.format(currentTime),
    };

    return Padding(
      padding: const EdgeInsets.only(top: Gap.sm, bottom: Gap.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.divider),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.gray,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReceivedLeadingAvatar(
    Message message,
    MessageGroupStatus? groupStatus,
  ) {
    const avatarSize = 28.0;
    if (!_isGroupHead(groupStatus)) {
      // Reserve identical width so grouped messages stay neatly aligned vertically.
      return const SizedBox(width: avatarSize + Gap.sm);
    }

    final senderName = (message.metadata?['senderName'] as String?)?.trim() ??
        _senderNamesById[message.authorId] ??
        'Invigilator';
    final photoUrl = (message.metadata?['senderPhotoUrl'] as String?)?.trim() ??
        _senderPhotosById[message.authorId];
    final (fgColor, bgColor) = _colorsForMember(message.authorId);

    return Padding(
      padding: const EdgeInsets.only(right: Gap.sm),
      child: UserAvatar(
        key: ValueKey('chat-avatar-${message.id}'),
        name: senderName,
        photoUrl: photoUrl,
        size: avatarSize,
        backgroundColor: bgColor,
        foregroundColor: fgColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<ChatMessage>>>(
      examMessagesStreamProvider(widget.examId),
      (_, next) {
        if (next.hasValue) {
          final merged = ref
              .read(chatRoomViewModelProvider(widget.examId).notifier)
              .mergeMessages(next.value!);
          _syncControllerMessages(merged);
          _markChatRead(merged);
        }
      },
    );

    final messagesAsync = ref.watch(examMessagesStreamProvider(widget.examId));
    final sendState = ref.watch(chatRoomViewModelProvider(widget.examId));
    final vm = ref.read(chatRoomViewModelProvider(widget.examId).notifier);
    final currentUid = ref.watch(currentUserProvider)?.uid ?? 'local-invigilator';

    if (messagesAsync.hasValue) {
      final merged = vm.mergeMessages(messagesAsync.value!);
      if (_chatController == null) {
        // Seed synchronously BEFORE Chat mounts so frame 1 starts directly at the latest message.
        _ensureControllerSeeded(merged);
      } else {
        final latestSig = _computeSignature(merged);
        if (latestSig != _lastSyncSignature) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _syncControllerMessages(merged);
          });
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Invigilator Chat'),
        actions: [
          if (sendState.isUploadingAttachment)
            const Padding(
              padding: EdgeInsets.only(right: Gap.lg),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: messagesAsync.when(
          loading: () => const ChatRoomSkeleton(),
          error: (_, _) => Center(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn\'t load chat messages',
              message: 'Check your connection and try again.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(examMessagesStreamProvider(widget.examId)),
            ),
          ),
          data: (latestMessages) {
            final merged = vm.mergeMessages(latestMessages);
            final controller = _ensureControllerSeeded(merged);
            return Chat(
              currentUserId: currentUid,
              resolveUser: _resolveUser,
              chatController: controller,
              theme: _buildMinimalChatTheme(context),
              backgroundColor: AppColors.white,
              timeFormat: _chatTimeFormat,
              onMessageSend: _handleSendText,
              onAttachmentTap: _handleAttachmentTap,
              onMessageTap: _handleMessageTap,
              builders: Builders(
                chatAnimatedListBuilder: (ctx, itemBuilder) => ChatAnimatedList(
                  itemBuilder: itemBuilder,
                  reversed: true,
                  initialScrollToEndMode: InitialScrollToEndMode.none,
                  shouldScrollToEndWhenAtBottom: false,
                  messagesGroupingMode: MessagesGroupingMode.timeDifference,
                  messageGroupingTimeoutInSeconds: 300,
                  onEndReached: sendState.hasMoreOlder ? _handleLoadOlder : null,
                  paginationThreshold: 0.2,
                ),
              chatMessageBuilder: (
                ctx,
                message,
                index,
                animation,
                child, {
                bool? isRemoved,
                required bool isSentByMe,
                MessageGroupStatus? groupStatus,
              }) {
                return flyer.ChatMessage(
                  message: message,
                  index: index,
                  animation: animation,
                  isRemoved: isRemoved,
                  groupStatus: groupStatus,
                  horizontalPadding: Gap.md,
                  verticalPadding: Gap.md,
                  verticalGroupedPadding: 3,
                  receivedMessageRowAlignment: CrossAxisAlignment.start,
                  headerWidget: _dayDividerHeaderIfNeeded(message, index),
                  leadingWidget:
                      isSentByMe ? null : _buildReceivedLeadingAvatar(message, groupStatus),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(ctx).width * 0.74,
                    ),
                    child: child,
                  ),
                );
              },
              emptyChatListBuilder: (_) => const Center(
                child: EmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'No messages yet',
                  message: 'Coordinate paper distribution and late arrivals here.',
                ),
              ),
              composerBuilder: (_) => Composer(
                sigmaX: 0,
                sigmaY: 0,
                backgroundColor: AppColors.white,
                inputFillColor: AppColors.surfaceMuted,
                hintText: 'Message invigilators…',
                hintColor: AppColors.grayTertiary,
                textColor: AppColors.ink,
                attachmentIcon: const Icon(Icons.attach_file_rounded, size: 20),
                attachmentIconColor: AppColors.gray,
                sendIcon: const Icon(Icons.send_rounded, size: 20),
                sendIconColor: AppColors.action,
                emptyFieldSendIconColor: AppColors.grayTertiary,
                sendButtonDisabled: sendState.isSending,
                sendOnEnter: true,
                textInputAction: TextInputAction.send,
                padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
                inputBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  borderSide: BorderSide.none,
                ),
                topWidget: const Divider(height: 1, color: AppColors.divider),
              ),
              textMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                  FlyerChatTextMessage(
                    message: message,
                    index: index,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    borderRadius: _bubbleRadius(isSentByMe: isSentByMe, groupStatus: groupStatus),
                    sentBackgroundColor: AppColors.ink,
                    receivedBackgroundColor: AppColors.surfaceMuted,
                    timeStyle: TextStyle(
                      fontSize: 10.5,
                      color: isSentByMe
                          ? AppColors.white.withValues(alpha: 0.72)
                          : AppColors.grayTertiary,
                    ),
                    topWidget: _senderHeaderIfGroupHead(
                      message,
                      isSentByMe: isSentByMe,
                      groupStatus: groupStatus,
                    ),
                  ),
              imageMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) {
                final header = _senderHeaderIfGroupHead(
                  message,
                  isSentByMe: isSentByMe,
                  groupStatus: groupStatus,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                );
                final radius = _bubbleRadius(isSentByMe: isSentByMe, groupStatus: groupStatus);

                return Container(
                  decoration: BoxDecoration(
                    color: isSentByMe ? AppColors.ink : AppColors.surfaceMuted,
                    borderRadius: radius,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ?header,
                      Padding(
                        padding: EdgeInsets.fromLTRB(3, header != null ? 0 : 3, 3, 3),
                        child: Hero(
                          tag: 'chat-image-${message.id}',
                          flightShuttleBuilder: (
                            _,
                            _,
                            _,
                            _,
                            _,
                          ) {
                            final provider =
                                FlyerChatMapper.resolveCustomImageProvider(message.source) ??
                                    NetworkImage(message.source);
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: Image(image: provider, fit: BoxFit.cover),
                            );
                          },
                          child: FlyerChatImageMessage(
                            message: message,
                            index: index,
                            borderRadius: BorderRadius.circular(11),
                            constraints: const BoxConstraints(maxHeight: 260, maxWidth: 250),
                            customImageProvider:
                                FlyerChatMapper.resolveCustomImageProvider(message.source),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
              fileMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) {
                final header = _senderHeaderIfGroupHead(
                  message,
                  isSentByMe: isSentByMe,
                  groupStatus: groupStatus,
                );
                return _WhatsAppFileBubble(
                  message: message,
                  isSentByMe: isSentByMe,
                  borderRadius: _bubbleRadius(isSentByMe: isSentByMe, groupStatus: groupStatus),
                  header: header,
                  isDownloading: _downloadingIds.contains(message.id),
                  isDownloaded: _downloadedIds.contains(message.id),
                  onDownloadTap: () => _downloadFileMessage(message),
                );
              },
            ),
          );
          },
        ),
      ),
    );
  }
}

class _WhatsAppFileBubble extends StatelessWidget {
  const _WhatsAppFileBubble({
    required this.message,
    required this.isSentByMe,
    required this.borderRadius,
    required this.isDownloading,
    required this.isDownloaded,
    required this.onDownloadTap,
    this.header,
  });

  final FileMessage message;
  final bool isSentByMe;
  final BorderRadius borderRadius;
  final Widget? header;
  final bool isDownloading;
  final bool isDownloaded;
  final VoidCallback onDownloadTap;

  @override
  Widget build(BuildContext context) {
    final bg = isSentByMe ? AppColors.ink : AppColors.surfaceMuted;
    final cardBg = isSentByMe
        ? AppColors.white.withValues(alpha: 0.10)
        : AppColors.white;
    final primaryFg = isSentByMe ? AppColors.white : AppColors.ink;
    final secondaryFg = isSentByMe
        ? AppColors.white.withValues(alpha: 0.72)
        : AppColors.gray;
    final ext = _fileExtension(message.name);
    final sizeText = _formatBytes(message.size ?? 0);
    final metaLine = ext.isEmpty ? sizeText : '$sizeText · $ext';
    final timeLabel =
        message.resolvedTime == null ? '' : Fmt.time(message.resolvedTime!.toLocal());

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: borderRadius,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?header,
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(Radii.card),
              border: isSentByMe ? null : Border.all(color: AppColors.divider),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isSentByMe
                        ? AppColors.white.withValues(alpha: 0.14)
                        : AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.input),
                  ),
                  child: Icon(_iconForExtension(ext), size: 20, color: primaryFg),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: primaryFg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        metaLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: secondaryFg),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Semantics(
                  button: true,
                  label: 'Download ${message.name}',
                  child: InkWell(
                    key: ValueKey('download-file-${message.id}'),
                    customBorder: const CircleBorder(),
                    onTap: isDownloading ? null : onDownloadTap,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSentByMe
                              ? AppColors.white.withValues(alpha: 0.32)
                              : AppColors.border,
                        ),
                      ),
                      child: Center(
                        child: isDownloading
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: primaryFg,
                                ),
                              )
                            : Icon(
                                isDownloaded ? Icons.check_rounded : Icons.download_rounded,
                                size: 18,
                                color: isDownloaded
                                    ? (isSentByMe ? AppColors.successBg : AppColors.success)
                                    : primaryFg,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (timeLabel.isNotEmpty) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                timeLabel,
                style: TextStyle(fontSize: 10.5, color: secondaryFg),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _fileExtension(String name) {
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot + 1 >= name.length) return '';
    return name.substring(dot + 1).toUpperCase();
  }

  static IconData _iconForExtension(String ext) => switch (ext) {
        'PDF' => Icons.picture_as_pdf_outlined,
        'XLS' || 'XLSX' || 'CSV' => Icons.table_chart_outlined,
        'DOC' || 'DOCX' || 'TXT' => Icons.description_outlined,
        _ => Icons.insert_drive_file_outlined,
      };

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return 'File';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb >= 10 ? 0 : 1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }
}

enum _AttachmentChoice { galleryImage, cameraImage, file }

String _inferMimeType(String fileName, {required String fallback}) {
  final dot = fileName.lastIndexOf('.');
  if (dot == -1 || dot + 1 >= fileName.length) return fallback;
  return switch (fileName.substring(dot + 1).toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    'txt' => 'text/plain',
    'csv' => 'text/csv',
    'doc' => 'application/msword',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls' => 'application/vnd.ms-excel',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    _ => fallback,
  };
}
