import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';
import 'package:test/test.dart';

/// Fast budgets so the suite stays quick. Strength gates that need real
/// thinking time use their own budget.
const _fast = Duration(milliseconds: 60);

/// Generates a random reachable position with at least one legal move.
GameState randomPosition(Random rng, int playerCount, {int maxPly = 14}) {
  while (true) {
    var g = GameState.initial(GameConfig(playerCount: playerCount));
    final steps = rng.nextInt(maxPly);
    for (var i = 0; i < steps; i++) {
      final ms = g.legalMoves();
      if (ms.isEmpty) break;
      g = g.apply(ms[rng.nextInt(ms.length)]);
      if (g.isOver) break;
    }
    if (!g.isOver && g.legalMoves().isNotEmpty) return g;
  }
}

/// A position where the seat to move has at least one immediate win.
GameState? positionWithWinInOne(Random rng, int playerCount) {
  final g = randomPosition(rng, playerCount);
  return g.winningMovesFor(g.turn).isEmpty ? null : g;
}

void main() {
  group('tactics', () {
    test('finds a win in one', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0,
      }, turn: 0);
      final t = Tactics.findIn(g, 0);
      expect(t.kind, TacticKind.win);
      expect(t.move, const Move(2, PieceSize.small));
    });

    test('finds the block when an opponent threatens', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 1,
        slotOf(1, 0): 1,
      }, turn: 0);
      final t = Tactics.findIn(g, 0);
      expect(t.kind, TacticKind.block);
      expect(t.move, const Move(2, PieceSize.small));
    });

    test('prefers winning over blocking', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0, slotOf(1, 0): 0, // seat 0 wins at cell 2 small
        slotOf(3, 1): 1, slotOf(4, 1): 1, // seat 1 wins at cell 5 medium
      }, turn: 0);
      final t = Tactics.findIn(g, 0);
      expect(t.kind, TacticKind.win);
    });

    test('reports no tactic on a quiet board', () {
      final g = GameState.initial(GameConfig.twoPlayer);
      expect(Tactics.findIn(g, 0).kind, TacticKind.none);
    });
  });

  group('strength gates', () {
    // These are the non-negotiable gates from docs/11. A bot that misses a
    // win-in-one or a block-in-one destroys player trust immediately.
    for (final d in [
      Difficulty.medium,
      Difficulty.hard,
      Difficulty.veryHard,
      Difficulty.master,
    ]) {
      test('${d.name} always takes an available win in one', () {
        final rng = Random(1234);
        var checked = 0;
        for (var i = 0; i < 4000 && checked < 400; i++) {
          for (final pc in [2, 3, 4]) {
            final g = positionWithWinInOne(rng, pc);
            if (g == null) continue;
            checked++;
            final bot = Bot(
              DifficultyProfile.of(d).copyWith(budget: _fast),
              random: Random(i),
            );
            final decision = bot.decide(g)!;
            final after = g.apply(decision.move);
            expect(after.result?.winnerSeat, g.turn,
                reason: 'missed win in one at ${pc}p\n${g.render()}');
          }
        }
        expect(checked, greaterThan(100), reason: 'not enough coverage');
      });

      test('${d.name} always blocks a lone win in one', () {
        final rng = Random(99);
        var checked = 0;
        for (var i = 0; i < 6000 && checked < 300; i++) {
          for (final pc in [2, 3]) {
            final g = randomPosition(rng, pc);
            final seat = g.turn;
            if (g.winningMovesFor(seat).isNotEmpty) continue; // must block, not win
            final threats = g.threatsAgainst(seat);
            if (threats.length != 1) continue;
            final slots = threats.values.first.map((m) => m.slot).toSet();
            if (slots.length != 1) continue;
            final slot = slots.first;
            if (g.remainingFor(seat, PieceSize.values[slot % 3]) == 0) continue;
            checked++;

            final bot = Bot(
              DifficultyProfile.of(d).copyWith(budget: _fast),
              random: Random(i),
            );
            final decision = bot.decide(g)!;
            expect(decision.move.slot, slot,
                reason: 'failed to block at ${pc}p\n${g.render()}');
          }
        }
        expect(checked, greaterThan(50), reason: 'not enough coverage');
      });
    }

    test('every tier emits only legal moves across full self-play games', () {
      for (final d in Difficulty.values) {
        for (final pc in [2, 3, 4]) {
          for (var seed = 0; seed < 6; seed++) {
            var g = GameState.initial(GameConfig(playerCount: pc));
            final bots = List.generate(
              pc,
              (i) => Bot(DifficultyProfile.of(d).copyWith(budget: _fast),
                  random: Random(seed * 31 + i)),
            );
            var guard = 0;
            while (!g.isOver) {
              expect(guard++, lessThan(40));
              final decision = bots[g.turn].decide(g);
              expect(decision, isNotNull);
              expect(g.isLegal(decision!.move), isTrue,
                  reason: '${d.name} ${pc}p produced ${decision.move}');
              g = g.apply(decision.move);
              g.assertInvariants();
            }
          }
        }
      }
    });

    test('easy is beatable by a competent beginner', () {
      // Beginner policy: take a win, block a threat, otherwise prefer the
      // centre. If Easy beats this most of the time, it is mislabelled.
      var beginnerWins = 0;
      var games = 0;
      for (var seed = 0; seed < 40; seed++) {
        var g = GameState.initial(GameConfig.twoPlayer);
        final easy = Bot(
          DifficultyProfile.of(Difficulty.easy).copyWith(budget: _fast),
          random: Random(seed),
        );
        final rng = Random(seed + 500);
        while (!g.isOver) {
          if (g.turn == 0) {
            g = g.apply(_beginnerMove(g, rng));
          } else {
            g = g.apply(easy.decide(g)!.move);
          }
        }
        games++;
        if (g.result?.winnerSeat == 0) beginnerWins++;
      }
      expect(beginnerWins / games, greaterThan(0.5),
          reason: 'Easy must lose to a beginner more often than not');
    });
  });

  group('search engines', () {
    test('negamax finds a forced win at 2 players', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0,
      }, turn: 0);
      final best = Negamax(SearchNode.from(g))
          .search(const Duration(milliseconds: 200));
      expect(best!.move, const Move(2, PieceSize.small));
      expect(best.score, greaterThan(Eval.winScore - 100));
    });

    test('mcts returns a legal move at 3 and 4 players', () {
      for (final pc in [3, 4]) {
        final g = GameState.initial(GameConfig(playerCount: pc));
        final best =
            MctsSearch(SearchNode.from(g), random: Random(1)).search(_fast);
        expect(best, isNotNull);
        expect(g.isLegal(best!.move), isTrue);
      }
    });

    test('mcts leaves the node exactly as it found it', () {
      final g = randomPosition(Random(5), 4);
      final node = SearchNode.from(g);
      final occBefore = List<int>.of(node.occ);
      final remBefore = List<int>.of(node.rem);
      final plyBefore = node.ply;
      MctsSearch(node, random: Random(2)).search(_fast);
      expect(node.occ, occBefore, reason: 'make/unmake must be balanced');
      expect(node.rem, remBefore);
      expect(node.ply, plyBefore);
      expect(node.allOcc, occBefore.fold<int>(0, (a, b) => a | b));
    });

    test('negamax leaves the node exactly as it found it', () {
      final g = randomPosition(Random(6), 2);
      final node = SearchNode.from(g);
      final occBefore = List<int>.of(node.occ);
      final remBefore = List<int>.of(node.rem);
      final turnBefore = node.turn;
      Negamax(node, ttBits: 12).search(_fast);
      expect(node.occ, occBefore);
      expect(node.rem, remBefore);
      expect(node.turn, turnBefore);
    });

    test('rankAll returns every legal move, best first', () {
      final g = GameState.initial(GameConfig.twoPlayer);
      final ranked = Bot.rankAll(g, budget: const Duration(milliseconds: 120));
      expect(ranked.map((r) => r.move).toSet(), g.legalMoves().toSet());
      for (var i = 1; i < ranked.length; i++) {
        expect(ranked[i - 1].score, greaterThanOrEqualTo(ranked[i].score));
      }
    });

    test('master respects its time budget', () {
      final g = randomPosition(Random(21), 4);
      final sw = Stopwatch()..start();
      Bot(DifficultyProfile.of(Difficulty.master)
              .copyWith(budget: const Duration(milliseconds: 300)))
          .decide(g);
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(300 * 3),
          reason: 'budget overrun: ${sw.elapsedMilliseconds}ms');
    });
  });

  group('evaluation', () {
    test('a reachable two-in-a-row scores above a lone piece', () {
      final one = GameState.fromSlots(GameConfig.twoPlayer, {slotOf(0, 0): 0});
      final two = GameState.fromSlots(
          GameConfig.twoPlayer, {slotOf(0, 0): 0, slotOf(1, 0): 0});
      expect(Eval.seatScore(SearchNode.from(two), 0),
          greaterThan(Eval.seatScore(SearchNode.from(one), 0)));
    });

    test('a blocked pattern contributes nothing', () {
      final open = GameState.fromSlots(
          GameConfig.twoPlayer, {slotOf(0, 0): 0, slotOf(1, 0): 0});
      final blocked = GameState.fromSlots(GameConfig.twoPlayer,
          {slotOf(0, 0): 0, slotOf(1, 0): 0, slotOf(2, 0): 1});
      expect(Eval.seatScore(SearchNode.from(blocked), 0),
          lessThan(Eval.seatScore(SearchNode.from(open), 0)));
    });

    test('unreachable patterns are excluded', () {
      // Seat 0 owns two smalls in the top row but has no smalls left, so the
      // row is dead to them even though no opponent is in it.
      final node = SearchNode.from(GameState.rehydrate(
        config: GameConfig.twoPlayer,
        occupancy: [(1 << slotOf(0, 0)) | (1 << slotOf(1, 0)), 0],
        remaining: [
          [0, 3, 3],
          [3, 3, 3],
        ],
        turn: 0,
        moveCount: 2,
      ));
      final withSmalls = SearchNode.from(GameState.rehydrate(
        config: GameConfig.twoPlayer,
        occupancy: [(1 << slotOf(0, 0)) | (1 << slotOf(1, 0)), 0],
        remaining: [
          [1, 3, 3],
          [3, 3, 3],
        ],
        turn: 0,
        moveCount: 2,
      ));
      expect(Eval.seatScore(node, 0),
          lessThan(Eval.seatScore(withSmalls, 0)));
    });
  });

  group('analysis helpers', () {
    test('completingPattern names the winning pattern', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(4, 0): 0,
        slotOf(4, 1): 0,
      }, turn: 0);
      final p = Bot.completingPattern(g, const Move(4, PieceSize.large));
      expect(p, isNotNull);
      expect(p!.kind, WinKind.concentric);
      expect(Bot.completingPattern(g, const Move(0, PieceSize.small)), isNull);
    });

    test('hint reasons are sensible', () {
      final win = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0,
      }, turn: 0);
      expect(Bot.analyse(win, budget: _fast)!.reason, HintReason.winsNow);

      final block = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 1,
        slotOf(1, 0): 1,
      }, turn: 0);
      expect(Bot.analyse(block, budget: _fast)!.reason, HintReason.blocks);
    });
  });
}

Move _beginnerMove(GameState g, Random rng) {
  final seat = g.turn;
  final wins = g.winningMovesFor(seat);
  if (wins.isNotEmpty) return wins.first;
  for (final entry in g.threatsAgainst(seat).entries) {
    for (final mv in entry.value) {
      if (g.isLegal(mv)) return mv;
    }
  }
  final legal = g.legalMoves();
  final centre = legal.where((m) => m.cell == 4).toList();
  if (centre.isNotEmpty) return centre[rng.nextInt(centre.length)];
  return legal[rng.nextInt(legal.length)];
}
