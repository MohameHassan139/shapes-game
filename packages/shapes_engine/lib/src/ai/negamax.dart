import 'dart:math';
import 'dart:typed_data';

import '../model/move.dart';
import '../rules/bits.dart';
import 'evaluation.dart';
import 'search_node.dart';

class ScoredMove {
  const ScoredMove(this.move, this.score);
  final Move move;
  final int score;
  @override
  String toString() => '$move=$score';
}

class SearchStats {
  int nodes = 0;
  int depth = 0;
  int ttHits = 0;
  bool timedOut = false;
  @override
  String toString() =>
      'depth=$depth nodes=$nodes ttHits=$ttHits timeout=$timedOut';
}

enum _Bound { exact, lower, upper }

/// Iterative-deepening alpha-beta for the zero-sum two-player case.
///
/// Two players only. Multiplayer is not zero-sum, so minimax does not
/// generalize cleanly there — [MctsSearch] handles 3 and 4 players.
class Negamax {
  Negamax(this.node, {int ttBits = 18, Random? random})
      : _ttMask = (1 << ttBits) - 1,
        _random = random ?? Random(),
        _ttKey = Int32List(1 << ttBits),
        _ttDepth = Int8List(1 << ttBits),
        _ttFlag = Int8List(1 << ttBits),
        _ttScore = Int32List(1 << ttBits),
        _ttMove = Int8List(1 << ttBits) {
    _initZobrist();
    for (var d = 0; d < _maxPly; d++) {
      _moveBuf.add(Int32List(kSlotCount));
      _killers.add(Int32List(2)..fillRange(0, 2, -1));
    }
  }

  static const int _maxPly = 40;

  final SearchNode node;
  final Random _random;

  final int _ttMask;
  final Int32List _ttKey;
  final Int8List _ttDepth;
  final Int8List _ttFlag;
  final Int32List _ttScore;
  final Int8List _ttMove;

  final List<Int32List> _moveBuf = [];
  final List<Int32List> _killers = [];
  final Int32List _history = Int32List(kSlotCount * 4);

  late final List<Int32List> _zobrist;

  final stats = SearchStats();

  DateTime _deadline = DateTime.now();
  bool _stop = false;
  bool seesForks = true;

  void _initZobrist() {
    final r = Random(0x5EED);
    _zobrist = List.generate(
      4,
      (_) => Int32List.fromList(
        List.generate(kSlotCount, (_) => r.nextInt(0x7FFFFFFF)),
      ),
      growable: false,
    );
  }

  int _hash() {
    var h = 0;
    for (var seat = 0; seat < node.playerCount; seat++) {
      var m = node.occ[seat];
      final z = _zobrist[seat];
      while (m != 0) {
        final slot = trailingZeros(m);
        m &= m - 1;
        h ^= z[slot];
      }
    }
    return h ^ (node.turn * 0x27D4EB2D);
  }

  /// Best move for the seat to move, searched until [budget] elapses.
  ScoredMove? search(Duration budget, {int maxDepth = _maxPly - 2}) {
    _deadline = DateTime.now().add(budget);
    _stop = false;
    stats
      ..nodes = 0
      ..depth = 0
      ..ttHits = 0
      ..timedOut = false;
    _history.fillRange(0, _history.length, 0);

    final root = node.turn;
    final buf = _moveBuf[0];
    final count = node.generate(root, buf);
    if (count == 0) return null;

    ScoredMove? best;
    final rootMoves = Int32List(count)..setRange(0, count, buf);

    for (var depth = 1; depth <= maxDepth; depth++) {
      var alpha = -Eval.winScore * 2;
      const beta = Eval.winScore * 2;
      var bestSlot = -1;
      var bestScore = -Eval.winScore * 2;
      var completed = true;

      // Search the previous iteration's best move first.
      if (best != null) {
        final i = rootMoves.indexOf(best.move.slot);
        if (i > 0) {
          final t = rootMoves[0];
          rootMoves[0] = rootMoves[i];
          rootMoves[i] = t;
        }
      }

      for (var i = 0; i < count; i++) {
        final slot = rootMoves[i];
        node.make(root, slot);
        int score;
        if (node.wonAt(root, slot)) {
          score = Eval.winScore - node.ply;
        } else {
          final next = node.nextSeat(root);
          if (next < 0) {
            score = 0; // draw
          } else {
            final prevTurn = node.turn;
            node.turn = next;
            score = -_negamax(depth - 1, -beta, -alpha, next, root);
            node.turn = prevTurn;
          }
        }
        node.unmake(root, slot);

        if (_stop) {
          completed = false;
          break;
        }
        if (score > bestScore) {
          bestScore = score;
          bestSlot = slot;
          if (score > alpha) alpha = score;
        }
      }

      if (completed && bestSlot >= 0) {
        best = ScoredMove(Move.fromSlot(bestSlot), bestScore);
        stats.depth = depth;
        // Stop on a proven WIN: the line is forced and depth cannot improve
        // on it. Deliberately do not stop on a proven loss — a deeper search
        // occasionally refutes a shallow "loss", and when the loss is real,
        // continuing lets mate-distance scoring pick the most resistant line
        // rather than resigning itself to the quickest one.
        if (bestScore >= Eval.winScore - _maxPly) break;
      }
      if (_stop || _outOfTime()) {
        stats.timedOut = true;
        break;
      }
    }

    return best;
  }

