import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import 'exam.dart';

class ExamRepository {
  ExamRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('exams');

  List<Exam> _parse(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map(Exam.fromDoc).whereType<Exam>().toList()
        ..sort((a, b) => a.startAt.compareTo(b.startAt));

  /// Exams assigned to one invigilator. Sorted client-side so no composite
  /// index is needed for `array-contains` + `orderBy`.
  Stream<List<Exam>> watchAssigned(String uid) =>
      _col.where('invigilatorIds', arrayContains: uid).snapshots().map(_parse);

  /// All exams (Exam Officer view and total invigilator count).
  Stream<List<Exam>> watchAll() => _col.orderBy('startAt').snapshots().map(_parse);

  Stream<Exam?> watchOne(String id) => _col.doc(id).snapshots().map(Exam.fromDoc);
}

/// Sample ongoing exam shown when Firestore has no exams (or rules aren't
/// published yet) so card-to-details navigation can be verified immediately.
Exam _mockOngoingExam() {
  final now = DateTime.now();
  return Exam(
    id: 'mock-ongoing-1',
    courseCode: 'SECJ3033',
    courseName: 'Mobile Application Programming',
    venue: 'Dewan Sultan Iskandar (DSI)',
    startAt: now.subtract(const Duration(minutes: 30)),
    endAt: now.add(const Duration(hours: 2)),
    totalSeats: 120,
    checkedIn: 94,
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
  final stream =
      user.role == UserRole.examOfficer ? repo.watchAll() : repo.watchAssigned(user.uid);
  return _watchWithMockFallback(stream);
});

final examProvider = StreamProvider.family<Exam?, String>((ref, id) {
  if (id == 'mock-ongoing-1') return Stream.value(_mockOngoingExam());
  return ref.watch(examRepositoryProvider).watchOne(id);
});
