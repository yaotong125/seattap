import 'package:cloud_firestore/cloud_firestore.dart';

enum AppNotificationType {
  scheduleImport,
  examUpdate,
  chatMessage,
  general;

  static AppNotificationType fromRaw(Object? raw) => switch (raw) {
        'schedule_import' || 'scheduleImport' => AppNotificationType.scheduleImport,
        'exam_update' || 'examUpdate' => AppNotificationType.examUpdate,
        'chat_message' || 'chatMessage' => AppNotificationType.chatMessage,
        _ => AppNotificationType.general,
      };

  String get wireValue => switch (this) {
        AppNotificationType.scheduleImport => 'schedule_import',
        AppNotificationType.examUpdate => 'exam_update',
        AppNotificationType.chatMessage => 'chat_message',
        AppNotificationType.general => 'general',
      };
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.examId,
    this.recipientIds = const [],
    this.targetRole = 'all',
    this.readBy = const [],
  });

  final String id;
  final String title;
  final String body;
  final AppNotificationType type;
  final DateTime createdAt;
  final String? examId;
  final List<String> recipientIds;
  final String targetRole;
  final List<String> readBy;

  bool isReadBy(String uid) => uid.isNotEmpty && readBy.contains(uid);

  bool isVisibleTo({required String uid, required String roleName}) {
    if (recipientIds.isNotEmpty && !recipientIds.contains(uid)) return false;
    if (targetRole.isNotEmpty &&
        targetRole != 'all' &&
        targetRole.toLowerCase() != roleName.toLowerCase()) {
      return false;
    }
    return true;
  }

  AppNotification copyWith({List<String>? readBy}) => AppNotification(
        id: id,
        title: title,
        body: body,
        type: type,
        createdAt: createdAt,
        examId: examId,
        recipientIds: recipientIds,
        targetRole: targetRole,
        readBy: readBy ?? this.readBy,
      );

  factory AppNotification.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc, {
    DateTime? fallbackTime,
  }) {
    final d = doc.data() ?? const {};
    final ts = d['createdAt'];
    final recipients = (d['recipientIds'] as List?) ?? const [];
    final readBy = (d['readBy'] as List?) ?? const [];
    final examId = (d['examId'] as String?)?.trim();
    return AppNotification(
      id: doc.id,
      title: ((d['title'] as String?) ?? 'SeatTap Update').trim(),
      body: ((d['body'] as String?) ?? '').trim(),
      type: AppNotificationType.fromRaw(d['type']),
      createdAt: ts is Timestamp ? ts.toDate() : (fallbackTime ?? DateTime.now()),
      examId: (examId == null || examId.isEmpty) ? null : examId,
      recipientIds: recipients.map((e) => e.toString()).toList(),
      targetRole: ((d['targetRole'] as String?) ?? 'all').trim(),
      readBy: readBy.map((e) => e.toString()).toList(),
    );
  }
}
