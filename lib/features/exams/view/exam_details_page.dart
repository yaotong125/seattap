import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../model/exam.dart';
import '../viewmodel/exam_details_viewmodel.dart';
import 'widgets/exam_widgets.dart';

/// General read-only exam details screen accessed from the Exams list.
class ExamDetailsPage extends ConsumerWidget {
  const ExamDetailsPage({super.key, required this.examId});
  final String examId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailsAsync = ref.watch(examDetailsViewModelProvider(examId));
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Exam details')),
      body: detailsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: ExamsErrorState(onRetry: () => ref.invalidate(examDetailsViewModelProvider(examId))),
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
                ExamStatus.ongoing => const StatusBadge(label: 'Ongoing', tone: BadgeTone.success),
                ExamStatus.upcoming => const StatusBadge(label: 'Upcoming', tone: BadgeTone.info),
                ExamStatus.completed => const StatusBadge(label: 'Completed'),
              },
              const SizedBox(height: Gap.lg),
              if (exam.courseCode.isNotEmpty) Text(exam.courseCode, style: t.bodySmall),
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
              SeatProgress(exam: exam),
            ],
          );
        },
      ),
    );
  }
}

/// Invigilator exam management screen accessed by tapping the "Ongoing Exam"
/// card on Invigilator: Home. Dedicated solely to session management (Sprint 2
/// placeholder), with general exam details kept on [ExamDetailsPage].
class OngoingExamDetailsPage extends StatelessWidget {
  const OngoingExamDetailsPage({super.key, required this.examId});
  final String examId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ongoing Exam Details')),
      body: const Center(
        child: EmptyState(
          icon: Icons.qr_code_scanner_outlined,
          title: 'Manage exam',
          message: 'Attendance scanning, seat management, and live invigilation tools '
              'will be available here in Sprint 2.',
        ),
      ),
    );
  }
}
