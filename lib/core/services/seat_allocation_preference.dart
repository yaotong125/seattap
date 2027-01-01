import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/core_providers.dart';

/// Persists whether an invigilator prefers random seat assignment (`true`) or
/// following the manual assignment plan (`false`).
class RandomSeatAssignmentNotifier extends Notifier<bool> {
  static const _prefsKey = 'random_seat_assignment_enabled';

  @override
  bool build() {
    try {
      return ref.watch(sharedPrefsProvider).getBool(_prefsKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    try {
      await ref.read(sharedPrefsProvider).setBool(_prefsKey, enabled);
    } catch (_) {
      // Ignore persistence failures in widget tests without SharedPreferences override.
    }
  }
}

final randomSeatAssignmentEnabledProvider =
    NotifierProvider<RandomSeatAssignmentNotifier, bool>(
  RandomSeatAssignmentNotifier.new,
);
