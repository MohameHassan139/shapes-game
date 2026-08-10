import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/app_decor.dart';
import '../../core/firebase_status.dart';
import '../../core/settings.dart';
import '../../data/auth_repository.dart';
import '../../data/game_repository.dart';
import '../../data/models.dart';
import '../common/game_backdrop.dart';
import '../common/player_avatar.dart';

class OnlineHubScreen extends ConsumerStatefulWidget {
  const OnlineHubScreen({super.key});

  @override
  ConsumerState<OnlineHubScreen> createState() => _OnlineHubScreenState();
}

class _OnlineHubScreenState extends ConsumerState<OnlineHubScreen> {
  int _playerCount = 2;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final ready = ref.watch(firebaseReadyProvider);

    return Scaffold(
      body: GameBackdrop(
        palette: palette,
        child: SafeArea(
          child: !ready
              ? _OfflineNotice(onBack: () => context.pop())
              : Column(
                  children: [
                    _Header(busy: _busy),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                        children: [
                          const _ProfileCard(),
                          const SizedBox(height: 22),
                          SectionLabel(t.players),
                          _PlayerCountPicker(
                            value: _playerCount,
                            enabled: !_busy,
                            onChanged: (n) =>
                                setState(() => _playerCount = n),
                          ),
                          const SizedBox(height: 24),
                          _ActionCard(
                            icon: Icons.bolt_rounded,
                            tint: const Color(0xFFF5A623),
                            title: t.quickMatch,
                            subtitle: t.lookingForOpponent,
                            enabled: !_busy,
                            onTap: _quickMatch,
                          )
                              .animate()
                              .fadeIn(duration: 320.ms)
                              .slideY(begin: 0.12, curve: Curves.easeOutCubic),
                          const SizedBox(height: 12),
                          _ActionCard(
                            icon: Icons.vpn_key_rounded,
                            tint: const Color(0xFF7C5CFF),
                            title: t.createRoom,
                            subtitle: t.shareRoomCode,
                            enabled: !_busy,
                            onTap: _createRoom,
                          )
                              .animate()
                              .fadeIn(delay: 60.ms, duration: 320.ms)
                              .slideY(begin: 0.12, curve: Curves.easeOutCubic),
                          const SizedBox(height: 12),
                          _ActionCard(
                            icon: Icons.login_rounded,
                            tint: const Color(0xFF1FA9C4),
                            title: t.joinRoom,
                            subtitle: t.enterRoomCode,
                            enabled: !_busy,
                            onTap: _promptJoin,
                          )
                              .animate()
                              .fadeIn(delay: 120.ms, duration: 320.ms)
                              .slideY(begin: 0.12, curve: Curves.easeOutCubic),
                          const SizedBox(height: 12),
                          _ActionCard(
                            icon: Icons.group_rounded,
                            tint: const Color(0xFFE8384F),
                            title: t.playWithFriend,
                            subtitle: t.inviteFriends,
                            enabled: !_busy,
                            onTap: () => context.push(Routes.friends),
                          )
                              .animate()
                              .fadeIn(delay: 180.ms, duration: 320.ms)
                              .slideY(begin: 0.12, curve: Curves.easeOutCubic),
                          const SizedBox(height: 30),
                          const _ActiveGames(),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ actions

  Future<void> _run(Future<String> Function() action) async {
    final repo = ref.read(gameRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    if (repo == null || auth == null) return;

    setState(() => _busy = true);
    try {
      await auth.ensureSignedIn();
      final target = await action();
      if (!mounted) return;
      context.push('${Routes.room}/$target');
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  ({String name, String avatar}) get _me {
    final p = ref.read(myProfileProvider).valueOrNull;
    return (name: p?.displayName ?? 'Player', avatar: p?.avatarId ?? 'default');
  }

  Future<void> _createRoom() => _run(() async {
        final repo = ref.read(gameRepositoryProvider)!;
        final room = await repo.createRoom(
          config: GameConfig(playerCount: _playerCount),
          hostName: _me.name,
          hostAvatar: _me.avatar,
        );
        return room.code;
      });

  /// Joins the oldest open public lobby, or opens one and waits in it.
  Future<void> _quickMatch() => _run(() async {
        final repo = ref.read(gameRepositoryProvider)!;
        return repo.quickMatch(
          config: GameConfig(playerCount: _playerCount),
          name: _me.name,
          avatarId: _me.avatar,
        );
      });

  Future<void> _promptJoin() async {
    final t = L10n.of(context);
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.enterRoomCode),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 8,
          ),
          textAlign: TextAlign.center,
          decoration: InputDecoration(
            hintText: t.roomCode,
            counterText: '',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppDecor.radiusS),
            ),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(t.joinRoom),
          ),
        ],
      ),
    );
    final trimmed = code?.trim().toUpperCase() ?? '';
    controller.dispose();
    if (trimmed.isEmpty || !mounted) return;
    context.push('${Routes.room}/$trimmed');
  }

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(describeOnlineError(context, e))));
  }
}

