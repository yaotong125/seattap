import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/radial_charts.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../../current_exam/view/current_exam_page.dart';
import '../model/exam.dart';
import '../viewmodel/exam_details_viewmodel.dart';
import 'widgets/exam_widgets.dart';

enum _ExamDetailsMenuAction {
  manageCurrentExam,
  allocateSeatsManually,
}

/// Exam details screen. Invigilators get an overflow menu for
/// Manage Current Exam (ongoing) and Allocate Seats Manually (upcoming/ongoing).
class ExamDetailsPage extends ConsumerWidget {
  const ExamDetailsPage({super.key, required this.examId});
  final String examId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailsAsync = ref.watch(examDetailsViewModelProvider(examId));
    final currentUser = ref.watch(currentUserProvider);
    final t = Theme.of(context).textTheme;

    final details = detailsAsync.value;
    final isInvigilator = currentUser?.role != UserRole.examOfficer;
    final canManageCurrent =
        isInvigilator && details != null && details.status == ExamStatus.ongoing;
    final canAllocateSeats = isInvigilator &&
        details != null &&
        (details.status == ExamStatus.ongoing || details.status == ExamStatus.upcoming);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exam Details'),
        actions: [
          if (canManageCurrent || canAllocateSeats)
            PopupMenuButton<_ExamDetailsMenuAction>(
              key: const ValueKey('exam-details-ellipsis-menu'),
              tooltip: 'Exam actions',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) {
                switch (action) {
                  case _ExamDetailsMenuAction.manageCurrentExam:
                    context.push(Routes.currentExam(details.exam.id));
                  case _ExamDetailsMenuAction.allocateSeatsManually:
                    context.push(Routes.allocateSeats(details.exam.id));
                }
              },
              itemBuilder: (_) => [
                if (canManageCurrent)
                  const PopupMenuItem(
                    value: _ExamDetailsMenuAction.manageCurrentExam,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.event_seat_outlined, size: 19, color: AppColors.ink),
                        SizedBox(width: Gap.sm),
                        Flexible(
                          child: Text(
                            'Manage Current Exam',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (canAllocateSeats)
                  const PopupMenuItem(
                    value: _ExamDetailsMenuAction.allocateSeatsManually,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.grid_view_rounded, size: 19, color: AppColors.ink),
                        SizedBox(width: Gap.sm),
                        Flexible(
                          child: Text(
                            'Allocate Seats Manually',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: detailsAsync.when(
        loading: () => const ExamDetailsSkeleton(),
        error: (_, _) => Center(
          child: ExamsErrorState(
            onRetry: () => ref.invalidate(examDetailsViewModelProvider(examId)),
          ),
        ),
        data: (details) {
          if (details == null) {
            return const Center(
              child: EmptyState(icon: Icons.search_off, title: 'Exam not found'),
            );
          }
          final exam = details.exam;

          return ListView(
            padding: const EdgeInsets.all(Gap.xl),
            children: [
              switch (details.status) {
                ExamStatus.ongoing =>
                  const StatusBadge(label: 'Current', tone: BadgeTone.success),
                ExamStatus.upcoming =>
                  const StatusBadge(label: 'Upcoming', tone: BadgeTone.info),
                ExamStatus.completed => const StatusBadge(label: 'Completed'),
              },
              const SizedBox(height: Gap.lg),
              if (exam.courseCodesDisplay.isNotEmpty) Text(exam.courseCodesDisplay, style: t.bodySmall),
              const SizedBox(height: Gap.xs),
              Text(exam.courseName, style: t.headlineSmall),
              const SizedBox(height: Gap.xl),
              const Divider(),
              InfoRow(
                icon: Icons.calendar_today_outlined,
                label: 'Date',
                value: Fmt.relativeDay(exam.startAt, details.now),
              ),
              InfoRow(
                icon: Icons.schedule,
                label: 'Time',
                value: Fmt.timeRange(exam.startAt, exam.endAt),
              ),
              InfoRow(icon: Icons.place_outlined, label: 'Venue', value: exam.venue),
              InfoRow(
                icon: Icons.groups_outlined,
                label: 'Invigilators',
                value: '${details.invigilatorCount}',
              ),
              const Divider(),
              const SizedBox(height: Gap.xl),
              ExamAttendanceRadialCard(
                checkedIn: exam.checkedIn,
                totalSeats: exam.totalSeats,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Live session management route for ongoing exams.
class OngoingExamDetailsPage extends StatelessWidget {
  const OngoingExamDetailsPage({super.key, required this.examId});
  final String examId;

  @override
  Widget build(BuildContext context) => CurrentExamPage(examId: examId);
}
