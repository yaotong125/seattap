import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/model/app_user.dart';
import '../../features/auth/model/user_repository.dart';
import '../../features/current_exam/model/current_exam_repository.dart';
import '../../features/current_exam/model/sprint2_models.dart';
import '../../features/exams/model/exam.dart';
import '../../features/exams/model/exam_repository.dart';
import '../../features/notifications/model/app_notification.dart';
import '../../features/notifications/model/notification_repository.dart';
import 'sound_effect_service.dart';

/// Watches live notifications and assigned exam chats to play audio cues.
/// Baseline snapshots are skipped so old items don't replay on startup.
class InAppNotificationSoundWatcher {
  InAppNotificationSoundWatcher(this._ref);

  final Ref _ref;
  StreamSubscription<List<AppNotification>>? _notifSub;
  final Map<String, StreamSubscription<List<ChatMessage>>> _chatSubs = {};
  final Set<String> _seenNotifIds = {};
  bool _notifBaselineReady = false;
  final Map<String, Set<String>> _seenChatIds = {};
  final Set<String> _chatBaselineReady = {};
  String? _activeUid;

  bool get _soundEnabled => _ref.read(soundEffectsEnabledProvider);

  void startForUser(AppUser? user) {
    if (user == null) {
      dispose();
      return;
    }
    if (_activeUid != user.uid) {
      dispose();
      _activeUid = user.uid;
      _listenNotifications(user);
    }
  }

  void syncExams(AppUser? user, List<Exam> exams) {
    if (user == null || _activeUid != user.uid) return;
    if (user.role == UserRole.examOfficer) {
      for (final sub in _chatSubs.values) {
        sub.cancel();
      }
      _chatSubs.clear();
      _seenChatIds.clear();
      _chatBaselineReady.clear();
      return;
    }
    final examRepo = _ref.read(currentExamRepositoryProvider);
    final desiredIds = {
      for (final e in exams) e.id,
    };

    for (final existingId in _chatSubs.keys.toList()) {
      if (!desiredIds.contains(existingId)) {
        _chatSubs.remove(existingId)?.cancel();
        _seenChatIds.remove(existingId);
        _chatBaselineReady.remove(existingId);
      }
    }

    for (final exam in exams) {
      if (_chatSubs.containsKey(exam.id)) continue;
      _chatSubs[exam.id] = examRepo.watchMessages(exam.id).listen(
        (messages) {
          final seen = _seenChatIds.putIfAbsent(exam.id, () => <String>{});
          if (!_chatBaselineReady.contains(exam.id)) {
            for (final m in messages) {
              seen.add(m.id);
            }
            _chatBaselineReady.add(exam.id);
            return;
          }
          var hasNewIncoming = false;
          for (final m in messages) {
            if (!seen.add(m.id)) continue;
            if (m.senderId == user.uid) continue;
            hasNewIncoming = true;
          }
          if (hasNewIncoming) {
            unawaited(
              _ref
                  .read(soundEffectServiceProvider)
                  .play(SoundCue.chatReceive, enabled: _soundEnabled),
            );
          }
        },
        onError: (_) {},
      );
    }
  }

  void _listenNotifications(AppUser user) {
    _notifSub = _ref
        .read(notificationRepositoryProvider)
        .watchNotifications(uid: user.uid, roleName: user.role.name)
        .listen(
      (items) {
        if (!_notifBaselineReady) {
          for (final n in items) {
            _seenNotifIds.add(n.id);
          }
          _notifBaselineReady = true;
          return;
        }
        var hasNewUnread = false;
        for (final n in items) {
          if (!_seenNotifIds.add(n.id)) continue;
          if (n.isReadBy(user.uid)) continue;
          hasNewUnread = true;
        }
        if (hasNewUnread) {
          unawaited(
            _ref
                .read(soundEffectServiceProvider)
                .play(SoundCue.notification, enabled: _soundEnabled),
          );
        }
      },
      onError: (_) {},
    );
  }

  void dispose() {
    _notifSub?.cancel();
    _notifSub = null;
    for (final sub in _chatSubs.values) {
      sub.cancel();
    }
    _chatSubs.clear();
    _seenNotifIds.clear();
    _notifBaselineReady = false;
    _seenChatIds.clear();
    _chatBaselineReady.clear();
    _activeUid = null;
  }
}

final inAppNotificationSoundWatcherProvider =
    Provider<InAppNotificationSoundWatcher>((ref) {
  final watcher = InAppNotificationSoundWatcher(ref);
  ref.listen<AppUser?>(currentUserProvider, (_, user) => watcher.startForUser(user),
      fireImmediately: true);
  ref.listen<AsyncValue<List<Exam>>>(visibleExamsProvider, (_, next) {
    final user = ref.read(currentUserProvider);
    if (next.hasValue) {
      watcher.syncExams(user, next.value!);
    }
  }, fireImmediately: true);
  ref.onDispose(watcher.dispose);
  return watcher;
});
