import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../../app/theme/game_palette.dart';

/// Draws board pieces procedurally.
///
/// No sprites: the three sizes are three silhouettes (square frame / ring /
/// triangle), drawn at any resolution, recoloured by theme for free. Size and
/// shape encode the same information, so the board stays readable without
/// relying on fine size discrimination or on colour.
abstract final class PiecePainter {
  /// Radius of each size as a fraction of the cell's half-extent.
  static const Map<PieceSize, double> radiusFactor = {
    PieceSize.large: 0.92,
    PieceSize.medium: 0.60,
    PieceSize.small: 0.30,
  };

  /// Stroke width as a fraction of the cell extent.
  static const double strokeFactor = 0.085;

  static double radiusOf(PieceSize size, double cellExtent) =>
      cellExtent * 0.5 * radiusFactor[size]!;

  /// Draws the engraved empty-slot outline, matching the moulded board.
  static void drawEmptySlot(
    Canvas canvas,
    Offset centre,
    double cellExtent,
    PieceSize size,
    GamePalette palette,
  ) {
    final r = radiusOf(size, cellExtent);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cellExtent * strokeFactor * 0.5
      ..color = palette.engrave;
    _tracePath(canvas, centre, r, size, paint, filled: false);
  }

  /// Draws a placed piece.
  ///
  /// [progress] drives the placement animation (0 = just released, 1 =
  /// settled). [ghost] renders the drag preview and the "pending" state of an
  /// optimistically applied online move.
  static void drawPiece(
    Canvas canvas,
    Offset centre,
    double cellExtent,
    PieceSize size,
    int seat,
    GamePalette palette, {
    double opacity = 1.0,
    bool ghost = false,
    bool highlighted = false,
    bool colourblindMark = false,
  }) {
    final r = radiusOf(size, cellExtent);
    final base = palette.seat(seat);
    final shade = palette.seatShade(seat);
    final stroke = cellExtent * strokeFactor;

    if (ghost) {
      final p = Paint()
        ..style = size == PieceSize.small ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = base.withValues(alpha: 0.38 * opacity);
      _tracePath(canvas, centre, r, size, p, filled: size == PieceSize.small);
      return;
    }

    // Soft drop shadow so stacked concentric pieces stay separable.
    final shadow = Paint()
      ..style = size == PieceSize.small ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = Colors.black.withValues(alpha: 0.16 * opacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    _tracePath(canvas, centre.translate(0, cellExtent * 0.022), r, size, shadow,
        filled: size == PieceSize.small);

    final body = Paint()
      ..style = size == PieceSize.small ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [base, shade],
      ).createShader(Rect.fromCircle(center: centre, radius: r));
    if (opacity < 1) {
      body
        ..shader = null
        ..color = Color.lerp(base, shade, 0.3)!.withValues(alpha: opacity);
    }
    _tracePath(canvas, centre, r, size, body, filled: size == PieceSize.small);

    // Top-left specular edge — sells the moulded-plastic look.
    if (size != PieceSize.small) {
      final gloss = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.28
        ..strokeCap = StrokeCap.round
        ..color = palette.pieceHighlight.withValues(alpha: 0.42 * opacity);
      _traceGloss(canvas, centre, r - stroke * 0.32, size, gloss);
    }

    if (highlighted) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.55
        ..color = Colors.white.withValues(alpha: 0.95);
      _tracePath(canvas, centre, r + stroke * 0.75, size, ring, filled: false);
    }

    if (colourblindMark) {
      _drawMark(canvas, centre, cellExtent, size, seat, opacity);
    }
  }

  /// A small glyph per seat, for players who cannot rely on hue.
  static void _drawMark(
    Canvas canvas,
    Offset centre,
    double cellExtent,
    PieceSize size,
    int seat,
    double opacity,
  ) {
    const glyphs = ['●', '▲', '■', '◆'];
    final fontSize = cellExtent * (size == PieceSize.small ? 0.11 : 0.13);
    final tp = TextPainter(
      text: TextSpan(
        text: glyphs[seat % 4],
        style: TextStyle(
          fontSize: fontSize,
          color: Colors.white.withValues(alpha: 0.92 * opacity),
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    // Park the mark on the stroke itself for outlined pieces so it never
    // collides with a piece nested inside.
    final dy = switch (size) {
      PieceSize.small => 0.0,
      PieceSize.medium => -radiusOf(size, cellExtent),
      PieceSize.large => -radiusOf(size, cellExtent),
    };
    tp.paint(canvas, centre.translate(-tp.width / 2, dy - tp.height / 2));
  }

  static void _tracePath(
    Canvas canvas,
    Offset c,
    double r,
    PieceSize size,
    Paint paint, {
    required bool filled,
  }) {
    switch (size) {
      case PieceSize.large:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: r * 2, height: r * 2),
            Radius.circular(r * 0.26),
          ),
          paint,
        );
      case PieceSize.medium:
        canvas.drawCircle(c, r, paint);
      case PieceSize.small:
        canvas.drawPath(_trianglePath(c, r), paint);
    }
  }

  static void _traceGloss(
    Canvas canvas,
    Offset c,
    double r,
    PieceSize size,
    Paint paint,
  ) {
    switch (size) {
      case PieceSize.large:
        final rect = Rect.fromCenter(center: c, width: r * 2, height: r * 2);
        final path = Path()
          ..moveTo(rect.left + r * 0.3, rect.top)
          ..lineTo(rect.right - r * 0.3, rect.top);
        canvas.drawPath(path, paint);
      case PieceSize.medium:
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r),
          math.pi * 1.15,
          math.pi * 0.55,
          false,
          paint,
        );
      case PieceSize.small:
        break;
    }
  }

  static Path _trianglePath(Offset c, double r) {
    final path = Path();
    for (var i = 0; i < 3; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 3;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }
}

/// Renders a single piece as a widget — used in trays, legends, the tutorial
/// and the result sheet.
class PieceIcon extends StatelessWidget {
  const PieceIcon({
    super.key,
    required this.size,
    required this.seat,
    required this.palette,
    this.extent = 40,
    this.opacity = 1.0,
    this.colourblindMark = false,
  });

  final PieceSize size;
  final int seat;
  final GamePalette palette;
  final double extent;
  final double opacity;
  final bool colourblindMark;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: extent,
        height: extent,
        child: CustomPaint(
          painter: _PieceIconPainter(
            size: size,
            seat: seat,
            palette: palette,
            opacity: opacity,
            colourblindMark: colourblindMark,
          ),
        ),
      );
}

class _PieceIconPainter extends CustomPainter {
  _PieceIconPainter({
    required this.size,
    required this.seat,
    required this.palette,
    required this.opacity,
    required this.colourblindMark,
  });

  final PieceSize size;
  final int seat;
  final GamePalette palette;
  final double opacity;
  final bool colourblindMark;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    PiecePainter.drawPiece(
      canvas,
      canvasSize.center(Offset.zero),
      canvasSize.shortestSide,
      size,
      seat,
      palette,
      opacity: opacity,
      colourblindMark: colourblindMark,
    );
  }

  @override
  bool shouldRepaint(_PieceIconPainter old) =>
      old.size != size ||
      old.seat != seat ||
      old.palette != palette ||
      old.opacity != opacity ||
      old.colourblindMark != colourblindMark;
}
