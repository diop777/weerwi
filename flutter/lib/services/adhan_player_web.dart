// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

import 'package:flutter/foundation.dart';

import 'adhan_player.dart';

/// Lecteur audio Web HTML5 instantané pour l'écoute des Muezzins et l'appel à la prière en direct.
class WeerWiAdhanPlayer {
  static html.AudioElement? _audio;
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
    final ext = fileKey == 'weerwi_adhan' ? 'wav' : 'mp3';
    final url = ext == 'mp3' ? 'audio/$fileKey.mp3' : 'audio/adhan_makkah.mp3';

    try {
      final el = html.AudioElement(url)..preload = 'auto';
      _audio = el;
      _playingId = muezzinId;
      _onStateChanged = onStateChanged;
      onStateChanged?.call();

      el.onEnded.first.then((_) {
        if (_audio == el) {
          _audio = null;
          _playingId = null;
          _onStateChanged?.call();
        }
      });
      await el.play();
    } catch (_) {
      _audio = null;
      _playingId = null;
      onStateChanged?.call();
    }
  }

  static Future<void> stop() async {
    final prev = _audio;
    _audio = null;
    final hadPlaying = _playingId != null;
    _playingId = null;
    if (prev != null) {
      try {
        prev.pause();
        prev.currentTime = 0;
      } catch (_) {}
    }
    if (hadPlaying) {
      _onStateChanged?.call();
    }
  }
}
