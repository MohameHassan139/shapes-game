import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/app_decor.dart';
import '../../core/settings.dart';
import '../../data/models.dart';
import '../../data/social_repository.dart';
import '../common/player_avatar.dart';

/// Invite friends straight into a room, the way every lobby-based game does.
///
/// Online friends come first and are the only ones offered a one-tap invite:
/// pinging someone who is offline is how invite systems train people to ignore
/// them. Everyone else can still be reached with the share sheet.
Future<void> showInviteFriendsSheet(
  BuildContext context, {
  required String code,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // Transparent so the sheet can paint the same moulded panel the dialogs
      // use, rather than Material's flat surface.
      backgroundColor: Colors.transparent,
      builder: (_) => _InviteFriendsSheet(code: code),
    );

class _InviteFriendsSheet extends ConsumerStatefulWidget {
  const _InviteFriendsSheet({required this.code});

  final String code;

  @override
  ConsumerState<_InviteFriendsSheet> createState() =>
      _InviteFriendsSheetState();
}

class _InviteFriendsSheetState extends ConsumerState<_InviteFriendsSheet> {
  final _invited = <String>{};
  final _sending = <String>{};

  Future<void> _invite(UserProfile friend) async {
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    setState(() => _sending.add(friend.uid));
    try {
      await social.sendInvite(friend.uid, widget.code);
      if (!mounted) return;
      setState(() => _invited.add(friend.uid));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(L10n.of(context).inviteSent(friend.displayName)),
        ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(L10n.of(context).errorTryAgain)),
        );
    } finally {
      if (mounted) setState(() => _sending.remove(friend.uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final social = ref.watch(socialRepositoryProvider);

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Text(t.inviteFriends, style: AppDecor.title(context, size: 22)),
            const SizedBox(height: 4),
            Text(
              '${t.roomCode}: ${widget.code}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.45,
              ),
              child: social == null
                  ? const SizedBox.shrink()
                  : StreamBuilder<List<UserProfile>>(
                      stream: social.watchFriends(),
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.all(28),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        final online = (snap.data ?? const <UserProfile>[])
                            .where((f) => f.presence.isOnline)
                            .toList()
                          ..sort(
                              (a, b) => a.displayName.compareTo(b.displayName));

                        if (online.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Text(
                              t.noFriendsOnline,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.55),
                              ),
                            ),
                          );
                        }

                        return ListView.builder(
                          shrinkWrap: true,
                          itemCount: online.length,
                          itemBuilder: (context, i) {
                            final f = online[i];
                            final sent = _invited.contains(f.uid);
                            final busy = _sending.contains(f.uid);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                decoration: AppDecor.card(
                                  palette,
                                  radius: AppDecor.radiusM,
                                ),
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    PlayerAvatar(
                                      name: f.displayName,
                                      uid: f.uid,
                                      palette: palette,
                                      extent: 40,
                                      presence: f.presence.effectiveState,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        f.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (busy)
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    else if (sent)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.check_rounded,
                                            size: 18,
                                            color: PresenceStyle.online,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            t.requestSent,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: PresenceStyle.online,
                                            ),
                                          ),
                                        ],
                                      )
                                    else
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(72, 38),
                                          textStyle: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        onPressed: () => _invite(f),
                                        child: Text(t.invite),
                                      ),
                                  ],
                                ),
                              ),
                            )
                                .animate()
                                .fadeIn(duration: 200.ms, delay: (25 * i).ms);
                          },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Share.share(
                t.inviteShareText(widget.code, InviteLink.app(widget.code)),
              ),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: Text(t.share),
            ),
          ],
        ),
      ),
    );
  }
}
