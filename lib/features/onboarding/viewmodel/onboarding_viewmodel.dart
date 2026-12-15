import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../model/onboarding_repository.dart';

typedef OnboardingSlide = ({IconData icon, String title, String body});

class OnboardingState {
  const OnboardingState({this.pageIndex = 0, this.totalPages = 3});

  final int pageIndex;
  final int totalPages;

  bool get isLast => pageIndex == totalPages - 1;
}

class OnboardingViewModel extends Notifier<OnboardingState> {
  static const slides = <OnboardingSlide>[
    (
      icon: Icons.event_note_outlined,
      title: 'See your exams at a glance',
      body: 'Every session you are assigned to, with venue and timing, ready when you are.',
    ),
    (
      icon: Icons.event_seat_outlined,
      title: 'Check in students quickly',
      body: 'Scan matric cards via NFC to assign seats and track live attendance.',
    ),
    (
      icon: Icons.notifications_none_rounded,
      title: 'Stay notified',
      body: 'Get updates on schedule or venue changes without chasing emails.',
    ),
  ];

  @override
  OnboardingState build() => OnboardingState(totalPages: slides.length);

  void setPage(int index) {
    state = OnboardingState(pageIndex: index, totalPages: slides.length);
  }

  Future<void> completeOnboarding() =>
      ref.read(onboardingSeenProvider.notifier).markSeen();
}

final onboardingViewModelProvider =
    NotifierProvider.autoDispose<OnboardingViewModel, OnboardingState>(
        OnboardingViewModel.new);
