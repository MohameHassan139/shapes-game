import 'dart:math';
import 'dart:typed_data';

import '../model/move.dart';
import '../rules/bits.dart';
import 'negamax.dart' show ScoredMove;
import 'search_node.dart';

class _McNode {
  _McNode(this.seat, this.moves, int playerCount)
      : rewards = Float64List(playerCount),
        children = List<_McNode?>.filled(moves.length, null);

  /// Seat to move at this node. -1 when terminal.
  final int seat;

  /// Legal slots from this node.
  final Int32List moves;

  final List<_McNode?> children;
  final Float64List rewards;
  int visits = 0;
  int expanded = 0;

  bool get fullyExpanded => expanded >= moves.length;
}

/// Monte Carlo tree search with UCT and per-seat reward vectors.
///
/// Used for 3 and 4 players, where the game is not zero-sum and minimax does
/// not generalize. It also degrades gracefully under a time budget, which is
/// what makes difficulty tuning a one-line change.
class MctsSearch {
  MctsSearch(this.node, {Random? random, this.explore = 1.35})
      : _random = random ?? Random();

  final SearchNode node;
  final Random _random;
  final double explore;

  /// Probability of taking an available immediate win during a playout.
  /// Pure-random playouts are noticeably weaker here because immediate wins
  /// are common and a random rollout misses them.
  double playoutWinChance = 0.85;

  /// Probability of blocking a single immediate threat during a playout.
  double playoutBlockChance = 0.65;

  int simulations = 0;

  final Int32List _gen = Int32List(kSlotCount);
  final Int32List _wins = Int32List(kSlotCount);
  final Int32List _threats = Int32List(kSlotCount);
  final Int32List _path = Int32List(64);
  final List<_McNode> _nodePath = [];

  ScoredMove? search(Duration budget, {int maxSimulations = 1 << 30}) {
    final deadline = DateTime.now().add(budget);
    simulations = 0;

    final root = _makeNode(node.turn);
    if (root.moves.isEmpty) return null;
    if (root.moves.length == 1) {
      return ScoredMove(Move.fromSlot(root.moves[0]), 0);
    }

    while (simulations < maxSimulations) {
      _iterate(root);
      simulations++;
      if (simulations & 0x3F == 0 && DateTime.now().isAfter(deadline)) break;
    }

    // Robust child: most visited, tie-broken by mean reward.
    var bestIdx = 0;
    var bestVisits = -1;
    var bestMean = -1.0;
    for (var i = 0; i < root.moves.length; i++) {
      final c = root.children[i];
      if (c == null) continue;
      final mean = c.visits == 0 ? 0.0 : c.rewards[root.seat] / c.visits;
      if (c.visits > bestVisits || (c.visits == bestVisits && mean > bestMean)) {
        bestVisits = c.visits;
        bestMean = mean;
        bestIdx = i;
      }
    }
    return ScoredMove(
      Move.fromSlot(root.moves[bestIdx]),
      (bestMean * 1000).round(),
    );
  }

