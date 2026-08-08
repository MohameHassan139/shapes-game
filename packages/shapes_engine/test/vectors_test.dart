import 'dart:convert';
import 'dart:io';

import 'package:shapes_engine/shapes_engine.dart';
import 'package:test/test.dart';

/// Replays the shared rule vectors through the Dart engine.
///
/// The same file is replayed by `functions/test/engine.test.ts`. If the two
/// engines ever disagree, CI goes red on both sides — which is the point.
void main() {
  final file = File('../../test/fixtures/rule_vectors.json');

  test('fixture exists (run tool/gen_rule_vectors.dart)', () {
    expect(file.existsSync(), isTrue, reason: 'missing ${file.path}');
  });

  if (!file.existsSync()) return;

  final data =
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final vectors = (data['vectors']! as List).cast<Map<String, Object?>>();

  test('fixture covers all 49 patterns and is substantial', () {
    expect(data['patternCount'], 49);
    expect(vectors.length, greaterThan(500));
  });

  test('every vector replays to the expected outcome', () {
    for (final v in vectors) {
      final id = v['id']! as String;
      final config = GameConfig.fromMap(
        (v['config']! as Map).cast<String, Object?>(),
      );
      final board = (v['board']! as Map).cast<String, Object?>();
      final slots = {
        for (final e in board.entries) int.parse(e.key): (e.value! as num).toInt(),
      };

      final state = GameState.rehydrate(
        config: config,
        occupancy: _occupancyFrom(slots, config.playerCount),
        remaining: _remainingFrom(slots, config.playerCount),
        turn: (v['turn']! as num).toInt(),
        moveCount: (v['moveCount']! as num).toInt(),
      );

      final move = Move.fromSlot((v['slot']! as num).toInt());
      final expected = (v['expected']! as Map).cast<String, Object?>();
      final expectedError = expected['error'] as String?;

      expect(state.legalityError(move), expectedError, reason: 'legality: $id');
      if (expectedError != null) continue;

      final after = state.apply(move);
      expect(after.turn, expected['turn'], reason: 'turn: $id');
      expect(after.moveCount, expected['moveCount'], reason: 'moveCount: $id');
      expect(
        GameCodec.boardMap(after),
        (expected['board']! as Map).map(
          (k, val) => MapEntry(k as String, (val as num).toInt()),
        ),
        reason: 'board: $id',
      );

      final expectedResult = expected['result'] as Map?;
      if (expectedResult == null) {
        expect(after.result, isNull, reason: 'result: $id');
      } else {
        expect(after.result, isNotNull, reason: 'result: $id');
        expect(after.result!.toMap()['type'], expectedResult['type'],
            reason: 'result type: $id');
        if (after.result case final WinResult w) {
          expect(w.seat, expectedResult['seat'], reason: 'winner: $id');
          expect(
            w.patternIds.toSet(),
            (expectedResult['patternIds']! as List)
                .map((e) => (e as num).toInt())
                .toSet(),
            reason: 'patterns: $id',
          );
        }
      }
    }
  });
}

List<int> _occupancyFrom(Map<int, int> slots, int playerCount) {
  final occ = List<int>.filled(playerCount, 0);
  for (final e in slots.entries) {
    occ[e.value] |= 1 << e.key;
  }
  return occ;
}

List<List<int>> _remainingFrom(Map<int, int> slots, int playerCount) {
  final rem = List<List<int>>.generate(
    playerCount,
    (_) => List<int>.filled(kSizeCount, kPiecesPerSize),
  );
  for (final e in slots.entries) {
    rem[e.value][e.key % 3]--;
  }
  return rem;
}
