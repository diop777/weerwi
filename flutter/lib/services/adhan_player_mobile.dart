import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'adhan_player.dart';

/// Lecteur audio natif Android & iOS (via `audioplayers`) pour préécouter chaque Muezzin
/// et jouer l'Adhan complet hors-ligne lorsque l'application est active.
class WeerWiAdhanPlayer {
  static AudioPlayer? _player;
  static String? _playingId;
  static VoidCallback? _onStateChanged;

  static String? get playingId => _playingId;
  static bool get isPlaying => _playingId != null;

  static Future<void> play(
    String muezzinId, {
    bool isFajrPrayer = false,
    bool fajrSpecial = true,
    VoidCallback? onStateChanged,
  }) async {
    await stop();
    final voice = findMuezzinById(muezzinId);
    if (voice.id == 'silent' || voice.rawResource.isEmpty) return;

    final fileKey = (isFajrPrayer && fajrSpecial && voice.isAdhanVoice) ? 'adhan_fajr' : voice.rawResource;
    final assetPath = fileKey == 'weerwi_adhan' ? 'audio/adhan_makkah.mp3' : 'audio/$fileKey.mp3';

    try {
      final p = AudioPlayer();
      _player = p;
      _playingId = muezzinId;
      _onStateChanged = onStateChanged;
      onStateChanged?.call();

      p.onPlayerComplete.listen((_) {
        if (_player == p) {
          _player = null;
          _playingId = null;
          _onStateChanged?.call();
        }
      });

      await p.setReleaseMode(ReleaseMode.stop);
      await p.play(AssetSource(assetPath));
    } catch (_) {
      _player = null;
      _playingId = null;
      onStateChanged?.call();
    }
  }

  static Future<void> stop() async {
    final prev = _player;
    _player = null;
    final hadPlaying = _playingId != null;
    _playingId = null;
    if (prev != null) {
      try {
        await prev.stop();
        await prev.dispose();
      } catch (_) {}
    }
    if (hadPlaying) {
      _onStateChanged?.call();
    }
  }
}
