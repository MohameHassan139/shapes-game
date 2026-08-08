// Is the 2-player opening a forced first-player win?
//
// Pure game-theoretic solve: no heuristic eval, search to terminal positions
// only. If this says "first player wins" then the early mate score the search
// reports is real, and the difficulty tiers have to be rethought rather than
// just deepened.
//
//   dart run tool/solve_opening.dart

import 'dart:typed_data';

import 'package:shapes_engine/shapes_engine.dart';

const int win = 1;
const int draw = 0;
const int loss = -1;

late SearchNode node;
final _buf = <Int32List>[];
final _tt = <int, int>{};
int nodes = 0;
DateTime deadline = DateTime.now();
bool timedOut = false;

void main() {
  final state = GameState.initial(GameConfig.twoPlayer);
  node = SearchNode.from(state);
  for (var i = 0; i < 32; i++) {
    _buf.add(Int32List(kSlotCount));
  }

  // Solve each distinct first move up to symmetry, so we learn *which*
  // openings win rather than just that one does.
  print('Solving every distinct first move (2 players, full depth)...\n');

  final seen = <String>{};
  for (var cell = 0; cell < kCellCount; cell++) {
    for (var size = 0; size < kSizeCount; size++) {
      final canonical = _canonicalKey(cell, size);
      if (!seen.add(canonical)) continue;

      final slot = slotOf(cell, size);
      nodes = 0;
      _tt.clear();
      timedOut = false;
      deadline = DateTime.now().add(const Duration(seconds: 120));

      final sw = Stopwatch()..start();
      node.make(0, slot);
      node.turn = 1;
      // Value from seat 1's point of view, then negate for seat 0.
      final v = -_solve(1);
      node.turn = 0;
      node.unmake(0, slot);
      sw.stop();

      final label = timedOut
          ? 'TIMED OUT'
          : v == win
              ? 'FIRST PLAYER WINS'
              : v == loss
                  ? 'first player LOSES'
                  : 'draw';
      print('${_name(cell, size).padRight(22)} $label   '
          '(${nodes.toString().padLeft(10)} nodes, ${sw.elapsedMilliseconds}ms)');
    }
  }
}

String _name(int cell, int size) {
  const sizes = ['small', 'medium', 'large'];
  const kinds = ['corner', 'edge', 'centre'];
  final kind = cell == 4 ? 2 : (cell.isEven ? 0 : 1);
  return '${kinds[kind]} ${sizes[size]} (r${cell ~/ 3 + 1}c${cell % 3 + 1})';
}

/// Groups first moves that are equivalent under the board's 8-fold symmetry.
String _canonicalKey(int cell, int size) {
  final kind = cell == 4 ? 'centre' : (cell.isEven ? 'corner' : 'edge');
  return '$kind$size';
}

/// Negamax over terminal values only. Returns win/draw/loss for the seat to
/// move, with alpha-beta on the {-1, 0, 1} value set.
int _solve(int seat, [int alpha = loss, int beta = win]) {
  nodes++;
  if ((nodes & 0xFFF) == 0 && DateTime.now().isAfter(deadline)) {
    timedOut = true;
    return draw;
  }
  if (timedOut) return draw;

  // Canonicalise under D4 so symmetric positions share a table entry.
  final key = _key(seat);
  final cached = _tt[key];
  if (cached != null) return cached;

  final buf = _buf[node.ply.clamp(0, 31)];
  final count = node.generate(seat, buf);
  if (count == 0) {
    final next = node.nextSeat(seat);
    if (next < 0) return draw;
    node.turn = next;
    final v = -_solve(next, -beta, -alpha);
    node.turn = seat;
    return v;
  }

  var best = loss;
  for (var i = 0; i < count; i++) {
    final slot = buf[i];
    node.make(seat, slot);
    int v;
    if (node.wonAt(seat, slot)) {
      v = win;
    } else {
      final next = node.nextSeat(seat);
      if (next < 0) {
        v = draw;
      } else {
        node.turn = next;
        v = -_solve(next, -beta, -alpha);
        node.turn = seat;
      }
    }
    node.unmake(seat, slot);

    if (v > best) best = v;
    if (best > alpha) alpha = best;
    if (alpha >= beta) break;
  }

  if (!timedOut) _tt[key] = best;
  return best;
}

int _key(int seat) {
  final canon = Symmetry.canonical([node.occ[0], node.occ[1]]);
  return Object.hash(canon[0], canon[1], seat);
}
