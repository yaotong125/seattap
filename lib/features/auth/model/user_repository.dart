import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import 'app_user.dart';

/// Reads/writes the `users/{uid}` profile documents.
class UserRepository {
  UserRepository(this._db);
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _doc(String uid) => _db.collection('users').doc(uid);

  static bool _hasPassword(User u) => u.providerData.any((p) => p.providerId == 'password');

  AppUser? _map(User authUser, DocumentSnapshot<Map<String, dynamic>> snap) {
    final data = snap.data();
    if (!snap.exists || data == null) return null;
    return AppUser.fromMap(
      authUser.uid,
      data,
      authEmail: authUser.email ?? '',
      hasPassword: _hasPassword(authUser),
    );
  }

  /// One-off lookup used during sign-in ("Is Email Registered?").
  ///
  /// Always asks the server. A default `get()` silently falls back to the
  /// offline cache when Firestore is slow or unreachable, and that cache can
  /// still hold "no such document" from an attempt made before the profile was
  /// created — which wrongly showed "Account not registered". If the server
  /// can't be reached this throws `unavailable`, shown as a network error.
  Future<AppUser?> fetch(User authUser) async =>
      _map(authUser, await _doc(authUser.uid).get(const GetOptions(source: Source.server)));

  /// Live profile; emits null when the profile is missing or invalid.
  /// A "missing" snapshot that only comes from the local cache is skipped,
  /// so a stale cache entry can't sign a registered user out.
  Stream<AppUser?> watch(User authUser) => _doc(authUser.uid)
      .snapshots(includeMetadataChanges: true)
      .where((s) => s.exists || !s.metadata.isFromCache)
      .map((s) => _map(authUser, s));

  Future<void> updateProfile(
    String uid, {
    required String displayName,
    required String phone,
    String? photoUrl,
  }) {
    return _doc(uid).set(
      {
        'displayName': displayName,
        'phone': phone,
        'photoUrl': ?photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }
}

final userRepositoryProvider =
    Provider<UserRepository>((ref) => UserRepository(ref.watch(firestoreProvider)));

final authUserProvider = StreamProvider<User?>(
  (ref) => ref.watch(firebaseAuthProvider).authStateChanges(),
);

/// The signed-in, registered user — or null when signed out / unregistered.
/// This is the single source of truth the router uses for guards.
/// Rebuilds (switching the profile subscription) whenever the auth user changes.
final sessionProvider = StreamProvider<AppUser?>((ref) async* {
  final authUser = await ref.watch(authUserProvider.future);
  if (authUser == null) {
    yield null;
    return;
  }
  yield* ref.watch(userRepositoryProvider).watch(authUser);
});

/// Convenience accessor for screens that are only reachable while signed in.
final currentUserProvider = Provider<AppUser?>((ref) => ref.watch(sessionProvider).value);
