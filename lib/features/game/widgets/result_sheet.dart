import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../core/settings.dart';
import '../controller/game_controller.dart';
import '../render/piece_painter.dart';

class ResultSheet extends ConsumerWidget {
  const ResultSheet({
    super.key,
    required this.state,
    required this.meta,
    required this.supportsRematch,
    required this.onRematch,
    required this.onHome,
  });

  final GameState state;
  final GameMeta meta;
  final bool supportsRematch;
  final VoidCallback onRematch;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final result = state.result;
    final winner = result?.winnerSeat;

    final headline = switch (result) {
      WinResult() when winner != null && meta.controls(winner) => t.youWin,
      WinResult(:final seat) =>
        meta.controlledSeats.isEmpty ? t.seatWins(meta.seats[seat].name) : t.youLose,
      DrawResult() => t.itsADraw,
      ForfeitResult(:final seat) => meta.controls(seat)
          ? t.youLose
          : (winner != null && meta.controls(winner) ? t.youWin : t.gameEnded),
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

    final standings = Rules.standings(state);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 22,
        bottom: MediaQuery.of(context).viewPadding.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            headline,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: winner == null ? null : palette.seat(winner),
              ),
            ),
          ],
          const SizedBox(height: 20),
          for (var i = 0; i < standings.length; i++)
            _StandingRow(
              place: i + 1,
              info: meta.seats[standings[i]],
              palette: palette,
              isWinner: standings[i] == winner,
            ),
          const SizedBox(height: 24),
          Row(
            children: [
              if (supportsRematch) ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onRematch,
                    icon: const Icon(Icons.replay),
                    label: Text(t.rematch),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text(t.home),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
  final dynamic palette;
  final bool isWinner;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Text(
                '$place.',
                style: TextStyle(
                  fontWeight: isWinner ? FontWeight.w800 : FontWeight.w500,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: isWinner ? 1 : 0.55),
                ),
              ),
            ),
            PieceIcon(
              size: PieceSize.medium,
              seat: info.seat,
              palette: palette,
              extent: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                info.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isWinner ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (info.isBot && info.botLevel != null)
              Text(
                info.botLevel!.name,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.5),
                ),
              ),
            if (isWinner) const Text('  🏆'),
          ],
        ),
      );
}
