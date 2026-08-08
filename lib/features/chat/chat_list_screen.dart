import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/firebase_status.dart';
import '../../data/auth_repository.dart';
import '../../data/social_repository.dart';

class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final social = ref.watch(socialRepositoryProvider);

    if (!ref.watch(firebaseReadyProvider) || social == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t.chats)),
        body: Center(child: Text(t.errorNoConnection)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.chats),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () => context.push(Routes.friends),
          ),
        ],
      ),
      body: StreamBuilder<List<ChatThreadSummary>>(
        stream: social.watchThreads(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final threads = snap.data ?? const <ChatThreadSummary>[];
          if (threads.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(t.noMessagesYet, textAlign: TextAlign.center),
              ),
            );
          }
          return ListView.builder(
            itemCount: threads.length,
            itemBuilder: (context, i) =>
                _ThreadRow(summary: threads[i]),
          );
        },
      ),
    );
  }
}

class _ThreadRow extends ConsumerWidget {
  const _ThreadRow({required this.summary});

  final ChatThreadSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authRepositoryProvider);

    return FutureBuilder(
      future: auth?.fetchProfile(summary.otherUid),
      builder: (context, snap) {
        final name = snap.data?.displayName ?? '…';
        return ListTile(
          leading: CircleAvatar(
            child: Text(name.isEmpty
                ? '?'
                : name.characters.first.toUpperCase()),
          ),
          title: Text(name,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            summary.preview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: summary.unread > 0
              ? Badge(label: Text('${summary.unread}'))
              : null,
          onTap: () => context.push(
            '${Routes.chat}/${summary.otherUid}'
            '?name=${Uri.encodeComponent(name)}',
          ),
        );
      },
    );
  }
}
