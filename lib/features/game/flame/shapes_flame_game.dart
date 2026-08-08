import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show Colors, TextPainter, TextSpan, TextStyle, FontWeight;
import 'package:shapes_engine/shapes_engine.dart';

import '../../../app/theme/game_palette.dart';
import '../controller/game_controller.dart';
import '../render/piece_painter.dart';
import 'board_layout.dart';

/// Feedback the board asks the host screen to produce (sound, haptics,
/// snackbars). Keeping it a callback means the game class stays free of
/// Flutter plumbing.
typedef BoardFeedback = void Function(BoardEvent event);

enum BoardEvent { select, place, illegal, win, lose, draw, opponentPlace }

/// The Flame scene: board, trays, pieces, and the placement interaction.
class ShapesFlameGame extends FlameGame with TapCallbacks, DragCallbacks {
  ShapesFlameGame({
    required this.controller,
    required GamePalette palette,
    this.colourblindMarks = false,
    this.reduceMotion = false,
    this.onFeedback,
  }) : _palette = palette;

  final GameController controller;
  final BoardFeedback? onFeedback;

  GamePalette _palette;
  bool colourblindMarks;
  bool reduceMotion;

  BoardLayout? _layout;

  /// Currently selected tray size. The whole cell becomes the tap target once
  /// a size is chosen — never hit-test the concentric rings directly.
  PieceSize? _selectedSize;

  /// Placement animation progress, keyed by slot.
  final Map<int, double> _placeProgress = {};

  /// Slot -> seat, mirrored from the state so we can animate pieces that the
  /// engine has already committed.
  final Map<int, int> _rendered = {};

  double _winProgress = 0;
  double _pulse = 0;
  Offset? _dragPoint;
  PieceSize? _dragSize;
  int? _hoverCell;

  GameState get state => controller.state;
  GameMeta get meta => controller.meta;

  GamePalette get palette => _palette;
  set palette(GamePalette value) {
    _palette = value;
    _board?.palette = value;
  }

  _BoardRenderer? _board;

  int get localSeat {
    final controlled = meta.controlledSeats;
    if (controlled.isEmpty) return 0;
    // Pass-and-play controls several seats; anchor on the lowest so the view
    // does not jump around between turns.
    return controlled.reduce(math.min);
  }

  PieceSize? get selectedSize => _selectedSize;

  @override
  Color backgroundColor() => _palette.background;

  @override
  Future<void> onLoad() async {
    _board = _BoardRenderer(this)..priority = 0;
    await add(_board!);
    _syncRendered(animate: false);
    controller.addListener(_onControllerChanged);
  }

  @override
  void onRemove() {
    controller.removeListener(_onControllerChanged);
    super.onRemove();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _rebuildLayout();
  }

  void _rebuildLayout() {
    if (size.x <= 0 || size.y <= 0) return;
    _layout = BoardLayout(
      canvas: Rect.fromLTWH(0, 0, size.x, size.y),
      playerCount: state.playerCount,
      localSeat: localSeat,
    );
  }

  BoardLayout? get layout {
    if (_layout == null) _rebuildLayout();
    return _layout;
  }

  void _onControllerChanged() {
    if (_layout == null || _layout!.playerCount != state.playerCount) {
      _rebuildLayout();
    }
    _syncRendered(animate: !reduceMotion);
    if (state.isOver && _winProgress == 0) {
      _winProgress = reduceMotion ? 1 : 0.0001;
      final result = state.result;
      if (result is WinResult) {
        onFeedback?.call(
            meta.controls(result.seat) ? BoardEvent.win : BoardEvent.lose);
      } else if (result is DrawResult) {
        onFeedback?.call(BoardEvent.draw);
      }
    }
    if (!state.isOver) _winProgress = 0;
  }

