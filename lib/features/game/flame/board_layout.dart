import 'dart:ui';

import 'package:shapes_engine/shapes_engine.dart';

/// Where a seat's tray sits on screen.
enum TrayEdge { bottom, left, top, right }

/// Pure geometry for the board scene. Kept separate from the Flame components
/// so it can be unit-tested without a game loop.
class BoardLayout {
  BoardLayout({
    required this.canvas,
    required this.playerCount,
    required this.localSeat,
  }) {
    final shortest = canvas.shortestSide;
    final usable = Size(
      canvas.width,
      canvas.height,
    );

    // Reserve tray thickness on every edge that has a tray, then fit the
    // largest square board in what is left.
    final edges = _edgesFor(playerCount);
    trayThickness = shortest * 0.155;
    const gap = 8.0;

    final horizontalTrays =
        (edges.contains(TrayEdge.left) ? 1 : 0) +
            (edges.contains(TrayEdge.right) ? 1 : 0);
    final verticalTrays = (edges.contains(TrayEdge.top) ? 1 : 0) +
        (edges.contains(TrayEdge.bottom) ? 1 : 0);

    final maxW = usable.width - horizontalTrays * (trayThickness + gap) - 16;
    final maxH = usable.height - verticalTrays * (trayThickness + gap) - 16;
    boardSize = (maxW < maxH ? maxW : maxH).clamp(120.0, shortest);

    final cx = canvas.width / 2;
    // Nudge the board up when only the bottom tray is heavy, so the local
    // player's tray never sits under the system gesture area.
    final cy = canvas.height / 2 +
        (edges.contains(TrayEdge.top) ? 0.0 : -(trayThickness + gap) / 2);

    boardRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: boardSize,
      height: boardSize,
    );
    cellExtent = boardSize / 3;

    trayRects = {};
    for (var i = 0; i < playerCount; i++) {
      final seat = seatAtPosition(i);
      trayRects[seat] = _trayRect(edges[i], gap);
    }
  }

  final Rect canvas;
  final int playerCount;
  final int localSeat;

  late final double trayThickness;
  late final double boardSize;
  late final Rect boardRect;
  late final double cellExtent;
  late final Map<int, Rect> trayRects;

  static List<TrayEdge> _edgesFor(int playerCount) => switch (playerCount) {
        2 => const [TrayEdge.bottom, TrayEdge.top],
        3 => const [TrayEdge.bottom, TrayEdge.left, TrayEdge.right],
        _ => const [TrayEdge.bottom, TrayEdge.left, TrayEdge.top, TrayEdge.right],
      };

  List<TrayEdge> get edges => _edgesFor(playerCount);

  /// Which seat sits at screen position [index], where 0 is always the
  /// bottom edge. This is the only place the local player's "always at the
  /// bottom" rule lives.
  int seatAtPosition(int index) => (localSeat + index) % playerCount;

  int positionOfSeat(int seat) => (seat - localSeat + playerCount) % playerCount;

  TrayEdge edgeOfSeat(int seat) => edges[positionOfSeat(seat)];

  Rect _trayRect(TrayEdge edge, double gap) => switch (edge) {
        TrayEdge.bottom => Rect.fromLTWH(
            boardRect.left,
            boardRect.bottom + gap,
            boardRect.width,
            trayThickness,
          ),
        TrayEdge.top => Rect.fromLTWH(
            boardRect.left,
            boardRect.top - gap - trayThickness,
            boardRect.width,
            trayThickness,
          ),
        TrayEdge.left => Rect.fromLTWH(
            boardRect.left - gap - trayThickness,
            boardRect.top,
            trayThickness,
            boardRect.height,
          ),
        TrayEdge.right => Rect.fromLTWH(
            boardRect.right + gap,
            boardRect.top,
            trayThickness,
            boardRect.height,
          ),
      };

  /// Centre of a board cell. The 3x3 grid is never rotated: cells have no
  /// orientation, and both ascending and descending count as wins, so a
  /// rotation would buy nothing and risk mapping bugs.
  Offset cellCentre(int cell) {
    final row = cell ~/ 3;
    final col = cell % 3;
    return Offset(
      boardRect.left + (col + 0.5) * cellExtent,
      boardRect.top + (row + 0.5) * cellExtent,
    );
  }

  Rect cellRect(int cell) => Rect.fromCenter(
        center: cellCentre(cell),
        width: cellExtent,
        height: cellExtent,
      );

  /// Cell under a point, or null.
  int? cellAt(Offset p) {
    if (!boardRect.contains(p)) return null;
    final col = ((p.dx - boardRect.left) / cellExtent).floor().clamp(0, 2);
    final row = ((p.dy - boardRect.top) / cellExtent).floor().clamp(0, 2);
    return row * 3 + col;
  }

  /// The three tray stack slots for a seat, ordered small, medium, large.
  List<Rect> trayStackRects(int seat) {
    final r = trayRects[seat]!;
    final vertical = r.height > r.width;
    final n = kSizeCount;
    return List.generate(n, (i) {
      if (vertical) {
        final h = r.height / n;
        return Rect.fromLTWH(r.left, r.top + i * h, r.width, h).deflate(3);
      }
      final w = r.width / n;
      return Rect.fromLTWH(r.left + i * w, r.top, w, r.height).deflate(3);
    });
  }

  /// Which (seat, size) tray stack is under a point, or null.
  ({int seat, PieceSize size})? trayStackAt(Offset p) {
    for (final entry in trayRects.entries) {
      if (!entry.value.inflate(6).contains(p)) continue;
      final rects = trayStackRects(entry.key);
      for (var i = 0; i < rects.length; i++) {
        if (rects[i].inflate(6).contains(p)) {
          return (seat: entry.key, size: PieceSize.values[i]);
        }
      }
    }
    return null;
  }
}
