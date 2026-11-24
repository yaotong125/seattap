import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';

class ProfilePhotoRepository {
  ProfilePhotoRepository(this._storage);
  final FirebaseStorage _storage;

  /// Uploads to Firebase Storage (`profile_photos/{uid}.jpg`) with a short
  /// timeout. If Storage is not enabled or rules block the upload, falls back
  /// to a compact base64 data URI stored in the user's Firestore profile.
  Future<String> upload(String uid, Uint8List bytes) async {
    try {
      _storage.setMaxUploadRetryTime(const Duration(seconds: 3));
      _storage.setMaxOperationRetryTime(const Duration(seconds: 3));
      final ref = _storage.ref('profile_photos/$uid.jpg');
      await ref
          .putData(bytes, SettableMetadata(contentType: 'image/jpeg'))
          .timeout(const Duration(seconds: 4));
      return await ref.getDownloadURL().timeout(const Duration(seconds: 3));
    } catch (_) {
      return 'data:image/jpeg;base64,${base64Encode(bytes)}';
    }
  }
}

final profilePhotoRepositoryProvider =
    Provider<ProfilePhotoRepository>((ref) => ProfilePhotoRepository(ref.watch(storageProvider)));
