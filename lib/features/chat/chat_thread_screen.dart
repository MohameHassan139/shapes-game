import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/app_decor.dart';
import '../../core/settings.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../data/social_repository.dart';
import '../common/game_backdrop.dart';
import '../common/player_avatar.dart';
import 'emote_bar.dart';

class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({
    super.key,
    required this.otherUid,
    required this.otherName,
  });

  final String otherUid;
  final String otherName;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  bool? _areFriends;
  bool _canSend = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final can = _controller.text.trim().isNotEmpty;
      if (can != _canSend) setState(() => _canSend = can);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final social = ref.read(socialRepositoryProvider);
      if (social == null) return;
      final friends = await social.areFriends(widget.otherUid);
      if (!mounted) return;
      setState(() => _areFriends = friends);
      await social.markRead(widget.otherUid);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    _controller.clear();
    try {
      await social.sendMessage(widget.otherUid, text);
    } on SocialException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.code == 'not-friends'
                ? L10n.of(context).emotesOnly
                : L10n.of(context).errorGeneric),
          ),
        );
    }
  }

  /// Long-press menu on a bubble.
  ///
  /// Copy is offered on anything; edit and delete only on your own messages,
  /// and edit only inside the window the rules will actually accept — an
  /// option that is going to be refused should not be shown.
  Future<void> _showActions(ChatMessage message, bool mine) async {
    final t = L10n.of(context);
    final myUid = ref.read(authRepositoryProvider)?.uid;
    final editable = mine && SocialRepository.canEdit(message, myUid);

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: Text(t.copy),
              onTap: () => Navigator.of(ctx).pop('copy'),
            ),
            if (editable)
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: Text(t.edit),
                onTap: () => Navigator.of(ctx).pop('edit'),
              ),
            if (mine)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded,
                    color: Theme.of(ctx).colorScheme.error),
                title: Text(
                  t.delete,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
                onTap: () => Navigator.of(ctx).pop('delete'),
              ),
            // Explains the missing Edit rather than leaving it a mystery.
            if (mine && !editable && message.type == ChatMessageType.text)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  t.editWindowClosed,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(ctx)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.55),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;

    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body));
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(t.copied)));
      case 'edit':
        await _promptEdit(message);
      case 'delete':
        await _confirmDelete(message);
    }
  }

  Future<void> _promptEdit(ChatMessage message) async {
    final t = L10n.of(context);
    final controller = TextEditingController(text: message.body);
    final body = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.editMessage),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 300,
          maxLines: 4,
          minLines: 1,
          decoration: const InputDecoration(counterText: ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(t.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.trim() == message.body || !mounted) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          ?.editMessage(widget.otherUid, message.id, body);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.editWindowClosed)));
    }
  }

  Future<void> _confirmDelete(ChatMessage message) async {
    final t = L10n.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t.deleteMessageConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.delete),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await ref
        .read(socialRepositoryProvider)
        ?.deleteMessage(widget.otherUid, message.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final social = ref.watch(socialRepositoryProvider);
    final myUid = ref.watch(authRepositoryProvider)?.uid;
    final other = ref.watch(profileProvider(widget.otherUid)).valueOrNull;
    final name = other?.displayName.isNotEmpty == true
        ? other!.displayName
        : widget.otherName;

    if (social == null) {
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

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: GameBackdrop(
        palette: palette,
        child: SafeArea(
          child: Column(
            children: [
              _ThreadHeader(
                name: name,
                uid: widget.otherUid,
                presence: other?.presence.effectiveState,
              ),
              Expanded(
                child: StreamBuilder<List<ChatMessage>>(
                  stream: social.watchMessages(widget.otherUid),
                  builder: (context, snap) {
                    final messages = snap.data ?? const <ChatMessage>[];
                    if (messages.isEmpty) {
                      return EmptyState(
                        icon: Icons.waving_hand_outlined,
                        message: t.noMessagesYet,
                      );
                    }
                    return ListView.builder(
                      controller: _scroll,
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      itemCount: messages.length,
                      itemBuilder: (context, i) {
                        final index = messages.length - 1 - i;
                        final m = messages[index];
                        final prev = index > 0 ? messages[index - 1] : null;
                        return _Bubble(
                          message: m,
                          mine: m.from == myUid,
                          grouped: prev?.from == m.from,
                          onLongPress: () => _showActions(m, m.from == myUid),
                        );
                      },
                    );
                  },
                ),
              ),
              // Free text is only unlocked between accepted friends; everyone
              // else gets emotes. See docs/07 §4.2 for why this is the default.
              if (_areFriends == false)
                _EmoteOnlyBar(
                  onEmote: (e) => social
                      .sendMessage(widget.otherUid, e)
                      .catchError((Object _) {}),
                )
              else
                _Composer(
                  controller: _controller,
                  canSend: _canSend,
                  onSend: _send,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreadHeader extends ConsumerWidget {
  const _ThreadHeader({
    required this.name,
    required this.uid,
    required this.presence,
  });

  final String name;
  final String uid;
  final PresenceState? presence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);

    final label = switch (presence) {
      PresenceState.online => t.online,
      PresenceState.inGame => t.inGame,
      PresenceState.away => t.away,
      _ => t.offline,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.pop(),
          ),
          PlayerAvatar(
            name: name,
            uid: uid,
            palette: palette,
            extent: 40,
            presence: presence,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: presence == null || presence == PresenceState.offline
                        ? Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5)
                        : PresenceStyle.of(presence!),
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

class _Composer extends ConsumerWidget {
  const _Composer({
    required this.controller,
    required this.canSend,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool canSend;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              decoration: AppDecor.well(palette, radius: 26),
              child: TextField(
                controller: controller,
                maxLength: 300,
                maxLines: 4,
                minLines: 1,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: t.typeAMessage,
                  counterText: '',
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedScale(
            scale: canSend ? 1 : 0.88,
            duration: const Duration(milliseconds: 140),
            child: AnimatedOpacity(
              opacity: canSend ? 1 : 0.45,
              duration: const Duration(milliseconds: 140),
              child: GestureDetector(
                onTap: canSend ? onSend : null,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: AppDecor.button(
                      Theme.of(context).colorScheme.primary,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: AppDecor.lift(
                      y: 3,
                      blur: 10,
                      tint: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  child: const Icon(Icons.send_rounded,
                      color: Colors.white, size: 22),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmoteOnlyBar extends StatelessWidget {
  const _EmoteOnlyBar({required this.onEmote});

  final ValueChanged<String> onEmote;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.5),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  t.emotesOnly,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          EmoteBar(onEmote: onEmote),
        ],
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.grouped,
    required this.onLongPress,
  });

  final ChatMessage message;
  final bool mine;

  /// True when the previous message came from the same person, so consecutive
  /// messages read as one block instead of a stack of identical badges.
  final bool grouped;

  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = ref.watch(paletteProvider);

    if (message.type == ChatMessageType.invite) {
      return _InviteCard(message: message, mine: mine)
          .animate()
          .fadeIn(duration: 200.ms)
          .slideY(begin: 0.15, curve: Curves.easeOutCubic);
    }

    final isEmote = message.type == ChatMessageType.emote ||
        (message.body.characters.length <= 2 &&
            message.type == ChatMessageType.text);

    final radius = Radius.circular(isEmote ? 16 : 20);
    const tail = Radius.circular(6);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          margin: EdgeInsets.only(top: grouped ? 2 : 8),
          padding: EdgeInsets.symmetric(
            horizontal: isEmote ? 12 : 15,
            vertical: isEmote ? 8 : 11,
          ),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.74,
          ),
          decoration: BoxDecoration(
            gradient: mine
                ? AppDecor.button(scheme.primary)
                : AppDecor.surface(palette),
            borderRadius: BorderRadius.only(
              topLeft: radius,
              topRight: radius,
              bottomLeft: mine ? radius : tail,
              bottomRight: mine ? tail : radius,
            ),
            border: mine
                ? null
                : Border.all(color: palette.boardEdge, width: 1.2),
            boxShadow: AppDecor.lift(y: 2, blur: 8, opacity: 0.6),
          ),
          child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message.flagged ? '⚠︎' : message.body,
                style: TextStyle(
                  fontSize: isEmote ? 30 : 15,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                  color: mine ? Colors.white : scheme.onSurface,
                ),
              ),
              // An edit that leaves no trace is the part people object to.
              if (message.isEdited && !isEmote)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    L10n.of(context).edited,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
                      color: (mine ? Colors.white : scheme.onSurface)
                          .withValues(alpha: 0.6),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 180.ms)
        .slideY(begin: 0.15, curve: Curves.easeOutCubic);
  }
}

/// A room invite, rendered as something you can act on rather than a code to
/// retype.
class _InviteCard extends ConsumerWidget {
  const _InviteCard({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final code = message.body.trim().toUpperCase();

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: AppDecor.card(palette, radius: AppDecor.radiusM),
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: AppDecor.button(const Color(0xFF7C5CFF)),
                borderRadius: BorderRadius.circular(AppDecor.radiusS),
              ),
              child: const Icon(Icons.sports_esports_rounded,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.invitedYouToPlay,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    code,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // The sender is already in the room; offering them a Join button
            // would just bounce them off "you are already seated".
            if (!mine)
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(64, 38),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: () => context.push('${Routes.room}/$code'),
                child: Text(t.joinGame),
              ),
          ],
        ),
      ),
    );
  }
}
