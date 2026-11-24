import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/providers/core_providers.dart';
import 'auth_config.dart';
import 'sign_in_result.dart';
import 'user_repository.dart';

/// Thrown by password operations with a user-presentable message.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository(this._auth, this._google, this._users);

  final FirebaseAuth _auth;
  final GoogleSignIn _google;
  final UserRepository _users;
  Future<void>? _googleInit;

  Future<SignInResult> signInWithEmail(String email, String password) async {
    try {
      final cred =
          await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
      return await _ensureRegistered(cred.user!);
    } on FirebaseAuthException catch (e) {
      return SignInInlineError(_messageFor(e));
    } on FirebaseException catch (e) {
      await signOut();
      return SignInInlineError(_messageFor(e));
    }
  }

  /// Google flow: Auth Successful? → Company Domain? → Email Registered?
  Future<SignInResult> signInWithGoogle() async {
    final GoogleSignInAccount account;
    try {
      await (_googleInit ??= _google.initialize(
        serverClientId: AuthConfig.googleServerClientId,
      ));
      account = await _google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return const SignInCancelled();
      }
      return const SignInAuthFailed();
    } catch (_) {
      return const SignInAuthFailed();
    }

    // Check the domain before touching Firebase so outsiders never get an account.
    if (!AuthConfig.isAllowedGoogleEmail(account.email)) {
      await _google.signOut();
      return SignInAccessDenied(account.email);
    }

    try {
      final idToken = account.authentication.idToken;
      final cred = await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      return await _ensureRegistered(cred.user!);
    } on FirebaseAuthException catch (e) {
      await _google.signOut();
      if (e.code == 'network-request-failed') return SignInInlineError(_messageFor(e));
      return const SignInAuthFailed();
    } on FirebaseException catch (e) {
      await signOut();
      return SignInInlineError(_messageFor(e));
    }
  }

  Future<SignInResult> _ensureRegistered(User user) async {
    final profile = await _users.fetch(user);
    if (profile != null) return const SignInSuccess();
    final email = user.email ?? '';
    await signOut();
    return SignInNotRegistered(email);
  }

  /// Firebase does not reveal whether an email exists when enumeration
  /// protection is on, so a neutral confirmation is shown in that case.
  /// Returns false only when Firebase explicitly reports "user-not-found".
  Future<bool> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return false;
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> verifyCurrentPassword(String password) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) throw const AuthException('Your session has expired.');
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password),
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e, wrongPassword: 'Current password is incorrect.'));
    }
  }

  Future<void> updatePassword(String newPassword) async {
    try {
      await _auth.currentUser!.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> signOut() async {
    await Future.wait([
      _auth.signOut(),
      _google.signOut().catchError((_) {}),
    ]);
  }

  static String _messageFor(FirebaseException e,
      {String wrongPassword = 'Incorrect email or password.'}) {
    return switch (e.code) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' || 'invalid-email' =>
        wrongPassword,
      'user-disabled' => 'This account has been disabled. Contact IT support.',
      'too-many-requests' => 'Too many attempts. Please wait a moment and try again.',
      'network-request-failed' || 'unavailable' =>
        'No internet connection. Check your network and try again.',
      'weak-password' => 'Choose a stronger password.',
      'requires-recent-login' => 'For security, please sign in again and retry.',
      'permission-denied' => 'Your account is not set up correctly. Contact IT support.',
      _ => 'Something went wrong. Please try again.',
    };
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(
      ref.watch(firebaseAuthProvider),
      ref.watch(googleSignInProvider),
      ref.watch(userRepositoryProvider),
    ));
