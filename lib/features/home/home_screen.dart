import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/settings.dart';
import '../game/render/piece_painter.dart';
import '../setup/game_launch.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final settings = ref.watch(settingsProvider);
    final palette = settings.palette;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: t.profile,
                          onPressed: () => context.push(Routes.profile),
                          icon: const Icon(Icons.person_outline),
                        ),
                        IconButton(
                          tooltip: t.settings,
                          onPressed: () => context.push(Routes.settings),
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _Logo(palette: palette),
                    const SizedBox(height: 12),
                    Text(
                      t.appTitle,
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t.tagline,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.65),
                          ),
                    ),
                    const SizedBox(height: 36),

                    if (!settings.tutorialDone)
                      _PrimaryTile(
                        icon: Icons.school_outlined,
                        label: t.tutorial,
                        subtitle: t.tutorialStep1Body,
                        onTap: () => context.push(Routes.tutorial),
                      ),
                    if (!settings.tutorialDone) const SizedBox(height: 12),

                    _PrimaryTile(
                      icon: Icons.smart_toy_outlined,
                      label: t.vsComputer,
                      subtitle:
                          '${t.playerCountLabel(settings.lastPlayerCount)} · ${_difficultyName(t, settings.lastDifficulty)}',
                      onTap: () => context.push(
                        Routes.setup,
                        extra: LaunchMode.vsComputer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PrimaryTile(
                      icon: Icons.people_alt_outlined,
                      label: t.passAndPlay,
                      subtitle: '2 – 4',
                      onTap: () => context.push(
                        Routes.setup,
                        extra: LaunchMode.passAndPlay,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PrimaryTile(
                      icon: Icons.public,
                      label: t.playOnline,
                      subtitle: t.quickMatch,
                      onTap: () => context.push(Routes.online),
                    ),

                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: _SecondaryTile(
                            icon: Icons.group_outlined,
                            label: t.friends,
                            onTap: () => context.push(Routes.friends),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _SecondaryTile(
                            icon: Icons.chat_bubble_outline,
                            label: t.chats,
                            onTap: () => context.push(Routes.chats),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _SecondaryTile(
                            icon: Icons.school_outlined,
                            label: t.tutorial,
                            onTap: () => context.push(Routes.tutorial),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _difficultyName(L10n t, Difficulty d) => switch (d) {
        Difficulty.easy => t.difficultyEasy,
        Difficulty.medium => t.difficultyMedium,
        Difficulty.hard => t.difficultyHard,
        Difficulty.veryHard => t.difficultyVeryHard,
        Difficulty.master => t.difficultyMaster,
      };
}

/// A miniature board showing one of each win condition — teaches the game
/// before the player has read a word.
class _Logo extends StatelessWidget {
  const _Logo({required this.palette});

  final dynamic palette;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Shapes Game board',
        child: SizedBox(
          height: 96,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++) ...[
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    PieceIcon(
                      size: PieceSize.values[i % 3],
                      seat: i,
                      palette: palette,
                      extent: 46,
                    ),
                  ],
                ),
                if (i < 3) const SizedBox(width: 6),
              ],
            ],
          ),
        ),
      );
}

class _PrimaryTile extends StatelessWidget {
  const _PrimaryTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right,
                  color: scheme.onSurface.withValues(alpha: 0.4)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecondaryTile extends StatelessWidget {
  const _SecondaryTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Icon(icon, size: 26),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      );
}
