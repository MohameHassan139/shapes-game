import 'dart:convert';
import 'dart:typed_data';

import '../model/game_config.dart';
import '../model/game_result.dart';
import '../model/game_state.dart';
import '../model/move.dart';
import 'bits.dart';

/// Codecs for game state.
///
/// Two encodings, both defined here so the Dart engine and the TypeScript
/// Cloud Functions mirror cannot drift:
///  * [encodeCompact] / [decodeCompact] — the move stream, for replays,
///    analytics and deep links.
///  * [toFirestore] / [fromFirestore] — the live-game document shape.
abstract final class GameCodec {
  // ------------------------------------------------------------ compact form

  /// `v1:<playerCount><flags>:<base64url of packed 5-bit slots>`
  static String encodeCompact(GameConfig config, List<Move> moves) {
    final flags = (config.conditions.sameSize ? 1 : 0) |
        (config.conditions.ordered ? 2 : 0) |
        (config.conditions.concentric ? 4 : 0) |
        (config.teams ? 8 : 0);

    final bits = <int>[];
    for (final m in moves) {
      final slot = m.slot;
      for (var b = 4; b >= 0; b--) {
        bits.add((slot >> b) & 1);
      }
    }
    final bytes = Uint8List((bits.length + 7) ~/ 8);
    for (var i = 0; i < bits.length; i++) {
      if (bits[i] == 1) bytes[i ~/ 8] |= 1 << (7 - (i % 8));
    }
    final body = base64Url.encode(bytes).replaceAll('=', '');
    return 'v1:${config.playerCount}$flags:${moves.length}:$body';
  }

  static ({GameConfig config, List<Move> moves}) decodeCompact(String s) {
    final parts = s.split(':');
    if (parts.length != 4 || parts[0] != 'v1') {
      throw FormatException('unsupported encoding', s);
    }
    final playerCount = int.parse(parts[1].substring(0, 1));
    final flags = int.parse(parts[1].substring(1));
    final count = int.parse(parts[2]);

    var b64 = parts[3];
    while (b64.length % 4 != 0) {
      b64 += '=';
    }
    final bytes = base64Url.decode(b64);

    final moves = <Move>[];
    for (var i = 0; i < count; i++) {
      var slot = 0;
      for (var b = 0; b < 5; b++) {
        final idx = i * 5 + b;
        final bit = (bytes[idx ~/ 8] >> (7 - (idx % 8))) & 1;
        slot = (slot << 1) | bit;
      }
      if (slot >= kSlotCount) throw FormatException('slot $slot out of range', s);
      moves.add(Move.fromSlot(slot));
    }

    return (
      config: GameConfig(
        playerCount: playerCount,
        conditions: WinConditions(
          sameSize: flags & 1 != 0,
          ordered: flags & 2 != 0,
          concentric: flags & 4 != 0,
        ),
        teams: flags & 8 != 0,
      ),
      moves: moves,
    );
  }

  // ---------------------------------------------------------- Firestore form

  /// Board as a flat `{"slot": seat}` map.
  ///
  /// Flat and string-keyed on purpose: it lets the security rules use
  /// `diff().affectedKeys()` to prove a write added exactly one slot.
  ///
  /// `remaining` is deliberately absent: it is a pure function of the board,
  /// and Firestore rejects arrays of arrays outright ("Nested arrays are not
  /// allowed"), which is what a `List<List<int>>` would be. [fromFirestore]
  /// derives it, as does the TypeScript engine mirror.
  static Map<String, Object?> toFirestore(GameState s) => {
        'config': s.config.toMap(),
        'board': boardMap(s),
        'turn': s.turn,
        'moveCount': s.moveCount,
        'result': s.result?.toMap(),
        'lastSlot': s.lastMove?.slot,
        'lastMoveSeat': s.lastMoveSeat,
      };

  static Map<String, int> boardMap(GameState s) {
    final out = <String, int>{};
    for (var seat = 0; seat < s.playerCount; seat++) {
      for (final slot in setBits(s.occupancy[seat])) {
        out['$slot'] = seat;
      }
    }
    return out;
  }

  /// Rebuilds a state from a Firestore document.
  ///
  /// Tolerant of unknown extra fields — forward compatibility matters when
  /// old clients read documents written by newer ones.
  static GameState fromFirestore(Map<String, Object?> m) {
    final config = GameConfig.fromMap(
      m['config'] == null
          ? const {}
          : Map<String, Object?>.from(m['config'] as Map),
    );
    final board = (m['board'] as Map?) ?? const {};
    final occupancy = List<int>.filled(config.playerCount, 0, growable: false);
    for (final e in board.entries) {
      final slot = int.parse(e.key as String);
      final seat = (e.value as num).toInt();
      if (slot < 0 || slot >= kSlotCount) {
        throw FormatException('slot out of range: $slot');
      }
      if (seat < 0 || seat >= config.playerCount) {
        throw FormatException('seat out of range: $seat');
      }
      if (occupancy[seat] & (1 << slot) != 0) {
        throw const FormatException('duplicate slot');
      }
      occupancy[seat] |= 1 << slot;
    }

    // Always derived from the board, never read from the document. Pieces are
    // only ever placed, so the count left of each size is exactly what the
    // board does not already hold — and deriving it means one less field that
    // a client could disagree with the server about.
    final remaining = List<List<int>>.generate(
      config.playerCount,
      (seat) => List<int>.generate(
        kSizeCount,
        (size) => kPiecesPerSize - popcount(occupancy[seat] & kSizeMask[size]),
        growable: false,
      ),
      growable: false,
    );

    final lastSlot = (m['lastSlot'] as num?)?.toInt();

    return GameState.rehydrate(
      config: config,
      occupancy: occupancy,
      remaining: remaining,
      turn: (m['turn'] as num?)?.toInt() ?? 0,
      moveCount: (m['moveCount'] as num?)?.toInt() ?? popcount(
          occupancy.fold(0, (a, b) => a | b)),
      result: GameResult.fromMap(m['result'] == null
          ? null
          : Map<String, Object?>.from(m['result'] as Map)),
      lastMove: lastSlot == null ? null : Move.fromSlot(lastSlot),
      lastMoveSeat: (m['lastMoveSeat'] as num?)?.toInt(),
    );
  }
}