  /// Brings the rendered piece map in line with the engine state, starting
  /// drop animations for anything new.
  void _syncRendered({required bool animate}) {
    final next = <int, int>{};
    for (var seat = 0; seat < state.playerCount; seat++) {
      for (final slot in setBits(state.occupancy[seat])) {
        next[slot] = seat;
      }
    }
    for (final slot in next.keys) {
      if (!_rendered.containsKey(slot)) {
        _placeProgress[slot] = animate ? 0.0 : 1.0;
        if (state.lastMoveSeat != null && !meta.controls(state.lastMoveSeat!)) {
          onFeedback?.call(BoardEvent.opponentPlace);
        }
      }
    }
    _rendered
      ..removeWhere((slot, _) => !next.containsKey(slot))
      ..addAll(next);
    _placeProgress.removeWhere((slot, _) => !next.containsKey(slot));
    if (_selectedSize != null &&
        state.remainingFor(state.turn, _selectedSize!) == 0) {
      _selectedSize = null;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _pulse = (_pulse + dt * 1.6) % (math.pi * 2);
    for (final slot in _placeProgress.keys.toList()) {
      final p = _placeProgress[slot]!;
      if (p < 1) _placeProgress[slot] = (p + dt * 3.6).clamp(0.0, 1.0);
    }
    if (_winProgress > 0 && _winProgress < 1) {
      _winProgress = (_winProgress + dt * 1.4).clamp(0.0, 1.0);
    }
  }

  // --------------------------------------------------------------- input

  @override
  void onTapDown(TapDownEvent event) {
    final l = layout;
    if (l == null) return;
    final p = event.localPosition.toOffset();

    final tray = l.trayStackAt(p);
    if (tray != null) {
      _handleTraySelect(tray.seat, tray.size);
      return;
    }

    final cell = l.cellAt(p);
    if (cell != null) _handleCellTap(cell);
  }

  void _handleTraySelect(int seat, PieceSize size) {
    if (state.isOver || !controller.isMyTurn) return;
    if (seat != state.turn) return;
    if (state.remainingFor(seat, size) == 0) {
      onFeedback?.call(BoardEvent.illegal);
      return;
    }
    _selectedSize = _selectedSize == size ? null : size;
    onFeedback?.call(BoardEvent.select);
  }

  void _handleCellTap(int cell) {
    if (state.isOver || !controller.isMyTurn) return;
    final size = _selectedSize;
    if (size == null) {
      // No size chosen yet: pick the smallest the player still holds whose
      // slot in this cell is free. Saves a tap in the common case.
      final auto = _autoSizeFor(cell);
      if (auto == null) {
        onFeedback?.call(BoardEvent.illegal);
        return;
      }
      _selectedSize = auto;
      onFeedback?.call(BoardEvent.select);
      return;
    }
    _tryPlace(Move(cell, size));
  }

  PieceSize? _autoSizeFor(int cell) {
    for (final size in PieceSize.values) {
      if (state.isLegal(Move(cell, size))) return size;
    }
    return null;
  }

  Future<void> _tryPlace(Move move) async {
    if (!state.isLegal(move)) {
      onFeedback?.call(BoardEvent.illegal);
      return;
    }
    _selectedSize = null;
    final outcome = await controller.submit(move);
    onFeedback?.call(outcome.ok ? BoardEvent.place : BoardEvent.illegal);
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    final l = layout;
    if (l == null || state.isOver || !controller.isMyTurn) return;
    final tray = l.trayStackAt(event.localPosition.toOffset());
    if (tray == null || tray.seat != state.turn) return;
    if (state.remainingFor(tray.seat, tray.size) == 0) return;
    _dragSize = tray.size;
    _selectedSize = tray.size;
    _dragPoint = event.localPosition.toOffset();
    onFeedback?.call(BoardEvent.select);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (_dragSize == null) return;
    final start = event.localStartPosition.toOffset();
    _dragPoint = (_dragPoint ?? start) + event.localDelta.toOffset();
    final l = layout;
    if (l != null) {
      final cell = l.cellAt(_dragPoint!);
      _hoverCell =
          (cell != null && state.isLegal(Move(cell, _dragSize!))) ? cell : null;
    }
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    final size = _dragSize;
    final cell = _hoverCell;
    _dragSize = null;
    _dragPoint = null;
    _hoverCell = null;
    if (size == null || cell == null) return;
    _tryPlace(Move(cell, size));
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    _dragSize = null;
    _dragPoint = null;
    _hoverCell = null;
  }

  void clearSelection() => _selectedSize = null;

  /// Highlights a suggested move for a few seconds.
  int? hintSlot;
  double hintTimer = 0;

  void showHint(Move move) {
    hintSlot = move.slot;
    hintTimer = 4;
    _selectedSize = move.size;
  }
}

/// Does the actual drawing. Split from the game class so the game holds state
/// and this holds paint logic.
class _BoardRenderer extends Component with HasGameReference<ShapesFlameGame> {
  _BoardRenderer(ShapesFlameGame g) : palette = g.palette;

