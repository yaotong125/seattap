import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/external_launcher_service.dart';
import '../model/current_exam_repository.dart';
import '../model/sprint2_models.dart';
import 'current_exam_viewmodel.dart';

class AbsenteeEntry {
  const AbsenteeEntry({
    required this.student,
    required this.sectionCode,
    required this.sectionLabel,
  });

  final Student student;
  final String sectionCode;
  final String sectionLabel;
}

class SectionAttendanceSummary {
  const SectionAttendanceSummary({
    required this.sectionCode,
    required this.sectionLabel,
    required this.present,
    required this.total,
    required this.absentees,
  });

  final String sectionCode;
  final String sectionLabel;
  final int present;
  final int total;
  final List<AbsenteeEntry> absentees;

  int get absent => (total - present).clamp(0, total);
  double get ratio => total <= 0 ? 0 : (present / total).clamp(0.0, 1.0);
  int get percentage => (ratio * 100).round();
}

class AttendanceOverviewData {
  const AttendanceOverviewData({
    required this.session,
    required this.overallPresent,
    required this.overallTotal,
    required this.sections,
    required this.allAbsentees,
  });

  final ExamSessionInfo session;
  final int overallPresent;
  final int overallTotal;
  final List<SectionAttendanceSummary> sections;
  final List<AbsenteeEntry> allAbsentees;

  int get overallAbsent => (overallTotal - overallPresent).clamp(0, overallTotal);
  double get overallRatio =>
      overallTotal <= 0 ? 0 : (overallPresent / overallTotal).clamp(0.0, 1.0);
  int get overallPercentage => (overallRatio * 100).round();
}

class AttendanceCountsSummary {
  const AttendanceCountsSummary({
    required this.session,
    required this.overallPresent,
    required this.overallEnrolled,
    required this.sections,
  });

  final ExamSessionInfo session;
  final int overallPresent;
  final int overallEnrolled;
  final List<SectionAttendanceSummary> sections;

  int get overallTotal => overallEnrolled;
  int get overallAbsent => (overallEnrolled - overallPresent).clamp(0, overallEnrolled);
  double get overallRatio =>
      overallEnrolled <= 0 ? 0 : (overallPresent / overallEnrolled).clamp(0.0, 1.0);
  int get overallPercentage => (overallRatio * 100).round();
}

/// Lightweight provider powered by server-side Firestore `count()` AggregateQueries
/// so [AttendancePage] renders live metrics without downloading full student rosters.
final attendanceCountsSummaryProvider =
    FutureProvider.autoDispose.family<AttendanceCountsSummary?, String>((ref, examId) async {
  final session = await ref.watch(examSessionStreamProvider(examId).future);
  if (session == null) return null;
  // Re-run aggregation counts whenever live attendances change.
  ref.watch(examAttendancesStreamProvider(examId));

  final counts =
      await ref.watch(currentExamRepositoryProvider).fetchAttendanceAggregations(session);

  final sectionCodes = <String>{
    for (final s in session.sections)
      if (normalizeSectionCode(s).isNotEmpty) normalizeSectionCode(s),
    ...counts.enrolledBySection.keys,
    ...counts.presentBySection.keys,
  }.toList()
    ..sort();

  final sections = <SectionAttendanceSummary>[
    for (final secCode in sectionCodes)
      SectionAttendanceSummary(
        sectionCode: secCode,
        sectionLabel: formatSectionLabel(secCode),
        present: counts.presentBySection[secCode] ?? 0,
        total: (counts.enrolledBySection[secCode] ?? 0) > 0
            ? counts.enrolledBySection[secCode]!
            : (counts.presentBySection[secCode] ?? 0),
        absentees: const [],
      ),
  ];

  final overallTotal = counts.overallEnrolled > 0
      ? counts.overallEnrolled
      : (session.totalCapacity > counts.overallPresent
          ? session.totalCapacity
          : counts.overallPresent);

  return AttendanceCountsSummary(
    session: session,
    overallPresent: counts.overallPresent,
    overallEnrolled: overallTotal,
    sections: sections,
  );
});

final enrolledRosterProvider =
    FutureProvider.autoDispose.family<List<EnrolledStudentEntry>, String>((ref, examId) async {
  final session = await ref.watch(examSessionStreamProvider(examId).future);
  if (session == null) return const [];
  return ref.watch(currentExamRepositoryProvider).fetchEnrolledRoster(session);
});

