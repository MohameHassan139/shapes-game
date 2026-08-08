import 'package:meta/meta.dart';

import '../rules/bits.dart';
import '../rules/win_masks.dart';
import 'game_config.dart';
import 'game_result.dart';
import 'move.dart';
import 'piece_size.dart';

/// Thrown when a move is applied that the rules do not permit.
class IllegalMoveException implements Exception {
  IllegalMoveException(this.move, this.reason);
  final Move move;
  final String reason;
  @override
  String toString() => 'IllegalMoveException($move): $reason';
}

/// Cached per-config list of enabled win patterns, so variant games do not
/// pay a filter cost on every win check.
class _PatternSet {
  _PatternSet(WinConditions c)
      : patterns = List.unmodifiable(
          kWinPatterns.where((p) => c.allows(p.kind)),
        ) {
    masks = List.unmodifiable(patterns.map((p) => p.mask));
    final through = List.generate(kSlotCount, (_) => <int>[]);
    for (final p in patterns) {
      for (final s in p.slots) {
        through[s].add(p.mask);
      }
    }
    masksThrough = List.unmodifiable(through.map(List<int>.unmodifiable));
  }

  final List<WinPattern> patterns;
  late final List<int> masks;
  late final List<List<int>> masksThrough;

  static final _cache = <WinConditions, _PatternSet>{};

  static _PatternSet of(WinConditions c) =>
      _cache.putIfAbsent(c, () => _PatternSet(c));
}

/// The complete, immutable state of a game in progress.
@immutable
class GameState {
  const GameState._({
    required this.config,
    required this.occupancy,
    required this.remaining,
    required this.turn,
    required this.moveCount,
    required this.result,
    required this.lastMove,
    required this.lastMoveSeat,
  });

  /// A fresh game.
  ///
  /// [startingSeat] matters more than it looks: this is a small, deterministic,
  /// perfect-information game, and moving first is a large advantage. Anything
  /// that plays repeated games against the same opponent — vs-AI, rematches,
  /// matchmaking — must rotate it, or one side wins on the coin flip alone.
  factory GameState.initial(GameConfig config, {int startingSeat = 0}) {
    assert(config.conditions.isValid, 'at least one win condition required');
    assert(startingSeat >= 0 && startingSeat < config.playerCount);
    return GameState._(
      config: config,
      occupancy: List.filled(config.playerCount, 0, growable: false),
      remaining: List.generate(
        config.playerCount,
        (_) => List.filled(kSizeCount, kPiecesPerSize, growable: false),
        growable: false,
      ),
      turn: startingSeat,
      moveCount: 0,
      result: null,
      lastMove: null,
      lastMoveSeat: null,
    );
  }

  /// Rebuilds a state from already-validated parts. Used by deserialization
  /// and by tests that need to construct a specific position directly.
  factory GameState.rehydrate({
    required GameConfig config,
    required List<int> occupancy,
    required List<List<int>> remaining,
    required int turn,
    required int moveCount,
    GameResult? result,
    Move? lastMove,
    int? lastMoveSeat,
  }) =>
      GameState._(
        config: config,
        occupancy: List<int>.unmodifiable(occupancy),
        remaining:
            List<List<int>>.unmodifiable(remaining.map(List<int>.unmodifiable)),
        turn: turn,
        moveCount: moveCount,
        result: result,
        lastMove: lastMove,
        lastMoveSeat: lastMoveSeat,
      );

  /// Builds a position from a `slot -> seat` map. Test and puzzle helper.
  factory GameState.fromSlots(
    GameConfig config,
    Map<int, int> slots, {
    int turn = 0,
  }) {
    final occ = List<int>.filled(config.playerCount, 0, growable: false);
    for (final e in slots.entries) {
      occ[e.value] |= 1 << e.key;
    }
    final rem = List<List<int>>.generate(
      config.playerCount,
      (seat) => List<int>.generate(
        kSizeCount,
        (size) => kPiecesPerSize - popcount(occ[seat] & kSizeMask[size]),
        growable: false,
      ),
      growable: false,
    );
    return GameState._(
      config: config,
      occupancy: occ,
      remaining: rem,
      turn: turn,
      moveCount: slots.length,
      result: null,
      lastMove: null,
      lastMoveSeat: null,
    );
  }

  final GameConfig config;

  /// `occupancy[seat]` is a 27-bit mask of the slots that seat owns.
  final List<int> occupancy;

  /// `remaining[seat][size]` in 0..3.
  final List<List<int>> remaining;

  final int turn;
  final int moveCount;
  final GameResult? result;
  final Move? lastMove;
  final int? lastMoveSeat;

  int get playerCount => config.playerCount;
  bool get isOver => result != null;

