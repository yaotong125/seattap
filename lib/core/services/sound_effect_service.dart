import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/core_providers.dart';

enum SoundCue {
  success('audios/scan_success.wav', 0.75),
  error('audios/scan_error.wav', 1.0),
  info('audios/scan_info.wav', 1.0);

  const SoundCue(this.assetPath, this.defaultVolume);
  final String assetPath;
  final double defaultVolume;
}

/// Persists whether invigilator sound effects are enabled on this device.
class SoundEffectsEnabledNotifier extends Notifier<bool> {
  static const _prefsKey = 'sound_effects_enabled';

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

final soundEffectsEnabledProvider =
    NotifierProvider<SoundEffectsEnabledNotifier, bool>(SoundEffectsEnabledNotifier.new);

abstract class SoundEffectService {
  Future<void> play(SoundCue cue, {bool enabled = true});
  Future<void> dispose();
}

/// Production sound effect service powered by `audioplayers` + subtle haptics.
class AudioPlayersSoundEffectService implements SoundEffectService {
  AudioPlayersSoundEffectService([this._player]);

  AudioPlayer? _player;

  AudioPlayer _ensurePlayer() {
    return _player ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  }

  @override
  Future<void> play(SoundCue cue, {bool enabled = true}) async {
    _triggerHaptic(cue);
    if (!enabled) return;
    try {
      final player = _ensurePlayer();
      await player.stop();
      await player.play(AssetSource(cue.assetPath), volume: cue.defaultVolume);
    } catch (_) {
      // Never block an exam scan flow if audio hardware is unavailable.
    }
  }

  void _triggerHaptic(SoundCue cue) {
    try {
      switch (cue) {
        case SoundCue.success:
          HapticFeedback.mediumImpact();
        case SoundCue.error:
          HapticFeedback.heavyImpact();
        case SoundCue.info:
          HapticFeedback.selectionClick();
      }
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    try {
      await _player?.dispose();
    } catch (_) {}
  }
}

/// Silent implementation used in unit and widget tests.
class NoopSoundEffectService implements SoundEffectService {
  final List<SoundCue> playedCues = [];

  @override
  Future<void> play(SoundCue cue, {bool enabled = true}) async {
    if (enabled) playedCues.add(cue);
  }

  @override
  Future<void> dispose() async {}
}

final soundEffectServiceProvider = Provider<SoundEffectService>((ref) {
  final service = AudioPlayersSoundEffectService();
  ref.onDispose(service.dispose);
  return service;
});
