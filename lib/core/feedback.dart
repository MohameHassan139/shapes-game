import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/game/flame/shapes_flame_game.dart';
import '../services/audio_service.dart';
import '../services/sfx_generator.dart';
import 'settings.dart';

/// Sound + haptics for board events.
///
/// A tactile board game with no tactile feedback feels dead, so this is wired
/// from day one rather than left as polish.
class FeedbackService {
  FeedbackService(this._ref);

  final Ref _ref;

  AppSettings get _settings => _ref.read(settingsProvider);

  void board(BoardEvent event) {
    final s = _settings;
    if (s.haptics) _haptic(event);
    if (s.sound) _sound(event);
  }

  void _haptic(BoardEvent event) {
    switch (event) {
      case BoardEvent.select:
        HapticFeedback.selectionClick();
      case BoardEvent.place:
        HapticFeedback.mediumImpact();
      case BoardEvent.opponentPlace:
        HapticFeedback.lightImpact();
      case BoardEvent.illegal:
        HapticFeedback.vibrate();
      case BoardEvent.win:
      case BoardEvent.lose:
      case BoardEvent.draw:
        HapticFeedback.heavyImpact();
    }
  }

  void _sound(BoardEvent event) {
    _ref.read(audioServiceProvider).playBoardEvent(event);
  }

  void tap() {
    final s = _settings;
    if (s.haptics) HapticFeedback.selectionClick();
    if (s.sound) _ref.read(audioServiceProvider).playSfx(SfxType.tap);
  }
}

final feedbackProvider = Provider<FeedbackService>(FeedbackService.new);

