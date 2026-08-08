import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/firebase_status.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../data/social_repository.dart';

class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    if (!ref.watch(firebaseReadyProvider)) {
      return Scaffold(
        appBar: AppBar(title: Text(t.friends)),
        body: Center(child: Text(t.errorNoConnection)),
      );
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.friends),
          bottom: TabBar(
            tabs: [
              Tab(text: t.friends),
              Tab(text: t.friendRequests),
              Tab(text: t.addFriend),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_FriendsTab(), _RequestsTab(), _AddTab()],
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
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(t.noFriendsYet, textAlign: TextAlign.center),
            ),
          );
        }
        // Online first, then in-game, then the rest — the useful ordering.
        final sorted = [...friends]..sort((a, b) {
            final rank = {
              PresenceState.inGame: 0,
              PresenceState.online: 1,
              PresenceState.away: 2,
              PresenceState.offline: 3,
            };
            final c = rank[a.presence.state]!.compareTo(rank[b.presence.state]!);
            return c != 0 ? c : a.displayName.compareTo(b.displayName);
          });
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: sorted.length,
          itemBuilder: (context, i) => FriendRow(profile: sorted[i]),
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
    final social = ref.watch(socialRepositoryProvider);
    final presence = profile.presence;

    final (colour, label) = switch (presence.state) {
      PresenceState.online => (Colors.green, t.online),
      PresenceState.inGame => (Colors.blue, t.inGame),
      PresenceState.away => (Colors.amber, t.away),
      PresenceState.offline => (Colors.grey, t.offline),
    };

    return ListTile(
      leading: Stack(
        children: [
          CircleAvatar(
            radius: 22,
            child: Text(
              profile.displayName.characters.first.toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: colour,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      ),
      title: Text(profile.displayName,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('#${profile.tag} · $label'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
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
            icon: const Icon(Icons.chat_bubble_outline, size: 20),
            onPressed: () => context.push(
              '${Routes.chat}/${profile.uid}?name=${Uri.encodeComponent(profile.displayName)}',
            ),
          ),
          PopupMenuButton<String>(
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
    final social = ref.watch(socialRepositoryProvider);
    if (social == null) return const SizedBox.shrink();

    return StreamBuilder<List<FriendRequest>>(
      stream: social.watchIncomingRequests(),
      builder: (context, snap) {
        final requests = snap.data ?? const <FriendRequest>[];
        if (requests.isEmpty) {
          return Center(child: Text(t.noMessagesYet));
        }
        return ListView(
          children: [
            for (final r in requests)
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_add)),
                title: Text(r.fromName.isEmpty ? r.from : r.fromName),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => social.respondToRequest(r, false),
                      child: Text(t.decline),
                    ),
                    FilledButton(
                      onPressed: () => social.respondToRequest(r, true),
                      child: Text(t.accept),
                    ),
                  ],
                ),
              ),
          ],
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
    final me = ref.watch(myProfileProvider).valueOrNull;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (me != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Text(t.yourFriendCode,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  SelectableText(
                    me.handle,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: me.handle));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(t.done)),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: Text(t.share),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 24),
        TextField(
          controller: _controller,
          decoration: InputDecoration(
            labelText: t.enterFriendCode,
            hintText: 'Name#1234',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _send,
          child: Text(t.addFriend),
        ),
        if (_status != null) ...[
          const SizedBox(height: 12),
          Text(
            switch (_status) {
              'sent' => t.requestSent,
              'already-friends' => t.friends,
              'not-found' => t.errorGeneric,
              _ => t.errorTryAgain,
            },
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
