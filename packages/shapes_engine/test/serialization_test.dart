import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';
import 'package:test/test.dart';

List<Move> randomGameMoves(Random rng, GameConfig cfg) {
  var g = GameState.initial(cfg);
  final moves = <Move>[];
  while (!g.isOver) {
    final ms = g.legalMoves();
    final m = ms[rng.nextInt(ms.length)];
    moves.add(m);
    g = g.apply(m);
  }
  return moves;
}

void main() {
  group('compact codec', () {
    test('round-trips full games at every player count', () {
      final rng = Random(17);
      for (final pc in [2, 3, 4]) {
        for (var i = 0; i < 200; i++) {
          final cfg = GameConfig(playerCount: pc);
          final moves = randomGameMoves(rng, cfg);
          final encoded = GameCodec.encodeCompact(cfg, moves);
          final decoded = GameCodec.decodeCompact(encoded);
          expect(decoded.config.playerCount, pc);
          expect(decoded.moves, moves);
          // And the decoded stream must actually replay.
          expect(Rules.replay(decoded.config, decoded.moves).moveCount,
              moves.length);
        }
      }
    });

    test('round-trips variant flags', () {
      const cfg = GameConfig(
        playerCount: 4,
        conditions: WinConditions(sameSize: false, ordered: true),
        teams: true,
      );
      final d = GameCodec.decodeCompact(GameCodec.encodeCompact(cfg, const []));
      expect(d.config, cfg);
    });

    test('handles the empty move list', () {
      final d = GameCodec.decodeCompact(
          GameCodec.encodeCompact(GameConfig.twoPlayer, const []));
      expect(d.moves, isEmpty);
    });

    test('rejects a malformed string', () {
      expect(() => GameCodec.decodeCompact('nope'), throwsFormatException);
      expect(() => GameCodec.decodeCompact('v2:2:0:'), throwsFormatException);
    });
  });

  group('firestore codec', () {
    test('round-trips arbitrary reachable positions', () {
      final rng = Random(23);
      for (final pc in [2, 3, 4]) {
        for (var i = 0; i < 300; i++) {
          var g = GameState.initial(GameConfig(playerCount: pc));
          final steps = rng.nextInt(20);
          for (var k = 0; k < steps && !g.isOver; k++) {
            final ms = g.legalMoves();
            g = g.apply(ms[rng.nextInt(ms.length)]);
          }
          final back = GameCodec.fromFirestore(GameCodec.toFirestore(g));
          expect(back.occupancy, g.occupancy);
          expect(back.remaining, g.remaining);
          expect(back.turn, g.turn);
          expect(back.moveCount, g.moveCount);
          expect(back.result, g.result);
          expect(back.config, g.config);
        }
      }
    });

    test('round-trips the empty and the full board', () {
      final empty = GameState.initial(GameConfig.threePlayer);
      expect(GameCodec.fromFirestore(GameCodec.toFirestore(empty)).moveCount, 0);

      var g = GameState.initial(GameConfig.threePlayer);
      final rng = Random(1);
      while (!g.isOver) {
        g = g.apply(g.legalMoves()[rng.nextInt(g.legalMoves().length)]);
      }
      final back = GameCodec.fromFirestore(GameCodec.toFirestore(g));
      expect(back.allOccupied, g.allOccupied);
    });

    test('tolerates unknown extra fields — forward compatibility', () {
      final map = GameCodec.toFirestore(
          GameState.initial(GameConfig.twoPlayer).apply(const Move(4, PieceSize.medium)));
      map['somethingNewFromAFutureClient'] = {'x': 1};
      map['anotherField'] = 'hello';
      expect(() => GameCodec.fromFirestore(map), returnsNormally);
    });

    test('derives remaining when the document omits it', () {
      final g = GameState.initial(GameConfig.twoPlayer)
          .apply(const Move(4, PieceSize.medium))
          .apply(const Move(0, PieceSize.large));
      final map = GameCodec.toFirestore(g)..remove('remaining');
      final back = GameCodec.fromFirestore(map);
      expect(back.remaining, g.remaining);
    });

    test('rejects a corrupt board', () {
      final map = GameCodec.toFirestore(GameState.initial(GameConfig.twoPlayer));
      (map['board']! as Map)['99'] = 0;
      expect(() => GameCodec.fromFirestore(map), throwsFormatException);

      final map2 = GameCodec.toFirestore(GameState.initial(GameConfig.twoPlayer));
      (map2['board']! as Map)['3'] = 7; // seat out of range
      expect(() => GameCodec.fromFirestore(map2), throwsFormatException);
    });

    test('board map keys are slot indices as strings', () {
      final g = GameState.initial(GameConfig.twoPlayer)
          .apply(const Move(4, PieceSize.medium));
      expect(GameCodec.boardMap(g), {'13': 0});
    });
  });

  group('D4 symmetry', () {
    test('cell maps are permutations and the set is closed', () {
      for (final map in Symmetry.cellMaps) {
        expect(map.toSet(), hasLength(9));
      }
      expect(Symmetry.cellMaps.toSet(), hasLength(8));
    });

    test('every transform maps the win-pattern set onto itself', () {
      final masks = kWinMasks.toSet();
      for (var t = 0; t < Symmetry.count; t++) {
        for (final m in kWinMasks) {
          expect(masks.contains(Symmetry.transform(m, t)), isTrue,
              reason: 'transform $t broke mask $m');
        }
      }
    });

    test('win-ness is invariant under every transform', () {
      final rng = Random(31);
      for (var i = 0; i < 20000; i++) {
        final occ = rng.nextInt(kFullBoard + 1);
        final w = isWin(occ);
        for (var t = 0; t < Symmetry.count; t++) {
          expect(isWin(Symmetry.transform(occ, t)), w,
              reason: 'transform $t changed win-ness of $occ');
        }
      }
    });

    test('canonicalization is stable across the whole orbit', () {
      final rng = Random(41);
      for (var i = 0; i < 3000; i++) {
        final occ = [rng.nextInt(kFullBoard + 1), rng.nextInt(kFullBoard + 1)];
        occ[1] &= ~occ[0]; // keep them disjoint, as real positions are
        final c = Symmetry.canonical(occ);
        for (var t = 0; t < Symmetry.count; t++) {
          final moved = [
            Symmetry.transform(occ[0], t),
            Symmetry.transform(occ[1], t),
          ];
          expect(Symmetry.canonical(moved), c,
              reason: 'orbit member $t canonicalized differently');
        }
      }
    });

    test('transforms preserve size — only cells move', () {
      for (var t = 0; t < Symmetry.count; t++) {
        for (var slot = 0; slot < kSlotCount; slot++) {
          expect(sizeOfSlot(Symmetry.slotMaps[t][slot]), sizeOfSlot(slot));
        }
      }
    });
  });
}
