import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/sound_effect_service.dart';
import '../../auth/model/auth_repository.dart';
import '../../auth/model/user_repository.dart';

class SettingsState {
  const SettingsState({
    required this.hasPassword,
    required this.soundEffectsEnabled,
  });

  final bool hasPassword;
  final bool soundEffectsEnabled;
}

class SettingsViewModel extends Notifier<SettingsState> {
  @override
  SettingsState build() => SettingsState(
        hasPassword: ref.watch(currentUserProvider)?.hasPassword ?? true,
        soundEffectsEnabled: ref.watch(soundEffectsEnabledProvider),
      );

  Future<void> setSoundEffectsEnabled(bool enabled) =>
      ref.read(soundEffectsEnabledProvider.notifier).setEnabled(enabled);

  Future<void> signOut() => ref.read(authRepositoryProvider).signOut();
}

final settingsViewModelProvider =
    NotifierProvider.autoDispose<SettingsViewModel, SettingsState>(
        SettingsViewModel.new);
