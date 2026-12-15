import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';
import '../model/profile_photo_repository.dart';

class EditProfileState {
  const EditProfileState({
    required this.user,
    this.newPhoto,
    this.isSaving = false,
    this.discardConfirmed = false,
  });

  final AppUser? user;
  final Uint8List? newPhoto;
  final bool isSaving;
  final bool discardConfirmed;

  EditProfileState copyWith({
    AppUser? user,
    Uint8List? newPhoto,
    bool? isSaving,
    bool? discardConfirmed,
  }) {
    return EditProfileState(
      user: user ?? this.user,
      newPhoto: newPhoto ?? this.newPhoto,
      isSaving: isSaving ?? this.isSaving,
      discardConfirmed: discardConfirmed ?? this.discardConfirmed,
    );
  }
}

class EditProfileViewModel extends Notifier<EditProfileState> {
  @override
  EditProfileState build() => EditProfileState(user: ref.read(currentUserProvider));

  bool isDirty({required String displayName, required String phone}) {
    final user = state.user;
    if (user == null) return false;
    return state.newPhoto != null ||
        displayName.trim() != user.displayName ||
        phone.trim() != user.phone;
  }

  Future<bool> pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 320,
        maxHeight: 320,
        imageQuality: 75,
      );
      if (file == null) return true;
      final bytes = await file.readAsBytes();
      if (ref.mounted) state = state.copyWith(newPhoto: bytes);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> save({required String displayName, required String phone}) async {
    final user = state.user;
    if (user == null || state.isSaving) return false;
    state = state.copyWith(isSaving: true);
    try {
      String? photoUrl;
      if (state.newPhoto != null) {
        photoUrl = await ref
            .read(profilePhotoRepositoryProvider)
            .upload(user.uid, state.newPhoto!);
      }
      await ref.read(userRepositoryProvider).updateProfile(
            user.uid,
            displayName: displayName.trim(),
            phone: phone.trim(),
            photoUrl: photoUrl,
          );
      return true;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(isSaving: false);
      return false;
    }
  }

  void confirmDiscard() {
    state = state.copyWith(discardConfirmed: true);
  }
}

final editProfileViewModelProvider =
    NotifierProvider.autoDispose<EditProfileViewModel, EditProfileState>(
        EditProfileViewModel.new);
