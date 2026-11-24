/// Outcome of a sign-in attempt; maps 1:1 to the decision nodes in the user flow.
sealed class SignInResult {
  const SignInResult();
}

/// Session established; the router moves the user to their role's home.
class SignInSuccess extends SignInResult {
  const SignInSuccess();
}

/// User dismissed the Google account picker — stay on Sign In silently.
class SignInCancelled extends SignInResult {
  const SignInCancelled();
}

/// Recoverable problem shown inline on Sign In (e.g. wrong password, offline).
class SignInInlineError extends SignInResult {
  const SignInInlineError(this.message);
  final String message;
}

/// "Is Auth Successful? → No" (Google provider failed).
class SignInAuthFailed extends SignInResult {
  const SignInAuthFailed();
}

/// "Is Company Domain? → No".
class SignInAccessDenied extends SignInResult {
  const SignInAccessDenied(this.email);
  final String email;
}

/// "Is Email Registered? → No".
class SignInNotRegistered extends SignInResult {
  const SignInNotRegistered(this.email);
  final String email;
}
