import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../model/exam.dart';
import '../model/exam_repository.dart';

enum ExamFilterStatus {
  all,
  ongoing,
  upcoming,
  completed;

  String get label => switch (this) {
        ExamFilterStatus.all => 'All',
        ExamFilterStatus.ongoing => 'Current',
        ExamFilterStatus.upcoming => 'Upcoming',
        ExamFilterStatus.completed => 'Completed',
      };
}

enum ExamFilterDatePreset {
  all,
  today,
  tomorrow,
  thisWeek,
  custom;

  String get label => switch (this) {
        ExamFilterDatePreset.all => 'All Dates',
        ExamFilterDatePreset.today => 'Today',
        ExamFilterDatePreset.tomorrow => 'Tomorrow',
        ExamFilterDatePreset.thisWeek => 'This Week',
        ExamFilterDatePreset.custom => 'Pick Date',
      };
}

enum ExamSortOrder {
  earliestFirst,
  latestFirst,
  courseCodeAsc;

  String get label => switch (this) {
        ExamSortOrder.earliestFirst => 'Earliest First',
        ExamSortOrder.latestFirst => 'Latest First',
        ExamSortOrder.courseCodeAsc => 'Course Code (A–Z)',
      };
}

class ExamsFilterCriteria {
  const ExamsFilterCriteria({
    this.status = ExamFilterStatus.all,
    this.datePreset = ExamFilterDatePreset.all,
    this.customDate,
    this.selectedVenues = const {},
    this.sortOrder = ExamSortOrder.earliestFirst,
  });

  final ExamFilterStatus status;
  final ExamFilterDatePreset datePreset;
  final DateTime? customDate;
  final Set<String> selectedVenues;
  final ExamSortOrder sortOrder;

  int get activeFilterCount {
    var count = 0;
    if (status != ExamFilterStatus.all) count++;
    if (datePreset != ExamFilterDatePreset.all) count++;
    count += selectedVenues.length;
    if (sortOrder != ExamSortOrder.earliestFirst) count++;
    return count;
  }

  bool get isDefault => activeFilterCount == 0;

  ExamsFilterCriteria copyWith({
    ExamFilterStatus? status,
    ExamFilterDatePreset? datePreset,
    DateTime? customDate,
    bool clearCustomDate = false,
    Set<String>? selectedVenues,
    ExamSortOrder? sortOrder,
  }) {
    return ExamsFilterCriteria(
      status: status ?? this.status,
      datePreset: datePreset ?? this.datePreset,
      customDate: clearCustomDate ? null : (customDate ?? this.customDate),
      selectedVenues: selectedVenues ?? this.selectedVenues,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
}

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
    this.hasMore = false,
    this.searchQuery = '',
    this.filter = const ExamsFilterCriteria(),
    this.availableVenues = const [],
    this.totalMatchingCount = 0,
  });

  final bool isExamOfficer;
  final DateTime now;
  final AsyncValue<List<ExamListRow>> rows;
  final bool hasMore;
  final String searchQuery;
  final ExamsFilterCriteria filter;
  final List<String> availableVenues;
  final int totalMatchingCount;

  String get title => 'Exams';

  bool get hasActiveSearchOrFilter =>
      searchQuery.trim().isNotEmpty || !filter.isDefault;
}

class _ExamsVisibleLimitNotifier extends Notifier<int> {
  @override
  int build() => ExamsListViewModel.pageSize;

  void increment() => state += ExamsListViewModel.pageSize;

  void reset() => state = ExamsListViewModel.pageSize;
}

class _ExamsSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;

  void clear() => state = '';
}

class _ExamsFilterNotifier extends Notifier<ExamsFilterCriteria> {
  @override
  ExamsFilterCriteria build() => const ExamsFilterCriteria();

  void setFilter(ExamsFilterCriteria next) => state = next;

  void reset() => state = const ExamsFilterCriteria();
}

final _examsVisibleLimitProvider =
    NotifierProvider.autoDispose<_ExamsVisibleLimitNotifier, int>(
  _ExamsVisibleLimitNotifier.new,
);

final _examsSearchQueryProvider =
    NotifierProvider.autoDispose<_ExamsSearchQueryNotifier, String>(
  _ExamsSearchQueryNotifier.new,
);

