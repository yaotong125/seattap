import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/model/auth_repository.dart';

enum PasswordChangeStep { current, create }

class ChangePasswordState {
  const ChangePasswordState({
    this.step = PasswordChangeStep.current,
    this.isLoading = false,
    this.error,
  });

  final PasswordChangeStep step;
  final bool isLoading;
  final String? error;

  bool get isCurrentStep => step == PasswordChangeStep.current;
}

class ChangePasswordViewModel extends Notifier<ChangePasswordState> {
  @override
  ChangePasswordState build() => const ChangePasswordState();

  void clearError() {
    if (state.error != null) {
      state = ChangePasswordState(step: state.step, isLoading: state.isLoading);
    }
  }

  Future<bool> submitCurrentPassword(String password) => _runStep(
        currentStep: PasswordChangeStep.current,
        nextStep: PasswordChangeStep.create,
        action: () => ref.read(authRepositoryProvider).verifyCurrentPassword(password),
      );

  Future<bool> submitNewPassword(String newPassword) => _runStep(
        currentStep: PasswordChangeStep.create,
        nextStep: PasswordChangeStep.create,
        action: () => ref.read(authRepositoryProvider).updatePassword(newPassword),
      );

  Future<bool> _runStep({
    required PasswordChangeStep currentStep,
    required PasswordChangeStep nextStep,
    required Future<void> Function() action,
  }) async {
    if (state.isLoading) return false;
    state = ChangePasswordState(step: currentStep, isLoading: true);
    try {
      await action();
      if (ref.mounted) state = ChangePasswordState(step: nextStep);
      return true;
    } on AuthException catch (e) {
      if (ref.mounted) state = ChangePasswordState(step: currentStep, error: e.message);
      return false;
    }
  }
}

final changePasswordViewModelProvider =
    NotifierProvider.autoDispose<ChangePasswordViewModel, ChangePasswordState>(
        ChangePasswordViewModel.new);
