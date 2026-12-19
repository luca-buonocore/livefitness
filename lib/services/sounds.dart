import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Short sounds and vibrations of the reward flow. The audio context makes
/// them follow the silent switch (iOS) and the ringer mode (Android).
class Sounds {
  Sounds._();
  static final instance = Sounds._();

  final _player = AudioPlayer();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    await _player.setAudioContext(AudioContext(
      iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
      android: const AudioContextAndroid(
        usageType: AndroidUsageType.notificationEvent,
        contentType: AndroidContentType.sonification,
        audioFocus: AndroidAudioFocus.none,
      ),
    ));
    await _player.setReleaseMode(ReleaseMode.stop);
    _ready = true;
  }

  Future<void> _play(String file) async {
    try {
      await _init();
      await _player.stop();
      await _player.play(AssetSource('sounds/$file'));
    } catch (_) {
      // sound is a bonus: never break the flow for it
    }
  }

  Future<void> coins() async {
    HapticFeedback.lightImpact();
    await _play('coins.wav');
  }

  Future<void> slam() async {
    HapticFeedback.mediumImpact();
    await _play('slam.wav');
  }

  Future<void> chest() async {
    HapticFeedback.heavyImpact();
    await _play('chest.wav');
  }

  Future<void> fanfare() async {
    HapticFeedback.mediumImpact();
    await _play('fanfare.wav');
  }

  void tap() => HapticFeedback.selectionClick();
}