  /// Ranked root moves — used for deliberate blundering and for hints.
  List<ScoredMove> rankRootMoves(Duration budget, {int depth = 4}) {
    _deadline = DateTime.now().add(budget);
    _stop = false;
    final root = node.turn;
    final buf = _moveBuf[0];
    final count = node.generate(root, buf);
    final moves = Int32List(count)..setRange(0, count, buf);
    final out = <ScoredMove>[];

    for (var i = 0; i < count; i++) {
      final slot = moves[i];
      node.make(root, slot);
      int score;
      if (node.wonAt(root, slot)) {
        score = Eval.winScore - node.ply;
      } else {
        final next = node.nextSeat(root);
        if (next < 0) {
          score = 0;
        } else {
          final prevTurn = node.turn;
          node.turn = next;
          score = -_negamax(depth - 1, -Eval.winScore * 2, Eval.winScore * 2,
              next, root);
          node.turn = prevTurn;
        }
      }
      node.unmake(root, slot);
      out.add(ScoredMove(Move.fromSlot(slot), score));
    }

    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  bool _outOfTime() {
    if (_stop) return true;
    // Checking the clock is not free; sample it.
    if (stats.nodes & 0x3FF != 0) return false;
    if (DateTime.now().isAfter(_deadline)) {
      _stop = true;
      return true;
    }
    return false;
  }

  int _negamax(int depth, int alpha, int beta, int seat, int perspective) {
    stats.nodes++;
    if (_outOfTime()) return 0;

    final alphaOrig = alpha;
    final key = _hash();
    final idx = key & _ttMask;
    var ttSlot = -1;

    if (_ttKey[idx] == key && _ttDepth[idx] >= depth) {
      stats.ttHits++;
      final s = _ttScore[idx];
      switch (_Bound.values[_ttFlag[idx]]) {
        case _Bound.exact:
          return s;
        case _Bound.lower:
          if (s > alpha) alpha = s;
        case _Bound.upper:
          if (s < beta) beta = s;
      }
      if (alpha >= beta) return s;
      ttSlot = _ttMove[idx];
    } else if (_ttKey[idx] == key) {
      ttSlot = _ttMove[idx];
    }

    if (depth <= 0) {
      // Sign is relative to the seat to move, which is [seat].
      final v = Eval.relative(node, seat, seesForks: seesForks);
      return v;
    }

    final ply = node.ply.clamp(0, _maxPly - 1);
    final buf = _moveBuf[ply];
    final count = node.generate(seat, buf);
    if (count == 0) {
      final next = node.nextSeat(seat);
      if (next < 0) return 0;
      final prev = node.turn;
      node.turn = next;
      final v = -_negamax(depth - 1, -beta, -alpha, next, perspective);
      node.turn = prev;
      return v;
    }

    _orderMoves(buf, count, seat, ttSlot, ply);

    var best = -Eval.winScore * 2;
    var bestSlot = buf[0];

    for (var i = 0; i < count; i++) {
      final slot = buf[i];
      node.make(seat, slot);
      int score;
      if (node.wonAt(seat, slot)) {
        // Mate-distance scoring: prefer faster wins and slower losses.
        score = Eval.winScore - node.ply;
      } else {
        final next = node.nextSeat(seat);
        if (next < 0) {
          score = 0;
        } else {
          final prev = node.turn;
          node.turn = next;
          score = -_negamax(depth - 1, -beta, -alpha, next, perspective);
          node.turn = prev;
        }
      }
      node.unmake(seat, slot);

      if (_stop) return best > -Eval.winScore * 2 ? best : 0;

      if (score > best) {
        best = score;
        bestSlot = slot;
      }
      if (best > alpha) alpha = best;
      if (alpha >= beta) {
        if (_killers[ply][0] != slot) {
          _killers[ply][1] = _killers[ply][0];
          _killers[ply][0] = slot;
        }
        _history[seat * kSlotCount + slot] += depth * depth;
        break;
      }
    }

    _ttKey[idx] = key;
    _ttDepth[idx] = depth.clamp(-128, 127);
    _ttScore[idx] = best;
    _ttMove[idx] = bestSlot;
    _ttFlag[idx] = (best <= alphaOrig
            ? _Bound.upper
            : best >= beta
                ? _Bound.lower
                : _Bound.exact)
        .index;

    return best;
  }

  static final Int32List _scratch = Int32List(kSlotCount);

  void _orderMoves(Int32List buf, int count, int seat, int ttSlot, int ply) {
    final scores = _scratch;
    final wins = winSlotsMask(node, seat);
    final threats = threatSlotsMask(node, seat);
    final k0 = _killers[ply][0];
    final k1 = _killers[ply][1];

    for (var i = 0; i < count; i++) {
      final slot = buf[i];
      var s = 0;
      if (slot == ttSlot) s += 1000000;
      if (wins & (1 << slot) != 0) s += 500000;
      if (threats & (1 << slot) != 0) s += 250000;
      if (slot == k0) s += 90000;
      if (slot == k1) s += 80000;
      s += _history[seat * kSlotCount + slot];
      s += node.masksThrough[slot].length * 10;
      scores[i] = s;
    }

    // Insertion sort — count is at most 27 and usually far less.
    for (var i = 1; i < count; i++) {
      final m = buf[i];
      final sc = scores[i];
      var j = i - 1;
      while (j >= 0 && scores[j] < sc) {
        buf[j + 1] = buf[j];
        scores[j + 1] = scores[j];
        j--;
      }
      buf[j + 1] = m;
      scores[j + 1] = sc;
    }
  }

  /// Picks a move with deliberate imperfection, for the lower tiers.
  ScoredMove? pickWithBlunder(
    List<ScoredMove> ranked,
    double blunderRate,
    int blunderRank,
  ) {
    if (ranked.isEmpty) return null;
    if (blunderRate <= 0 || ranked.length == 1) return ranked.first;
    if (_random.nextDouble() >= blunderRate) return ranked.first;
    final n = blunderRank.clamp(1, ranked.length);
    return ranked[_random.nextInt(n)];
  }
}

/// Bitmask of slots where [seat] wins immediately.
int winSlotsMask(SearchNode n, int seat) {
  var out = 0;
  final base = n.winOcc(seat);
  var empty = n.emptyMask();
  final rbase = seat * kSizeCount;
  while (empty != 0) {
    final slot = trailingZeros(empty);
    empty &= empty - 1;
    if (n.rem[rbase + (slot % 3)] <= 0) continue;
    final o = base | (1 << slot);
    final t = n.masksThrough[slot];
    for (var i = 0; i < t.length; i++) {
      if (o & t[i] == t[i]) {
        out |= 1 << slot;
        break;
      }
    }
  }
  return out;
}

/// Bitmask of slots where an opponent of [seat] wins immediately.
int threatSlotsMask(SearchNode n, int seat) {
  var out = 0;
  for (var s = 0; s < n.playerCount; s++) {
    if (n.sameTeam(s, seat)) continue;
    out |= winSlotsMask(n, s);
  }
  return out;
}
