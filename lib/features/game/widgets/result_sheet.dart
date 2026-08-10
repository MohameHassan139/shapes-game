import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/app_decor.dart';
import '../../../app/theme/game_palette.dart';
import '../../../core/settings.dart';
import '../../common/confetti.dart';
import '../../common/juicy_button.dart';
import '../controller/game_controller.dart';
import '../render/piece_painter.dart';

class ResultSheet extends ConsumerStatefulWidget {
  const ResultSheet({
    super.key,
    required this.state,
    required this.meta,
    required this.supportsRematch,
    required this.onRematch,
    required this.onHome,
    this.rematchNeedsAgreement = false,
  });

  final GameState state;
  final GameMeta meta;
  final bool supportsRematch;
  final VoidCallback onRematch;
  final VoidCallback onHome;

  /// Online, "play again" only casts a vote — the game restarts when everyone
  /// has agreed, so the sheet has to stay up and say what it is waiting for.
  final bool rematchNeedsAgreement;

  @override
  ConsumerState<ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends ConsumerState<ResultSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  )..forward();

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  /// Set once this player has voted. Local to the sheet: the screen navigates
  /// away as soon as the rematch exists, so nothing needs to unset it.
  bool _voted = false;

  bool get _waitingForOthers => widget.rematchNeedsAgreement && _voted;

  void _rematch() {
    if (widget.rematchNeedsAgreement) setState(() => _voted = true);
    widget.onRematch();
  }

  bool get _localWon {
    final winner = widget.state.result?.winnerSeat;
    return winner != null && widget.meta.controls(winner);
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final reduceMotion = ref.watch(settingsProvider).reduceMotion;
    final result = widget.state.result;
    final winner = result?.winnerSeat;

    final headline = switch (result) {
      WinResult() when _localWon => t.youWin,
      WinResult(:final seat) => widget.meta.controlledSeats.isEmpty
          ? t.seatWins(widget.meta.seats[seat].name)
          : t.youLose,
      DrawResult() => t.itsADraw,
      ForfeitResult(:final seat) => widget.meta.controls(seat)
          ? t.youLose
          : (_localWon ? t.youWin : t.gameEnded),
      _ => t.gameEnded,
    };

    final subtitle = switch (result) {
      WinResult(isMultiPattern: true) => t.doubleWin,
      WinResult(:final kind) => switch (kind) {
          WinKind.sameSize => t.winSameSize,
          WinKind.ordered => t.winOrdered,
          WinKind.concentric => t.winConcentric,
        },
      _ => null,
    };

    final standings = Rules.standings(widget.state);
    final accent = winner == null
        ? Theme.of(context).colorScheme.primary
        : palette.seat(winner);

    return Stack(
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: AppDecor.background(palette),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppDecor.radiusXL),
            ),
          ),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 14,
            bottom: MediaQuery.of(context).viewPadding.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 5,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 18),

              _PopIn(
                animation: _entry,
                begin: 0.0,
                child: _Crest(
                  won: _localWon,
                  draw: result is DrawResult,
                  accent: accent,
                ),
              ),
              const SizedBox(height: 12),

              _PopIn(
                animation: _entry,
                begin: 0.15,
                child: ShaderMask(
                  shaderCallback: (rect) => LinearGradient(
                    colors: [
                      Color.lerp(accent, Colors.white, 0.35)!,
                      accent,
                    ],
                  ).createShader(rect),
                  child: Text(
                    headline,
                    textAlign: TextAlign.center,
                    style: AppDecor.title(context, size: 34)
                        .copyWith(color: Colors.white),
                  ),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                _PopIn(
                  animation: _entry,
                  begin: 0.25,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: accent.withValues(alpha: 0.35), width: 1.5),
                    ),
                    child: Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 20),
              for (var i = 0; i < standings.length; i++)
                _PopIn(
                  animation: _entry,
                  begin: 0.3 + i * 0.09,
                  child: _StandingRow(
                    place: i + 1,
                    info: widget.meta.seats[standings[i]],
                    palette: palette,
                    isWinner: standings[i] == winner,
                  ),
                ),

              const SizedBox(height: 22),
              if (_waitingForOthers) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      t.waitingForRematch,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  if (widget.supportsRematch) ...[
                    Expanded(
                      child: JuicyButton(
                        label: _waitingForOthers ? t.waitingForRematch : t.playAgain,
                        icon: Icons.replay_rounded,
                        color: accent,
                        enabled: !_waitingForOthers,
                        onPressed: _waitingForOthers ? null : _rematch,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: JuicyButton(
                      label: t.home,
                      icon: Icons.home_rounded,
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      foreground: Theme.of(context).colorScheme.onSurface,
                      onPressed: widget.onHome,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Only celebrate when the local player actually won — confetti for a
        // loss is mockery.
        if (_localWon && !reduceMotion)
          Positioned.fill(
            child: ConfettiBurst(
              colors: [
                palette.seat(winner!),
                Color.lerp(palette.seat(winner), Colors.white, 0.4)!,
                palette.seatShade(winner),
                Colors.amber,
              ],
            ),
          ),
      ],
    );
  }
}

/// Staggered scale + fade entry.
class _PopIn extends StatelessWidget {
  const _PopIn({
    required this.animation,
    required this.begin,
    required this.child,
  });

  final Animation<double> animation;
  final double begin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(begin.clamp(0, 0.9), 1, curve: Curves.easeOutBack),
    );
    return AnimatedBuilder(
      animation: curved,
      builder: (context, c) => Opacity(
        opacity: curved.value.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.85 + 0.15 * curved.value, child: c),
      ),
      child: child,
    );
  }
}

class _Crest extends StatelessWidget {
  const _Crest({required this.won, required this.draw, required this.accent});

  final bool won;
  final bool draw;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
        width: 82,
        height: 82,
        decoration: BoxDecoration(
          gradient: AppDecor.button(accent),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.45),
              blurRadius: 26,
              offset: const Offset(0, 8),
            ),
          ],
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.35),
            width: 2,
          ),
        ),
        child: Icon(
          won
              ? Icons.emoji_events_rounded
              : draw
                  ? Icons.handshake_rounded
                  : Icons.flag_rounded,
          size: 42,
          color: Colors.white,
        ),
      );
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({
    required this.place,
    required this.info,
    required this.palette,
    required this.isWinner,
  });

  final int place;
  final SeatInfo info;
  final GamePalette palette;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final colour = palette.seat(info.seat);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: isWinner
            ? LinearGradient(
                colors: [
                  colour.withValues(alpha: 0.20),
                  colour.withValues(alpha: 0.06),
                ],
              )
            : null,
        color: isWinner ? null : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(AppDecor.radiusS),
        border: Border.all(
          color: isWinner ? colour.withValues(alpha: 0.5) : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$place',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: isWinner ? 1 : 0.45),
              ),
            ),
          ),
          PieceIcon(
            size: PieceSize.medium,
            seat: info.seat,
            palette: palette,
            extent: 28,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              info.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: isWinner ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          if (info.isBot && info.botLevel != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                info.botLevel!.name,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
          if (isWinner)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.emoji_events_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}
