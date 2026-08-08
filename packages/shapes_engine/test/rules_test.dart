import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';
import 'package:test/test.dart';

const s = PieceSize.small;
const m = PieceSize.medium;
const l = PieceSize.large;

GameState play(GameState g, List<Move> moves) {
  var cur = g;
  for (final mv in moves) {
    cur = cur.apply(mv);
    cur.assertInvariants();
  }
  return cur;
}

void main() {
  group('worked examples from docs/02 §9', () {
    test('W1 — same size, top row, large', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 2): 0,
        slotOf(1, 2): 0,
      }, turn: 0);
      final after = g.apply(const Move(2, l));
      expect(after.result, isA<WinResult>());
      final r = after.result! as WinResult;
      expect(r.seat, 0);
      expect(r.kind, WinKind.sameSize);
    });

    test('W2 — ascending on the main diagonal', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 1,
        slotOf(4, 1): 1,
      }, turn: 1);
      final after = g.apply(const Move(8, l));
      expect(after.result, isA<WinResult>());
      expect((after.result! as WinResult).kind, WinKind.ordered);
    });

    test('W2 near miss — small, SMALL, large is NOT a win', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 1,
        slotOf(4, 0): 1, // wrong size in the middle
      }, turn: 1);
      final after = g.apply(const Move(8, l));
      expect(after.result, isNull, reason: 'ordered line needs S-M-L exactly');
    });

    test('W2 — descending also wins', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 2): 0,
        slotOf(4, 1): 0,
      }, turn: 0);
      final after = g.apply(const Move(8, s));
      expect((after.result! as WinResult).kind, WinKind.ordered);
    });

    test('W3 — concentric in the centre cell', () {
      final g = GameState.fromSlots(GameConfig.threePlayer, {
        slotOf(4, 0): 2,
        slotOf(4, 1): 2,
      }, turn: 2);
      final after = g.apply(const Move(4, l));
      expect((after.result! as WinResult).kind, WinKind.concentric);
    });

    test('W3 — a foreign slot in the cell blocks the concentric win', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(4, 0): 0,
        slotOf(4, 1): 1,
      }, turn: 0);
      expect(g.isLegal(const Move(4, l)), isTrue);
      final after = g.apply(const Move(4, l));
      expect(after.result, isNull);
    });

    test('shared cell from the source video is legal and wins nothing', () {
      // blue large + blue medium + yellow small in one cell (2:08 in the video)
      final g = GameState.fromSlots(GameConfig.fourPlayer, {
        slotOf(7, 2): 1,
        slotOf(7, 1): 1,
      }, turn: 3);
      final after = g.apply(const Move(7, s));
      expect(after.result, isNull);
      expect(after.ownerOf(7, s), 3);
      expect(after.ownerOf(7, m), 1);
      expect(after.ownerOf(7, l), 1);
    });

    test('a "line" that is not one of the eight is not a win', () {
      // cells 0, 1, 5 are not collinear
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 1): 0,
        slotOf(1, 1): 0,
      }, turn: 0);
      expect(g.apply(const Move(5, m)).result, isNull);
    });

    test('one placement can complete two patterns at once', () {
      // Seat 0 has smalls at cells 0 and 1, plus medium+large in cell 2.
      // Placing small in cell 2 closes the same-size top row AND the
      // concentric cell.
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0,
        slotOf(2, 1): 0,
        slotOf(2, 2): 0,
      }, turn: 0);
      final r = g.apply(const Move(2, s)).result! as WinResult;
      expect(r.patternIds.length, greaterThanOrEqualTo(2));
      expect(r.isMultiPattern, isTrue);
      expect(r.kind, WinKind.concentric, reason: 'rarer condition wins the label');
    });
  });

  group('legality', () {
    test('rejects an occupied slot', () {
      final g = GameState.initial(GameConfig.twoPlayer).apply(const Move(4, m));
      expect(g.isLegal(const Move(4, m)), isFalse);
      expect(g.legalityError(const Move(4, m)), 'slot-taken');
      expect(() => g.apply(const Move(4, m)), throwsA(isA<IllegalMoveException>()));
    });

    test('rejects a size the seat has exhausted', () {
      var g = GameState.initial(GameConfig.twoPlayer);
      // Seat 0 spends all three larges; seat 1 plays smalls in between.
      g = play(g, [
        const Move(0, l), const Move(0, s),
        const Move(1, l), const Move(1, s),
        const Move(3, l), const Move(3, s),
      ]);
      expect(g.turn, 0);
      expect(g.remainingFor(0, l), 0);
      expect(g.legalityError(const Move(8, l)), 'no-pieces');
    });

    test('rejects an out-of-range cell', () {
      final g = GameState.initial(GameConfig.twoPlayer);
      expect(g.legalityError(const Move(9, s)), 'bad-cell');
      expect(g.legalityError(const Move(-1, s)), 'bad-cell');
    });

    test('rejects any move once the game is over', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0,
      }, turn: 0).apply(const Move(2, s));
      expect(g.isOver, isTrue);
      expect(g.legalityError(const Move(4, m)), 'game-over');
      expect(g.legalMoves(), isEmpty);
    });

    test('legalMoves matches brute force', () {
      final rng = Random(7);
      for (var trial = 0; trial < 300; trial++) {
        var g = GameState.initial(GameConfig.threePlayer);
        final steps = rng.nextInt(20);
        for (var i = 0; i < steps && !g.isOver; i++) {
          final ms = g.legalMoves();
          if (ms.isEmpty) break;
          g = g.apply(ms[rng.nextInt(ms.length)]);
        }
        if (g.isOver) continue;
        final brute = <Move>[];
        for (var c = 0; c < 9; c++) {
          for (final size in PieceSize.values) {
            final mv = Move(c, size);
            if (g.isSlotEmpty(mv.slot) && g.remainingFor(g.turn, size) > 0) {
              brute.add(mv);
            }
          }
        }
        expect(g.legalMoves().toSet(), brute.toSet());
      }
    });

    test('legalMovesForSize is a filtered legalMoves', () {
      final g = GameState.initial(GameConfig.fourPlayer).apply(const Move(4, m));
      for (final size in PieceSize.values) {
        expect(
          g.legalMovesForSize(size).toSet(),
          g.legalMoves().where((mv) => mv.size == size).toSet(),
        );
      }
    });
  });

  group('turn order and termination', () {
    test('turn rotates through every seat', () {
      for (final pc in [2, 3, 4]) {
        var g = GameState.initial(GameConfig(playerCount: pc));
        final seen = <int>[];
        for (var i = 0; i < pc; i++) {
          seen.add(g.turn);
          g = g.apply(g.legalMoves().first);
        }
        expect(seen, List.generate(pc, (i) => i));
      }
    });

    test('a seat with no playable size is skipped, not stuck', () {
      // Every large slot is taken; seat 1 holds only larges.
      final slots = <int, int>{};
      for (var c = 0; c < 9; c++) {
        slots[slotOf(c, 2)] = 0; // not realistic piece-wise, but exercises skip
      }
      final occ = List<int>.filled(2, 0);
      for (final e in slots.entries) {
        occ[e.value] |= 1 << e.key;
      }
      final g = GameState.rehydrate(
        config: GameConfig.twoPlayer,
        occupancy: occ,
        remaining: [
          [3, 3, 0],
          [0, 0, 3], // seat 1 has only larges, and no large slot is free
        ],
        turn: 0,
        moveCount: 9,
      );
      expect(g.seatHasLegalMove(1), isFalse);
      final after = g.apply(const Move(0, s));
      expect(after.turn, 0, reason: 'seat 1 has no move and must be skipped');
    });

    test('2 players: pieces run out at ply 18 leaving 9 empty slots', () {
      final rng = Random(3);
      var draws = 0;
      for (var trial = 0; trial < 200; trial++) {
        var g = GameState.initial(GameConfig.twoPlayer);
        while (!g.isOver) {
          final ms = g.legalMoves();
          g = g.apply(ms[rng.nextInt(ms.length)]);
        }
        if (g.result is DrawResult) {
          draws++;
          expect(g.moveCount, 18);
          expect(popcount(g.allOccupied), 18);
        }
        expect(g.moveCount, lessThanOrEqualTo(18));
      }
      expect(draws, greaterThan(0), reason: 'draws must be reachable at 2P');
    });

    test('3 players: the board fills exactly at ply 27', () {
      final rng = Random(11);
      for (var trial = 0; trial < 300; trial++) {
        var g = GameState.initial(GameConfig.threePlayer);
        while (!g.isOver) {
          g = g.apply(g.legalMoves()[rng.nextInt(g.legalMoves().length)]);
        }
        if (g.result is DrawResult) {
          expect(g.moveCount, 27);
          expect(g.allOccupied, kFullBoard);
        }
      }
    });

    test('4 players: never exceeds 27 plies', () {
      final rng = Random(13);
      for (var trial = 0; trial < 300; trial++) {
        var g = GameState.initial(GameConfig.fourPlayer);
        while (!g.isOver) {
          g = g.apply(g.legalMoves()[rng.nextInt(g.legalMoves().length)]);
        }
        expect(g.moveCount, lessThanOrEqualTo(27));
      }
    });

    test('forfeit ends the game and names a winner only in a 2P game', () {
      final two = GameState.initial(GameConfig.twoPlayer)
          .withForfeit(0, ForfeitReason.resign);
      expect((two.result! as ForfeitResult).winnerSeat, 1);

      final four = GameState.initial(GameConfig.fourPlayer)
          .withForfeit(2, ForfeitReason.timeout);
      expect((four.result! as ForfeitResult).winnerSeat, isNull);
    });
  });

  group('invariants under fuzzing', () {
    test('random self-play never violates I1-I5 or loops forever', () {
      for (var seed = 0; seed < 2000; seed++) {
        final rng = Random(seed);
        for (final pc in [2, 3, 4]) {
          var g = GameState.initial(GameConfig(playerCount: pc));
          var guard = 0;
          while (!g.isOver) {
            expect(guard++, lessThan(40), reason: 'termination guard');
            final ms = g.legalMoves();
            expect(ms, isNotEmpty);
            g = g.apply(ms[rng.nextInt(ms.length)]);
            g.assertInvariants();
          }
          expect(g.result, isNotNull);
        }
      }
    });

    test('teams variant: a pattern may mix teammate colours', () {
      const cfg = GameConfig(playerCount: 4, teams: true);
      final g = GameState.fromSlots(cfg, {
        slotOf(0, 1): 0,
        slotOf(1, 1): 2, // teammate
      }, turn: 0);
      final after = g.apply(const Move(2, m));
      expect(after.result, isA<WinResult>());
      expect(after.result!.winnerSeat, 0);
    });

    test('teams variant: an opponent in the line still blocks', () {
      const cfg = GameConfig(playerCount: 4, teams: true);
      final g = GameState.fromSlots(cfg, {
        slotOf(0, 1): 0,
        slotOf(1, 1): 1, // opponent
      }, turn: 0);
      expect(g.apply(const Move(2, m)).result, isNull);
    });
  });

  group('win-condition variants', () {
    test('disabling concentric removes those 9 wins', () {
      const cfg = GameConfig(
        conditions: WinConditions(concentric: false),
      );
      expect(GameState.initial(cfg).enabledPatterns, hasLength(40));
      final g = GameState.fromSlots(cfg, {
        slotOf(4, 0): 0,
        slotOf(4, 1): 0,
      }, turn: 0);
      expect(g.apply(const Move(4, l)).result, isNull);
    });

    test('disabling same-size removes those 24 wins', () {
      const cfg = GameConfig(conditions: WinConditions(sameSize: false));
      expect(GameState.initial(cfg).enabledPatterns, hasLength(25));
      final g = GameState.fromSlots(cfg, {
        slotOf(0, 1): 0,
        slotOf(1, 1): 0,
      }, turn: 0);
      expect(g.apply(const Move(2, m)).result, isNull);
    });
  });

  group('inspection helpers', () {
    test('winningMovesFor finds every immediate win', () {
      final g = GameState.fromSlots(GameConfig.twoPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0, // small row threat at cell 2
        slotOf(3, 1): 0,
        slotOf(4, 1): 0, // medium row threat at cell 5
      }, turn: 0);
      final wins = g.winningMovesFor(0).toSet();
      expect(wins, contains(const Move(2, s)));
      expect(wins, contains(const Move(5, m)));
    });

    test('threatsAgainst reports opponents about to win', () {
      final g = GameState.fromSlots(GameConfig.threePlayer, {
        slotOf(0, 0): 1,
        slotOf(1, 0): 1,
      }, turn: 0);
      final t = g.threatsAgainst(0);
      expect(t.keys, contains(1));
      expect(t[1], contains(const Move(2, s)));
    });

    test('standings put the winner first', () {
      final g = GameState.fromSlots(GameConfig.fourPlayer, {
        slotOf(0, 0): 0,
        slotOf(1, 0): 0,
      }, turn: 0).apply(const Move(2, s));
      expect(Rules.standings(g).first, 0);
      expect(Rules.standings(g), hasLength(4));
    });

    test('replay reproduces a game and rejects an illegal move list', () {
      final moves = [
        const Move(4, m), const Move(0, s), const Move(4, s),
      ];
      final g = Rules.replay(GameConfig.twoPlayer, moves);
      expect(g.moveCount, 3);
      expect(
        () => Rules.replay(GameConfig.twoPlayer, [...moves, const Move(4, m)]),
        throwsA(isA<IllegalMoveException>()),
      );
    });

    test('replayTrace returns every intermediate position', () {
      final trace = Rules.replayTrace(
          GameConfig.twoPlayer, [const Move(4, m), const Move(0, s)]);
      expect(trace, hasLength(3));
      expect(trace.first.moveCount, 0);
      expect(trace.last.moveCount, 2);
    });
  });
}
