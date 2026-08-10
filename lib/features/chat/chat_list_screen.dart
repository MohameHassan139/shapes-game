import 'package:flutter/material.dart';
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

class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final social = ref.watch(socialRepositoryProvider);

    if (!ref.watch(firebaseReadyProvider) || social == null) {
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
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => context.pop(),
                    ),
                    Expanded(
                      child: Text(t.chats,
                          style: AppDecor.title(context, size: 24)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.group_add_rounded),
                      onPressed: () => context.push(Routes.friends),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<List<ChatThreadSummary>>(
                  stream: social.watchThreads(),
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final threads = snap.data ?? const <ChatThreadSummary>[];
                    if (threads.isEmpty) {
                      return EmptyState(
                        icon: Icons.forum_outlined,
                        message: t.noMessagesYet,
                        action: FilledButton.icon(
                          onPressed: () => context.push(Routes.friends),
                          icon: const Icon(Icons.group_add_rounded, size: 20),
                          label: Text(t.addFriend),
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      itemCount: threads.length,
                      itemBuilder: (context, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ThreadRow(summary: threads[i])
                            .animate()
                            .fadeIn(duration: 240.ms, delay: (25 * i).ms),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreadRow extends ConsumerWidget {
  const _ThreadRow({required this.summary});

  final ChatThreadSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(paletteProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    // One profile fetch per row, resolved once and cached by the future.
    final profile = ref.watch(profileProvider(summary.otherUid)).valueOrNull;
    final name = profile?.displayName ?? '…';
    final unread = summary.unread > 0;
    final isInvite = summary.lastType == ChatMessageType.invite;

    return GestureDetector(
      onTap: () => context.push(
        '${Routes.chat}/${summary.otherUid}'
        '?name=${Uri.encodeComponent(name)}',
      ),
      child: Container(
        decoration: AppDecor.card(palette, radius: AppDecor.radiusM),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            PlayerAvatar(
              name: name,
              uid: summary.otherUid,
              palette: palette,
              extent: 46,
              presence: profile?.presence.effectiveState,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: unread ? FontWeight.w900 : FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (isInvite) ...[
                        const Icon(Icons.sports_esports_rounded,
                            size: 14, color: Color(0xFF7C5CFF)),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          isInvite
                              ? L10n.of(context).invitedYouToPlay
                              : summary.preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                unread ? FontWeight.w700 : FontWeight.w500,
                            color: isInvite
                                ? const Color(0xFF7C5CFF)
                                : onSurface
                                    .withValues(alpha: unread ? 0.8 : 0.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${summary.unread}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
