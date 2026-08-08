// Generates `test/fixtures/rule_vectors.json`, consumed by BOTH the Dart
// engine test suite and the TypeScript Cloud Functions suite.
//
// Any divergence between the two engines fails CI on both sides. This is the
// cheapest possible insurance against the worst class of bug in the system:
// the client and the server disagreeing about whether a move won.
//
//   dart run tool/gen_rule_vectors.dart

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:shapes_engine/shapes_engine.dart';

void main() {
  final vectors = <Map<String, Object?>>[];
  final rng = Random(20260808);

  // 1. Every one of the 49 patterns, completed by its last slot.
  for (final p in kWinPatterns) {
    final slots = <int, int>{};
    for (final s in p.slots.take(2)) {
      slots[s] = 0;
    }
    final state = GameState.fromSlots(GameConfig.twoPlayer, slots);
    vectors.add(_vector('pattern-${p.id}', state, Move.fromSlot(p.slots.last)));
  }

  // 2. Every 2-of-3 near miss must NOT win.
  for (final p in kWinPatterns) {
    for (var skip = 0; skip < 3; skip++) {
      final slots = <int, int>{};
      for (var i = 0; i < 3; i++) {
        if (i != skip && i != 2) slots[p.slots[i]] = 0;
      }
      if (slots.length != 1) continue;
      final state = GameState.fromSlots(GameConfig.twoPlayer, slots);
      final move = Move.fromSlot(p.slots[skip == 2 ? 0 : 2]);
      if (!state.isLegal(move)) continue;
      vectors.add(_vector('nearmiss-${p.id}-$skip', state, move));
    }
  }

  // 3. Random reachable positions at every player count.
  for (final pc in [2, 3, 4]) {
    for (var i = 0; i < 220; i++) {
      var s = GameState.initial(GameConfig(playerCount: pc));
      final steps = rng.nextInt(22);
      for (var k = 0; k < steps && !s.isOver; k++) {
        final ms = s.legalMoves();
        s = s.apply(ms[rng.nextInt(ms.length)]);
      }
      if (s.isOver) continue;
      final ms = s.legalMoves();
      if (ms.isEmpty) continue;
      vectors.add(_vector('random-$pc-$i', s, ms[rng.nextInt(ms.length)]));
    }
  }

  // 4. Illegal moves — both engines must reject them for the same reason.
  for (var i = 0; i < 80; i++) {
    var s = GameState.initial(GameConfig(playerCount: 2 + rng.nextInt(3)));
    final steps = 1 + rng.nextInt(16);
    for (var k = 0; k < steps && !s.isOver; k++) {
      final ms = s.legalMoves();
      s = s.apply(ms[rng.nextInt(ms.length)]);
    }
    if (s.isOver) continue;
    final taken = setBits(s.allOccupied).toList();
    if (taken.isEmpty) continue;
    final move = Move.fromSlot(taken[rng.nextInt(taken.length)]);
    vectors.add(_vector('illegal-$i', s, move));
  }

  // 5. Variants: each win condition disabled in turn.
  for (final conditions in [
    const WinConditions(sameSize: false),
    const WinConditions(ordered: false),
    const WinConditions(concentric: false),
  ]) {
    for (final p in kWinPatterns) {
      final slots = <int, int>{};
      for (final s in p.slots.take(2)) {
        slots[s] = 0;
      }
      final state = GameState.fromSlots(
        GameConfig(conditions: conditions),
        slots,
      );
      vectors.add(_vector(
        'variant-${conditions.sameSize}${conditions.ordered}'
        '${conditions.concentric}-${p.id}',
        state,
        Move.fromSlot(p.slots.last),
      ));
    }
  }

  final file = File('test/fixtures/rule_vectors.json');
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'generator': 'tool/gen_rule_vectors.dart',
      'patternCount': kWinPatterns.length,
      'vectors': vectors,
    }),
  );
  stdout.writeln('wrote ${vectors.length} vectors to ${file.path}');
}

Map<String, Object?> _vector(String id, GameState state, Move move) {
  final error = state.legalityError(move);
  final after = error == null ? state.apply(move) : null;

  return {
    'id': id,
    'config': state.config.toMap(),
    'board': GameCodec.boardMap(state),
    'turn': state.turn,
    'moveCount': state.moveCount,
    'slot': move.slot,
    'expected': {
      'error': error,
      if (after != null) ...{
        'turn': after.turn,
        'moveCount': after.moveCount,
        'board': GameCodec.boardMap(after),
        'result': after.result?.toMap(),
      },
    },
  };
}
