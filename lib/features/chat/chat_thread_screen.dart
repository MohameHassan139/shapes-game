import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n/app_localizations.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../data/social_repository.dart';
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

  @override
  void initState() {
    super.initState();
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.code == 'not-friends'
              ? L10n.of(context).emotesOnly
              : L10n.of(context).errorGeneric),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final social = ref.watch(socialRepositoryProvider);
    final myUid = ref.watch(authRepositoryProvider)?.uid;

    if (social == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.otherName)),
        body: Center(child: Text(t.errorNoConnection)),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.otherName)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: social.watchMessages(widget.otherUid),
              builder: (context, snap) {
                final messages = snap.data ?? const <ChatMessage>[];
                if (messages.isEmpty) {
                  return Center(child: Text(t.noMessagesYet));
                }
                return ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[messages.length - 1 - i];
                    return _Bubble(message: m, mine: m.from == myUid);
                  },
                );
              },
            ),
          ),
          // Free text is only unlocked between accepted friends; everyone else
          // gets emotes. See docs/07 §4.2 for why this is the default.
          if (_areFriends == false)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    t.emotesOnly,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 8),
                  EmoteBar(
                    onEmote: (e) => social.sendMessage(widget.otherUid, e)
                        .catchError((Object _) {}),
                  ),
                ],
              ),
            )
          else
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        maxLength: 300,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: t.typeAMessage,
                          counterText: '',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _send,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isEmote = message.type == ChatMessageType.emote ||
        (message.body.length <= 4 && message.type == ChatMessageType.text);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: EdgeInsets.symmetric(
          horizontal: isEmote ? 10 : 14,
          vertical: isEmote ? 6 : 10,
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.72,
        ),
        decoration: BoxDecoration(
          color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          message.flagged ? '⚠︎' : message.body,
          style: TextStyle(fontSize: isEmote ? 28 : 15),
        ),
      ),
    );
  }
}
