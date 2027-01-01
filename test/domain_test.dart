import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seattap/core/utils/formatters.dart';
import 'package:seattap/core/utils/validators.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/auth_config.dart';
import 'package:seattap/features/exams/model/exam.dart';

void main() {
  group('AuthConfig domain rule', () {
    test('accepts @graduate.utm.my emails case-insensitively', () {
      expect(AuthConfig.isAllowedGoogleEmail('student@graduate.utm.my'), isTrue);
      expect(AuthConfig.isAllowedGoogleEmail('Staff@GRADUATE.UTM.MY '), isTrue);
    });

    test('rejects other domains', () {
      expect(AuthConfig.isAllowedGoogleEmail('user@utm.my'), isFalse);
      expect(AuthConfig.isAllowedGoogleEmail('user@gmail.com'), isFalse);
    });
  });

  group('Validators', () {
    test('validates email, password and phone rules', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('bad-email'), isNotNull);
      expect(Validators.email('ok@graduate.utm.my'), isNull);

      expect(Validators.newPassword('short1'), isNotNull);
      expect(Validators.newPassword('allletters'), isNotNull);
      expect(Validators.newPassword('ValidPass1'), isNull);

      expect(Validators.phone(''), isNull);
      expect(Validators.phone('+60 12-345 6789'), isNull);
      expect(Validators.phone('abc'), isNotNull);
    });
  });

  group('AppUser & Exam domain models', () {
    test('AppUser.fromMap returns null for missing/invalid role', () {
      expect(
        AppUser.fromMap('u1', {'email': 'a@b.c'}, authEmail: 'a@b.c', hasPassword: true),
        isNull,
      );
      final user = AppUser.fromMap(
        'u1',
        {'displayName': 'Ahmad Faiz', 'role': 'invigilator', 'staffId': 'S1'},
        authEmail: 'ahmad@graduate.utm.my',
        hasPassword: true,
      );
      expect(user, isNotNull);
      expect(user!.role, UserRole.invigilator);
      expect(user.firstName, 'Ahmad');
      expect(Fmt.initials(user.displayName), 'AF');

      final officer = AppUser.fromMap(
        'u2',
        {'displayName': 'Siti Nurhaliza', 'role': 'examOfficer', 'staffId': 'EO1'},
        authEmail: 'examofficer@graduate.utm.my',
        hasPassword: true,
      );
      expect(officer, isNotNull);
      expect(officer!.role, UserRole.examOfficer);
      expect(officer.role.label, 'Exam Officer');
    });

    test('Exam derives statusAt, checkInRatio, and uniqueInvigilatorCount', () {
      final start = DateTime(2026, 11, 23, 9, 0);
      final end = DateTime(2026, 11, 23, 12, 0);
      final exam = Exam(
        id: 'e1',
        courseCode: 'SECJ3033',
        courseName: 'Mobile Application Programming',
        venue: 'DSI',
        startAt: start,
        endAt: end,
        totalSeats: 100,
        checkedIn: 75,
        invigilatorIds: const ['u1'],
      );
      final exam2 = Exam(
        id: 'e2',
        courseCode: 'SECR2043',
        courseName: 'Operating Systems',
        venue: 'MPK 1',
        startAt: start,
        endAt: end,
        totalSeats: 80,
        checkedIn: 0,
        invigilatorIds: const ['u1', 'u2', 'u3'],
      );
      expect(exam.statusAt(DateTime(2026, 11, 23, 8, 30)), ExamStatus.upcoming);
      expect(exam.statusAt(DateTime(2026, 11, 23, 10, 0)), ExamStatus.ongoing);
      expect(exam.statusAt(DateTime(2026, 11, 23, 12, 0)), ExamStatus.completed);
      expect(exam.checkInRatio, 0.75);
      expect(exam.isOnDay(Timestamp.fromDate(start).toDate()), isTrue);
      expect(Exam.uniqueInvigilatorCount([exam, exam2]), 3);
    });

    test('Fmt.firstName and Fmt.initials skip academic and Malay honorifics', () {
      expect(Fmt.firstName('Dr. Jumail bin Taliba'), 'Jumail');
      expect(Fmt.initials('Dr. Jumail bin Taliba'), 'JT');

      expect(Fmt.firstName('Assoc. Prof. Ts. Dr. Rohayanti binti Hassan'), 'Rohayanti');
      expect(Fmt.initials('Assoc. Prof. Ts. Dr. Rohayanti binti Hassan'), 'RH');

      expect(Fmt.firstName('Dr. Shamini a/p Raja Kumaran'), 'Shamini');
      expect(Fmt.initials('Dr. Shamini a/p Raja Kumaran'), 'SK');

      expect(Fmt.firstName('Ahmad Faiz'), 'Ahmad');
      expect(Fmt.initials('Ahmad Faiz'), 'AF');

      final drUser = AppUser.fromMap(
        'u3',
        {'displayName': 'Ts. Dr. Chan Weng Howe', 'role': 'invigilator'},
        authEmail: 'chanwenghowe@graduate.utm.my',
        hasPassword: true,
      );
      expect(drUser!.firstName, 'Chan');
    });
  });
}
