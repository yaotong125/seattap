import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../model/exam.dart';
import '../model/exam_repository.dart';

class ExamOfficerDashboardState {
  const ExamOfficerDashboardState({
    required this.user,
    required this.now,
    required this.exams,
  });

  final AppUser? user;
  final DateTime now;
  final AsyncValue<ExamOfficerDashboardData> exams;
}

class ExamOfficerDashboardData {
  const ExamOfficerDashboardData({
    required this.todayExams,
    required this.ongoingCount,
    required this.invigilatorCount,
  });

  final List<Exam> todayExams;
  final int ongoingCount;
  final int invigilatorCount;
}

class ExamOfficerDashboardViewModel extends Notifier<ExamOfficerDashboardState> {
  @override
  ExamOfficerDashboardState build() {
    final user = ref.watch(currentUserProvider);
    final now = ref.watch(nowProvider);
    final examsAsync = ref.watch(visibleExamsProvider).whenData((all) {
      final today = all.where((e) => e.isOnDay(now)).toList();
      final ongoing = today.where((e) => e.statusAt(now) == ExamStatus.ongoing).length;
      return ExamOfficerDashboardData(
        todayExams: today,
        ongoingCount: ongoing,
        invigilatorCount: Exam.uniqueInvigilatorCount(today),
      );
    });
    return ExamOfficerDashboardState(user: user, now: now, exams: examsAsync);
  }

  Future<void> refresh() => ref.refresh(visibleExamsProvider.future);

  void retry() => ref.invalidate(visibleExamsProvider);
}

final examOfficerDashboardViewModelProvider =
    NotifierProvider.autoDispose<ExamOfficerDashboardViewModel, ExamOfficerDashboardState>(
        ExamOfficerDashboardViewModel.new);