  _PatternSet get _ps => _PatternSet.of(config.conditions);

  /// Union of every seat's occupancy.
  int get allOccupied {
    var m = 0;
    for (var i = 0; i < occupancy.length; i++) {
      m |= occupancy[i];
    }
    return m;
  }

  bool isSlotEmpty(int slot) => (allOccupied >> slot) & 1 == 0;

  /// Which seat owns [slot], or null.
  int? ownerOfSlot(int slot) {
    final bit = 1 << slot;
    for (var i = 0; i < occupancy.length; i++) {
      if (occupancy[i] & bit != 0) return i;
    }
    return null;
  }

  int? ownerOf(int cell, PieceSize size) => ownerOfSlot(slotOf(cell, size.index));

  int remainingFor(int seat, PieceSize size) => remaining[seat][size.index];

  int totalRemaining(int seat) =>
      remaining[seat][0] + remaining[seat][1] + remaining[seat][2];

  /// Occupancy that counts toward a win for [seat] — includes teammates.
  int winningOccupancyFor(int seat) {
    if (!config.teams) return occupancy[seat];
    var m = 0;
    for (final a in config.alliesOf(seat)) {
      m |= occupancy[a];
    }
    return m;
  }

  // ---------------------------------------------------------------- legality

  bool isLegal(Move move) => legalityError(move) == null;

  /// Null when legal, otherwise a short machine-readable reason.
  String? legalityError(Move move) {
    if (isOver) return 'game-over';
    if (move.cell < 0 || move.cell >= kCellCount) return 'bad-cell';
    if (!isSlotEmpty(move.slot)) return 'slot-taken';
    if (remaining[turn][move.size.index] <= 0) return 'no-pieces';
    return null;
  }

  bool seatHasLegalMove(int seat) {
    final empty = ~allOccupied & kFullBoard;
    if (empty == 0) return false;
    for (var s = 0; s < kSizeCount; s++) {
      if (remaining[seat][s] > 0 && empty & kSizeMask[s] != 0) return true;
    }
    return false;
  }

  /// Every move the seat to move may play.
  List<Move> legalMoves() {
    if (isOver) return const [];
    final out = <Move>[];
    var empty = ~allOccupied & kFullBoard;
    while (empty != 0) {
      final slot = trailingZeros(empty);
      empty &= empty - 1;
      if (remaining[turn][slot % 3] > 0) out.add(Move.fromSlot(slot));
    }
    return out;
  }

  /// Legal moves restricted to one size.
  List<Move> legalMovesForSize(PieceSize size) {
    if (isOver || remaining[turn][size.index] <= 0) return const [];
    final open = ~allOccupied & kFullBoard & kSizeMask[size.index];
    return setBits(open).map(Move.fromSlot).toList(growable: false);
  }

  // ------------------------------------------------------------------ apply

  /// Returns the state after [move], or throws [IllegalMoveException].
  GameState apply(Move move) {
    final err = legalityError(move);
    if (err != null) throw IllegalMoveException(move, err);
    return applyUnchecked(move);
  }

  /// Same as [apply] without validation. Only for callers that have already
  /// checked legality (the search, and code replaying a trusted move list).
  GameState applyUnchecked(Move move) {
    final seat = turn;
    final occ = List<int>.of(occupancy, growable: false);
    occ[seat] |= 1 << move.slot;

    final rem = List<List<int>>.generate(
      playerCount,
      (i) => i == seat
          ? (List<int>.of(remaining[i], growable: false)
            ..[move.size.index] -= 1)
          : remaining[i],
      growable: false,
    );

    final winOcc = config.teams
        ? config.alliesOf(seat).fold(0, (m, a) => m | occ[a])
        : occ[seat];

    GameResult? res;
    final masks = _ps.masksThrough[move.slot];
    for (var i = 0; i < masks.length; i++) {
      if (winOcc & masks[i] == masks[i]) {
        res = WinResult(
          seat: seat,
          patternIds: _ps.patterns
              .where((p) => winOcc & p.mask == p.mask)
              .map((p) => p.id)
              .toList(growable: false),
        );
        break;
      }
    }

    var nextTurn = seat;
    if (res == null) {
      nextTurn = _nextSeat(seat, occ, rem);
      if (nextTurn < 0) {
        res = const DrawResult();
        nextTurn = seat;
      }
    }

    return GameState._(
      config: config,
      occupancy: occ,
      remaining: rem,
      turn: nextTurn,
      moveCount: moveCount + 1,
      result: res,
      lastMove: move,
      lastMoveSeat: seat,
    );
  }

