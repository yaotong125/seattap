import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../core/widgets/radial_charts.dart';
import '../../../auth/model/app_user.dart';
import '../../../notifications/model/notification_repository.dart';
import '../../model/exam.dart';

/// Shared home scaffold for Invigilator Home and Exam Officer Dashboard.
class ExamHomeScaffold<T> extends StatelessWidget {
  const ExamHomeScaffold({
    super.key,
    required this.user,
    required this.now,
    required this.dataAsync,
    required this.onRefresh,
    required this.onRetry,
    required this.sliversBuilder,
    this.loadingSliver,
  });

  final AppUser user;
  final DateTime now;
  final AsyncValue<T> dataAsync;
  final Future<void> Function() onRefresh;
  final VoidCallback onRetry;
  final List<Widget> Function(T data) sliversBuilder;
  final Widget? loadingSliver;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: HomeHeader(user: user, now: now),
              ),
              ...dataAsync.when(
                skipLoadingOnRefresh: true,
                loading: () => [
                  loadingSliver ??
                      const SliverToBoxAdapter(child: ExamCardSkeletonList(itemCount: 3)),
                ],
                error: (_, _) => [
                  SliverToBoxAdapter(child: ExamsErrorState(onRetry: onRetry)),
                ],
                data: sliversBuilder,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Greeting + Bell (→ Notifications) + Avatar (→ Profile), shared by both homes.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key, required this.user, required this.now});

  final AppUser user;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.md, Gap.lg),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${Fmt.greeting(now)}, ${user.firstName}',
              style: t.titleLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Semantics(
                button: true,
                label: unreadCount > 0
                    ? 'Notifications, $unreadCount unread'
                    : 'Notifications',
                child: IconButton(
                  tooltip: 'Notifications',
                  icon: const Icon(Icons.notifications_none_rounded),
                  onPressed: () => context.push(Routes.notifications),
                ),
              ),
              if (unreadCount > 0)
                Positioned(
                  top: 10,
                  right: 10,
                  child: IgnorePointer(
                    child: Container(
                      key: const ValueKey('bell-unread-badge'),
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: AppColors.action,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 1.5),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: Gap.xs),
          Semantics(
            button: true,
            label: 'Profile',
            child: InkResponse(
              radius: 24,
              onTap: () => context.push(Routes.profile),
              child: Padding(
                padding: const EdgeInsets.all(Gap.xs),
                child: UserAvatar(name: user.displayName, photoUrl: user.photoUrl, size: 36),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Highlighted card for the exam in progress.
class OngoingExamCard extends StatelessWidget {
  const OngoingExamCard({super.key, required this.exam});
  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      onTap: () => context.push(Routes.ongoingExam(exam.id)),
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (exam.courseCodesDisplay.isNotEmpty)
                Text(exam.courseCodesDisplay, style: t.bodySmall),
              if (exam.courseCodesDisplay.isNotEmpty) const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(
                  Fmt.timeRange(exam.startAt, exam.endAt),
                  style: t.bodySmall,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          Text(exam.courseName, style: t.titleLarge),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 16, color: AppColors.gray),
              const SizedBox(width: Gap.xs),
              Expanded(child: Text(exam.venue, style: t.bodyMedium?.copyWith(color: AppColors.gray))),
            ],
          ),
          const SizedBox(height: Gap.xl),
          SeatProgress(exam: exam),
        ],
      ),
    );
  }
}

class SeatProgress extends StatelessWidget {
  const SeatProgress({super.key, required this.exam});
  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Seats checked in', style: t.bodySmall),
            const Spacer(),
            Text('${exam.checkedIn} / ${exam.totalSeats}',
                style: t.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                )),
          ],
        ),
        const SizedBox(height: Gap.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: exam.checkInRatio,
            minHeight: 8,
            color: TrafficLightProgress.colorForRatio(exam.checkInRatio),
            backgroundColor: AppColors.surfaceMuted,
            semanticsLabel: 'Seats checked in',
          ),
        ),
      ],
    );
  }
}

/// Compact row for an exam in a list.
class ExamTile extends StatelessWidget {
  const ExamTile({super.key, required this.exam, required this.now});
  final Exam exam;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final status = exam.statusAt(now);
    return InkWell(
      onTap: () => context.push(Routes.exam(exam.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.md),
        child: Row(
          children: [
            _DateBlock(date: exam.startAt),
            const SizedBox(width: Gap.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exam.courseName,
                      style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    '${exam.courseCodesDisplay.isEmpty ? '' : '${exam.courseCodesDisplay} · '}'
                    '${Fmt.time(exam.startAt)} · ${exam.venue}',
                    style: t.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (status != ExamStatus.upcoming) ...[
              const SizedBox(width: Gap.sm),
              status == ExamStatus.ongoing
                  ? const StatusBadge(label: 'Current', tone: BadgeTone.success)
                  : const StatusBadge(label: 'Completed'),
            ],
          ],
        ),
      ),
    );
  }
}

class _DateBlock extends StatelessWidget {
  const _DateBlock({required this.date});
  final DateTime date;

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(_months[date.month - 1].toUpperCase(),
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.gray, height: 1.2)),
          Text('${date.day}',
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.2,
                  fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}

/// Loading / error wrapper for exam lists in slivers.
class ExamsErrorState extends StatelessWidget {
  const ExamsErrorState({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Couldn\'t load exams',
        message: 'Check your connection and try again.',
        actionLabel: 'Retry',
        onAction: onRetry,
      );
}
