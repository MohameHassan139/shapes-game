import 'package:flutter/material.dart';

import '../../app/theme/app_decor.dart';
import '../../app/theme/game_palette.dart';
import '../../data/models.dart';

/// Colours for the four presence states, in one place so the friends list, the
/// lobby and the chat header cannot drift apart.
abstract final class PresenceStyle {
  static const online = Color(0xFF3ECF6B);
  static const inGame = Color(0xFF3E9BFF);
  static const away = Color(0xFFF5B93B);
  static const offline = Color(0xFF9AA3AE);

  static Color of(PresenceState state) => switch (state) {
        PresenceState.online => online,
        PresenceState.inGame => inGame,
        PresenceState.away => away,
        PresenceState.offline => offline,
      };
}

/// A player's avatar: their initial on a seat-coloured disc, with an optional
/// presence dot.
///
/// The disc takes its colour from the uid rather than a stored avatar id, so a
/// player looks the same everywhere in the app without a round trip, and two
/// people in the same lobby are very unlikely to collide.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    required this.palette,
    this.uid,
    this.extent = 46,
    this.presence,
    this.isBot = false,
    this.dimmed = false,
  });

  final String name;
  final GamePalette palette;
  final String? uid;
  final double extent;
  final PresenceState? presence;
  final bool isBot;
  final bool dimmed;

  Color get _seed {
    final key = uid ?? name;
    if (key.isEmpty) return palette.seatColors.first;
    final hash = key.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0x7fffffff);
    return palette.seatColors[hash % palette.seatColors.length];
  }

  @override
  Widget build(BuildContext context) {
    final base = isBot ? PresenceStyle.offline : _seed;
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first;
    final dotSize = extent * 0.30;

    return SizedBox(
      width: extent,
      height: extent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Opacity(
            opacity: dimmed ? 0.45 : 1,
            child: Container(
              width: extent,
              height: extent,
              decoration: BoxDecoration(
                gradient: AppDecor.button(base),
                shape: BoxShape.circle,
                boxShadow: AppDecor.lift(y: 3, blur: 10, tint: base),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: isBot
                  ? Icon(Icons.smart_toy_rounded,
                      size: extent * 0.5, color: Colors.white)
                  : Text(
                      initial.toUpperCase(),
                      style: TextStyle(
                        fontSize: extent * 0.42,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            offset: const Offset(0, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          if (presence != null)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: PresenceStyle.of(presence!),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.background,
                    width: dotSize * 0.18,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The small pill that names a presence state next to an avatar.
class PresencePill extends StatelessWidget {
  const PresencePill({super.key, required this.state, required this.label});

  final PresenceState state;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colour = PresenceStyle.of(state);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              color: colour,
            ),
          ),
        ],
      ),
    );
  }
}

/// Section label used down the online and social screens.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(text.toUpperCase(), style: AppDecor.label(context)),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

/// Friendly empty state: an icon, a line, and optionally something to do.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 38,
                  color: onSurface.withValues(alpha: 0.35)),
            ),
            const SizedBox(height: 18),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 20),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
