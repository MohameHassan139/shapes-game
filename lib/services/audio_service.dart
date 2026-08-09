import 'dart:async';

// flame_audio re-exports audioplayers (AudioPlayer, Source, ...), and
// foundation provides Uint8List — importing either directly would mean
// depending on a package this app does not declare.
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings.dart';
import '../features/game/flame/shapes_flame_game.dart';
import 'sfx_generator.dart';

/// Audio service responsible for managing background music and game sound effects.
/// Uses [FlameAudio.bgm] for `assets/audio/vector_racing_hard_loop.mp3` and
/// synthesized WAV audio sources for low-latency sound effects.
class AudioService with WidgetsBindingObserver {
  AudioService(this._ref) {
    _init();
  }

  final Ref _ref;
  bool _bgmInitialized = false;
  bool _isBgmPlaying = false;

  final Map<SfxType, Uint8List> _sfxCache = {};
  final Map<SfxType, AudioPlayer> _sfxPlayers = {};

  void _init() {
    WidgetsBinding.instance.addObserver(this);
    _preloadSfx();

    _ref.listen<AppSettings>(settingsProvider, (previous, next) {
      if (previous?.music != next.music) {
        _handleMusicSetting(next.music);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final settings = _ref.read(settingsProvider);
      _handleMusicSetting(settings.music);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final musicEnabled = _ref.read(settingsProvider).music;
    if (!musicEnabled) return;

    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _pauseBgm();
    } else if (state == AppLifecycleState.resumed) {
      _resumeBgm();
    }
  }

  void _handleMusicSetting(bool enabled) {
    if (enabled) {
      playBgm();
    } else {
      stopBgm();
    }
  }

  /// Plays background music loop from assets/audio/vector_racing_hard_loop.mp3
  Future<void> playBgm() async {
    try {
      if (!_bgmInitialized) {
        FlameAudio.bgm.initialize();
        _bgmInitialized = true;
      }
      await FlameAudio.bgm.play('vector_racing_hard_loop.mp3', volume: 0.45);
      _isBgmPlaying = true;
    } catch (e) {
      debugPrint('AudioService: Error starting background music: $e');
    }
  }

  /// Stops background music
  Future<void> stopBgm() async {
    try {
      if (_isBgmPlaying || _bgmInitialized) {
        await FlameAudio.bgm.stop();
        _isBgmPlaying = false;
      }
    } catch (e) {
      debugPrint('AudioService: Error stopping background music: $e');
    }
  }

  Future<void> _pauseBgm() async {
    try {
      if (_isBgmPlaying) {
        await FlameAudio.bgm.pause();
      }
    } catch (e) {
      debugPrint('AudioService: Error pausing background music: $e');
    }
  }

  Future<void> _resumeBgm() async {
    try {
      if (_isBgmPlaying) {
        await FlameAudio.bgm.resume();
      }
    } catch (e) {
      debugPrint('AudioService: Error resuming background music: $e');
    }
  }

  /// Plays sound effect for a specific [SfxType]
  void playSfx(SfxType type) {
    final soundEnabled = _ref.read(settingsProvider).sound;
    if (!soundEnabled) return;

    try {
      final sfxName = switch (type) {
        SfxType.select => 'select.wav',
        SfxType.place => 'place.wav',
        SfxType.opponentPlace => 'opponent_place.wav',
        SfxType.illegal => 'illegal.wav',
        SfxType.win => 'win.wav',
        SfxType.lose => 'lose.wav',
        SfxType.draw => 'draw.wav',
        SfxType.tap => 'tap.wav',
      };

      // `catchError` on a Future<AudioPlayer> has to return an AudioPlayer,
      // which we have no way to produce on failure. Handle it with an async
      // wrapper instead, so the fallback runs and nothing is left to return.
      unawaited(() async {
        try {
          await FlameAudio.play(sfxName, volume: 0.75);
        } catch (_) {
          _playCachedSfx(type);
        }
      }());
    } catch (_) {
      _playCachedSfx(type);
    }
  }

  /// Plays sound effect corresponding to board events
  void playBoardEvent(BoardEvent event) {
    switch (event) {
      case BoardEvent.select:
        playSfx(SfxType.select);
      case BoardEvent.place:
        playSfx(SfxType.place);
      case BoardEvent.opponentPlace:
        playSfx(SfxType.opponentPlace);
      case BoardEvent.illegal:
        playSfx(SfxType.illegal);
      case BoardEvent.win:
        playSfx(SfxType.win);
      case BoardEvent.lose:
        playSfx(SfxType.lose);
      case BoardEvent.draw:
        playSfx(SfxType.draw);
    }
  }

  void _playCachedSfx(SfxType type) async {
    try {
      final bytes = _sfxCache[type];
      if (bytes == null) {
        SystemSound.play(SystemSoundType.click);
        return;
      }
      final player = _sfxPlayers.putIfAbsent(type, () => AudioPlayer());
      await player.stop();
      await player.play(BytesSource(bytes), volume: 0.75);
    } catch (_) {
      SystemSound.play(SystemSoundType.click);
    }
  }

  void _preloadSfx() {
    for (final type in SfxType.values) {
      _sfxCache[type] = generateSfxWav(type);
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stopBgm();
    for (final player in _sfxPlayers.values) {
      player.dispose();
    }
    _sfxPlayers.clear();
  }
}

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService(ref);
  ref.onDispose(service.dispose);
  return service;
});
