import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/seat_allocation_preference.dart';
import '../../../core/services/sound_effect_service.dart';
import '../../auth/model/app_user.dart';
import '../../auth/model/auth_repository.dart';
import '../../auth/model/user_repository.dart';

class SettingsState {
  const SettingsState({
    required this.hasPassword,
    required this.isInvigilator,
    required this.soundEffectsEnabled,
    required this.randomSeatAssignmentEnabled,
  });

  final bool hasPassword;
  final bool isInvigilator;
  final bool soundEffectsEnabled;
  final bool randomSeatAssignmentEnabled;
}

class SettingsViewModel extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final user = ref.watch(currentUserProvider);
    return SettingsState(
      hasPassword: user?.hasPassword ?? true,
      isInvigilator: user?.role != UserRole.examOfficer,
      soundEffectsEnabled: ref.watch(soundEffectsEnabledProvider),
      randomSeatAssignmentEnabled: ref.watch(randomSeatAssignmentEnabledProvider),
    );
  }

  Future<void> setSoundEffectsEnabled(bool enabled) =>
      ref.read(soundEffectsEnabledProvider.notifier).setEnabled(enabled);

  Future<void> setRandomSeatAssignmentEnabled(bool enabled) =>
      ref.read(randomSeatAssignmentEnabledProvider.notifier).setEnabled(enabled);

  Future<void> signOut() => ref.read(authRepositoryProvider).signOut();
}

final settingsViewModelProvider =
    NotifierProvider.autoDispose<SettingsViewModel, SettingsState>(
        SettingsViewModel.new);
