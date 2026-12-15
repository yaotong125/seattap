import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../auth/model/app_user.dart';
import '../../model/exam.dart';

/// Shared home scaffold for Invigilator Home and Exam Officer Dashboard.
class ExamHomeScaffold<T> extends StatelessWidget {
  const ExamHomeScaffold({
    super.key,
    required this.user,
    required this.now,
    required this.subtitle,
    required this.dataAsync,
    required this.onRefresh,
    required this.onRetry,
    required this.sliversBuilder,
  });

  final AppUser user;
  final DateTime now;
  final String subtitle;
  final AsyncValue<T> dataAsync;
  final Future<void> Function() onRefresh;
  final VoidCallback onRetry;
  final List<Widget> Function(T data) sliversBuilder;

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
                child: HomeHeader(user: user, now: now, subtitle: subtitle),
              ),
              ...dataAsync.when(
                skipLoadingOnRefresh: true,
                loading: () => const [
                  SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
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
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.user, required this.now, required this.subtitle});

  final AppUser user;
  final DateTime now;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.md, Gap.lg),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${Fmt.greeting(now)}, ${user.firstName}',
                    style: t.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: Gap.xs),
                Text(subtitle, style: t.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => context.push(Routes.notifications),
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
              const StatusBadge(label: 'Current', tone: BadgeTone.success),
              const Spacer(),
              Text(Fmt.timeRange(exam.startAt, exam.endAt), style: t.bodySmall),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Text(exam.courseCode, style: t.bodySmall),
          const SizedBox(height: Gap.xs),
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
                style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
          ],
        ),
        const SizedBox(height: Gap.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: exam.checkInRatio,
            minHeight: 8,
            color: AppColors.success,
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
                    '${exam.courseCode.isEmpty ? '' : '${exam.courseCode} · '}'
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
                  fontSize: 18, fontWeight: FontWeight.w500, color: AppColors.ink, height: 1.2)),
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
