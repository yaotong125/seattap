import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../viewmodel/exams_list_viewmodel.dart';
import 'widgets/exam_widgets.dart';

/// Sprint 1 placeholder: a plain chronological list, grouped by day.
/// Shared by "Invigilator: Exams" (assigned only) and "Exam Officer: Exams" (all).
class ExamsListPage extends ConsumerWidget {
  const ExamsListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(examsListViewModelProvider);
    final vm = ref.read(examsListViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(state.title), automaticallyImplyLeading: false),
      body: state.rows.when(
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: ExamsErrorState(onRetry: vm.retry)),
        data: (rows) {
          if (rows.isEmpty) {
            return const Center(
              child: EmptyState(
                icon: Icons.event_note_outlined,
                title: 'No exams scheduled',
                message: 'Upcoming sessions will appear here.',
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: vm.refresh,
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: Gap.xl),
              itemCount: rows.length,
              itemBuilder: (_, i) => switch (rows[i]) {
                ExamDayHeaderRow(:final label) => Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.sm),
                    child: Text(label.toUpperCase(),
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: AppColors.gray, letterSpacing: 0.4)),
                  ),
                ExamItemRow(:final exam) => ExamTile(exam: exam, now: state.now),
              },
            ),
          );
        },
      ),
    );
  }
}
