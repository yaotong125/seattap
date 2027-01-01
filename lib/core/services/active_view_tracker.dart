import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/model/user_repository.dart';
import '../../features/current_exam/viewmodel/chat_room_viewmodel.dart';
import '../providers/core_providers.dart';

/// Persists per-user, per-exam chat last-read timestamps for unread badges.
class ChatReadTracker {
  const ChatReadTracker(this._prefs);

  final SharedPreferences _prefs;

  static String _key(String userId, String examId) =>
      'chat_last_read_${userId}_$examId';

  DateTime? lastReadAt({required String userId, required String examId}) {
    final ms = _prefs.getInt(_key(userId, examId));
    if (ms == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> markRead({
    required String userId,
    required String examId,
    DateTime? readAt,
  }) async {
    final stamp = (readAt ?? DateTime.now()).millisecondsSinceEpoch;
    final current = _prefs.getInt(_key(userId, examId)) ?? 0;
    if (stamp > current) {
      await _prefs.setInt(_key(userId, examId), stamp);
    }
  }
}

class ChatReadVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final chatReadVersionProvider =
    NotifierProvider<ChatReadVersionNotifier, int>(ChatReadVersionNotifier.new);

final chatReadTrackerProvider = Provider<ChatReadTracker?>((ref) {
  try {
    return ChatReadTracker(ref.watch(sharedPrefsProvider));
  } catch (_) {
    return null;
  }
});

/// Counts unread co-invigilator messages in [examId] for the Chat badge dot.
final unreadChatCountProvider =
    Provider.autoDispose.family<int, String>((ref, examId) {
  ref.watch(chatReadVersionProvider);
  final user = ref.watch(currentUserProvider);
  final tracker = ref.watch(chatReadTrackerProvider);
  final messages = ref.watch(examMessagesStreamProvider(examId)).value;
  if (user == null || messages == null || messages.isEmpty) return 0;

  final lastRead = tracker?.lastReadAt(userId: user.uid, examId: examId);
  var count = 0;
  for (final msg in messages) {
    if (msg.senderId == user.uid) continue;
    if (lastRead == null || msg.sentAt.isAfter(lastRead)) {
      count++;
    }
  }
  return count;
});
