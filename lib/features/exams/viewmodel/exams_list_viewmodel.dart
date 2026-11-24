import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../model/exam.dart';
import '../model/exam_repository.dart';

sealed class ExamListRow {
  const ExamListRow();
}

class ExamDayHeaderRow extends ExamListRow {
  const ExamDayHeaderRow(this.label);
  final String label;
}

class ExamItemRow extends ExamListRow {
  const ExamItemRow(this.exam);
  final Exam exam;
}

class ExamsListState {
  const ExamsListState({
    required this.isExamOfficer,
    required this.now,
    required this.rows,
  });

  final bool isExamOfficer;
  final DateTime now;
  final AsyncValue<List<ExamListRow>> rows;

  String get title => isExamOfficer ? 'All exams' : 'My exams';
}

class ExamsListViewModel extends Notifier<ExamsListState> {
  @override
  ExamsListState build() {
    final isExamOfficer = ref.watch(currentUserProvider)?.role == UserRole.examOfficer;
    final now = ref.watch(nowProvider);
    final rowsAsync = ref.watch(visibleExamsProvider).whenData((exams) {
      // Hide past days; keep today's completed exams for context.
      final startOfToday = DateTime(now.year, now.month, now.day);
      final visible = exams.where((e) => !e.endAt.isBefore(startOfToday)).toList();
      return _groupByDay(visible, now);
    });
    return ExamsListState(isExamOfficer: isExamOfficer, now: now, rows: rowsAsync);
  }

  Future<void> refresh() => ref.refresh(visibleExamsProvider.future);

  void retry() => ref.invalidate(visibleExamsProvider);

  static List<ExamListRow> _groupByDay(List<Exam> exams, DateTime now) {
    final rows = <ExamListRow>[];
    String? current;
    for (final e in exams) {
      final label = Fmt.relativeDay(e.startAt, now);
      if (label != current) {
        rows.add(ExamDayHeaderRow(label));
        current = label;
      }
      rows.add(ExamItemRow(e));
    }
    return rows;
  }
}

final examsListViewModelProvider =
    NotifierProvider.autoDispose<ExamsListViewModel, ExamsListState>(
        ExamsListViewModel.new);
