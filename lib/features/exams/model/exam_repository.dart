import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import 'exam.dart';

class ExamRepository {
  ExamRepository(this._db);
  final FirebaseFirestore _db;
  final Map<String, int> _venueCapacityCache = {};

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('exams');

  Future<List<Exam>> _parseAndHydrate(QuerySnapshot<Map<String, dynamic>> s) async {
    final hydrated = <Exam>[];
    for (final doc in s.docs) {
      final parsed = await _hydrateCapacityIfNeeded(doc, Exam.fromDoc(doc));
      if (parsed != null) hydrated.add(parsed);
    }
    hydrated.sort((a, b) => a.startAt.compareTo(b.startAt));
    return hydrated;
  }

  /// Exams assigned to one invigilator (matches either `invigilators` ERD field,
  /// `invigilatorIds` legacy field, or `staffId`).
  Stream<List<Exam>> watchAssigned(String uid, {String staffId = ''}) {
    return _col.snapshots().asyncMap((snap) async {
      final all = await _parseAndHydrate(snap);
      return all.where((e) {
        if (e.invigilatorIds.contains(uid)) return true;
        if (staffId.isNotEmpty && e.invigilatorIds.contains(staffId)) return true;
        return false;
      }).toList();
    });
  }

  /// All exams across both `startTime` (Sprint 2 ERD) and `startAt` (Sprint 1) schemas.
  Stream<List<Exam>> watchAll() => _col.snapshots().asyncMap(_parseAndHydrate);

  Future<int?> _resolveVenueCapacity({
    required String building,
    required String hall,
  }) async {
    final cacheKey = '${building}_$hall';
    final cached = _venueCapacityCache[cacheKey];
    if (cached != null) return cached;

    try {
      Map<String, dynamic>? venueData;
      if (building.isNotEmpty) {
        final vDoc = await _db.collection('venues').doc('${building}_$hall').get();
        venueData = vDoc.data();
      }
      if (venueData == null) {
        final q = await _db
            .collection('venues')
            .where('hall', isEqualTo: hall)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) venueData = q.docs.first.data();
      }
      if (venueData != null) {
        final r = (venueData['row'] as num?)?.toInt() ?? 0;
        final c = (venueData['column'] as num?)?.toInt() ?? 0;
        if (r > 0 && c > 0) {
          final cap = r * c;
          _venueCapacityCache[cacheKey] = cap;
          return cap;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Exam?> _hydrateCapacityIfNeeded(
    DocumentSnapshot<Map<String, dynamic>> doc,
    Exam? parsed,
  ) async {
    if (parsed == null) return null;
    final raw = doc.data();
    if (raw == null || raw['totalSeats'] != null || parsed.hall.isEmpty) {
      return parsed;
    }
    final cap = await _resolveVenueCapacity(
      building: parsed.building,
      hall: parsed.hall,
    );
    if (cap != null && cap != parsed.totalSeats) {
      return Exam(
        id: parsed.id,
        courseCode: parsed.courseCode,
        courseName: parsed.courseName,
        venue: parsed.venue,
        startAt: parsed.startAt,
        endAt: parsed.endAt,
        totalSeats: cap,
        checkedIn: parsed.checkedIn,
        invigilatorIds: parsed.invigilatorIds,
        building: parsed.building,
        hall: parsed.hall,
        sections: parsed.sections,
      );
    }
    return parsed;
  }

  Stream<Exam?> watchOne(String id) => _col
      .doc(id)
      .snapshots()
      .asyncMap((doc) => _hydrateCapacityIfNeeded(doc, Exam.fromDoc(doc)));
}

/// Sample current exam shown when Firestore has no exams (or rules aren't
/// published yet), aligned with `InMemoryCurrentExamRepository.seededDemo`.
Exam _mockOngoingExam() {
  final now = DateTime.now();
  return Exam(
    id: 'mock-ongoing-1',
    courseCode: 'SECJ3033',
    courseName: 'Mobile Application Programming',
    venue: 'N28A · Exam Hall A',
    building: 'N28A',
    hall: 'Exam Hall A',
    sections: const ['01', '02', '03'],
    startAt: now.subtract(const Duration(minutes: 30)),
    endAt: now.add(const Duration(hours: 2)),
    totalSeats: 24,
    checkedIn: 18,
    invigilatorIds: const ['mock-invigilator'],
  );
}

Stream<List<Exam>> _watchWithMockFallback(Stream<List<Exam>> stream) async* {
  try {
    await for (final exams in stream) {
      yield exams.isEmpty ? [_mockOngoingExam()] : exams;
    }
  } catch (_) {
    yield [_mockOngoingExam()];
  }
}

final examRepositoryProvider =
    Provider<ExamRepository>((ref) => ExamRepository(ref.watch(firestoreProvider)));

/// All exams across the system, used to compute actual total invigilator counts.
final allExamsProvider = StreamProvider<List<Exam>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const []);
  return _watchWithMockFallback(ref.watch(examRepositoryProvider).watchAll());
});

/// Exams visible to the current user: assigned ones for invigilators, all for exam officers.
final visibleExamsProvider = StreamProvider<List<Exam>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const []);
  final repo = ref.watch(examRepositoryProvider);
  final stream = user.role == UserRole.examOfficer
      ? repo.watchAll()
      : repo.watchAssigned(user.uid, staffId: user.staffId);
  return _watchWithMockFallback(stream);
});

final examProvider = StreamProvider.family<Exam?, String>((ref, id) {
  if (id == 'mock-ongoing-1') return Stream.value(_mockOngoingExam());
  return ref.watch(examRepositoryProvider).watchOne(id);
});
