import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A one-shot confetti burst for wins.
///
/// Deliberately simple physics — launch impulse, gravity, drag, tumble — on a
/// single painter. The alternative (a package) drags in a dependency for
/// eighty lines of maths, and this way the colours come straight from the
/// winner's seat palette.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    super.key,
    required this.colors,
    this.count = 90,
    this.duration = const Duration(milliseconds: 2600),
    this.origin = const Alignment(0, -0.15),
  });

  final List<Color> colors;
  final int count;
  final Duration duration;
  final Alignment origin;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();

  late final List<_Flake> _flakes;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    _flakes = List.generate(widget.count, (i) {
      // Bias upward and outward so it reads as a burst, not a fountain.
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * math.pi * 1.15;
      final speed = 0.55 + rng.nextDouble() * 0.85;
      return _Flake(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed,
        color: widget.colors[i % widget.colors.length],
        size: 6 + rng.nextDouble() * 8,
        spin: (rng.nextDouble() - 0.5) * 14,
        wobble: rng.nextDouble() * math.pi * 2,
        square: rng.nextBool(),
        delay: rng.nextDouble() * 0.12,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              size: Size.infinite,
              painter: _ConfettiPainter(
                flakes: _flakes,
                t: _controller.value,
                origin: widget.origin,
              ),
            ),
          ),
        ),
      );
}

class _Flake {
  _Flake({
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
    required this.spin,
    required this.wobble,
    required this.square,
    required this.delay,
  });

  final double vx;
  final double vy;
  final Color color;
  final double size;
  final double spin;
  final double wobble;
  final bool square;
  final double delay;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({
    required this.flakes,
    required this.t,
    required this.origin,
  });

  final List<_Flake> flakes;
  final double t;
  final Alignment origin;

  static const _gravity = 1.55;
  static const _drag = 0.42;

  @override
  void paint(Canvas canvas, Size size) {
    final start = origin.alongSize(size);
    final reach = size.height;

    for (final f in flakes) {
      final local = ((t - f.delay) / (1 - f.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;

      // Horizontal velocity decays; vertical accelerates under gravity.
      final x = start.dx +
          f.vx * reach * local * (1 - _drag * local) +
          math.sin(local * 8 + f.wobble) * 14;
      final y = start.dy +
          (f.vy * local + _gravity * local * local * 0.5) * reach;

      // Fade out over the last third.
      final opacity = local < 0.7 ? 1.0 : (1 - (local - 0.7) / 0.3);
      if (opacity <= 0) continue;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(f.spin * local);
      // Tumble: squash the width so the flake reads as flipping.
      final squash = math.cos(local * 12 + f.wobble).abs().clamp(0.25, 1.0);

      final paint = Paint()..color = f.color.withValues(alpha: opacity);
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: f.size * squash,
        height: f.size * 1.4,
      );
      if (f.square) {
        canvas.drawRect(rect, paint);
      } else {
        canvas.drawOval(rect, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
