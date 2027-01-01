import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/model/user_repository.dart';
import '../model/app_notification.dart';
import '../model/notification_repository.dart';

class NotificationsState {
  const NotificationsState({
    required this.items,
    required this.currentUserId,
    required this.unreadCount,
    this.hasMore = false,
    this.isLoadingMore = false,
  });

  final AsyncValue<List<AppNotification>> items;
  final String currentUserId;
  final int unreadCount;
  final bool hasMore;
  final bool isLoadingMore;
}

class _OlderNotificationsState {
  const _OlderNotificationsState({
    this.items = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
    this.seededHasMore = false,
  });

  final List<AppNotification> items;
  final bool hasMore;
  final bool isLoadingMore;
  final bool seededHasMore;
}

class _OlderNotificationsNotifier extends Notifier<_OlderNotificationsState> {
  @override
  _OlderNotificationsState build() {
    // Reset paged history whenever the signed-in user changes.
    ref.watch(currentUserProvider);
    return const _OlderNotificationsState();
  }

  void setState(_OlderNotificationsState next) => state = next;

  void reset() => state = const _OlderNotificationsState();
}

final _olderNotificationsProvider = NotifierProvider.autoDispose<
    _OlderNotificationsNotifier, _OlderNotificationsState>(
  _OlderNotificationsNotifier.new,
);

class NotificationsViewModel extends Notifier<NotificationsState> {
  static const int pageSize = 20;

  @override
  NotificationsState build() {
    final user = ref.watch(currentUserProvider);
    final latestAsync = ref.watch(notificationsStreamProvider);
    final olderState = ref.watch(_olderNotificationsProvider);
    final unread = ref.watch(unreadNotificationsCountProvider);

    final mergedAsync = latestAsync.whenData((latest) {
      final byId = <String, AppNotification>{
        for (final item in olderState.items) item.id: item,
        for (final item in latest) item.id: item,
      };
      final merged = byId.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return merged;
    });

    final totalUnread = mergedAsync.value == null
        ? unread
        : mergedAsync.value!
            .where((n) => user != null && !n.isReadBy(user.uid))
            .length;

    final effectiveHasMore = olderState.seededHasMore
        ? olderState.hasMore
        : ((latestAsync.value?.length ?? 0) >= pageSize);

    return NotificationsState(
      items: mergedAsync,
      currentUserId: user?.uid ?? '',
      unreadCount: totalUnread,
      hasMore: effectiveHasMore,
      isLoadingMore: olderState.isLoadingMore,
    );
  }

  Future<void> loadMore() async {
    final user = ref.read(currentUserProvider);
    final olderState = ref.read(_olderNotificationsProvider);
    final current = state.items.value ?? const <AppNotification>[];
    if (user == null ||
        olderState.isLoadingMore ||
        !state.hasMore ||
        current.isEmpty) {
      return;
    }

    final olderNotifier = ref.read(_olderNotificationsProvider.notifier);
    olderNotifier.setState(
      _OlderNotificationsState(
        items: olderState.items,
        hasMore: state.hasMore,
        isLoadingMore: true,
        seededHasMore: true,
      ),
    );

    try {
      final oldest = current.last.createdAt;
      final fetched = await ref
          .read(notificationRepositoryProvider)
          .fetchOlderNotifications(
            uid: user.uid,
            roleName: user.role.name,
            beforeCreatedAt: oldest,
            limit: pageSize,
          );
      if (!ref.mounted) return;
      final existingIds = {
        for (final item in olderState.items) item.id,
        for (final item in current) item.id,
      };
      final nextItems = <AppNotification>[...olderState.items];
      for (final item in fetched) {
        if (existingIds.add(item.id)) {
          nextItems.add(item);
        }
      }
      olderNotifier.setState(
        _OlderNotificationsState(
          items: nextItems,
          hasMore: fetched.length >= pageSize,
          isLoadingMore: false,
          seededHasMore: true,
        ),
      );
    } catch (_) {
      if (ref.mounted) {
        olderNotifier.setState(
          _OlderNotificationsState(
            items: olderState.items,
            hasMore: state.hasMore,
            isLoadingMore: false,
            seededHasMore: true,
          ),
        );
      }
    }
  }

  Future<void> refresh() {
    ref.read(_olderNotificationsProvider.notifier).reset();
    return ref.refresh(notificationsStreamProvider.future).then((_) {});
  }

  Future<void> markRead(AppNotification notification) async {
    final uid = state.currentUserId;
    if (uid.isEmpty || notification.isReadBy(uid)) return;
    final olderState = ref.read(_olderNotificationsProvider);
    final idx = olderState.items.indexWhere((n) => n.id == notification.id);
    if (idx != -1) {
      final updated = List<AppNotification>.of(olderState.items);
      updated[idx] = updated[idx].copyWith(
        readBy: {...updated[idx].readBy, uid}.toList(),
      );
      ref.read(_olderNotificationsProvider.notifier).setState(
            _OlderNotificationsState(
              items: updated,
              hasMore: olderState.hasMore,
              isLoadingMore: olderState.isLoadingMore,
              seededHasMore: olderState.seededHasMore,
            ),
          );
    }
    await ref
        .read(notificationRepositoryProvider)
        .markRead(notificationId: notification.id, uid: uid);
  }

  Future<void> markAllRead() async {
    final uid = state.currentUserId;
    final list = state.items.value ?? const [];
    if (uid.isEmpty) return;
    final unreadIds = list
        .where((n) => !n.isReadBy(uid))
        .map((n) => n.id)
        .toList();
    if (unreadIds.isEmpty) return;
    final unreadSet = unreadIds.toSet();
    final olderState = ref.read(_olderNotificationsProvider);
    if (olderState.items.any((n) => unreadSet.contains(n.id))) {
      final updated = olderState.items
          .map(
            (n) => unreadSet.contains(n.id)
                ? n.copyWith(readBy: {...n.readBy, uid}.toList())
                : n,
          )
          .toList();
      ref.read(_olderNotificationsProvider.notifier).setState(
            _OlderNotificationsState(
              items: updated,
              hasMore: olderState.hasMore,
              isLoadingMore: olderState.isLoadingMore,
              seededHasMore: olderState.seededHasMore,
            ),
          );
    }
    await ref
        .read(notificationRepositoryProvider)
        .markAllRead(notificationIds: unreadIds, uid: uid);
  }

  void retry() {
    ref.read(_olderNotificationsProvider.notifier).reset();
    ref.invalidate(notificationsStreamProvider);
  }
}

final notificationsViewModelProvider =
    NotifierProvider.autoDispose<NotificationsViewModel, NotificationsState>(
  NotificationsViewModel.new,
);
