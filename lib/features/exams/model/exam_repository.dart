import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../../current_exam/model/sprint2_models.dart';
import 'exam.dart';
import 'exam_import_parser.dart';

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

  void clearVenueCache() => _venueCapacityCache.clear();

  /// Streams exams assigned to an invigilator, matching `uid`, `staffId`,
  /// `email`, or normalized display name across both `invigilators` and
  /// `invigilatorIds` so imported timetable rows resolve cleanly.
  Stream<List<Exam>> watchAssigned(
    String uid, {
    String staffId = '',
    String displayName = '',
    String email = '',
  }) {
    final normStaffId = staffId.trim().toLowerCase();
    final normEmail = email.trim().toLowerCase();
    final normCleanName = cleanInvigilatorName(displayName).toLowerCase();
    final normNameKey = normalizeInvigilatorLookupKey(displayName);

    return _col.snapshots().asyncMap((snap) async {
      final all = await _parseAndHydrate(snap);
      return all.where((e) {
        final candidates = <String>{
          ...e.invigilatorIds,
          ...e.authInvigilatorTokens,
        };
        for (final entry in candidates) {
          final raw = entry.trim();
          if (raw.isEmpty) continue;
          if (raw == uid) return true;
          final lower = raw.toLowerCase();
          if (normStaffId.isNotEmpty && lower == normStaffId) return true;
          if (normEmail.isNotEmpty && lower == normEmail) return true;
          if (normCleanName.isNotEmpty &&
              cleanInvigilatorName(raw).toLowerCase() == normCleanName) {
            return true;
          }
          if (normNameKey.isNotEmpty &&
              normalizeInvigilatorLookupKey(raw) == normNameKey) {
            return true;
          }
        }
        return false;
      }).toList();
    });
  }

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
      final candidates = canonicalVenueHallCandidates(hall);
      for (final candidate in candidates) {
        final docId = building.isNotEmpty ? '${building}_$candidate' : candidate;
        final vDoc = await _db.collection('venues').doc(docId).get();
        if (vDoc.exists && vDoc.data() != null) {
          venueData = vDoc.data();
          break;
        }
        final q = await _db
            .collection('venues')
            .where('hall', isEqualTo: candidate)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) {
          venueData = q.docs.first.data();
          break;
        }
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
    if (parsed == null || parsed.hall.isEmpty) return parsed;
    final cap = await _resolveVenueCapacity(
      building: parsed.building,
      hall: parsed.hall,
    );
    if (cap != null && cap != parsed.totalSeats) {
      return Exam(
        id: parsed.id,
        courseCode: parsed.courseCode,
        courseCodes: parsed.courseCodes,
        courseName: parsed.courseName,
        venue: parsed.venue,
        startAt: parsed.startAt,
        endAt: parsed.endAt,
        totalSeats: cap,
        checkedIn: parsed.checkedIn,
        invigilatorIds: parsed.invigilatorIds,
        authInvigilatorTokens: parsed.authInvigilatorTokens,
        building: parsed.building,
        hall: parsed.hall,
        sections: parsed.sections,
      );
    }
    return parsed;
  }

  Exam _withCapacity(Exam parsed, int? cap) {
    if (cap == null || cap <= 0 || cap == parsed.totalSeats) return parsed;
    return Exam(
      id: parsed.id,
      courseCode: parsed.courseCode,
      courseCodes: parsed.courseCodes,
      courseName: parsed.courseName,
      venue: parsed.venue,
      startAt: parsed.startAt,
      endAt: parsed.endAt,
      totalSeats: cap,
      checkedIn: parsed.checkedIn,
      invigilatorIds: parsed.invigilatorIds,
      authInvigilatorTokens: parsed.authInvigilatorTokens,
      building: parsed.building,
      hall: parsed.hall,
      sections: parsed.sections,
    );
  }

  int? _capacityFromVenueData(Map<String, dynamic>? venueData) {
    if (venueData == null) return null;
    final r = (venueData['row'] as num?)?.toInt() ?? 0;
    final c = (venueData['column'] as num?)?.toInt() ?? 0;
    return (r > 0 && c > 0) ? r * c : null;
  }

  Future<({DocumentReference<Map<String, dynamic>>? ref, int? capacity})>
      _resolveVenueCapacityRef({
    required String building,
    required String hall,
  }) async {
    if (hall.isEmpty) return (ref: null, capacity: null);
    final candidates = canonicalVenueHallCandidates(hall);
    try {
      for (final candidate in candidates) {
        final docId = building.isNotEmpty ? '${building}_$candidate' : candidate;
        final docRef = _db.collection('venues').doc(docId);
        final vDoc = await docRef.get();
        if (vDoc.exists && vDoc.data() != null) {
          return (ref: docRef, capacity: _capacityFromVenueData(vDoc.data()));
        }
        final q = await _db
            .collection('venues')
            .where('hall', isEqualTo: candidate)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) {
          final match = q.docs.first;
          return (ref: match.reference, capacity: _capacityFromVenueData(match.data()));
        }
      }
    } catch (_) {}
    if (candidates.isEmpty) return (ref: null, capacity: null);
    final primaryDocId = building.isNotEmpty ? '${building}_${candidates.first}' : candidates.first;
    return (ref: _db.collection('venues').doc(primaryDocId), capacity: null);
  }

  Stream<Exam?> watchOne(String id) {
    final controller = StreamController<Exam?>();
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? examSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? venueSub;

    Exam? latestExam;
    String? watchedVenueKey;
    int? latestCapacity;
    var generation = 0;

    void emitCurrent() {
      if (controller.isClosed) return;
      final exam = latestExam;
      controller.add(exam == null ? null : _withCapacity(exam, latestCapacity));
    }

    controller.onListen = () {
      examSub = _col.doc(id).snapshots().listen(
        (doc) async {
          final gen = ++generation;
          final parsed = Exam.fromDoc(doc);
          latestExam = parsed;

          if (parsed == null || parsed.hall.isEmpty) {
            await venueSub?.cancel();
            venueSub = null;
            watchedVenueKey = null;
            latestCapacity = null;
            if (gen == generation) emitCurrent();
            return;
          }

          final venueKey = '${parsed.building}|${parsed.hall}';
          if (venueKey != watchedVenueKey) {
            await venueSub?.cancel();
            venueSub = null;
            watchedVenueKey = venueKey;
            latestCapacity = null;

            final resolved = await _resolveVenueCapacityRef(
              building: parsed.building,
              hall: parsed.hall,
            );
            if (controller.isClosed || gen != generation) return;

            latestCapacity = resolved.capacity;
            if (latestCapacity != null) {
              _venueCapacityCache['${parsed.building}_${parsed.hall}'] = latestCapacity!;
            }
            emitCurrent();

            final venueRef = resolved.ref;
            if (venueRef != null) {
              venueSub = venueRef.snapshots().listen(
                (vSnap) {
                  if (controller.isClosed || gen != generation) return;
                  latestCapacity =
                      vSnap.exists ? _capacityFromVenueData(vSnap.data()) : null;
                  if (latestCapacity != null) {
                    _venueCapacityCache['${parsed.building}_${parsed.hall}'] = latestCapacity!;
                  }
                  emitCurrent();
                },
                onError: (_) {},
              );
            }
          } else {
            emitCurrent();
          }
        },
        onError: controller.addError,
      );
    };

    controller.onCancel = () async {
      await venueSub?.cancel();
      await examSub?.cancel();
    };

    return controller.stream;
  }

  /// Batch-imports validated exams and missing course docs without wiping live
  /// attendance on re-import. Matches lecturer names against `/users` so
  /// Firestore rules authorize assigned invigilators immediately.
  Future<int> importExams(List<ImportedExamRecord> records) async {
    if (records.isEmpty) return 0;

    final usersByKey = <String, List<_UserIdentity>>{};
    try {
      final usersSnap = await _db.collection('users').get();
      for (final doc in usersSnap.docs) {
        final data = doc.data();
        final identity = _UserIdentity(
          uid: doc.id,
          staffId: ((data['staffId'] as String?) ?? '').trim(),
          officialName: ((data['officialName'] as String?) ?? '').trim(),
          displayName: ((data['displayName'] as String?) ?? '').trim(),
          email: ((data['email'] as String?) ?? '').trim(),
        );
        void indexKey(String key) {
          if (key.isEmpty) return;
          usersByKey.putIfAbsent(key, () => []).add(identity);
        }

        indexKey(normalizeInvigilatorLookupKey(identity.displayName));
        indexKey(normalizeInvigilatorLookupKey(identity.officialName));
        indexKey(identity.staffId.toLowerCase());
        indexKey(identity.email.toLowerCase());
      }
    } catch (_) {
      // Proceed even if user directory lookup fails; officialName rules still apply.
    }

    final existingMap = <String, bool>{};
    const lookupChunkSize = 20;
    for (var i = 0; i < records.length; i += lookupChunkSize) {
      final chunk = records.sublist(
        i,
        (i + lookupChunkSize) < records.length ? (i + lookupChunkSize) : records.length,
      );
      final snaps = await Future.wait(chunk.map((r) => _col.doc(r.documentId).get()));
      for (var j = 0; j < chunk.length; j++) {
        existingMap[chunk[j].documentId] = snaps[j].exists;
      }
    }

    final writes = <({DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data, SetOptions? options})>[];
    final seenCourses = <String>{};

    for (final rec in records) {
      final docRef = _col.doc(rec.documentId);
      final payload = rec.toFirestoreMap();
      final authTokens = <String>{...rec.invigilatorIds};

      for (final inv in rec.invigilatorIds) {
        final key = normalizeInvigilatorLookupKey(inv);
        final matches = usersByKey[key] ?? usersByKey[inv.trim().toLowerCase()];
        if (matches != null) {
          for (final u in matches) {
            if (u.uid.isNotEmpty) authTokens.add(u.uid);
            if (u.staffId.isNotEmpty) authTokens.add(u.staffId);
            if (u.officialName.isNotEmpty) authTokens.add(u.officialName);
          }
        }
      }

      payload['invigilators'] = rec.invigilatorIds;
      payload['invigilatorIds'] = authTokens.toList();

      if (existingMap[rec.documentId] != true) {
        payload['no_of_attendees'] = 0;
        payload['checkedIn'] = 0;
      }
      writes.add((ref: docRef, data: payload, options: SetOptions(merge: true)));

      for (final code in rec.effectiveCourseCodes) {
        if (code.isNotEmpty && seenCourses.add(code)) {
          writes.add((
            ref: _db.collection('courses').doc(code),
            data: {'code': code, 'name': rec.courseName},
            options: SetOptions(merge: true),
          ));
        }
      }
    }

    final count = records.length;
    final first = records.first;
    final body = count == 1
        ? '${first.courseCodesDisplay} (${first.venueDisplay}) was added to the schedule.'
        : '$count exams including ${first.courseCodesDisplay} were added to the schedule.';
    writes.add((
      ref: _db.collection('notifications').doc(),
      data: {
        'title': count == 1 ? 'New exam scheduled' : 'Exam schedule updated',
        'body': body,
        'type': 'schedule_import',
        'examId': first.documentId,
        'targetRole': 'all',
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      },
      options: null,
    ));

    // Firestore caps each WriteBatch at 500 ops; chunk at 400 for headroom.
    const batchChunkSize = 400;
    for (var i = 0; i < writes.length; i += batchChunkSize) {
      final batch = _db.batch();
      final end = (i + batchChunkSize) < writes.length ? (i + batchChunkSize) : writes.length;
      for (var j = i; j < end; j++) {
        final op = writes[j];
        if (op.options != null) {
          batch.set(op.ref, op.data, op.options);
        } else {
          batch.set(op.ref, op.data);
        }
      }
      await batch.commit();
    }

    return count;
  }

  /// Server-side count of exams scheduled on [day].
  Future<int> countExamsOnDay(DateTime day) async {
    final startOfDay = DateTime(day.year, day.month, day.day);
    final startOfNext = startOfDay.add(const Duration(days: 1));
    final snap = await _col
        .where('startTime', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay))
        .where('startTime', isLessThan: Timestamp.fromDate(startOfNext))
        .count()
        .get();
    return snap.count ?? 0;
  }
}

class _UserIdentity {
  const _UserIdentity({
    required this.uid,
    required this.staffId,
    required this.officialName,
    required this.displayName,
    required this.email,
  });

  final String uid;
  final String staffId;
  final String officialName;
  final String displayName;
  final String email;
}

final examRepositoryProvider = Provider<ExamRepository>((ref) {
  // Rebuild on user switch so cached venue capacities don't cross sessions.
  ref.watch(currentUserProvider.select((u) => u?.uid));
  return ExamRepository(ref.watch(firestoreProvider));
});

final allExamsProvider = StreamProvider<List<Exam>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const []);
  return ref.watch(examRepositoryProvider).watchAll();
});

final visibleExamsProvider = StreamProvider<List<Exam>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const []);
  final repo = ref.watch(examRepositoryProvider);
  return user.role == UserRole.examOfficer
      ? repo.watchAll()
      : repo.watchAssigned(
          user.uid,
          staffId: user.staffId,
          displayName: user.displayName,
          email: user.email,
        );
});

final examProvider = StreamProvider.family<Exam?, String>((ref, id) {
  return ref.watch(examRepositoryProvider).watchOne(id);
});
