import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/app_decor.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/game_palette.dart';
import '../../core/settings.dart';
import '../common/game_backdrop.dart';
import '../common/juicy_button.dart';
import '../game/render/piece_painter.dart';
import '../setup/game_launch.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final settings = ref.watch(settingsProvider);
    final palette = settings.palette;

    return Scaffold(
      body: GameBackdrop(
        palette: palette,
        animate: !settings.reduceMotion,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          JuicyIconButton(
                            icon: Icons.person_outline,
                            tooltip: t.profile,
                            onPressed: () => context.push(Routes.profile),
                          ),
                          const Spacer(),
                          JuicyIconButton(
                            icon: Icons.volume_up_outlined,
                            tooltip: t.sound,
                            color: settings.sound
                                ? null
                                : Theme.of(context).colorScheme.errorContainer,
                            onPressed: () => ref
                                .read(settingsProvider.notifier)
                                .setSound(!settings.sound),
                          ),
                          const SizedBox(width: 10),
                          JuicyIconButton(
                            icon: Icons.settings_outlined,
                            tooltip: t.settings,
                            onPressed: () => context.push(Routes.settings),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),
                      _Hero(palette: palette, animate: !settings.reduceMotion),
                      const SizedBox(height: 26),

                      if (!settings.tutorialDone) ...[
                        JuicyButton(
                          label: t.tutorial,
                          icon: Icons.school_rounded,
                          color: AppTheme.brandAccent,
                          onPressed: () => context.push(Routes.tutorial),
                        ),
                        const SizedBox(height: 14),
                      ],

                      JuicyButton(
                        label: t.vsComputer,
                        icon: Icons.smart_toy_rounded,
                        color: palette.seat(1),
                        height: 66,
                        fontSize: 20,
                        onPressed: () => context.push(
                          Routes.setup,
                          extra: LaunchMode.vsComputer,
                        ),
                        badge: _Badge(
                          text: _difficultyName(t, settings.lastDifficulty),
                        ),
                      ),
                      const SizedBox(height: 14),
                      JuicyButton(
                        label: t.passAndPlay,
                        icon: Icons.groups_rounded,
                        color: palette.seat(2),
                        height: 66,
                        fontSize: 20,
                        onPressed: () => context.push(
                          Routes.setup,
                          extra: LaunchMode.passAndPlay,
                        ),
                        badge: const _Badge(text: '2-4'),
                      ),
                      const SizedBox(height: 14),
                      JuicyButton(
                        label: t.playOnline,
                        icon: Icons.public_rounded,
                        color: palette.seat(0),
                        height: 66,
                        fontSize: 20,
                        onPressed: () => context.push(Routes.online),
                      ),

                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniTile(
                              icon: Icons.group_outlined,
                              label: t.friends,
                              palette: palette,
                              onTap: () => context.push(Routes.friends),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _MiniTile(
                              icon: Icons.chat_bubble_outline_rounded,
                              label: t.chats,
                              palette: palette,
                              onTap: () => context.push(Routes.chats),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _MiniTile(
                              icon: Icons.help_outline_rounded,
                              label: t.tutorial,
                              palette: palette,
                              onTap: () => context.push(Routes.tutorial),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _difficultyName(L10n t, Difficulty d) => switch (d) {
        Difficulty.easy => t.difficultyEasy,
        Difficulty.medium => t.difficultyMedium,
        Difficulty.hard => t.difficultyHard,
        Difficulty.veryHard => t.difficultyVeryHard,
        Difficulty.master => t.difficultyMaster,
      };
}

/// Title plus a live miniature board that plays the three win conditions on a
/// loop — it teaches the game before the player has read a word.
class _Hero extends StatefulWidget {
  const _Hero({required this.palette, required this.animate});

  final GamePalette palette;
  final bool animate;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return Column(
      children: [
        SizedBox(
          height: 132,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              size: const Size(double.infinity, 132),
              painter: _HeroBoardPainter(
                palette: widget.palette,
                t: _controller.value,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        ShaderMask(
          shaderCallback: (rect) => LinearGradient(
            colors: [
              widget.palette.seat(0),
              widget.palette.seat(1),
              widget.palette.seat(2),
            ],
          ).createShader(rect),
          child: Text(
            t.appTitle,
            textAlign: TextAlign.center,
            style: AppDecor.title(context, size: 38).copyWith(
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          t.tagline,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}

/// Cycles through the three ways to win on a 3-cell strip.
class _HeroBoardPainter extends CustomPainter {
  _HeroBoardPainter({required this.palette, required this.t});

  final GamePalette palette;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const cells = 3;
    final extent = math.min(size.height * 0.92, size.width / (cells + 0.6));
    final totalWidth = extent * cells;
    final left = (size.width - totalWidth) / 2;
    final cy = size.height / 2;

    // Which win condition is on show, and how far through its reveal.
    final phase = (t * 3) % 3;
    final stage = phase.floor();
    final local = phase - stage;

    for (var i = 0; i < cells; i++) {
      final centre = Offset(left + (i + 0.5) * extent, cy);

      // Tray well behind each cell.
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: centre,
          width: extent * 0.92,
          height: extent * 0.92,
        ),
        Radius.circular(extent * 0.2),
      );
      canvas
        ..drawRRect(rect, Paint()..color = palette.boardSurface)
        ..drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = palette.boardEdge,
        );

      for (final size3 in PieceSize.values) {
        PiecePainter.drawEmptySlot(canvas, centre, extent, size3, palette);
      }

      // Pieces appear one cell at a time, then the set fades out.
      final appear = ((local * 4) - i).clamp(0.0, 1.0);
      if (appear <= 0) continue;
      final fade = local > 0.85 ? 1 - (local - 0.85) / 0.15 : 1.0;

      final (pieceSize, seat) = switch (stage) {
        // Same size in a line.
        0 => (PieceSize.medium, 0),
        // Ascending order.
        1 => (PieceSize.values[i], 1),
        // Concentric — all three in the middle cell only.
        _ => (PieceSize.values[i], 2),
      };

      final target = stage == 2 ? Offset(left + 1.5 * extent, cy) : centre;

      canvas.save();
      canvas.translate(target.dx, target.dy);
      canvas.scale(0.6 + 0.4 * Curves.easeOutBack.transform(appear));
      canvas.translate(-target.dx, -target.dy);
      PiecePainter.drawPiece(
        canvas,
        target,
        extent,
        pieceSize,
        seat,
        palette,
        opacity: appear * fade,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_HeroBoardPainter old) =>
      old.t != t || old.palette != palette;
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );
}

class _MiniTile extends StatelessWidget {
  const _MiniTile({
    required this.icon,
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final GamePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDecor.radiusM),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: AppDecor.card(palette),
          child: Column(
            children: [
              Icon(icon, size: 24),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
}
