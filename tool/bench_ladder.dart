// Measures how strong each difficulty tier actually plays.
//
//   dart run tool/bench_ladder.dart
//
// Why the split by who opens: Shapes Game is a **proven first-player win** at
// 2 players (see tool/solve_opening.dart — "edge medium" solves to a forced
// win exhaustively). So a raw win rate between two competent bots is just a
// report of who moved first, and tells you nothing about strength.
//
// The two numbers that DO measure strength:
//   CONVERT — win rate when the bot opens. A strong bot converts its
//             theoretical win; a weak one throws it away.
//   HOLD    — win rate when the bot moves second. Only possible when the
//             opponent misplays, so this measures punishing power.

import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';

const games = 60;

void main() {
  print('Shapes Game is a proven first-player win at 2 players, so strength');
  print('is measured as CONVERT (win% when opening) and HOLD (win% when');
  print('moving second). CONVERT should approach 100% as tiers get stronger.\n');

  print('=== each tier vs a competent beginner (2 players) ===');
  print('tier       CONVERT   HOLD');
  for (final d in Difficulty.values) {
    final r = _split(_botPolicy(d), _beginner);
    print('${d.name.padRight(10)} ${_pct(r.aFirstWins)}   ${_pct(r.aSecondWins)}');
  }

  print('\n=== each tier vs a fork-seeing human (2 players) ===');
  print('tier       CONVERT   HOLD');
  for (final d in Difficulty.values) {
    final r = _split(_botPolicy(d), _sharpHuman);
    print('${d.name.padRight(10)} ${_pct(r.aFirstWins)}   ${_pct(r.aSecondWins)}');
  }

  print('\n=== adjacent tiers (2 players) ===');
  print('pairing                  stronger CONVERT   stronger HOLD');
  for (var i = 0; i + 1 < Difficulty.values.length; i++) {
    final lower = Difficulty.values[i];
    final upper = Difficulty.values[i + 1];
    final r = _split(_botPolicy(upper), _botPolicy(lower));
    print('${upper.name.padRight(10)} vs ${lower.name.padRight(10)} '
        '     ${_pct(r.aFirstWins)}            ${_pct(r.aSecondWins)}');
  }

  print('\n=== 4 players, 1 beginner + 3 bots (beginner win%) ===');
  for (final d in Difficulty.values) {
    var wins = 0;
    for (var g = 0; g < 40; g++) {
      final rng = Random(g * 7919 + 13);
      final policies = [_beginner, _botPolicy(d), _botPolicy(d), _botPolicy(d)];
      var state = GameState.initial(
        const GameConfig(playerCount: 4),
        startingSeat: g % 4,
      );
      while (!state.isOver) {
        state = state.apply(policies[state.turn](state, rng));
      }
      if (state.result?.winnerSeat == 0) wins++;
    }
    print('${d.name.padRight(10)} beginner wins ${(100 * wins / 40).round()}%');
  }
}

String _pct(int n) => '${(100 * n / (games ~/ 2)).round().toString().padLeft(3)}%';

typedef Policy = Move Function(GameState state, Random rng);

class _Split {
  int aFirstWins = 0;
  int aSecondWins = 0;
}

/// Plays [games] games, half with A opening and half with B opening, and
/// reports A's wins in each half separately.
_Split _split(Policy a, Policy b) {
  final out = _Split();
  for (var g = 0; g < games; g++) {
    final aOpens = g.isEven;
    final rng = Random(g * 7919 + 13);
    // Seat 0 is always A; the opening seat is what alternates.
    var state = GameState.initial(
      GameConfig.twoPlayer,
      startingSeat: aOpens ? 0 : 1,
    );
    while (!state.isOver) {
      state = state.apply((state.turn == 0 ? a : b)(state, rng));
    }
    if (state.result?.winnerSeat == 0) {
      if (aOpens) {
        out.aFirstWins++;
      } else {
        out.aSecondWins++;
      }
    }
  }
  return out;
}

Policy _botPolicy(Difficulty d) {
  return (state, rng) => Bot(
        DifficultyProfile.of(d).copyWith(
          // Cap the wall clock so the benchmark finishes; depth and rollout
          // caps are what separate the tiers, and those are untouched.
          budget: const Duration(milliseconds: 250),
        ),
        random: rng,
      ).decide(state)!.move;
}

/// Takes a win, blocks a threat, otherwise prefers the centre.
Move _beginner(GameState state, Random rng) {
  final seat = state.turn;
  final wins = state.winningMovesFor(seat);
  if (wins.isNotEmpty) return wins.first;
  for (final e in state.threatsAgainst(seat).entries) {
    for (final mv in e.value) {
      if (state.isLegal(mv)) return mv;
    }
  }
  final legal = state.legalMoves();
  final centre = legal.where((m) => m.cell == 4).toList();
  if (centre.isNotEmpty) return centre[rng.nextInt(centre.length)];
  return legal[rng.nextInt(legal.length)];
}

/// Also looks for double threats. Roughly an attentive adult.
Move _sharpHuman(GameState state, Random rng) {
  final seat = state.turn;
  final wins = state.winningMovesFor(seat);
  if (wins.isNotEmpty) return wins.first;
  for (final e in state.threatsAgainst(seat).entries) {
    for (final mv in e.value) {
      if (state.isLegal(mv)) return mv;
    }
  }
  Move? fork;
  var best = 1;
  for (final mv in state.legalMoves()) {
    final after = state.applyUnchecked(mv);
    final threats = after.winningMovesFor(seat).length;
    if (threats > best) {
      best = threats;
      fork = mv;
    }
  }
  if (fork != null) return fork;
  final legal = state.legalMoves();
  final centre = legal.where((m) => m.cell == 4).toList();
  if (centre.isNotEmpty) return centre[rng.nextInt(centre.length)];
  return legal[rng.nextInt(legal.length)];
}
