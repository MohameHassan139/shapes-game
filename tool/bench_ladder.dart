// Measures how strong each difficulty tier actually plays.
//
//   dart run tool/bench_ladder.dart
//
// Two things it answers:
//  1. Does a "competent beginner" (takes wins, blocks threats, else centre)
//     beat each tier? Anything above Easy should lose to this rarely.
//  2. Does each tier beat the tier below it, in the 60-80% band?

import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';

const gamesPerPairing = 60;

void main() {
  print('=== beginner vs each tier (2 players) ===');
  for (final d in Difficulty.values) {
    final r = _run(
      playerCount: 2,
      seatPolicies: [_beginner, _botPolicy(d)],
      games: gamesPerPairing,
    );
    print('beginner vs ${d.name.padRight(9)} '
        'beginner wins ${_pct(r[0], gamesPerPairing)}  '
        'bot wins ${_pct(r[1], gamesPerPairing)}  '
        'draws ${_pct(gamesPerPairing - r[0] - r[1], gamesPerPairing)}');
  }

  print('\n=== beginner vs each tier (4 players, 1 human + 3 bots) ===');
  for (final d in Difficulty.values) {
    final policies = [
      _beginner,
      _botPolicy(d),
      _botPolicy(d),
      _botPolicy(d),
    ];
    final r = _run(playerCount: 4, seatPolicies: policies, games: 40);
    print('beginner vs ${d.name.padRight(9)} beginner wins ${_pct(r[0], 40)}');
  }

  print('\n=== adjacent tiers (2 players) ===');
  for (var i = 0; i + 1 < Difficulty.values.length; i++) {
    final lower = Difficulty.values[i];
    final upper = Difficulty.values[i + 1];
    final r = _run(
      playerCount: 2,
      seatPolicies: [_botPolicy(upper), _botPolicy(lower)],
      games: gamesPerPairing,
    );
    print('${upper.name.padRight(9)} vs ${lower.name.padRight(9)} '
        'stronger wins ${_pct(r[0], gamesPerPairing)}');
  }
}

String _pct(int n, int total) =>
    '${(100 * n / total).toStringAsFixed(0).padLeft(3)}%';

typedef Policy = Move Function(GameState state, Random rng);

Policy _botPolicy(Difficulty d) {
  return (state, rng) {
    final bot = Bot(
      DifficultyProfile.of(d).copyWith(
        // Keep the benchmark quick; strength per unit budget is what matters.
        budget: const Duration(milliseconds: 120),
      ),
      random: rng,
    );
    return bot.decide(state)!.move;
  };
}

/// Takes a win, blocks a single threat, otherwise prefers the centre.
/// A bot that loses to this is mislabelled, whatever it is called.
Move _beginner(GameState state, Random rng) {
  final seat = state.turn;
  final wins = state.winningMovesFor(seat);
  if (wins.isNotEmpty) return wins.first;
  for (final entry in state.threatsAgainst(seat).entries) {
    for (final mv in entry.value) {
      if (state.isLegal(mv)) return mv;
    }
  }
  final legal = state.legalMoves();
  final centre = legal.where((m) => m.cell == 4).toList();
  if (centre.isNotEmpty) return centre[rng.nextInt(centre.length)];
  return legal[rng.nextInt(legal.length)];
}

/// Returns wins per seat.
List<int> _run({
  required int playerCount,
  required List<Policy> seatPolicies,
  required int games,
}) {
  final wins = List<int>.filled(playerCount, 0);
  for (var g = 0; g < games; g++) {
    final rng = Random(g * 7919 + 13);
    var state = GameState.initial(GameConfig(playerCount: playerCount));
    // Alternate who moves first so the first-move advantage cancels out.
    final offset = g % playerCount;
    while (!state.isOver) {
      final policy = seatPolicies[(state.turn + offset) % playerCount];
      state = state.apply(policy(state, rng));
    }
    final winner = state.result?.winnerSeat;
    if (winner != null) {
      wins[(winner + offset) % playerCount]++;
    }
  }
  return wins;
}