  GamePalette palette;

  @override
  void update(double dt) {
    super.update(dt);
    if (game.hintTimer > 0) {
      game.hintTimer -= dt;
      if (game.hintTimer <= 0) game.hintSlot = null;
    }
  }

  @override
  void render(Canvas canvas) {
    final l = game.layout;
    if (l == null) return;
    palette = game.palette;

    _drawBoard(canvas, l);
    _drawSlots(canvas, l);
    _drawPieces(canvas, l);
    _drawWin(canvas, l);
    for (var seat = 0; seat < game.state.playerCount; seat++) {
      _drawTray(canvas, l, seat);
    }
    _drawGhost(canvas, l);
  }

  void _drawBoard(Canvas canvas, BoardLayout l) {
    final r = RRect.fromRectAndRadius(
      l.boardRect.inflate(l.cellExtent * 0.07),
      Radius.circular(l.cellExtent * 0.18),
    );
    canvas.drawRRect(
      r.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(r, Paint()..color = palette.boardSurface);
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = palette.boardEdge,
    );

    // Cell separators.
    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = palette.engrave;
    for (var i = 1; i < 3; i++) {
      final x = l.boardRect.left + i * l.cellExtent;
      final y = l.boardRect.top + i * l.cellExtent;
      canvas.drawLine(
          Offset(x, l.boardRect.top), Offset(x, l.boardRect.bottom), grid);
      canvas.drawLine(
          Offset(l.boardRect.left, y), Offset(l.boardRect.right, y), grid);
    }
  }

