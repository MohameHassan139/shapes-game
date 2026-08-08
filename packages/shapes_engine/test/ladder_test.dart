import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';
import 'package:test/test.dart';

/// Guards the difficulty ladder against silently collapsing.
///
/// It collapsed once already: every tier finished its search well inside its
/// budget, so Hard, Very Hard and Master all produced identical moves and the
/// difficulty selector did nothing. These tests fail if that recurs.
///
/// Measured as CONVERT / HOLD rather than raw win rate, because Shapes Game is
/// a **proven first-player win** at 2 players (tool/solve_opening.dart solves
/// "edge medium" exhaustively to a forced win). A raw head-to-head win rate
/// between two competent bots just reports who moved first.
void main() {
  group('difficulty tiers are distinguishable', () {
    test('every tier produces a distinct search configuration', () {
      final profiles = Difficulty.values.map(DifficultyProfile.of).toList();

      // Depth must be strictly increasing — it is the primary strength dial.
      for (var i = 1; i < profiles.length; i++) {
        expect(profiles[i].maxDepth, greaterThan(profiles[i - 1].maxDepth),
            reason: '${profiles[i].difficulty.name} must search deeper than '
                '${profiles[i - 1].difficulty.name}');
        expect(
          profiles[i].maxSimulations,
          greaterThan(profiles[i - 1].maxSimulations),
          reason: '${profiles[i].difficulty.name} must simulate more than '
              '${profiles[i - 1].difficulty.name}',
        );
      }

      // Fallibility must be strictly decreasing.
      for (var i = 1; i < profiles.length; i++) {
        expect(
          profiles[i].blunderRate,
          lessThan(profiles[i - 1].blunderRate),
          reason: '${profiles[i].difficulty.name} must blunder less than '
              '${profiles[i - 1].difficulty.name}',
        );
      }

      // Only Master is flawless.
      expect(DifficultyProfile.of(Difficulty.master).blunderRate, 0);
      expect(
        DifficultyProfile.of(Difficulty.veryHard).blunderRate,
        greaterThan(0),
        reason: 'Master must be the only tier that never slips',
      );
    });

    test('tiers actually play differently from the same position', () {
      // The regression that started this: identical moves across tiers.
      final rng = Random(4242);
      var disagreements = 0;
      const positions = 60;

      for (var i = 0; i < positions; i++) {
        var state = GameState.initial(GameConfig.twoPlayer,
            startingSeat: i % 2);
        final steps = rng.nextInt(8);
        for (var k = 0; k < steps && !state.isOver; k++) {
          final ms = state.legalMoves();
          state = state.apply(ms[rng.nextInt(ms.length)]);
        }
        if (state.isOver) continue;

        final easy = Bot(
          DifficultyProfile.of(Difficulty.easy)
              .copyWith(budget: const Duration(milliseconds: 40)),
          random: Random(i),
        ).decide(state)!;
        final master = Bot(
          DifficultyProfile.of(Difficulty.master)
              .copyWith(budget: const Duration(milliseconds: 120)),
          random: Random(i),
        ).decide(state)!;
        if (easy.move != master.move) disagreements++;
      }

      expect(disagreements, greaterThan(positions ~/ 4),
          reason: 'Easy and Master should disagree often; if they rarely do, '
              'the tiers have collapsed into one strength again');
    });

    test('Easy squanders won games; the rest convert them', () {
      // CONVERT: win rate when the bot opens. Since opening is a theoretical
      // win, a competent tier should nearly always convert and Easy should
      // not.
      final easyConvert = _convertRate(Difficulty.easy);
      final masterConvert = _convertRate(Difficulty.master);

      expect(easyConvert, lessThan(0.85),
          reason: 'Easy must throw away won games — a child has to beat it');
      expect(masterConvert, greaterThan(0.9),
          reason: 'Master must convert a theoretically won opening');
      expect(masterConvert, greaterThan(easyConvert));
    });

    test('stronger tiers punish a beginner more often when moving second', () {
      // HOLD: winning as the second player is only possible when the opponent
      // errs, so this is a direct measure of punishing power.
      final easyHold = _holdRate(Difficulty.easy);
      final masterHold = _holdRate(Difficulty.master);

      expect(masterHold, greaterThan(easyHold + 0.2),
          reason: 'Master must punish mistakes far more than Easy '
              '(easy=$easyHold master=$masterHold)');
    });
  });
}

const _games = 20;
const _fast = Duration(milliseconds: 60);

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

/// Win rate for the bot (seat 0) when the bot opens.
double _convertRate(Difficulty d) => _rate(d, botOpens: true);

/// Win rate for the bot (seat 0) when the beginner opens.
double _holdRate(Difficulty d) => _rate(d, botOpens: false);

double _rate(Difficulty d, {required bool botOpens}) {
  var wins = 0;
  for (var g = 0; g < _games; g++) {
    final rng = Random(g * 7919 + 13);
    final bot = Bot(
      DifficultyProfile.of(d).copyWith(budget: _fast),
      random: Random(g),
    );
    var state = GameState.initial(
      GameConfig.twoPlayer,
      startingSeat: botOpens ? 0 : 1,
    );
    while (!state.isOver) {
      state = state.apply(
        state.turn == 0 ? bot.decide(state)!.move : _beginner(state, rng),
      );
    }
    if (state.result?.winnerSeat == 0) wins++;
  }
  return wins / _games;
}
