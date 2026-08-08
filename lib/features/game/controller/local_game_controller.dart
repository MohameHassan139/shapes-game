import 'dart:async';

import 'package:shapes_engine/shapes_engine.dart';

import 'bot_runner.dart';
import 'game_controller.dart';

/// Drives offline play: pass-and-play, vs AI, or any mix of the two.
///
/// Bot seats are declared in [SeatInfo.isBot]; the controller drives them
/// automatically after every human move, so the UI never has to know the
/// difference.
class LocalGameController extends GameController {
  LocalGameController({
    required GameConfig config,
    required List<SeatInfo> seats,
    this.allowUndo = true,
    this.allowHints = true,
    int startingSeat = 0,
    BotRunner? runner,
  })  : _runner = runner ?? BotRunner(),
        _startingSeat = startingSeat % config.playerCount,
        _state = GameState.initial(config,
            startingSeat: startingSeat % config.playerCount),
        _seats = seats,
        _config = config {
    _meta = GameMeta(
      seats: seats,
      controlledSeats: {
        for (final s in seats)
          if (!s.isBot) s.seat,
      },
    );
    _history.add(_state);
    // A bot may hold seat 0.
    scheduleMicrotask(_maybeRunBots);
  }

  final BotRunner _runner;
  final GameConfig _config;
  final List<SeatInfo> _seats;
  final bool allowUndo;
  final bool allowHints;

  final List<GameState> _history = [];

  /// Who opened this game. Rotated on every rematch — moving first is a large
  /// advantage in this game (at 2 players it is a proven forced win), so a
  /// fixed starter would decide the match before a piece is placed.
  int _startingSeat;

  GameState _state;
  late GameMeta _meta;
  bool _disposed = false;
  int _botGeneration = 0;

  @override
  GameState get state => _state;

  @override
  GameMeta get meta => _meta;

  @override
  bool get canUndo =>
      allowUndo && _history.length > 1 && meta.thinkingSeat == null;

  @override
  bool get canHint =>
      allowHints && !_state.isOver && _meta.controls(_state.turn);

  @override
  bool get supportsRematch => true;

  @override
  Future<MoveOutcome> submit(Move move) async {
    if (_state.isOver) return const MoveOutcome.rejected(MoveRejection.gameOver);
    if (!_meta.controls(_state.turn)) {
      return const MoveOutcome.rejected(MoveRejection.notYourTurn);
    }
    final err = _state.legalityError(move);
    if (err != null) {
      return MoveOutcome.rejected(MoveRejection.illegal, err);
    }

    _apply(move);
    unawaited(_maybeRunBots());
    return const MoveOutcome.accepted();
  }

  void _apply(Move move) {
    _state = _state.apply(move);
    _history.add(_state);
    _notify();
  }

  /// Plays out every consecutive bot seat until it is a human's turn again.
  Future<void> _maybeRunBots() async {
    final generation = ++_botGeneration;
    while (!_disposed &&
        !_state.isOver &&
        _seats[_state.turn].isBot &&
        generation == _botGeneration) {
      final seat = _state.turn;
      final level = _seats[seat].botLevel ?? Difficulty.medium;

      _meta = _meta.copyWith(thinkingSeat: seat);
      _notify();

      final move = await _runner.think(_state, level);

      // The player may have undone or quit while the bot was thinking.
      if (_disposed || generation != _botGeneration) return;
      _meta = _meta.copyWith(clearThinking: true);

      if (move == null || !_state.isLegal(move)) {
        final legal = _state.legalMoves();
        if (legal.isEmpty) break;
        _apply(legal.first);
      } else {
        _apply(move);
      }
    }
    if (!_disposed && generation == _botGeneration) {
      _meta = _meta.copyWith(clearThinking: true);
      _notify();
    }
  }

  @override
  Future<void> undo() async {
    if (!canUndo) return;
    // Cancel any in-flight bot thinking so it cannot land on a stale board.
    _botGeneration++;
    _meta = _meta.copyWith(clearThinking: true);

    // Step back past bot moves to the player's own previous decision.
    do {
      _history.removeLast();
      _state = _history.last;
    } while (_history.length > 1 &&
        !_meta.controls(_state.turn) &&
        !_state.isOver);

    _notify();
    if (!_state.isOver && _seats[_state.turn].isBot) {
      unawaited(_maybeRunBots());
    }
  }

  @override
  Future<BotDecision?> hint() async {
    if (!canHint) return null;
    return _runner.analyse(_state);
  }

  @override
  Future<void> resign() async {
    if (_state.isOver) return;
    _botGeneration++;
    _state = _state.withForfeit(_state.turn, ForfeitReason.resign);
    _history.add(_state);
    _meta = _meta.copyWith(clearThinking: true);
    _notify();
  }

  @override
  Future<void> requestRematch() async {
    _botGeneration++;
    // Rotate who opens. Without this, a rematch is the same coin flip every
    // time and the same side wins every time.
    _startingSeat = (_startingSeat + 1) % _config.playerCount;
    _state = GameState.initial(_config, startingSeat: _startingSeat);
    _history
      ..clear()
      ..add(_state);
    _meta = _meta.copyWith(clearThinking: true, clearError: true);
    _notify();
    unawaited(_maybeRunBots());
  }

  /// Whose turn it was at the opening of the current game.
  int get startingSeat => _startingSeat;

  /// Full move list, for the replay viewer and post-game analysis.
  List<Move> get moveHistory => [
        for (var i = 1; i < _history.length; i++)
          if (_history[i].lastMove != null) _history[i].lastMove!,
      ];

  List<GameState> get stateHistory => List.unmodifiable(_history);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _botGeneration++;
    super.dispose();
  }
}
