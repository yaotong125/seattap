import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../model/exam.dart';
import '../model/exam_repository.dart';

class ExamDetailsData {
  const ExamDetailsData({
    required this.exam,
    required this.status,
    required this.invigilatorCount,
    required this.now,
  });

  final Exam exam;
  final ExamStatus status;
  final int invigilatorCount;
  final DateTime now;
}

final examDetailsViewModelProvider =
    Provider.autoDispose.family<AsyncValue<ExamDetailsData?>, String>((ref, examId) {
  final now = ref.watch(nowProvider);
  final examAsync = ref.watch(examProvider(examId));
  final allExams = ref.watch(allExamsProvider).value;

  return examAsync.whenData((exam) {
    if (exam == null) return null;
    final dayExams = allExams?.where((e) => e.isOnDay(exam.startAt)).toList();
    final invigilatorCount = (dayExams != null && dayExams.isNotEmpty)
        ? Exam.uniqueInvigilatorCount(dayExams)
        : exam.invigilatorIds.length;
    return ExamDetailsData(
      exam: exam,
      status: exam.statusAt(now),
      invigilatorCount: invigilatorCount,
      now: now,
    );
  });
});
