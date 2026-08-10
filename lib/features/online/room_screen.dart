import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/app_decor.dart';
import '../../core/settings.dart';
import '../../data/auth_repository.dart';
import '../../data/game_repository.dart';
import '../../data/models.dart';
import '../../data/presence_repository.dart';
import '../common/game_backdrop.dart';
import '../common/juicy_button.dart';
import '../common/player_avatar.dart';
import '../game/controller/game_controller.dart';
import '../setup/game_launch.dart';
import 'invite_friends_sheet.dart';
import 'online_hub_screen.dart' show describeOnlineError;

/// The lobby for a room or a quick-match queue.
///
/// Joins on open, shows the seats filling live, and hands off to the board the
/// moment the game turns active.
class RoomScreen extends ConsumerStatefulWidget {
  const RoomScreen({super.key, required this.code});

  /// Either a 6-character room code or a raw game id (quick match / resume).
  final String code;

  @override
  ConsumerState<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends ConsumerState<RoomScreen> {
  String? _gameId;
  Object? _error;
  bool _navigated = false;

  /// How long the player has been sitting in an unfilled lobby.
  Timer? _tick;
  var _waited = Duration.zero;

  /// After this, offer to start against bots rather than wait indefinitely.
  static const _offerBotsAfter = Duration(seconds: 20);

  bool get _isCode => widget.code.length == 6 && !widget.code.contains('-');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _join());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _waited += const Duration(seconds: 1));
    });
  }

  Future<void> _join() async {
    final repo = ref.read(gameRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    if (repo == null || auth == null) {
      setState(() => _error = GameJoinException('offline'));
      return;
    }
    try {
      await auth.ensureSignedIn();
      final profile = ref.read(myProfileProvider).valueOrNull;
      final id = _isCode
          ? await repo.joinRoom(
              widget.code,
              name: profile?.displayName ?? 'Player',
              avatarId: profile?.avatarId ?? 'default',
            )
          : widget.code;
      if (!mounted) return;
      setState(() => _gameId = id);

      // Presence is decoration. It must never be able to fail the join, which
      // is exactly what it used to do when it pointed at a database that did
      // not exist.
      unawaited(ref.read(presenceRepositoryProvider)?.enterGame(id) ??
          Future.value());
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    ref.read(presenceRepositoryProvider)?.leaveGame();
    super.dispose();
  }

  var _cleanedUp = false;

  /// Backing out of a lobby you opened takes it off the queue, or the next
  /// player joins a game nobody is waiting in any more.
  ///
  /// Runs on both exits — the close button and a system back — but only once,
  /// and never blocks the pop: a `PopScope` that swallows the pop and then
  /// re-issues it just re-enters itself.
  void _cleanupLobby(OnlineGame? game) {
    if (_cleanedUp) return;
    _cleanedUp = true;
    final uid = ref.read(authRepositoryProvider)?.uid;
    final repo = ref.read(gameRepositoryProvider);
    if (game != null && game.isWaiting && game.hostUid == uid && repo != null) {
      unawaited(repo.cancelLobby(game.id));
    }
  }

  void _leave(OnlineGame? game) {
    _cleanupLobby(game);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final repo = ref.watch(gameRepositoryProvider);
    final palette = ref.watch(paletteProvider);

    if (_error != null) {
      return Scaffold(
        body: GameBackdrop(
          palette: palette,
          child: SafeArea(
            child: EmptyState(
              icon: Icons.error_outline_rounded,
              message: describeOnlineError(context, _error!),
              action: FilledButton(
                onPressed: () => context.pop(),
                child: Text(t.back),
              ),
            ),
          ),
        ),
      );
    }

    if (_gameId == null || repo == null) {
      return Scaffold(
        body: GameBackdrop(
          palette: palette,
          child: const SafeArea(child: _LobbySpinner()),
        ),
      );
    }

    return StreamBuilder<OnlineGame?>(
      stream: repo.watchGame(_gameId!),
      builder: (context, snap) {
        final game = snap.data;
        if (game == null) {
          return Scaffold(
            body: GameBackdrop(
              palette: palette,
              child: const SafeArea(child: _LobbySpinner()),
            ),
          );
        }

        final uid = ref.read(authRepositoryProvider)?.uid;
        final mySeat = game.seatOf(uid ?? '');

        // The host withdrew the lobby, or it ended without this device ever
        // reaching the board. Saying so beats leaving everyone watching seats
        // that will never fill.
        if (game.status == 'aborted' ||
            (game.status == 'finished' && !_navigated)) {
          return Scaffold(
            body: GameBackdrop(
              palette: palette,
              child: SafeArea(
                child: EmptyState(
                  icon: Icons.meeting_room_outlined,
                  message: t.roomClosed,
                  action: FilledButton(
                    onPressed: () => context.pop(),
                    child: Text(t.back),
                  ),
                ),
              ),
            ),
          );
        }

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
        final code = _isCode ? widget.code : null;
        final isPublic = game.mode == 'public';

        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) _cleanupLobby(game);
          },
          child: Scaffold(
            body: GameBackdrop(
              palette: palette,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => _leave(game),
                          ),
                          Expanded(
                            child: Text(
                              isPublic ? t.publicMatch : t.privateRoom,
                              style: AppDecor.title(context, size: 22),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                        children: [
                          if (code != null) _CodeCard(code: code),
                          if (code != null) const SizedBox(height: 22),
                          if (code == null && game.isWaiting)
                            const _SearchingCard(),
                          if (code == null && game.isWaiting)
                            const SizedBox(height: 22),
                          SectionLabel(
                            t.seatsFilled(
                              game.seats.length,
                              game.state.playerCount,
                            ),
                          ),
                          for (var seat = 0;
                              seat < game.state.playerCount;
                              seat++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _SeatCard(
                                index: seat,
                                seat: seat < game.seats.length
                                    ? game.seats[seat]
                                    : null,
                                isMe: seat < game.seats.length &&
                                    game.seats[seat].uid == uid,
                                isHost: seat == 0,
                              ),
                            ),
                          const SizedBox(height: 16),
                          if (code != null && game.isWaiting) ...[
                            JuicyButton(
                              label: t.inviteFriends,
                              icon: Icons.person_add_alt_1_rounded,
                              color: const Color(0xFF3ECF6B),
                              onPressed: () =>
                                  showInviteFriendsSheet(context, code: code),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (isHost && game.isWaiting) ...[
                            if (_waited >= _offerBotsAfter)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  t.waitingLongOfferBots,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                              ).animate().fadeIn(duration: 400.ms),
                            JuicyButton(
                              label: t.startWithBots,
                              icon: Icons.smart_toy_rounded,
                              color: const Color(0xFF7C5CFF),
                              onPressed: () => repo.startWithBots(
                                game.id,
                                Difficulty.hard,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          OutlinedButton.icon(
                            onPressed: () => _leave(game),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: Text(
                              isPublic && game.isWaiting
                                  ? t.cancelSearch
                                  : t.leaveLobby,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LobbySpinner extends StatelessWidget {
  const _LobbySpinner();

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

/// The shareable code, sized to be read out loud across a room.
class _CodeCard extends ConsumerWidget {
  const _CodeCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);

    return Container(
      decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        children: [
          Text(t.roomCode.toUpperCase(), style: AppDecor.label(context)),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: AppDecor.well(palette, radius: AppDecor.radiusM),
            child: Text(
              code,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                letterSpacing: 10,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            t.shareRoomCode,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(t.copied)));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(t.copy),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Share.share(
                    t.inviteShareText(code, InviteLink.app(code)),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: Text(t.share),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The public-queue equivalent of the code card: a calm, obviously-alive
/// "we are looking" state, so waiting does not read as a hang.
class _SearchingCard extends ConsumerWidget {
  const _SearchingCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);

    return Container(
      decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  color: const Color(0xFFF5A623).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
              )
                  .animate(onPlay: (c) => c.repeat())
                  .scaleXY(begin: 0.85, end: 1.15, duration: 1400.ms)
                  .fadeOut(delay: 700.ms, duration: 700.ms),
              const Icon(Icons.bolt_rounded,
                  size: 34, color: Color(0xFFF5A623)),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            t.lookingForOpponent,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            t.searchingForPlayers,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }
}

class _SeatCard extends ConsumerWidget {
  const _SeatCard({
    required this.index,
    required this.seat,
    required this.isMe,
    required this.isHost,
  });

  final int index;
  final OnlineSeat? seat;
  final bool isMe;
  final bool isHost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final filled = seat != null;

    final card = Container(
      decoration: filled
          ? AppDecor.card(palette, radius: AppDecor.radiusM)
          : AppDecor.well(palette, radius: AppDecor.radiusM),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          if (filled)
            PlayerAvatar(
              name: seat!.name,
              uid: seat!.uid,
              palette: palette,
              extent: 44,
              isBot: seat!.isBot,
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: onSurface.withValues(alpha: 0.3),
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  filled ? seat!.name : t.openSeat,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: filled
                        ? onSurface
                        : onSurface.withValues(alpha: 0.45),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  !filled
                      ? t.waitingForPlayers
                      : isMe
                          ? (isHost ? t.youAreHost : t.online)
                          : seat!.isBot
                              ? t.vsComputer
                              : t.onlineNow,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          if (filled)
            Icon(
              seat!.isBot
                  ? Icons.smart_toy_rounded
                  : Icons.check_circle_rounded,
              size: 22,
              color: seat!.isBot
                  ? onSurface.withValues(alpha: 0.4)
                  : PresenceStyle.online,
            ),
        ],
      ),
    );

    // Only the arrival of a player is worth animating; the empty seats are
    // already animated by their spinner.
    return filled
        ? card
            .animate()
            .fadeIn(duration: 260.ms)
            .slideX(begin: 0.05, curve: Curves.easeOutCubic)
        : card;
  }
}
