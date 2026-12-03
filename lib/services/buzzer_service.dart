import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Looping store-floor buzzer. Plays until the pending order is handled.
class BuzzerService {
  BuzzerService._();
  static final BuzzerService instance = BuzzerService._();

  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  bool _prepared = false;

  Future<void> _prepare() async {
    if (_prepared) return;
    _prepared = true;
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: {AVAudioSessionOptions.mixWithOthers},
          ),
          android: AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.alarm,
            audioFocus: AndroidAudioFocus.gain,
          ),
        ),
      );
    } catch (error) {
      debugPrint('[Buzzer] audio context: $error');
    }
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.setVolume(1);
  }

  Future<void> start() async {
    if (_playing) {
      // Already looping the store floor alert.
      return;
    }
    _playing = true;
    try {
      await _prepare();
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(1);
      await _player.play(AssetSource('sounds/store_buzzer.wav'));
    } catch (error) {
      debugPrint('[Buzzer] play failed: $error');
      _playing = false;
      SystemSound.play(SystemSoundType.alert);
    }
    await HapticFeedback.heavyImpact();
  }

  Future<void> stop() async {
    _playing = false;
    try {
      await _player.stop();
    } catch (_) {}
  }

  /// Single non-looping alert for new delivery partner registration requests.
  Future<void> pingOnce() async {
    try {
      await SystemSound.play(SystemSoundType.alert);
      await HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  bool get isPlaying => _playing;
}
