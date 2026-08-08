import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/firebase_status.dart';
import '../../data/auth_repository.dart';
import '../../data/game_repository.dart';
import '../../data/models.dart';
import '../game/render/piece_painter.dart';
import '../../core/settings.dart';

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
    final ready = ref.watch(firebaseReadyProvider);
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final palette = ref.watch(paletteProvider);

    if (!ready) {
      return Scaffold(
        appBar: AppBar(title: Text(t.playOnline)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48),
                const SizedBox(height: 16),
                Text(t.errorNoConnection, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  t.playOffline,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(t.playOnline)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (profile != null)
            Card(
              child: ListTile(
                leading: PieceIcon(
                  size: PieceSize.medium,
                  seat: 0,
                  palette: palette,
                  extent: 34,
                ),
                title: Text(profile.displayName),
                subtitle: Text('#${profile.tag} · ${t.rating} ${profile.rating}'),
                trailing: IconButton(
                  icon: const Icon(Icons.person_outline),
                  onPressed: () => context.push(Routes.profile),
                ),
              ),
            ),
          const SizedBox(height: 20),

          Text(t.players.toUpperCase(),
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (final n in [2, 3, 4])
                ButtonSegment(value: n, label: Text('$n')),
            ],
            selected: {_playerCount},
            onSelectionChanged: (s) => setState(() => _playerCount = s.first),
          ),

          const SizedBox(height: 24),
          _HubTile(
            icon: Icons.bolt,
            title: t.quickMatch,
            subtitle: t.searchingForPlayers,
            enabled: !_busy,
            onTap: _quickMatch,
          ),
          const SizedBox(height: 12),
          _HubTile(
            icon: Icons.vpn_key_outlined,
            title: t.createRoom,
            subtitle: t.shareRoomCode,
            enabled: !_busy,
            onTap: _createRoom,
          ),
          const SizedBox(height: 12),
          _HubTile(
            icon: Icons.login,
            title: t.joinRoom,
            subtitle: t.enterRoomCode,
            enabled: !_busy,
            onTap: _promptJoin,
          ),
          const SizedBox(height: 12),
          _HubTile(
            icon: Icons.group_outlined,
            title: t.playWithFriend,
            subtitle: t.friends,
            enabled: !_busy,
            onTap: () => context.push(Routes.friends),
          ),

          const SizedBox(height: 28),
          _ActiveGames(),
        ],
      ),
    );
  }

  Future<void> _createRoom() async {
    final repo = ref.read(gameRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    if (repo == null || auth == null) return;

    setState(() => _busy = true);
    try {
      await auth.ensureSignedIn();
      final profile = ref.read(myProfileProvider).valueOrNull;
      final room = await repo.createRoom(
        config: GameConfig(playerCount: _playerCount),
        hostName: profile?.displayName ?? 'Host',
        hostAvatar: profile?.avatarId ?? 'default',
      );
      if (!mounted) return;
      context.push('${Routes.room}/${room.code}');
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
          decoration: InputDecoration(hintText: t.roomCode),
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
    if (code == null || code.trim().isEmpty || !mounted) return;
    context.push('${Routes.room}/${code.trim().toUpperCase()}');
  }

  Future<void> _quickMatch() async {
    // Matchmaking is served by a Cloud Function; until it is deployed the
    // honest fallback is a private room the player can share.
    final t = L10n.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.searchingForPlayers)));
    await _createRoom();
  }

  void _showError(Object e) {
    if (!mounted) return;
    final t = L10n.of(context);
    final message = switch (e) {
      GameJoinException(code: 'invalid-code') => t.invalidRoomCode,
      GameJoinException(code: 'room-full') => t.roomFull,
      _ => t.errorGeneric,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          enabled: enabled,
          leading: Icon(icon, size: 28),
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: enabled ? onTap : null,
        ),
      );
}

class _ActiveGames extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(gameRepositoryProvider);
    if (repo == null) return const SizedBox.shrink();
    final t = L10n.of(context);

    return StreamBuilder<List<OnlineGame>>(
      stream: repo.watchMyActiveGames(),
      builder: (context, snap) {
        final games = snap.data ?? const <OnlineGame>[];
        if (games.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.resumeGame.toUpperCase(),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1)),
            const SizedBox(height: 8),
            for (final g in games)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    g.seats.map((s) => s.name).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    g.isWaiting ? t.waitingForPlayers : '${g.state.moveCount} moves',
                  ),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () => context.push('${Routes.room}/${g.id}'),
                ),
              ),
          ],
        );
      },
    );
  }
}