  /// Engraved empty slots, plus the legal-target pulse for the selected size.
  void _drawSlots(Canvas canvas, BoardLayout l) {
    final state = game.state;
    final selected = game.selectedSize;
    final pulseT = (math.sin(game._pulse) + 1) / 2;

    for (var cell = 0; cell < kCellCount; cell++) {
      final centre = l.cellCentre(cell);
      for (final size in PieceSize.values) {
        final slot = slotOf(cell, size.index);
        if (!state.isSlotEmpty(slot)) continue;
        PiecePainter.drawEmptySlot(canvas, centre, l.cellExtent, size, palette);
      }

      if (selected == null || state.isOver || !game.controller.isMyTurn) {
        continue;
      }
      final move = Move(cell, selected);
      if (!state.isLegal(move)) continue;

      final highlight = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = l.cellExtent * 0.05
        ..color = palette
            .seat(state.turn)
            .withValues(alpha: 0.35 + 0.35 * pulseT);
      final r = PiecePainter.radiusOf(selected, l.cellExtent);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: centre, width: r * 2.2, height: r * 2.2),
          Radius.circular(r * 0.3),
        ),
        highlight,
      );
    }

    // Hint marker.
    final hint = game.hintSlot;
    if (hint != null) {
      final centre = l.cellCentre(cellOfSlot(hint));
      canvas.drawCircle(
        centre,
        l.cellExtent * 0.48 * (0.9 + 0.1 * pulseT),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.amber.withValues(alpha: 0.85),
      );
    }
  }

  void _drawPieces(Canvas canvas, BoardLayout l) {
    final state = game.state;
    final pending = game.meta.pendingMove?.slot;

    // Large first so smaller pieces nest visually on top.
    for (final size in [PieceSize.large, PieceSize.medium, PieceSize.small]) {
      for (var cell = 0; cell < kCellCount; cell++) {
        final slot = slotOf(cell, size.index);
        final seat = game._rendered[slot];
        if (seat == null) continue;

        final t = game._placeProgress[slot] ?? 1.0;
        final eased = _easeOutBack(t);
        final centre = l.cellCentre(cell);

        canvas.save();
        canvas.translate(centre.dx, centre.dy);
        canvas.scale(0.55 + 0.45 * eased);
        canvas.translate(-centre.dx, -centre.dy);
        PiecePainter.drawPiece(
          canvas,
          centre,
          l.cellExtent,
          size,
          seat,
          palette,
          opacity: slot == pending ? 0.72 : (0.35 + 0.65 * t),
          colourblindMark: game.colourblindMarks,
          highlighted: state.lastMove?.slot == slot && !state.isOver,
        );
        canvas.restore();
      }
    }
  }

  void _drawWin(Canvas canvas, BoardLayout l) {
    final result = game.state.result;
    if (result is! WinResult || game._winProgress <= 0) return;
    final t = _easeInOutCubic(game._winProgress);
    final colour = palette.seat(result.seat);

    for (final pattern in result.patterns) {
      if (pattern.kind == WinKind.concentric) {
        final centre = l.cellCentre(pattern.cells.first);
        canvas.drawCircle(
          centre,
          l.cellExtent * 0.62 * t,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = colour.withValues(alpha: 0.9 * t),
        );
      } else {
        final a = l.cellCentre(pattern.cells.first);
        final b = l.cellCentre(pattern.cells.last);
        canvas.drawLine(
          a,
          Offset.lerp(a, b, t)!,
          Paint()
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round
            ..color = colour.withValues(alpha: 0.9),
        );
      }
    }
  }

  void _drawTray(Canvas canvas, BoardLayout l, int seat) {
    final rect = l.trayRects[seat];
    if (rect == null) return;
    final state = game.state;
    final info = game.meta.seats[seat];
    final isActive = !state.isOver && state.turn == seat;

    final rr = RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide * 0.22));
    canvas.drawRRect(rr, Paint()..color = palette.boardSurface);
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? 3 : 1.4
        ..color = isActive
            ? palette.seat(seat)
            : palette.boardEdge,
    );

    if (isActive) {
      final pulseT = (math.sin(game._pulse) + 1) / 2;
      canvas.drawRRect(
        rr.inflate(2 + 2 * pulseT),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = palette.seat(seat).withValues(alpha: 0.25 + 0.3 * pulseT),
      );
    }

    final stacks = l.trayStackRects(seat);
    for (var i = 0; i < stacks.length; i++) {
      final size = PieceSize.values[i];
      final left = state.remainingFor(seat, size);
      final cellExtent = stacks[i].shortestSide * 0.92;
      final centre = stacks[i].center;

      if (left == 0) {
        PiecePainter.drawEmptySlot(canvas, centre, cellExtent, size, palette);
        continue;
      }

      final selected = game.selectedSize == size && state.turn == seat;
      final lift = selected ? -stacks[i].shortestSide * 0.09 : 0.0;
      PiecePainter.drawPiece(
        canvas,
        centre.translate(0, lift),
        cellExtent,
        size,
        seat,
        palette,
        colourblindMark: game.colourblindMarks,
        highlighted: selected,
        opacity: (isActive || game.meta.controls(seat)) ? 1.0 : 0.78,
      );

      _drawCount(canvas, stacks[i], left, seat);
    }

    // Name plate under the local tray only — the HUD covers the others.
    if (l.edgeOfSeat(seat) == TrayEdge.bottom) {
      _drawLabel(
        canvas,
        Offset(rect.center.dx, rect.bottom + 12),
        info.name,
        palette.seat(seat),
      );
    }
  }

  void _drawCount(Canvas canvas, Rect stack, int count, int seat) {
    if (count >= 3) return; // full stack needs no badge
    final tp = TextPainter(
      text: TextSpan(
        text: '$count',
        style: TextStyle(
          fontSize: stack.shortestSide * 0.26,
          fontWeight: FontWeight.w700,
          color: palette.seatShade(seat),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final at = Offset(stack.right - tp.width - 2, stack.bottom - tp.height - 1);
    canvas.drawCircle(
      at + Offset(tp.width / 2, tp.height / 2),
      tp.width.clamp(8.0, 20.0),
      Paint()..color = palette.boardSurface.withValues(alpha: 0.9),
    );
    tp.paint(canvas, at);
  }

  void _drawLabel(Canvas canvas, Offset centre, String text, Color colour) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: colour,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, centre.translate(-tp.width / 2, 0));
  }

  void _drawGhost(Canvas canvas, BoardLayout l) {
    final p = game._dragPoint;
    final size = game._dragSize;
    if (p == null || size == null) return;

    final hover = game._hoverCell;
    if (hover != null) {
      PiecePainter.drawPiece(
        canvas,
        l.cellCentre(hover),
        l.cellExtent,
        size,
        game.state.turn,
        palette,
        ghost: true,
      );
    }
    PiecePainter.drawPiece(
      canvas,
      p,
      l.cellExtent,
      size,
      game.state.turn,
      palette,
      opacity: 0.85,
      colourblindMark: game.colourblindMarks,
    );
  }

  static double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    final x = t - 1;
    return 1 + c3 * x * x * x + c1 * x * x;
  }
}

double _easeInOutCubic(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