final _examsFilterProvider =
    NotifierProvider.autoDispose<_ExamsFilterNotifier, ExamsFilterCriteria>(
  _ExamsFilterNotifier.new,
);

/// Canonical venue filter label used by both the top-sheet chips and filtering logic.
String venueFilterLabel(Exam exam) {
  final hall = exam.hall.trim();
  if (hall.isNotEmpty) return hall;
  return exam.venue.trim();
}

class ExamsListViewModel extends Notifier<ExamsListState> {
  static const int pageSize = 20;

  @override
  ExamsListState build() {
    final isExamOfficer = ref.watch(currentUserProvider)?.role == UserRole.examOfficer;
    final now = ref.watch(nowProvider);
    final visibleLimit = ref.watch(_examsVisibleLimitProvider);
    final searchQuery = ref.watch(_examsSearchQueryProvider);
    final filter = ref.watch(_examsFilterProvider);

    var hasMore = false;
    var totalMatchingCount = 0;
    var availableVenues = const <String>[];

    final rowsAsync = ref.watch(visibleExamsProvider).whenData((exams) {
      final baseExams = _visibleScheduleExams(exams, now);
      availableVenues = _extractVenues(baseExams);

      final filtered = filterAndSortExams(
        exams: baseExams,
        now: now,
        searchQuery: searchQuery,
        filter: filter,
      );
      totalMatchingCount = filtered.length;
      hasMore = filtered.length > visibleLimit;
      final page = filtered.take(visibleLimit).toList();

      if (filter.sortOrder == ExamSortOrder.courseCodeAsc) {
        return [for (final e in page) ExamItemRow(e)];
      }
      return _groupByDay(page, now);
    });

    return ExamsListState(
      isExamOfficer: isExamOfficer,
      now: now,
      rows: rowsAsync,
      hasMore: hasMore,
      searchQuery: searchQuery,
      filter: filter,
      availableVenues: availableVenues,
      totalMatchingCount: totalMatchingCount,
    );
  }

  /// Counts matches for a draft filter inside the top sheet (`Apply (N)` CTA).
  int countMatches(ExamsFilterCriteria draft) {
    final exams = ref.read(visibleExamsProvider).value;
    if (exams == null) return 0;
    final now = ref.read(nowProvider);
    final query = ref.read(_examsSearchQueryProvider);
    final baseExams = _visibleScheduleExams(exams, now);
    return filterAndSortExams(
      exams: baseExams,
      now: now,
      searchQuery: query,
      filter: draft,
    ).length;
  }

  void setSearchQuery(String query) {
    ref.read(_examsSearchQueryProvider.notifier).setQuery(query);
    ref.read(_examsVisibleLimitProvider.notifier).reset();
  }

  void applyFilter(ExamsFilterCriteria next) {
    ref.read(_examsFilterProvider.notifier).setFilter(next);
    ref.read(_examsVisibleLimitProvider.notifier).reset();
  }

  void resetFilters() {
    ref.read(_examsFilterProvider.notifier).reset();
    ref.read(_examsVisibleLimitProvider.notifier).reset();
  }

  void clearStatusFilter() {
    applyFilter(state.filter.copyWith(status: ExamFilterStatus.all));
  }

  void clearDateFilter() {
    applyFilter(
      state.filter.copyWith(
        datePreset: ExamFilterDatePreset.all,
        clearCustomDate: true,
      ),
    );
  }

  void removeVenueFilter(String venue) {
    final nextVenues = Set<String>.of(state.filter.selectedVenues)..remove(venue);
    applyFilter(state.filter.copyWith(selectedVenues: nextVenues));
  }

  void clearSortOrder() {
    applyFilter(state.filter.copyWith(sortOrder: ExamSortOrder.earliestFirst));
  }

  void clearAllSearchAndFilters() {
    ref.read(_examsSearchQueryProvider.notifier).clear();
    ref.read(_examsFilterProvider.notifier).reset();
    ref.read(_examsVisibleLimitProvider.notifier).reset();
  }

  void loadMore() {
    if (!state.hasMore) return;
    ref.read(_examsVisibleLimitProvider.notifier).increment();
  }

