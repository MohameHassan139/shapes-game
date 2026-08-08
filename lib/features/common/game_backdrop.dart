import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/theme/app_decor.dart';
import '../../app/theme/game_palette.dart';
import '../game/render/piece_painter.dart';

/// The living background used behind every screen.
///
/// A gradient wash plus a handful of the game's own pieces drifting behind the
/// content at low opacity. It ties the whole app to the board rather than
/// decorating it with generic shapes, and it costs one repaint per frame on a
/// single custom painter.
class GameBackdrop extends StatefulWidget {
  const GameBackdrop({
    super.key,
    required this.palette,
    required this.child,
    this.animate = true,
    this.density = 9,
  });

  final GamePalette palette;
  final Widget child;
  final bool animate;
  final int density;

  @override
  State<GameBackdrop> createState() => _GameBackdropState();
}

class _GameBackdropState extends State<GameBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  late final List<_Drifter> _drifters;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(7);
    _drifters = List.generate(widget.density, (i) {
      return _Drifter(
        seat: rng.nextInt(4),
        size: PieceSize.values[rng.nextInt(3)],
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        scale: 0.5 + rng.nextDouble() * 1.1,
        speed: 0.25 + rng.nextDouble() * 0.7,
        phase: rng.nextDouble() * math.pi * 2,
        spin: (rng.nextDouble() - 0.5) * 0.5,
      );
    });
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(GameBackdrop old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppDecor.background(widget.palette)),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _DrifterPainter(
                    drifters: _drifters,
                    t: _controller.value,
                    palette: widget.palette,
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _Drifter {
  _Drifter({
    required this.seat,
    required this.size,
    required this.x,
    required this.y,
    required this.scale,
    required this.speed,
    required this.phase,
    required this.spin,
  });

  final int seat;
  final PieceSize size;
  final double x;
  final double y;
  final double scale;
  final double speed;
  final double phase;
  final double spin;
}

class _DrifterPainter extends CustomPainter {
  _DrifterPainter({
    required this.drifters,
    required this.t,
    required this.palette,
  });

  final List<_Drifter> drifters;
  final double t;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final extent = size.shortestSide * 0.22;
    for (final d in drifters) {
      // Slow vertical drift with a gentle horizontal sway.
      final progress = (d.y + t * d.speed) % 1.2 - 0.1;
      final sway = math.sin(t * math.pi * 2 * d.speed + d.phase) * 0.05;
      final centre = Offset(
        (d.x + sway) * size.width,
        progress * size.height,
      );

      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(t * math.pi * 2 * d.spin + d.phase);
      canvas.translate(-centre.dx, -centre.dy);

      PiecePainter.drawPiece(
        canvas,
        centre,
        extent * d.scale,
        d.size,
        d.seat,
        palette,
        opacity: palette.isDark ? 0.10 : 0.13,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DrifterPainter old) =>
      old.t != t || old.palette != palette;
}
