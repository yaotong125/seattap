import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../model/app_notification.dart';
import '../viewmodel/notifications_viewmodel.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      ref.read(notificationsViewModelProvider.notifier).loadMore();
    }
  }

  IconData _iconFor(AppNotificationType type) => switch (type) {
        AppNotificationType.scheduleImport => Icons.event_available_outlined,
        AppNotificationType.examUpdate => Icons.update_rounded,
        AppNotificationType.chatMessage => Icons.chat_bubble_outline_rounded,
        AppNotificationType.general => Icons.notifications_none_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsViewModelProvider);
    final vm = ref.read(notificationsViewModelProvider.notifier);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: vm.markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: state.items.when(
        skipLoadingOnRefresh: true,
        loading: () => const NotificationsSkeleton(),
        error: (_, _) => Center(
          child: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn\'t load notifications',
            message: 'Check your connection and try again.',
            actionLabel: 'Retry',
            onAction: vm.retry,
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: vm.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  EmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'You\'re all caught up',
                    message: 'Schedule and venue updates will appear here.',
                  ),
                ],
              ),
            );
          }

          final showFooter = state.hasMore || state.isLoadingMore;
          return RefreshIndicator(
            onRefresh: vm.refresh,
            child: ListView.separated(
              controller: _scrollCtrl,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.length + (showFooter ? 1 : 0),
              separatorBuilder: (_, _) =>
                  const Divider(indent: Gap.xl, endIndent: Gap.xl),
              itemBuilder: (context, index) {
                if (index >= items.length) {
                  return Padding(
                    key: const ValueKey('notifications-load-more'),
                    padding: const EdgeInsets.symmetric(vertical: Gap.md),
                    child: Center(
                      child: state.isLoadingMore
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : TextButton(
                              onPressed: vm.loadMore,
                              child: const Text('Load more'),
                            ),
                    ),
                  );
                }

                final item = items[index];
                final isUnread =
                    state.currentUserId.isNotEmpty && !item.isReadBy(state.currentUserId);
                final t = Theme.of(context).textTheme;
                final timeLabel =
                    '${Fmt.relativeDay(item.createdAt, now)} · ${Fmt.time(item.createdAt)}';

                return InkWell(
                  key: ValueKey('notification-item-${item.id}'),
                  onTap: () async {
                    await vm.markRead(item);
                    if (!context.mounted) return;
                    final examId = item.examId;
                    if (examId != null && examId.isNotEmpty) {
                      if (item.type == AppNotificationType.chatMessage) {
                        context.push(Routes.examChat(examId));
                      } else {
                        context.push(Routes.exam(examId));
                      }
                    }
                  },
                  child: Container(
                    color: isUnread
                        ? AppColors.infoBg.withValues(alpha: 0.25)
                        : AppColors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.xl,
                      vertical: Gap.md,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isUnread
                                ? AppColors.action.withValues(alpha: 0.12)
                                : AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(Radii.input),
                          ),
                          child: Icon(
                            _iconFor(item.type),
                            size: 20,
                            color: isUnread ? AppColors.action : AppColors.gray,
                          ),
                        ),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: t.bodyMedium?.copyWith(
                                        fontWeight:
                                            isUnread ? FontWeight.w600 : FontWeight.w500,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  if (isUnread) ...[
                                    const SizedBox(width: Gap.sm),
                                    Container(
                                      key: ValueKey('notification-unread-dot-${item.id}'),
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: AppColors.action,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (item.body.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  item.body,
                                  style: t.bodySmall?.copyWith(
                                    color: AppColors.gray,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                timeLabel,
                                style: t.bodySmall?.copyWith(
                                  fontSize: 11,
                                  color: AppColors.grayTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
