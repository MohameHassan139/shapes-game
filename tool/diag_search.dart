// Diagnoses whether the search converts thinking time into strength.
//
//   dart run tool/diag_search.dart

import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';

void main() {
  print('=== does depth grow with budget? (2P, opening) ===');
  for (final ms in [50, 120, 400, 800, 1500, 2500]) {
    final state = GameState.initial(GameConfig.twoPlayer);
    final nm = Negamax(SearchNode.from(state));
    final sw = Stopwatch()..start();
    final best = nm.search(Duration(milliseconds: ms));
    sw.stop();
    print('budget ${ms.toString().padLeft(5)}ms  '
        'depth ${nm.stats.depth.toString().padLeft(2)}  '
        'nodes ${nm.stats.nodes.toString().padLeft(9)}  '
        'ttHits ${nm.stats.ttHits.toString().padLeft(8)}  '
        'elapsed ${sw.elapsedMilliseconds}ms  '
        'best $best');
  }

  print('\n=== nodes per second ===');
  final state = GameState.initial(GameConfig.twoPlayer);
  final nm = Negamax(SearchNode.from(state));
  final sw = Stopwatch()..start();
  nm.search(const Duration(milliseconds: 1000));
  sw.stop();
  print('${(nm.stats.nodes / sw.elapsedMilliseconds * 1000 / 1000).round()}k nodes/sec');

  print('\n=== head to head with REAL budgets (2P, 40 games) ===');
  for (final pair in [
    [Difficulty.master, Difficulty.hard],
    [Difficulty.master, Difficulty.veryHard],
    [Difficulty.veryHard, Difficulty.hard],
    [Difficulty.hard, Difficulty.medium],
  ]) {
    final r = _head(pair[0], pair[1], games: 40);
    print('${pair[0].name.padRight(9)} vs ${pair[1].name.padRight(9)} '
        '${r[0]} - ${r[1]}  (draws ${40 - r[0] - r[1]})');
  }

  print('\n=== can a 4-ply-lookahead human beat each tier? ===');
  for (final d in Difficulty.values) {
    final r = _vsStrongHuman(d, games: 30);
    print('${d.name.padRight(9)} human wins ${r[0]}  bot wins ${r[1]}  '
        'draws ${30 - r[0] - r[1]}');
  }
}

List<int> _head(Difficulty a, Difficulty b, {required int games}) {
  final wins = [0, 0];
  for (var g = 0; g < games; g++) {
    final rng = Random(g * 7919 + 13);
    final bots = [
      Bot(DifficultyProfile.of(a), random: Random(rng.nextInt(1 << 30))),
      Bot(DifficultyProfile.of(b), random: Random(rng.nextInt(1 << 30))),
    ];
    var state = GameState.initial(GameConfig.twoPlayer);
    final offset = g % 2;
    while (!state.isOver) {
      final who = (state.turn + offset) % 2;
      state = state.apply(bots[who].decide(state)!.move);
    }
    final winner = state.result?.winnerSeat;
    if (winner != null) wins[(winner + offset) % 2]++;
  }
  return wins;
}

/// A human who takes wins, blocks, prefers forks, and otherwise searches
/// shallowly. Roughly what an attentive person does.
List<int> _vsStrongHuman(Difficulty d, {required int games}) {
  final wins = [0, 0];
  for (var g = 0; g < games; g++) {
    final rng = Random(g * 31 + 7);
    final bot = Bot(DifficultyProfile.of(d), random: Random(g));
    var state = GameState.initial(GameConfig.twoPlayer);
    final offset = g % 2;
    while (!state.isOver) {
      final who = (state.turn + offset) % 2;
      state = state.apply(
        who == 0 ? _human(state, rng) : bot.decide(state)!.move,
      );
    }
    final winner = state.result?.winnerSeat;
    if (winner != null) wins[(winner + offset) % 2]++;
  }
  return wins;
}

Move _human(GameState state, Random rng) {
  final seat = state.turn;
  final wins = state.winningMovesFor(seat);
  if (wins.isNotEmpty) return wins.first;
  for (final e in state.threatsAgainst(seat).entries) {
    for (final mv in e.value) {
      if (state.isLegal(mv)) return mv;
    }
  }
  // Prefer a move that creates two threats at once.
  Move? fork;
  var bestThreats = 1;
  for (final mv in state.legalMoves()) {
    final after = state.applyUnchecked(mv);
    final t = after.winningMovesFor(seat).length;
    if (t > bestThreats) {
      bestThreats = t;
      fork = mv;
    }
  }
  if (fork != null) return fork;
  final legal = state.legalMoves();
  final centre = legal.where((m) => m.cell == 4).toList();
  if (centre.isNotEmpty) return centre[rng.nextInt(centre.length)];
  return legal[rng.nextInt(legal.length)];
}
