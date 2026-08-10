import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/game_palette.dart';
import '../controller/game_controller.dart';
import '../render/piece_painter.dart';

/// Top bar: who is playing, whose turn it is, and the turn clock.
class GameHud extends StatelessWidget {
  const GameHud({
    super.key,
    required this.state,
    required this.meta,
    required this.palette,
    required this.onMenu,
  });

  final GameState state;
  final GameMeta meta;
  final GamePalette palette;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final turnSeat = state.turn;
    final thinking = meta.thinkingSeat;

    final label = state.isOver
        ? ''
        : thinking != null
            ? t.thinking
            : meta.controls(turnSeat)
                ? t.yourTurn
                : t.seatTurn(meta.seats[turnSeat].name);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: onMenu,
                icon: const Icon(Icons.close),
                tooltip: t.quitGame,
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    label,
                    key: ValueKey(label),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: state.isOver
                          ? null
                          : palette.seat(turnSeat),
                    ),
                  ),
                ),
              ),
              if (meta.turnDeadline != null)
                _TurnClock(deadline: meta.turnDeadline!)
              else
                const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 54,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var seat = 0; seat < state.playerCount; seat++)
                  Flexible(
                    child: _SeatChip(
                      info: meta.seats[seat],
                      palette: palette,
                      remaining: state.totalRemaining(seat),
                      active: !state.isOver && state.turn == seat,
                      thinking: thinking == seat,
                      isWinner: state.result?.winnerSeat == seat,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SeatChip extends StatelessWidget {
  const _SeatChip({
    required this.info,
    required this.palette,
    required this.remaining,
    required this.active,
    required this.thinking,
    required this.isWinner,
  });

  final SeatInfo info;
  final GamePalette palette;
  final int remaining;
  final bool active;
  final bool thinking;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final colour = palette.seat(info.seat);
    return Semantics(
      label: '${info.name}, $remaining pieces left'
          '${active ? ', to move' : ''}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? colour.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? colour : Colors.transparent,
            width: 1.6,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                PieceIcon(
                  size: PieceSize.medium,
                  seat: info.seat,
                  palette: palette,
                  extent: 22,
                  opacity: info.connected ? 1 : 0.4,
                ),
                if (thinking)
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colour,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          info.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (isWinner) const Text(' 🏆', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                  Text(
                    '$remaining',
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            if (!info.connected)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.cloud_off, size: 13),
              ),
          ],
        ),
      ),
    );
  }
}

/// Counts down to a server-set deadline.
///
/// The deadline itself comes from `turnStartedAt`, a server timestamp, so a
/// wrong device clock cannot bring a forfeit forward: the security rules check
/// the same deadline against `request.time` before accepting the claim.
class _TurnClock extends StatefulWidget {
  const _TurnClock({required this.deadline});
  final DateTime deadline;

  @override
  State<_TurnClock> createState() => _TurnClockState();
}

class _TurnClockState extends State<_TurnClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.deadline.difference(DateTime.now());
    final seconds = left.inSeconds.clamp(0, 999);
    final urgent = seconds <= 5;
    return SizedBox(
      width: 48,
      child: Text(
        '$seconds',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: urgent ? Theme.of(context).colorScheme.error : null,
        ),
      ),
    );
  }
}