  /// Ranked root moves by mean reward — for hints and deliberate blundering.
  List<ScoredMove> rankRootMoves(
    Duration budget, {
    int maxSimulations = 1 << 30,
  }) {
    final deadline = DateTime.now().add(budget);
    final root = _makeNode(node.turn);
    if (root.moves.isEmpty) return const [];
    simulations = 0;
    while (simulations < maxSimulations) {
      _iterate(root);
      simulations++;
      if (simulations & 0x3F == 0 && DateTime.now().isAfter(deadline)) break;
    }
    final out = <ScoredMove>[];
    for (var i = 0; i < root.moves.length; i++) {
      final c = root.children[i];
      final mean = (c == null || c.visits == 0)
          ? -1.0
          : c.rewards[root.seat] / c.visits;
      out.add(ScoredMove(Move.fromSlot(root.moves[i]), (mean * 1000).round()));
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  _McNode _makeNode(int seat) {
    final n = node.generate(seat, _gen);
    return _McNode(
      seat,
      Int32List(n)..setRange(0, n, _gen),
      node.playerCount,
    );
  }

  void _iterate(_McNode root) {
    _nodePath
      ..clear()
      ..add(root);
    var depth = 0;
    var current = root;
    int? winner;

    // --- selection + expansion -------------------------------------------
    while (true) {
      if (current.moves.isEmpty) break; // terminal: nobody can move

      int idx;
      if (!current.fullyExpanded) {
        idx = current.expanded++;
        // Shuffle in the newly expanded child's position so expansion order
        // is not always left-to-right.
        final j = idx + _random.nextInt(current.moves.length - idx);
        final t = current.moves[idx];
        current.moves[idx] = current.moves[j];
        current.moves[j] = t;
      } else {
        idx = _selectUct(current);
      }

      final slot = current.moves[idx];
      final seat = current.seat;
      node.make(seat, slot);
      _path[depth++] = slot;

      if (node.wonAt(seat, slot)) {
        winner = seat;
        final child = current.children[idx] ??=
            _McNode(-1, Int32List(0), node.playerCount);
        _nodePath.add(child);
        break;
      }

      final next = node.nextSeat(seat);
      var child = current.children[idx];
      if (child == null) {
        child = next < 0
            ? _McNode(-1, Int32List(0), node.playerCount)
            : _makeNode(next);
        current.children[idx] = child;
        _nodePath.add(child);
        current = child;
        break; // newly created node: stop descending, go to playout
      }
      _nodePath.add(child);
      current = child;
      if (next < 0) break;
    }

    // --- playout ----------------------------------------------------------
    var playoutDepth = 0;
    if (winner == null && current.moves.isNotEmpty) {
      var seat = current.seat;
      while (seat >= 0) {
        final slot = _playoutMove(seat);
        if (slot < 0) break;
        node.make(seat, slot);
        _path[depth + playoutDepth] = slot;
        playoutDepth++;
        if (node.wonAt(seat, slot)) {
          winner = seat;
          break;
        }
        seat = node.nextSeat(seat);
      }
    }

    // --- backpropagation --------------------------------------------------
    final pc = node.playerCount;
    for (final n in _nodePath) {
      n.visits++;
      if (winner == null) {
        final share = 1.0 / pc;
        for (var s = 0; s < pc; s++) {
          n.rewards[s] += share;
        }
      } else {
        for (var s = 0; s < pc; s++) {
          if (node.sameTeam(s, winner)) n.rewards[s] += 1.0;
        }
      }
    }

    // --- undo -------------------------------------------------------------
    // Walk back through both the tree path and the playout.
    var total = depth + playoutDepth;
    var seatIdx = 0;
    // Re-derive which seat played each slot by replaying ownership.
    while (total > 0) {
      total--;
      final slot = _path[total];
      final bit = 1 << slot;
      for (var s = 0; s < pc; s++) {
        if (node.occ[s] & bit != 0) {
          seatIdx = s;
          break;
        }
      }
      node.unmake(seatIdx, slot);
    }
  }

  int _selectUct(_McNode n) {
    final logN = log(n.visits + 1);
    var best = 0;
    var bestVal = -double.infinity;
    for (var i = 0; i < n.moves.length; i++) {
      final c = n.children[i];
      if (c == null || c.visits == 0) return i;
      final mean = c.rewards[n.seat] / c.visits;
      final val = mean + explore * sqrt(logN / c.visits);
      if (val > bestVal) {
        bestVal = val;
        best = i;
      }
    }
    return best;
  }

  int _playoutMove(int seat) {
    // Take an immediate win most of the time.
    final wc = node.winningSlots(seat, _wins);
    if (wc > 0 && _random.nextDouble() < playoutWinChance) {
      return _wins[_random.nextInt(wc)];
    }
    // Block a single immediate threat most of the time.
    var tc = 0;
    for (var s = 0; s < node.playerCount; s++) {
      if (node.sameTeam(s, seat)) continue;
      final c = node.winningSlots(s, _gen);
      for (var i = 0; i < c && tc < kSlotCount; i++) {
        final slot = _gen[i];
        if (node.rem[seat * kSizeCount + (slot % 3)] > 0) _threats[tc++] = slot;
      }
    }
    if (tc > 0 && _random.nextDouble() < playoutBlockChance) {
      return _threats[_random.nextInt(tc)];
    }
    final c = node.generate(seat, _gen);
    if (c == 0) return -1;
    return _gen[_random.nextInt(c)];
  }
}