  Future<void> refresh() {
    ref.read(examRepositoryProvider).clearVenueCache();
    ref.read(_examsVisibleLimitProvider.notifier).reset();
    return ref.refresh(visibleExamsProvider.future).then((_) {});
  }

  void retry() {
    ref.read(examRepositoryProvider).clearVenueCache();
    ref.read(_examsVisibleLimitProvider.notifier).reset();
    ref.invalidate(visibleExamsProvider);
  }

  /// Hide past days; keep today's completed exams for context.
  static List<Exam> _visibleScheduleExams(List<Exam> exams, DateTime now) {
    final startOfToday = DateTime(now.year, now.month, now.day);
    return exams.where((e) => !e.endAt.isBefore(startOfToday)).toList();
  }

  static List<String> _extractVenues(List<Exam> exams) {
    final venues = <String>{
      for (final e in exams)
        if (venueFilterLabel(e).isNotEmpty) venueFilterLabel(e),
    };
    return venues.toList()..sort();
  }

  static List<Exam> filterAndSortExams({
    required List<Exam> exams,
    required DateTime now,
    required String searchQuery,
    required ExamsFilterCriteria filter,
  }) {
    final q = searchQuery.trim().toLowerCase();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final tomorrow = startOfToday.add(const Duration(days: 1));
    final weekEndExclusive = startOfToday.add(const Duration(days: 7));

    final filtered = exams.where((exam) {
      // Text search across course code(s), name, venue/building/hall, and sections.
      if (q.isNotEmpty) {
        final codeMatch = exam.courseCode.toLowerCase().contains(q) ||
            exam.courseCodes.any((c) => c.toLowerCase().contains(q));
        final nameMatch = exam.courseName.toLowerCase().contains(q);
        final venueMatch = exam.venue.toLowerCase().contains(q) ||
            exam.building.toLowerCase().contains(q) ||
            exam.hall.toLowerCase().contains(q);
        final sectionMatch = exam.sections.any((s) => s.toLowerCase().contains(q));
        if (!codeMatch && !nameMatch && !venueMatch && !sectionMatch) {
          return false;
        }
      }

      // Status filter.
      if (filter.status != ExamFilterStatus.all) {
        final st = exam.statusAt(now);
        final matches = switch (filter.status) {
          ExamFilterStatus.all => true,
          ExamFilterStatus.ongoing => st == ExamStatus.ongoing,
          ExamFilterStatus.upcoming => st == ExamStatus.upcoming,
          ExamFilterStatus.completed => st == ExamStatus.completed,
        };
        if (!matches) return false;
      }

      // Date filter.
      switch (filter.datePreset) {
        case ExamFilterDatePreset.all:
          break;
        case ExamFilterDatePreset.today:
          if (!exam.isOnDay(startOfToday)) return false;
        case ExamFilterDatePreset.tomorrow:
          if (!exam.isOnDay(tomorrow)) return false;
        case ExamFilterDatePreset.thisWeek:
          final examDay = DateTime(exam.startAt.year, exam.startAt.month, exam.startAt.day);
          if (examDay.isBefore(startOfToday) || !examDay.isBefore(weekEndExclusive)) {
            return false;
          }
        case ExamFilterDatePreset.custom:
          if (filter.customDate != null && !exam.isOnDay(filter.customDate!)) {
            return false;
          }
      }

      // Venue multi-select filter.
      if (filter.selectedVenues.isNotEmpty &&
          !filter.selectedVenues.contains(venueFilterLabel(exam))) {
        return false;
      }

      return true;
    }).toList();

    switch (filter.sortOrder) {
      case ExamSortOrder.earliestFirst:
        filtered.sort((a, b) => a.startAt.compareTo(b.startAt));
      case ExamSortOrder.latestFirst:
        filtered.sort((a, b) => b.startAt.compareTo(a.startAt));
      case ExamSortOrder.courseCodeAsc:
        filtered.sort((a, b) {
          final cmp = a.courseCode.compareTo(b.courseCode);
          return cmp != 0 ? cmp : a.startAt.compareTo(b.startAt);
        });
    }

    return filtered;
  }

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
