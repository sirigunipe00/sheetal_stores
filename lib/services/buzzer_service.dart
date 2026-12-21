import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Looping store-floor buzzer. Plays until the pending order is handled.
class BuzzerService {
  BuzzerService._();
  static final BuzzerService instance = BuzzerService._();

  final AudioPlayer _player = AudioPlayer();
  bool _wantPlaying = false;
  bool _prepared = false;
  int _token = 0;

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
    _wantPlaying = true;
    final token = ++_token;
    try {
      await _prepare();
      if (!_wantPlaying || token != _token) return;
      await _player.stop();
      if (!_wantPlaying || token != _token) return;
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(1);
      await _player.play(AssetSource('sounds/store_buzzer.wav'));
      // Accept/reject may have stopped us while play() was starting.
      if (!_wantPlaying || token != _token) {
        await _player.stop();
      }
    } catch (error) {
      debugPrint('[Buzzer] play failed: $error');
      if (_wantPlaying && token == _token) {
        SystemSound.play(SystemSoundType.alert);
      }
    }
    if (_wantPlaying && token == _token) {
      await HapticFeedback.heavyImpact();
    }
  }

  Future<void> stop() async {
    _wantPlaying = false;
    _token++;
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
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

  bool get isPlaying => _wantPlaying;
}
