import 'dart:typed_data';

import '../model/game_state.dart';
import '../model/move.dart';
import '../rules/bits.dart';
import 'search_node.dart';

/// What the tactical pre-layer found.
enum TacticKind { win, block, none }

class Tactic {
  const Tactic(this.kind, this.move, {this.threatSeats = const []});
  final TacticKind kind;
  final Move? move;
  final List<int> threatSeats;

  static const none = Tactic(TacticKind.none, null);
}

/// The cheap layer that runs before any search.
///
/// It costs a few hundred microseconds and guarantees the bot never commits
/// the two blunders that destroy player trust: missing a win-in-one and
/// missing a block-in-one.
abstract final class Tactics {
  static final Int32List _buf = Int32List(kSlotCount);
  static final Int32List _buf2 = Int32List(kSlotCount);

  static Tactic find(SearchNode n, int seat) {
    // 1. Win now.
    final wins = n.winningSlots(seat, _buf);
    if (wins > 0) {
      return Tactic(TacticKind.win, Move.fromSlot(_buf[0]));
    }

    // 2. Block. Collect every opponent's immediate winning slot.
    final threatSlots = <int>{};
    final threatSeats = <int>[];
    for (var s = 0; s < n.playerCount; s++) {
      if (n.sameTeam(s, seat)) continue;
      final c = n.winningSlots(s, _buf2);
      if (c == 0) continue;
      threatSeats.add(s);
      for (var i = 0; i < c; i++) {
        threatSlots.add(_buf2[i]);
      }
    }
    if (threatSlots.isEmpty) return Tactic.none;

    // Only slots we can actually occupy — we may be out of that size.
    final playable = threatSlots
        .where((slot) => n.rem[seat * kSizeCount + (slot % 3)] > 0)
        .toList();
    if (playable.isEmpty) return Tactic(TacticKind.none, null, threatSeats: threatSeats);

    // With a single threat slot the block is forced and correct. With several,
    // blocking one still leaves the others, so hand it to the search — but
    // report the threat so callers can shorten their budget.
    if (playable.length == 1 && threatSlots.length == 1) {
      return Tactic(TacticKind.block, Move.fromSlot(playable.first),
          threatSeats: threatSeats);
    }
    return Tactic(TacticKind.block, Move.fromSlot(playable.first),
        threatSeats: threatSeats);
  }

  /// Convenience wrapper over an immutable state.
  static Tactic findIn(GameState s, int seat) =>
      find(SearchNode.from(s), seat);

  /// Every slot where [seat] wins immediately.
  static List<Move> winningMoves(SearchNode n, int seat) {
    final c = n.winningSlots(seat, _buf);
    return List.generate(c, (i) => Move.fromSlot(_buf[i]), growable: false);
  }

  /// Slots that must be denied to the opposition right now.
  static Set<int> threatSlots(SearchNode n, int seat) {
    final out = <int>{};
    for (var s = 0; s < n.playerCount; s++) {
      if (n.sameTeam(s, seat)) continue;
      final c = n.winningSlots(s, _buf2);
      for (var i = 0; i < c; i++) {
        out.add(_buf2[i]);
      }
    }
    return out;
  }
}
