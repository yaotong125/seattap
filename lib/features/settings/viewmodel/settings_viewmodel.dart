import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/model/auth_repository.dart';
import '../../auth/model/user_repository.dart';

class SettingsState {
  const SettingsState({required this.hasPassword});
  final bool hasPassword;
}

class SettingsViewModel extends Notifier<SettingsState> {
  @override
  SettingsState build() => SettingsState(
        hasPassword: ref.watch(currentUserProvider)?.hasPassword ?? true,
      );

  Future<void> signOut() => ref.read(authRepositoryProvider).signOut();
}

final settingsViewModelProvider =
    NotifierProvider.autoDispose<SettingsViewModel, SettingsState>(
        SettingsViewModel.new);
