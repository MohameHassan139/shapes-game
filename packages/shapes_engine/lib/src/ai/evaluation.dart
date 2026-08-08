import 'dart:typed_data';

import '../rules/bits.dart';
import 'search_node.dart';

/// Pattern-based position evaluation.
///
/// A pattern contributes only when it is both **live** (no foreign piece in
/// it) and **reachable** (the seat still holds enough pieces of each size to
/// finish it). Skipping the reachability test is the classic mistake here: the
/// bot chases lines it can no longer complete and plays visibly badly in the
/// endgame.
abstract final class Eval {
  static const int winScore = 1000000;

  /// Score by how many slots of a live pattern the seat already owns.
  static const List<int> byOwned = [0, 1, 12, winScore];

  /// A slot that completes two or more live patterns is a double threat and
  /// usually a forced win a ply or two later.
  static const int forkBonus = 45;

  /// The centre cell's medium slot appears in 13 of the 49 patterns — far
  /// more than any other slot, because it is the middle of all four lines and
  /// the middle of an ordered line is always the medium.
  static const int centreMediumBonus = 8;
  static const int tempoBonus = 3;

  /// Large pieces are the flexible resource; spending them early is usually
  /// premature.
  static const int earlyLargePenalty = 2;
  static const int earlyPlyCutoff = 6;

  static final Int32List _completions = Int32List(kSlotCount);

  /// Positive score for [seat] in isolation.
  static int seatScore(SearchNode n, int seat, {bool seesForks = true}) {
    final mine = n.winOcc(seat);
    final foreign = n.allOcc & ~mine;
    final rbase = seat * kSizeCount;
    final r0 = n.rem[rbase], r1 = n.rem[rbase + 1], r2 = n.rem[rbase + 2];

    var score = 0;
    if (seesForks) {
      for (var i = 0; i < kSlotCount; i++) {
        _completions[i] = 0;
      }
    }

    final masks = n.masks;
    for (var i = 0; i < masks.length; i++) {
      final m = masks[i];
      if (foreign & m != 0) continue; // dead

      final ownedMask = mine & m;
      final owned = popcount(ownedMask);
      if (owned == 0) continue;

      // Reachability: enough pieces left of each size to finish this pattern.
      final missing = m & ~ownedMask;
      if (popcount(missing & kSizeMask[0]) > r0) continue;
      if (popcount(missing & kSizeMask[1]) > r1) continue;
      if (popcount(missing & kSizeMask[2]) > r2) continue;

      score += byOwned[owned];

      if (seesForks && owned == 2) {
        _completions[trailingZeros(missing)]++;
      }
    }

    if (seesForks) {
      var forks = 0;
      for (var i = 0; i < kSlotCount; i++) {
        if (_completions[i] >= 1) forks++;
      }
      // Two distinct completion slots that an opponent cannot both block.
      if (forks >= 2) score += forkBonus * (forks - 1);
    }

    if (mine & (1 << 13) != 0) score += centreMediumBonus;

    if (n.ply < earlyPlyCutoff) {
      final largesSpent = kPiecesPerSize - r2;
      score -= earlyLargePenalty * largesSpent;
    }

    return score;
  }

  /// Zero-sum evaluation from [seat]'s point of view. Used by negamax.
  static int relative(SearchNode n, int seat, {bool seesForks = true}) {
    final mine = seatScore(n, seat, seesForks: seesForks);
    var best = 0;
    for (var s = 0; s < n.playerCount; s++) {
      if (n.sameTeam(s, seat)) continue;
      final v = seatScore(n, s, seesForks: seesForks);
      if (v > best) best = v;
    }
    var score = mine - best;
    if (n.turn == seat) score += tempoBonus;
    return score;
  }
}
