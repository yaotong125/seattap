import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model/auth_repository.dart';

class ForgotPasswordState {
  const ForgotPasswordState({this.isLoading = false, this.error});

  final bool isLoading;
  final String? error;
}

class ForgotPasswordViewModel extends Notifier<ForgotPasswordState> {
  @override
  ForgotPasswordState build() => const ForgotPasswordState();

  void clearError() {
    if (state.error != null) state = ForgotPasswordState(isLoading: state.isLoading);
  }

  /// Sends a reset link and returns the trimmed email on success, or null on failure.
  Future<String?> submit(String rawEmail) async {
    if (state.isLoading) return null;
    state = const ForgotPasswordState(isLoading: true);
    try {
      final email = rawEmail.trim();
      final found = await ref.read(authRepositoryProvider).sendPasswordReset(email);
      if (!ref.mounted) return null;
      if (found) {
        state = const ForgotPasswordState();
        return email;
      }
      state = const ForgotPasswordState(
        error: 'We couldn\'t find an account with this email.',
      );
      return null;
    } on AuthException catch (e) {
      if (ref.mounted) state = ForgotPasswordState(error: e.message);
      return null;
    }
  }
}

final forgotPasswordViewModelProvider =
    NotifierProvider.autoDispose<ForgotPasswordViewModel, ForgotPasswordState>(
        ForgotPasswordViewModel.new);
