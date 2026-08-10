import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/app_decor.dart';
import '../../core/firebase_status.dart';
import '../../core/settings.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../data/social_repository.dart';
import '../common/game_backdrop.dart';
import '../common/player_avatar.dart';

class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);

    if (!ref.watch(firebaseReadyProvider)) {
      return Scaffold(
        body: GameBackdrop(
          palette: palette,
          child: SafeArea(
            child: EmptyState(
              icon: Icons.cloud_off_rounded,
              message: t.errorNoConnection,
              action: FilledButton(
                onPressed: () => context.pop(),
                child: Text(t.back),
              ),
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: GameBackdrop(
          palette: palette,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => context.pop(),
                      ),
                      Expanded(
                        child: Text(t.friends,
                            style: AppDecor.title(context, size: 24)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        onPressed: () => context.push(Routes.chats),
                      ),
                    ],
                  ),
                ),
                TabBar(
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                  tabs: [
                    Tab(text: t.friends),
                    Tab(text: t.friendRequests),
                    Tab(text: t.addFriend),
                  ],
                ),
                const Expanded(
                  child: TabBarView(
                    children: [_FriendsTab(), _RequestsTab(), _AddTab()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final social = ref.watch(socialRepositoryProvider);
    if (social == null) return const SizedBox.shrink();

    return StreamBuilder<List<UserProfile>>(
      stream: social.watchFriends(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final friends = snap.data ?? const <UserProfile>[];
        if (friends.isEmpty) {
          return EmptyState(
            icon: Icons.group_add_rounded,
            message: t.noFriendsYet,
          );
        }
        // Online first, then in-game, then the rest — the useful ordering.
        const rank = {
          PresenceState.inGame: 0,
          PresenceState.online: 1,
          PresenceState.away: 2,
          PresenceState.offline: 3,
        };
        final sorted = [...friends]..sort((a, b) {
            final c = rank[a.presence.effectiveState]!
                .compareTo(rank[b.presence.effectiveState]!);
            return c != 0 ? c : a.displayName.compareTo(b.displayName);
          });

        final onlineCount =
            sorted.where((f) => f.presence.isOnline).length;

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          itemCount: sorted.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return SectionLabel(
                onlineCount > 0
                    ? '${t.onlineNow} · $onlineCount'
                    : t.friends,
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FriendRow(profile: sorted[i - 1])
                  .animate()
                  .fadeIn(duration: 240.ms, delay: (18 * i).ms),
            );
          },
        );
      },
    );
  }
}

/// One friend, with presence and the actions that make presence useful.
class FriendRow extends ConsumerWidget {
  const FriendRow({super.key, required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final social = ref.watch(socialRepositoryProvider);
    final presence = profile.presence;
    final state = presence.effectiveState;

    final label = switch (state) {
      PresenceState.online => t.online,
      PresenceState.inGame => t.inGame,
      PresenceState.away => t.away,
      PresenceState.offline => t.offline,
    };

    return Container(
      decoration: AppDecor.card(palette, radius: AppDecor.radiusM),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Row(
        children: [
          PlayerAvatar(
            name: profile.displayName,
            uid: profile.uid,
            palette: palette,
            extent: 46,
            presence: state,
            dimmed: state == PresenceState.offline,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                PresencePill(state: state, label: label),
              ],
            ),
          ),
          // Seeing "in a game" and being able to jump in with one tap is what
          // turns a friends list into a reason to open the app.
          if (presence.isInGame && profile.allowSpectators)
            TextButton(
              onPressed: () =>
                  context.push('${Routes.room}/${presence.gameId}'),
              child: Text(t.watch),
            )
          else if (presence.isOnline)
            TextButton(
              onPressed: () => context.push(Routes.online),
              child: Text(t.invite),
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
            onPressed: () => context.push(
              '${Routes.chat}/${profile.uid}'
              '?name=${Uri.encodeComponent(profile.displayName)}',
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            onSelected: (value) async {
              if (social == null) return;
              switch (value) {
                case 'remove':
                  await social.removeFriend(profile.uid);
                case 'block':
                  await social.block(profile.uid);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'remove', child: Text(t.removeFriend)),
              PopupMenuItem(value: 'block', child: Text(t.block)),
            ],
          ),
        ],
      ),
    );
  }
}

class _RequestsTab extends ConsumerWidget {
  const _RequestsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final social = ref.watch(socialRepositoryProvider);
    if (social == null) return const SizedBox.shrink();

    return StreamBuilder<List<FriendRequest>>(
      stream: social.watchIncomingRequests(),
      builder: (context, snap) {
        final requests = snap.data ?? const <FriendRequest>[];
        if (requests.isEmpty) {
          return EmptyState(
            icon: Icons.mark_email_unread_outlined,
            message: t.friendRequests,
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          itemCount: requests.length,
          itemBuilder: (context, i) {
            final r = requests[i];
            final name = r.fromName.isEmpty ? r.from : r.fromName;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                decoration: AppDecor.card(palette, radius: AppDecor.radiusM),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    PlayerAvatar(
                      name: name,
                      uid: r.from,
                      palette: palette,
                      extent: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => social.respondToRequest(r, false),
                      child: Text(t.decline),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 40),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () => social.respondToRequest(r, true),
                      child: Text(t.accept),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 240.ms, delay: (30 * i).ms),
            );
          },
        );
      },
    );
  }
}

class _AddTab extends ConsumerStatefulWidget {
  const _AddTab();

  @override
  ConsumerState<_AddTab> createState() => _AddTabState();
}

class _AddTabState extends ConsumerState<_AddTab> {
  final _controller = TextEditingController();
  String? _status;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final auth = ref.read(authRepositoryProvider);
    final social = ref.read(socialRepositoryProvider);
    if (auth == null || social == null) return;

    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final target = await auth.findByHandle(_controller.text);
      if (target == null) {
        setState(() => _status = 'not-found');
        return;
      }
      await social.sendFriendRequest(target.uid);
      if (!mounted) return;
      setState(() => _status = 'sent');
      _controller.clear();
    } on SocialException catch (e) {
      setState(() => _status = e.code);
    } catch (_) {
      setState(() => _status = 'error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final me = ref.watch(myProfileProvider).valueOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (me != null) ...[
          SectionLabel(t.yourFriendCode),
          Container(
            decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration:
                      AppDecor.well(palette, radius: AppDecor.radiusM),
                  child: Text(
                    me.handle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: me.handle));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                                SnackBar(content: Text(t.copied)));
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: Text(t.copy),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
        ],
        SectionLabel(t.addFriend),
        TextField(
          controller: _controller,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _busy ? null : _send(),
          decoration: InputDecoration(
            labelText: t.enterFriendCode,
            hintText: 'Name#1234',
            prefixIcon: const Icon(Icons.alternate_email_rounded),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppDecor.radiusS),
              borderSide: BorderSide(color: palette.boardEdge),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _send,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.person_add_alt_1_rounded, size: 20),
          label: Text(t.addFriend),
        ),
        if (_status != null) ...[
          const SizedBox(height: 14),
          Text(
            switch (_status) {
              'sent' => t.requestSent,
              'already-friends' => t.friends,
              'blocked' => t.block,
              'self' => t.errorGeneric,
              'not-found' => t.errorGeneric,
              _ => t.errorTryAgain,
            },
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: _status == 'sent'
                  ? PresenceStyle.online
                  : Theme.of(context).colorScheme.error,
            ),
          ).animate().fadeIn(duration: 200.ms),
        ],
      ],
    );
  }
}
