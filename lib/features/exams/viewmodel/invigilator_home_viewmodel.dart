import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../model/exam.dart';
import '../model/exam_repository.dart';

class InvigilatorHomeState {
  const InvigilatorHomeState({
    required this.user,
    required this.now,
    required this.exams,
  });

  final AppUser? user;
  final DateTime now;
  final AsyncValue<InvigilatorHomeData> exams;
}

class InvigilatorHomeData {
  const InvigilatorHomeData({
    required this.ongoing,
    required this.upcomingPreview,
    required this.hasUpcoming,
  });

  final List<Exam> ongoing;
  final List<Exam> upcomingPreview;
  final bool hasUpcoming;
}

class InvigilatorHomeViewModel extends Notifier<InvigilatorHomeState> {
  static const _upcomingPreviewLimit = 3;

  @override
  InvigilatorHomeState build() {
    final user = ref.watch(currentUserProvider);
    final now = ref.watch(nowProvider);
    final examsAsync = ref.watch(visibleExamsProvider).whenData((all) {
      final ongoing = all.where((e) => e.statusAt(now) == ExamStatus.ongoing).toList();
      final upcoming = all.where((e) => e.statusAt(now) == ExamStatus.upcoming).toList();
      return InvigilatorHomeData(
        ongoing: ongoing,
        upcomingPreview: upcoming.take(_upcomingPreviewLimit).toList(),
        hasUpcoming: upcoming.isNotEmpty,
      );
    });
    return InvigilatorHomeState(user: user, now: now, exams: examsAsync);
  }

  Future<void> refresh() => ref.refresh(visibleExamsProvider.future);

  void retry() => ref.invalidate(visibleExamsProvider);
}

final invigilatorHomeViewModelProvider =
    NotifierProvider.autoDispose<InvigilatorHomeViewModel, InvigilatorHomeState>(
        InvigilatorHomeViewModel.new);
