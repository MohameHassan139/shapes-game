import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/settings.dart';
import '../../data/auth_repository.dart';
import '../../data/game_repository.dart';
import '../../data/models.dart';
import '../../data/presence_repository.dart';
import '../game/controller/game_controller.dart';
import '../game/render/piece_painter.dart';
import '../setup/game_launch.dart';

/// The lobby for a private room. Joins on open, then waits for the seats to
/// fill (or for the host to add bots) and hands off to the game screen.
class RoomScreen extends ConsumerStatefulWidget {
  const RoomScreen({super.key, required this.code});

  /// Either a 6-character room code or a raw game id (resume path).
  final String code;

  @override
  ConsumerState<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends ConsumerState<RoomScreen> {
  String? _gameId;
  String? _error;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _join());
  }

  Future<void> _join() async {
    final repo = ref.read(gameRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    if (repo == null || auth == null) {
      setState(() => _error = 'offline');
      return;
    }
    try {
      await auth.ensureSignedIn();
      final profile = ref.read(myProfileProvider).valueOrNull;
      // A 6-char token is a room code; anything else is a game id we already
      // have a seat in (the resume path).
      final id = widget.code.length == 6 && !widget.code.contains('-')
          ? await repo.joinRoom(
              widget.code,
              name: profile?.displayName ?? 'Player',
              avatarId: profile?.avatarId ?? 'default',
            )
          : widget.code;
      if (!mounted) return;
      setState(() => _gameId = id);
      await ref.read(presenceRepositoryProvider)?.enterGame(id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is GameJoinException ? e.code : 'generic');
    }
  }

  @override
  void dispose() {
    ref.read(presenceRepositoryProvider)?.leaveGame();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final repo = ref.watch(gameRepositoryProvider);
    final palette = ref.watch(paletteProvider);

    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(t.privateRoom)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 44),
                const SizedBox(height: 14),
                Text(
                  switch (_error) {
                    'invalid-code' => t.invalidRoomCode,
                    'room-full' => t.roomFull,
                    'already-started' => t.gameEnded,
                    _ => t.errorGeneric,
                  },
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => context.pop(),
                  child: Text(t.back),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_gameId == null || repo == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t.privateRoom)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return StreamBuilder<OnlineGame?>(
      stream: repo.watchGame(_gameId!),
      builder: (context, snap) {
        final game = snap.data;
        if (game == null) {
          return Scaffold(
            appBar: AppBar(title: Text(t.privateRoom)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final uid = ref.read(authRepositoryProvider)?.uid;
        final mySeat = game.seatOf(uid ?? '');

        if (game.isActive && !_navigated && mySeat != null) {
          _navigated = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            context.pushReplacement(
              Routes.game,
              extra: GameLaunch(
                mode: LaunchMode.online,
                config: game.state.config,
                onlineGameId: game.id,
                localSeat: mySeat,
                seats: [
                  for (final s in game.seats)
                    SeatInfo(
                      seat: s.seat,
                      name: s.name,
                      uid: s.uid,
                      avatarId: s.avatarId,
                      isBot: s.isBot,
                      botLevel: s.botLevel,
                      connected: s.connected,
                    ),
                ],
              ),
            );
          });
        }

        final isHost = game.hostUid == uid;
        final code = widget.code.length == 6 ? widget.code : null;

        return Scaffold(
          appBar: AppBar(title: Text(t.privateRoom)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              if (code != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(t.roomCode,
                            style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            )),
                        const SizedBox(height: 8),
                        SelectableText(
                          code,
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(t.shareRoomCode, textAlign: TextAlign.center),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(
                                    ClipboardData(text: code));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(t.done)),
                                );
                              },
                              icon: const Icon(Icons.copy, size: 18),
                              label: Text(t.roomCode),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              onPressed: () => Share.share(
                                '${t.appTitle}: https://shapesgame.app/j/$code',
                              ),
                              icon: const Icon(Icons.share, size: 18),
                              label: Text(t.share),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
              Text(
                '${t.players} ${game.seats.length}/${game.state.playerCount}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (var seat = 0; seat < game.state.playerCount; seat++)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: PieceIcon(
                      size: PieceSize.medium,
                      seat: seat,
                      palette: palette,
                      extent: 30,
                      opacity: seat < game.seats.length ? 1 : 0.3,
                    ),
                    title: Text(
                      seat < game.seats.length
                          ? game.seats[seat].name
                          : t.waitingForPlayers,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: seat < game.seats.length
                            ? null
                            : Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.5),
                      ),
                    ),
                    trailing: seat < game.seats.length
                        ? (game.seats[seat].isBot
                            ? const Icon(Icons.smart_toy_outlined, size: 20)
                            : const Icon(Icons.check_circle, size: 20))
                        : const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                  ),
                ),
              const SizedBox(height: 20),
              if (isHost && game.isWaiting)
                FilledButton.icon(
                  onPressed: () => repo.startWithBots(game.id, Difficulty.hard),
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: Text(t.startWithBots),
                ),
            ],
          ),
        );
      },
    );
  }
}
