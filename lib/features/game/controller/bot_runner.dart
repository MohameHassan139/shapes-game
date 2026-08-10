import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shapes_engine/shapes_engine.dart';

/// Runs the AI off the UI thread.
///
/// Only primitives cross the isolate boundary — a handful of ints — so the
/// transfer cost is negligible and there is no chance of an unsendable object
/// sneaking in later.
class BotRunner {
  BotRunner({this.minThinkTime = const Duration(milliseconds: 120)});

  /// A floor on how long a bot appears to think, so a reply does not land
  /// before the player's finger has left the screen.
  ///
  /// Kept short deliberately. Easy and medium search in 2–15 ms, so a longer
  /// floor is not the bot thinking — it is the app sitting still, and it is
  /// what made every tier feel sluggish regardless of difficulty.
  final Duration minThinkTime;

  /// Web has no isolates. The search is time-budgeted, so running it inline
  /// there costs a single dropped frame rather than a hang, but we cap the
  /// budget to keep that frame short.
  static bool get _canUseIsolate => !kIsWeb;

  Future<Move?> think(GameState state, Difficulty difficulty) async {
    if (state.isOver) return null;
    final legal = state.legalMoves();
    if (legal.isEmpty) return null;
    if (legal.length == 1) {
      await Future<void>.delayed(minThinkTime);
      return legal.first;
    }

    final started = DateTime.now();
    final request = _BotRequest.fromState(state, difficulty, web: !_canUseIsolate);

    int slot;
    if (_canUseIsolate) {
      slot = await Isolate.run(() => _solve(request));
    } else {
      slot = _solve(request);
    }

    final elapsed = DateTime.now().difference(started);
    if (elapsed < minThinkTime) {
      await Future<void>.delayed(minThinkTime - elapsed);
    }

    final move = Move.fromSlot(slot);
    // Belt and braces: never hand an illegal move to the game.
    return state.isLegal(move) ? move : legal.first;
  }

  /// Best move plus the reason, for hints. Always full strength.
  Future<BotDecision?> analyse(
    GameState state, {
    Duration budget = const Duration(milliseconds: 500),
  }) async {
    if (state.isOver) return null;
    return Bot.analyse(state, budget: budget);
  }
}

/// Flat, primitives-only payload for the isolate.
@immutable
class _BotRequest {
  const _BotRequest({
    required this.occupancy,
    required this.remaining,
    required this.turn,
    required this.moveCount,
    required this.playerCount,
    required this.sameSize,
    required this.ordered,
    required this.concentric,
    required this.teams,
    required this.difficultyIndex,
    required this.budgetMs,
    required this.seed,
  });

  factory _BotRequest.fromState(
    GameState s,
    Difficulty d, {
    required bool web,
  }) {
    final profile = DifficultyProfile.of(d);
    var budget = profile.budget.inMilliseconds;
    // Without an isolate the search blocks the frame, so keep it short.
    if (web && budget > 400) budget = 400;
    return _BotRequest(
      occupancy: List<int>.of(s.occupancy),
      remaining: [
        for (final row in s.remaining) ...row,
      ],
      turn: s.turn,
      moveCount: s.moveCount,
      playerCount: s.playerCount,
      sameSize: s.config.conditions.sameSize,
      ordered: s.config.conditions.ordered,
      concentric: s.config.conditions.concentric,
      teams: s.config.teams,
      difficultyIndex: d.index,
      budgetMs: budget,
      seed: DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF,
    );
  }

  final List<int> occupancy;
  final List<int> remaining;
  final int turn;
  final int moveCount;
  final int playerCount;
  final bool sameSize;
  final bool ordered;
  final bool concentric;
  final bool teams;
  final int difficultyIndex;
  final int budgetMs;
  final int seed;

  GameState toState() => GameState.rehydrate(
        config: GameConfig(
          playerCount: playerCount,
          conditions: WinConditions(
            sameSize: sameSize,
            ordered: ordered,
            concentric: concentric,
          ),
          teams: teams,
        ),
        occupancy: occupancy,
        remaining: [
          for (var i = 0; i < playerCount; i++)
            remaining.sublist(i * 3, i * 3 + 3),
        ],
        turn: turn,
        moveCount: moveCount,
      );
}

/// Top-level so it can be torn off into the isolate.
int _solve(_BotRequest req) {
  final state = req.toState();
  final difficulty = Difficulty.values[req.difficultyIndex];
  final profile = DifficultyProfile.of(difficulty)
      .copyWith(budget: Duration(milliseconds: req.budgetMs));
  final bot = Bot(profile, random: Random(req.seed));
  final decision = bot.decide(state);
  return (decision?.move ?? state.legalMoves().first).slot;
}
