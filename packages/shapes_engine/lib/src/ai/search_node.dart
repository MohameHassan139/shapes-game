import 'dart:typed_data';

import '../model/game_config.dart';
import '../model/game_state.dart';
import '../rules/bits.dart';
import '../rules/win_masks.dart';

/// Mutable make/unmake position used by the search.
///
/// The immutable [GameState] is what the app sees; this is what the search
/// runs on. Nothing here allocates inside the hot loop.
class SearchNode {
  SearchNode(this.config, List<WinPattern> patterns)
      : occ = Int32List(4),
        rem = Int8List(4 * kSizeCount),
        playerCount = config.playerCount,
        masks = Int32List.fromList(patterns.map((p) => p.mask).toList()) {
    final through = List.generate(kSlotCount, (_) => <int>[]);
    for (final p in patterns) {
      for (final s in p.slots) {
        through[s].add(p.mask);
      }
    }
    masksThrough = through
        .map((l) => Int32List.fromList(l))
        .toList(growable: false);
    // Size composition of each pattern, for the reachability test.
    needBySize = List.generate(
      kSizeCount,
      (size) => Int8List.fromList(
        patterns.map((p) => popcount(p.mask & kSizeMask[size])).toList(),
      ),
      growable: false,
    );
  }

  factory SearchNode.from(GameState s) {
    final n = SearchNode(s.config, s.enabledPatterns);
    n.loadFrom(s);
    return n;
  }

  final GameConfig config;
  final int playerCount;

  final Int32List occ;
  final Int8List rem;
  final Int32List masks;
  late final List<Int32List> masksThrough;
  late final List<Int8List> needBySize;

  int allOcc = 0;
  int turn = 0;
  int ply = 0;

  int get patternCount => masks.length;

  void loadFrom(GameState s) {
    allOcc = 0;
    for (var i = 0; i < 4; i++) {
      occ[i] = i < s.playerCount ? s.occupancy[i] : 0;
      allOcc |= occ[i];
      for (var k = 0; k < kSizeCount; k++) {
        rem[i * kSizeCount + k] = i < s.playerCount ? s.remaining[i][k] : 0;
      }
    }
    turn = s.turn;
    ply = s.moveCount;
  }

  /// Occupancy that counts toward a win for [seat] (teammates included).
  int winOcc(int seat) {
    if (!config.teams || playerCount != 4) return occ[seat];
    return seat.isEven ? occ[0] | occ[2] : occ[1] | occ[3];
  }

  bool sameTeam(int a, int b) =>
      (config.teams && playerCount == 4) ? a % 2 == b % 2 : a == b;

  void make(int seat, int slot) {
    final bit = 1 << slot;
    occ[seat] |= bit;
    allOcc |= bit;
    rem[seat * kSizeCount + (slot % 3)]--;
    ply++;
  }

  void unmake(int seat, int slot) {
    final bit = 1 << slot;
    occ[seat] &= ~bit;
    allOcc &= ~bit;
    rem[seat * kSizeCount + (slot % 3)]++;
    ply--;
  }

  /// True when [seat] has a completed pattern that includes [slot].
  bool wonAt(int seat, int slot) {
    final o = winOcc(seat);
    final t = masksThrough[slot];
    for (var i = 0; i < t.length; i++) {
      if (o & t[i] == t[i]) return true;
    }
    return false;
  }

  int emptyMask() => ~allOcc & kFullBoard;

  bool canMove(int seat) {
    final empty = emptyMask();
    if (empty == 0) return false;
    final base = seat * kSizeCount;
    for (var s = 0; s < kSizeCount; s++) {
      if (rem[base + s] > 0 && empty & kSizeMask[s] != 0) return true;
    }
    return false;
  }

  /// Next seat able to move, or -1 when the game is over.
  int nextSeat(int from) {
    for (var step = 1; step <= playerCount; step++) {
      final s = (from + step) % playerCount;
      if (canMove(s)) return s;
    }
    return -1;
  }

  /// Writes the legal slots for [seat] into [out], returning the count.
  int generate(int seat, Int32List out) {
    var n = 0;
    var empty = emptyMask();
    final base = seat * kSizeCount;
    while (empty != 0) {
      final slot = trailingZeros(empty);
      empty &= empty - 1;
      if (rem[base + (slot % 3)] > 0) out[n++] = slot;
    }
    return n;
  }

  /// Slots where [seat] would win immediately. Returns the count written.
  int winningSlots(int seat, Int32List out) {
    var n = 0;
    final base = winOcc(seat);
    var empty = emptyMask();
    final rbase = seat * kSizeCount;
    while (empty != 0) {
      final slot = trailingZeros(empty);
      empty &= empty - 1;
      if (rem[rbase + (slot % 3)] <= 0) continue;
      final o = base | (1 << slot);
      final t = masksThrough[slot];
      for (var i = 0; i < t.length; i++) {
        if (o & t[i] == t[i]) {
          out[n++] = slot;
          break;
        }
      }
    }
    return n;
  }

  SearchNode cloneEmpty() => SearchNode(config, _patternsFor());

  List<WinPattern> _patternsFor() =>
      kWinPatterns.where((p) => config.conditions.allows(p.kind)).toList();
}