/// Retained client-side join used by [ContactAbsenteesPage] because Firestore
/// aggregation queries cannot execute a cross-collection anti-join (`NOT IN`)
/// returning absentee student names and phone numbers.
final attendanceOverviewProvider =
    Provider.autoDispose.family<AsyncValue<AttendanceOverviewData?>, String>((ref, examId) {
  final sessionAsync = ref.watch(examSessionStreamProvider(examId));
  final attendancesAsync = ref.watch(examAttendancesStreamProvider(examId));
  final rosterAsync = ref.watch(enrolledRosterProvider(examId));

  if (sessionAsync.isLoading || attendancesAsync.isLoading || rosterAsync.isLoading) {
    return const AsyncValue.loading();
  }
  if (sessionAsync.hasError) {
    return AsyncValue.error(sessionAsync.error!, sessionAsync.stackTrace!);
  }
  if (attendancesAsync.hasError) {
    return AsyncValue.error(attendancesAsync.error!, attendancesAsync.stackTrace!);
  }
  if (rosterAsync.hasError) {
    return AsyncValue.error(rosterAsync.error!, rosterAsync.stackTrace!);
  }

  final session = sessionAsync.value;
  if (session == null) return const AsyncValue.data(null);

  final attendances = attendancesAsync.value ?? const [];
  final roster = rosterAsync.value ?? const [];

  final presentMatricIds = attendances.map((a) => a.matricId).toSet();

  // Collect ordered section codes from exam.sections, roster, and live attendances.
  final sectionCodes = <String>{
    for (final s in session.sections)
      if (normalizeSectionCode(s).isNotEmpty) normalizeSectionCode(s),
    for (final r in roster)
      if (r.section.isNotEmpty) r.section,
    for (final a in attendances)
      if (a.section.isNotEmpty) a.section,
  }.toList()
    ..sort();

  final sections = <SectionAttendanceSummary>[];
  final allAbsentees = <AbsenteeEntry>[];

  for (final secCode in sectionCodes) {
    final secLabel = formatSectionLabel(secCode);
    final secRoster = roster.where((r) => r.section == secCode).toList();
    final presentFromAtt = attendances.where((a) => a.section == secCode).length;

    if (secRoster.isNotEmpty) {
      var presentCount = 0;
      final secAbsentees = <AbsenteeEntry>[];
      for (final entry in secRoster) {
        if (presentMatricIds.contains(entry.student.matricId)) {
          presentCount++;
        } else {
          final absentee = AbsenteeEntry(
            student: entry.student,
            sectionCode: secCode,
            sectionLabel: secLabel,
          );
          secAbsentees.add(absentee);
          allAbsentees.add(absentee);
        }
      }
      sections.add(
        SectionAttendanceSummary(
          sectionCode: secCode,
          sectionLabel: secLabel,
          present: presentCount > presentFromAtt ? presentCount : presentFromAtt,
          total: secRoster.length,
          absentees: secAbsentees,
        ),
      );
    } else {
      sections.add(
        SectionAttendanceSummary(
          sectionCode: secCode,
          sectionLabel: secLabel,
          present: presentFromAtt,
          total: presentFromAtt,
          absentees: const [],
        ),
      );
    }
  }

  final overallPresent = attendances.length;
  final overallTotal = roster.isNotEmpty
      ? roster.length
      : (session.totalCapacity > overallPresent ? session.totalCapacity : overallPresent);

  return AsyncValue.data(
    AttendanceOverviewData(
      session: session,
      overallPresent: overallPresent,
      overallTotal: overallTotal,
      sections: sections,
      allAbsentees: allAbsentees,
    ),
  );
});

class ContactAbsenteesFilterState {
  const ContactAbsenteesFilterState({
    this.activeSectionKey = 'all',
    this.searchQuery = '',
  });

  final String activeSectionKey;
  final String searchQuery;

  ContactAbsenteesFilterState copyWith({
    String? activeSectionKey,
    String? searchQuery,
  }) {
    return ContactAbsenteesFilterState(
      activeSectionKey: activeSectionKey ?? this.activeSectionKey,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class ContactAbsenteesViewModel extends Notifier<ContactAbsenteesFilterState> {
  ContactAbsenteesViewModel(this.examId);
  final String examId;

  @override
  ContactAbsenteesFilterState build() => const ContactAbsenteesFilterState();

  void selectSection(String sectionKey) {
    state = state.copyWith(activeSectionKey: sectionKey);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  List<AbsenteeEntry> filterAbsentees(List<AbsenteeEntry> all) {
    final q = state.searchQuery.trim().toLowerCase();
    return all.where((entry) {
      final sectionMatches =
          state.activeSectionKey == 'all' || entry.sectionCode == state.activeSectionKey;
      if (!sectionMatches) return false;
      if (q.isEmpty) return true;
      return entry.student.name.toLowerCase().contains(q) ||
          entry.student.matricId.toLowerCase().contains(q) ||
          entry.student.phoneNo.toLowerCase().contains(q);
    }).toList();
  }

  Future<bool> contactViaWhatsApp({
    required AbsenteeEntry entry,
    required ExamSessionInfo session,
  }) {
    if (entry.student.phoneNo.trim().isEmpty) return Future.value(false);
    final url = ExternalLauncherService.buildAbsenteeWhatsAppUrl(
      phone: entry.student.phoneNo,
      studentName: entry.student.name,
      courseCode: session.code,
      venue: session.hallDisplay,
    );
    return ref.read(externalLauncherServiceProvider).openUrl(url);
  }
}

final contactAbsenteesViewModelProvider = NotifierProvider.autoDispose
    .family<ContactAbsenteesViewModel, ContactAbsenteesFilterState, String>(
  ContactAbsenteesViewModel.new,
);
