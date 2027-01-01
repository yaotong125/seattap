import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/model/user_repository.dart';
import 'app_notification.dart';

abstract class NotificationRepository {
  Stream<List<AppNotification>> watchNotifications({
    required String uid,
    required String roleName,
    int limit = 20,
  });

  Future<List<AppNotification>> fetchOlderNotifications({
    required String uid,
    required String roleName,
    required DateTime beforeCreatedAt,
    int limit = 20,
  });

  Future<void> markRead({
    required String notificationId,
    required String uid,
  });

  Future<void> markAllRead({
    required List<String> notificationIds,
    required String uid,
  });

  Future<int> countTotalNotifications();
}

class FirestoreNotificationRepository implements NotificationRepository {
  FirestoreNotificationRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('notifications');

  @override
  Stream<List<AppNotification>> watchNotifications({
    required String uid,
    required String roleName,
    int limit = 20,
  }) {
    return _col
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(AppNotification.fromDoc)
              .where((n) => n.isVisibleTo(uid: uid, roleName: roleName))
              .toList(),
        );
  }

  @override
  Future<List<AppNotification>> fetchOlderNotifications({
    required String uid,
    required String roleName,
    required DateTime beforeCreatedAt,
    int limit = 20,
  }) async {
    final snap = await _col
        .where('createdAt', isLessThan: Timestamp.fromDate(beforeCreatedAt))
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return snap.docs
        .map(AppNotification.fromDoc)
        .where((n) => n.isVisibleTo(uid: uid, roleName: roleName))
        .toList();
  }

  @override
  Future<void> markRead({
    required String notificationId,
    required String uid,
  }) async {
    await _col.doc(notificationId).update({
      'readBy': FieldValue.arrayUnion([uid]),
    });
  }

  @override
  Future<void> markAllRead({
    required List<String> notificationIds,
    required String uid,
  }) async {
    if (notificationIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in notificationIds) {
      batch.update(_col.doc(id), {
        'readBy': FieldValue.arrayUnion([uid]),
      });
    }
    await batch.commit();
  }

  /// Server-side Firestore aggregation count for total notifications.
  @override
  Future<int> countTotalNotifications() async {
    final snap = await _col.count().get();
    return snap.count ?? 0;
  }
}

class InMemoryNotificationRepository implements NotificationRepository {
  InMemoryNotificationRepository([List<AppNotification>? initial])
      : _items = List<AppNotification>.of(initial ?? const []);

  final List<AppNotification> _items;
  final _ctrl = StreamController<void>.broadcast();

  @override
  Stream<List<AppNotification>> watchNotifications({
    required String uid,
    required String roleName,
    int limit = 20,
  }) async* {
    List<AppNotification> snapshot() {
      final list = _items
          .where((n) => n.isVisibleTo(uid: uid, roleName: roleName))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list.take(limit).toList();
    }

    yield snapshot();
    await for (final _ in _ctrl.stream) {
      yield snapshot();
    }
  }

  @override
  Future<List<AppNotification>> fetchOlderNotifications({
    required String uid,
    required String roleName,
    required DateTime beforeCreatedAt,
    int limit = 20,
  }) async {
    final older = _items
        .where(
          (n) =>
              n.isVisibleTo(uid: uid, roleName: roleName) &&
              n.createdAt.isBefore(beforeCreatedAt),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return older.take(limit).toList();
  }

  @override
  Future<void> markRead({
    required String notificationId,
    required String uid,
  }) async {
    final idx = _items.indexWhere((n) => n.id == notificationId);
    if (idx == -1) return;
    final nextRead = {..._items[idx].readBy, uid}.toList();
    _items[idx] = _items[idx].copyWith(readBy: nextRead);
    _ctrl.add(null);
  }

  @override
  Future<void> markAllRead({
    required List<String> notificationIds,
    required String uid,
  }) async {
    final targetSet = notificationIds.toSet();
    for (var i = 0; i < _items.length; i++) {
      if (targetSet.contains(_items[i].id)) {
        _items[i] = _items[i].copyWith(readBy: {..._items[i].readBy, uid}.toList());
      }
    }
    _ctrl.add(null);
  }

  @override
  Future<int> countTotalNotifications() async => _items.length;
}

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => FirestoreNotificationRepository(ref.watch(firestoreProvider)),
);

final notificationsStreamProvider =
    StreamProvider.autoDispose<List<AppNotification>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return Stream.value(const []);
  }
  return ref.watch(notificationRepositoryProvider).watchNotifications(
        uid: user.uid,
        roleName: user.role.name,
      );
});

final unreadNotificationsCountProvider = Provider.autoDispose<int>((ref) {
  final user = ref.watch(currentUserProvider);
  final items = ref.watch(notificationsStreamProvider).value ?? const [];
  if (user == null) return 0;
  return items.where((n) => !n.isReadBy(user.uid)).length;
});
