import '../model/game_config.dart';
import '../model/game_state.dart';
import '../model/move.dart';
import 'bits.dart';

/// Stateless helpers built on [GameState]. Kept separate so the state class
/// stays focused on the core transition.
abstract final class Rules {
  /// Replays a move list from the initial position.
  ///
  /// Throws [IllegalMoveException] on the first move that does not fit —
  /// which is exactly what makes this usable as a server-side verifier.
  static GameState replay(GameConfig config, Iterable<Move> moves) {
    var s = GameState.initial(config);
    for (final m in moves) {
      s = s.apply(m);
    }
    return s;
  }

  /// Same as [replay] but returns every intermediate state, for the replay
  /// viewer and post-game analysis.
  static List<GameState> replayTrace(GameConfig config, Iterable<Move> moves) {
    var s = GameState.initial(config);
    final out = <GameState>[s];
    for (final m in moves) {
      s = s.apply(m);
      out.add(s);
    }
    return out;
  }

  /// Maximum plies possible for a player count: min(27 slots, 9 * players).
  static int maxPlies(int playerCount) =>
      kSlotCount < playerCount * 9 ? kSlotCount : playerCount * 9;

  /// The seat that would move after [seat] ignoring skip logic.
  static int nextSeatNaive(int seat, int playerCount) =>
      (seat + 1) % playerCount;

  /// Final standings for a finished game, best first.
  ///
  /// The winner is first. Everyone else is ranked by "survival score": how
  /// many win patterns were still live and reachable for them at the end.
  /// Deterministic, and it avoids making losers keep playing a lost game.
  static List<int> standings(GameState s) {
    final seats = List.generate(s.playerCount, (i) => i);
    final winner = s.result?.winnerSeat;
    final scores = <int, int>{
      for (final seat in seats) seat: _survivalScore(s, seat),
    };
    seats.sort((a, b) {
      if (a == winner) return -1;
      if (b == winner) return 1;
      final c = scores[b]!.compareTo(scores[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
    return seats;
  }

  static int _survivalScore(GameState s, int seat) {
    final mine = s.winningOccupancyFor(seat);
    final foreign = s.allOccupied & ~mine;
    var score = 0;
    for (final p in s.enabledPatterns) {
      if (foreign & p.mask != 0) continue; // blocked
      final owned = popcount(mine & p.mask);
      if (owned == 0) continue;
      // Only count patterns the seat could still have finished.
      var ok = true;
      for (var size = 0; size < kSizeCount; size++) {
        final needed = popcount(p.mask & kSizeMask[size] & ~mine);
        if (needed > s.remaining[seat][size]) {
          ok = false;
          break;
        }
      }
      if (ok) score += owned * owned;
    }
    return score;
  }
}