  /// Next seat with a legal move, or -1 when nobody can move.
  int _nextSeat(int from, List<int> occ, List<List<int>> rem) {
    var all = 0;
    for (final o in occ) {
      all |= o;
    }
    final empty = ~all & kFullBoard;
    if (empty == 0) return -1;
    for (var step = 1; step <= playerCount; step++) {
      final s = (from + step) % playerCount;
      for (var size = 0; size < kSizeCount; size++) {
        if (rem[s][size] > 0 && empty & kSizeMask[size] != 0) return s;
      }
    }
    return -1;
  }

  /// Ends the game without a placement (resign / timeout / disconnect).
  GameState withForfeit(int seat, ForfeitReason reason) {
    final others =
        List.generate(playerCount, (i) => i).where((i) => i != seat).toList();
    return GameState._(
      config: config,
      occupancy: occupancy,
      remaining: remaining,
      turn: turn,
      moveCount: moveCount,
      result: ForfeitResult(
        seat: seat,
        reason: reason,
        winnerSeat: others.length == 1 ? others.first : null,
      ),
      lastMove: lastMove,
      lastMoveSeat: lastMoveSeat,
    );
  }

  // ------------------------------------------------------------- inspection

  /// Slots where placing would immediately win for [seat].
  List<Move> winningMovesFor(int seat) {
    final out = <Move>[];
    final base = winningOccupancyFor(seat);
    var empty = ~allOccupied & kFullBoard;
    while (empty != 0) {
      final slot = trailingZeros(empty);
      empty &= empty - 1;
      if (remaining[seat][slot % 3] <= 0) continue;
      final occ = base | (1 << slot);
      final masks = _ps.masksThrough[slot];
      for (var i = 0; i < masks.length; i++) {
        if (occ & masks[i] == masks[i]) {
          out.add(Move.fromSlot(slot));
          break;
        }
      }
    }
    return out;
  }

  /// Every seat other than [seat] that could win on their next placement,
  /// mapped to the moves that would do it.
  Map<int, List<Move>> threatsAgainst(int seat) {
    final out = <int, List<Move>>{};
    for (var s = 0; s < playerCount; s++) {
      if (s == seat || config.teamOf(s) == config.teamOf(seat)) continue;
      final w = winningMovesFor(s);
      if (w.isNotEmpty) out[s] = w;
    }
    return out;
  }

  /// Enabled patterns, for callers that need to reason about win conditions.
  List<WinPattern> get enabledPatterns => _ps.patterns;

  void assertInvariants() {
    assert(() {
      var union = 0;
      for (var i = 0; i < playerCount; i++) {
        // I1 — no slot owned twice
        if (occupancy[i] & union != 0) {
          throw StateError('I1: seat $i overlaps another seat');
        }
        union |= occupancy[i];
        // I2 — no bits above 26
        if (occupancy[i] & ~kFullBoard != 0) {
          throw StateError('I2: seat $i has bits outside the board');
        }
        for (var s = 0; s < kSizeCount; s++) {
          // I4 — remaining in range
          if (remaining[i][s] < 0 || remaining[i][s] > kPiecesPerSize) {
            throw StateError('I4: seat $i size $s remaining=${remaining[i][s]}');
          }
          // I3 — placed + remaining == 3
          final placed = popcount(occupancy[i] & kSizeMask[s]);
          if (placed + remaining[i][s] != kPiecesPerSize) {
            throw StateError(
                'I3: seat $i size $s placed=$placed rem=${remaining[i][s]}');
          }
        }
      }
      // I5 — moveCount matches the board
      if (popcount(union) != moveCount) {
        throw StateError('I5: moveCount=$moveCount board=${popcount(union)}');
      }
      return true;
    }());
  }

  GameState copyWith({int? turn, GameResult? result}) => GameState._(
        config: config,
        occupancy: occupancy,
        remaining: remaining,
        turn: turn ?? this.turn,
        moveCount: moveCount,
        result: result ?? this.result,
        lastMove: lastMove,
        lastMoveSeat: lastMoveSeat,
      );

  @override
  String toString() {
    final b = StringBuffer('GameState(${playerCount}p ply=$moveCount turn=$turn');
    if (result != null) b.write(' $result');
    b.write(')');
    return b.toString();
  }

  /// Human-readable board dump, used by tests and debugging.
  String render() {
    const glyphs = ['.', 'A', 'B', 'C', 'D'];
    final b = StringBuffer();
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        final cell = r * 3 + c;
        for (var s = 0; s < 3; s++) {
          final o = ownerOfSlot(slotOf(cell, s));
          b.write(glyphs[o == null ? 0 : o + 1]);
        }
        if (c < 2) b.write('|');
      }
      b.write('\n');
    }
    return b.toString();
  }
}
