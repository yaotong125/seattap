import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sprint 1 placeholder state for notifications.
class NotificationsState {
  const NotificationsState({this.items = const []});
  final List<String> items;
}

final notificationsViewModelProvider =
    Provider.autoDispose<NotificationsState>((_) => const NotificationsState());
