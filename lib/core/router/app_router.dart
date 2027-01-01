import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/model/app_user.dart';
import '../../features/auth/model/user_repository.dart';
import '../../features/auth/view/forgot_password_page.dart';
import '../../features/auth/view/sign_in_outcome_pages.dart';
import '../../features/auth/view/sign_in_page.dart';
import '../../features/current_exam/view/allocate_seats_page.dart';
import '../../features/current_exam/view/attendance_page.dart';
import '../../features/current_exam/view/chat_room_page.dart';
import '../../features/current_exam/view/contact_absentees_page.dart';
import '../../features/current_exam/view/current_exam_page.dart';
import '../../features/exams/view/exam_details_page.dart';
import '../../features/exams/view/exam_officer_dashboard_page.dart';
import '../../features/exams/view/exams_list_page.dart';
import '../../features/exams/view/invigilator_home_page.dart';
import '../../features/notifications/view/notifications_page.dart';
import '../../features/onboarding/model/onboarding_repository.dart';
import '../../features/onboarding/view/onboarding_page.dart';
import '../../features/onboarding/view/splash_page.dart';
import '../../features/onboarding/view/welcome_page.dart';
import '../../features/profile/view/edit_profile_page.dart';
import '../../features/profile/view/profile_page.dart';
import '../../features/settings/view/change_password_page.dart';
import '../../features/settings/view/settings_page.dart';
import 'role_shell.dart';
import 'routes.dart';

class _RefreshNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}

String homeFor(UserRole role) => role == UserRole.examOfficer ? Routes.dashboard : Routes.home;

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RefreshNotifier();
  ref.listen(sessionProvider, (_, _) => refresh.ping());
  ref.listen(onboardingSeenProvider, (_, _) => refresh.ping());

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => _redirect(ref, state.matchedLocation),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingPage()),
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInPage()),
      GoRoute(path: Routes.forgotPassword, builder: (_, _) => const ForgotPasswordPage()),
      GoRoute(
        path: Routes.resetSent,
        builder: (_, s) => ResetLinkSentPage(email: s.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(path: Routes.authFailed, builder: (_, _) => const AuthFailedPage()),
      GoRoute(
        path: Routes.accessDenied,
        builder: (_, s) => AccessDeniedPage(email: s.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(
        path: Routes.itContact,
        builder: (_, s) => ItContactPage(email: s.uri.queryParameters['email'] ?? ''),
      ),

      // Invigilator: Home | Exams
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => RoleShell(shell: shell, destinations: RoleShell.invigilatorTabs),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.home, builder: (_, _) => const InvigilatorHomePage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.exams, builder: (_, _) => const ExamsListPage()),
          ]),
        ],
      ),

      // Exam Officer: Dashboard | Exams
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => RoleShell(shell: shell, destinations: RoleShell.examOfficerTabs),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.dashboard, builder: (_, _) => const ExamOfficerDashboardPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.examOfficerExams, builder: (_, _) => const ExamsListPage()),
          ]),
        ],
      ),

      GoRoute(
        path: '/exam/:id',
        builder: (_, s) => ExamDetailsPage(examId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'allocate-seats',
            builder: (_, s) => AllocateSeatsPage(examId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/current-exam/:id',
        builder: (_, s) => CurrentExamPage(examId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'attendance',
            builder: (_, s) => AttendancePage(examId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'absentees',
            builder: (_, s) => ContactAbsenteesPage(examId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'chat',
            builder: (_, s) => ChatRoomPage(examId: s.pathParameters['id']!),
          ),
        ],
      ),
      // Legacy route alias kept for backward compatibility
      GoRoute(
        path: '/ongoing-exam/:id',
        builder: (_, s) => CurrentExamPage(examId: s.pathParameters['id']!),
      ),
      GoRoute(path: Routes.notifications, builder: (_, _) => const NotificationsPage()),
      GoRoute(
        path: Routes.profile,
        builder: (_, _) => const ProfilePage(),
        routes: [GoRoute(path: 'edit', builder: (_, _) => const EditProfilePage())],
      ),
      GoRoute(
        path: Routes.settings,
        builder: (_, _) => const SettingsPage(),
        routes: [
          GoRoute(path: 'change-password', builder: (_, _) => const ChangePasswordPage()),
          GoRoute(path: 'password-updated', builder: (_, _) => const PasswordUpdatedPage()),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

/// Implements the Splash → First launch? → Session active? → Role decisions.
String? _redirect(Ref ref, String loc) {
  final session = ref.read(sessionProvider);
  if (!session.hasValue && !session.hasError) {
    return loc == Routes.splash ? null : Routes.splash;
  }

  final user = session.value;
  if (user == null) {
    if (Routes.signedOutOnly.contains(loc) || Routes.outcomes.contains(loc)) return null;
    final seen = ref.read(onboardingSeenProvider);
    return loc == Routes.splash && !seen ? Routes.welcome : Routes.signIn;
  }

  final home = homeFor(user.role);
  if (loc == Routes.splash || Routes.signedOutOnly.contains(loc)) return home;

  // Role guard: keep each role inside its own shell.
  final isExamOfficerArea = loc == Routes.dashboard || loc.startsWith('/exam-officer');
  final isInvigilatorArea = loc == Routes.home || loc == Routes.exams;
  if (user.role == UserRole.examOfficer && isInvigilatorArea) return home;
  if (user.role == UserRole.invigilator && isExamOfficerArea) return home;
  return null;
}
