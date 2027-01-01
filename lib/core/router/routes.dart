abstract final class Routes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const onboarding = '/onboarding';
  static const signIn = '/sign-in';
  static const forgotPassword = '/forgot-password';
  static const resetSent = '/reset-sent';
  static const authFailed = '/auth-failed';
  static const accessDenied = '/access-denied';
  static const itContact = '/it-contact';

  // Invigilator shell
  static const home = '/home';
  static const exams = '/exams';
  // Exam Officer shell
  static const dashboard = '/dashboard';
  static const examOfficerExams = '/exam-officer/exams';

  static const notifications = '/notifications';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';
  static const changePassword = '/settings/change-password';
  static const passwordUpdated = '/settings/password-updated';

  static String exam(String id) => '/exam/$id';
  static String allocateSeats(String id) => '/exam/$id/allocate-seats';
  static String currentExam(String id) => '/current-exam/$id';
  static String ongoingExam(String id) => currentExam(id);
  static String examAttendance(String id) => '/current-exam/$id/attendance';
  static String examAbsentees(String id) => '/current-exam/$id/absentees';
  static String examChat(String id) => '/current-exam/$id/chat';

  /// Reachable while signed out; signed-in users are sent home from these.
  static const signedOutOnly = {welcome, onboarding, signIn, forgotPassword, resetSent};

  /// Sign-in outcome pages; reachable in any state.
  static const outcomes = {authFailed, accessDenied, itContact};
}
