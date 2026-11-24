import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model/auth_repository.dart';
import '../model/sign_in_result.dart';

enum SignInBusy { none, email, google }

class SignInState {
  const SignInState({this.busy = SignInBusy.none, this.error});

  final SignInBusy busy;
  final String? error;

  bool get isBusy => busy != SignInBusy.none;
}

class SignInViewModel extends Notifier<SignInState> {
  @override
  SignInState build() => const SignInState();

  Future<SignInResult?> signInWithEmail(String email, String password) => _run(
        SignInBusy.email,
        () => ref.read(authRepositoryProvider).signInWithEmail(email, password),
      );

  Future<SignInResult?> signInWithGoogle() => _run(
        SignInBusy.google,
        ref.read(authRepositoryProvider).signInWithGoogle,
      );

  void clearError() {
    if (state.error != null) state = SignInState(busy: state.busy);
  }

  Future<SignInResult?> _run(SignInBusy kind, Future<SignInResult> Function() action) async {
    if (state.isBusy) return null;
    state = SignInState(busy: kind);
    final result = await action();
    if (!ref.mounted) return null;
    if (result case SignInInlineError(:final message)) {
      state = SignInState(error: message);
    } else {
      state = const SignInState();
    }
    return result;
  }
}

final signInViewModelProvider =
    NotifierProvider.autoDispose<SignInViewModel, SignInState>(SignInViewModel.new);