/// Turns whatever went wrong into something a player can act on.
///
/// "Something went wrong" for every failure is what made the original problem
/// so hard to place: a blocked write, a dropped connection and a full room all
/// looked identical.
String describeOnlineError(BuildContext context, Object e) {
  final t = L10n.of(context);
  return switch (e) {
    GameJoinException(code: 'invalid-code') => t.invalidRoomCode,
    GameJoinException(code: 'room-full') => t.roomFull,
    GameJoinException(code: 'already-started') => t.gameEnded,
    GameJoinException(code: 'not-signed-in') => t.errorSignIn,
    FirebaseAuthException() => t.errorSignIn,
    FirebaseException(code: 'permission-denied') => t.errorPermission,
    FirebaseException(code: 'unavailable') => t.errorNoConnection,
    _ => t.errorGeneric,
  };
}

// ------------------------------------------------------------------- pieces

class _Header extends StatelessWidget {
  const _Header({required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.pop(),
          ),
          Expanded(
            child: Text(t.playOnline, style: AppDecor.title(context, size: 24)),
          ),
          if (busy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
        ],
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      message: '${t.errorNoConnection}\n${t.playOffline}',
      action: FilledButton(onPressed: onBack, child: Text(t.back)),
    );
  }
}

class _ProfileCard extends ConsumerWidget {
  const _ProfileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final profile = ref.watch(myProfileProvider).valueOrNull;

    return Container(
      decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          PlayerAvatar(
            name: profile?.displayName ?? '…',
            uid: profile?.uid,
            palette: palette,
            extent: 52,
            presence: PresenceState.online,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile?.displayName ?? '…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  profile == null
                      ? t.guest
                      : '#${profile.tag}  ·  ${t.rating} ${profile.rating}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => context.push(Routes.profile),
          ),
        ],
      ),
    );
  }
}

class _PlayerCountPicker extends ConsumerWidget {
  const _PlayerCountPicker({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(paletteProvider);
    return Row(
      children: [
        for (final n in const [2, 3, 4]) ...[
          Expanded(
            child: GestureDetector(
              onTap: enabled ? () => onChanged(n) : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 66,
                decoration: value == n
                    ? BoxDecoration(
                        gradient: AppDecor.button(palette.seatColors[n - 2]),
                        borderRadius:
                            BorderRadius.circular(AppDecor.radiusM),
                        boxShadow: [
                          AppDecor.bevel(palette.seatColors[n - 2], depth: 4),
                        ],
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      )
                    : AppDecor.well(palette, radius: AppDecor.radiusM),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$n',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: value == n
                            ? Colors.white
                            : Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                      ),
                    ),
                    Text(
                      L10n.of(context).players,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: value == n
                            ? Colors.white.withValues(alpha: 0.85)
                            : Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (n != 4) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _ActionCard extends ConsumerStatefulWidget {
  const _ActionCard({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  ConsumerState<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends ConsumerState<_ActionCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(paletteProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: widget.enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.enabled ? widget.onTap : null,
      child: AnimatedScale(
        scale: _down ? 0.975 : 1,
        duration: const Duration(milliseconds: 90),
        child: Opacity(
          opacity: widget.enabled ? 1 : 0.5,
          child: Container(
            decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: AppDecor.button(widget.tint),
                    borderRadius: BorderRadius.circular(AppDecor.radiusS),
                    boxShadow: AppDecor.lift(
                        y: 3, blur: 10, tint: widget.tint),
                  ),
                  child: Icon(widget.icon, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: onSurface.withValues(alpha: 0.35),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveGames extends ConsumerWidget {
  const _ActiveGames();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(gameRepositoryProvider);
    if (repo == null) return const SizedBox.shrink();
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final uid = ref.watch(authRepositoryProvider)?.uid;

    /// Whose move it is matters far more than the score when deciding which
    /// of your games to open next.
    String subtitle(OnlineGame g) {
      if (g.isWaiting) return t.waitingForPlayers;
      final turn = g.state.turn;
      if (uid != null && g.seatOf(uid) == turn) return t.yourTurn;
      return turn < g.seats.length
          ? t.seatTurn(g.seats[turn].name)
          : t.seatsFilled(g.seats.length, g.state.playerCount);
    }

    return StreamBuilder<List<OnlineGame>>(
      stream: repo.watchMyActiveGames(),
      builder: (context, snap) {
        final games = snap.data ?? const <OnlineGame>[];
        if (games.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(t.resumeGame),
            for (final g in games)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GestureDetector(
                  onTap: () => context.push('${Routes.room}/${g.id}'),
                  child: Container(
                    decoration:
                        AppDecor.card(palette, radius: AppDecor.radiusM),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 34 + 18.0 * (g.seats.length - 1).clamp(0, 3),
                          height: 34,
                          child: Stack(
                            children: [
                              for (var i = 0;
                                  i < g.seats.length.clamp(0, 4);
                                  i++)
                                Positioned(
                                  left: i * 18,
                                  child: PlayerAvatar(
                                    name: g.seats[i].name,
                                    uid: g.seats[i].uid,
                                    palette: palette,
                                    extent: 34,
                                    isBot: g.seats[i].isBot,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                g.seats.map((s) => s.name).join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                subtitle(g),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.play_arrow_rounded),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
