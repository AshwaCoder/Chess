import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

enum ChessSound { move, capture, castle, check, promote, gameEnd, notify }

class SoundService {
  static final SoundService instance = SoundService._();
  SoundService._();

  AudioPlayer? _player;
  bool soundEnabled = true;
  bool hapticsEnabled = true;

  static const Map<ChessSound, String> _assetMap = {
    ChessSound.move: 'sounds/move.wav',
    ChessSound.capture: 'sounds/capture.wav',
    ChessSound.castle: 'sounds/castle.wav',
    ChessSound.check: 'sounds/check.wav',
    ChessSound.promote: 'sounds/promote.wav',
    ChessSound.gameEnd: 'sounds/game_end.wav',
    ChessSound.notify: 'sounds/notify.wav',
  };

  Future<void> play(ChessSound sound) async {
    if (hapticsEnabled) {
      switch (sound) {
        case ChessSound.capture:
        case ChessSound.check:
          HapticFeedback.mediumImpact();
          break;
        case ChessSound.gameEnd:
        case ChessSound.promote:
          HapticFeedback.heavyImpact();
          break;
        default:
          HapticFeedback.selectionClick();
      }
    }

    if (!soundEnabled) return;
    final asset = _assetMap[sound];
    if (asset == null) return;

    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(AssetSource(asset), volume: 0.85);
    } catch (_) {
      // Ignore audio failures on headless or unsupported test environments.
    }
  }

  void dispose() {
    _player?.dispose();
    _player = null;
  }
}
