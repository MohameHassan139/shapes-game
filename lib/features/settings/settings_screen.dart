import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme/game_palette.dart';
import '../../core/settings.dart';
import '../../data/auth_repository.dart';
import '../game/render/piece_painter.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(t.settings)),
      body: ListView(
        children: [
          _Header(t.sound),
          SwitchListTile(
            title: Text(t.sound),
            value: s.sound,
            onChanged: notifier.setSound,
          ),
          SwitchListTile(
            title: Text(t.music),
            value: s.music,
            onChanged: notifier.setMusic,
          ),
          SwitchListTile(
            title: Text(t.haptics),
            value: s.haptics,
            onChanged: notifier.setHaptics,
          ),

          _Header(t.theme),
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final p in GamePalette.all)
                  _ThemeSwatch(
                    palette: p,
                    selected: s.themeId == p.id,
                    onTap: () => notifier.setTheme(p.id),
                  ),
              ],
            ),
          ),

          _Header(t.settings),
          SwitchListTile(
            title: Text(t.colourblindMode),
            subtitle: Text(t.colourblindModeDesc),
            value: s.colourblindMarks,
            onChanged: notifier.setColourblind,
          ),
          SwitchListTile(
            title: Text(t.reduceMotion),
            value: s.reduceMotion,
            onChanged: notifier.setReduceMotion,
          ),
          ListTile(
            title: Text(t.language),
            trailing: DropdownButton<String?>(
              value: s.localeCode,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: null, child: Text('System')),
                DropdownMenuItem(value: 'en', child: Text('English')),
                DropdownMenuItem(value: 'ar', child: Text('العربية')),
              ],
              onChanged: notifier.setLocale,
            ),
          ),

          _Header(t.friends),
          SwitchListTile(
            title: Text(t.presenceVisibility),
            value: s.presenceVisible,
            onChanged: notifier.setPresenceVisible,
          ),
          SwitchListTile(
            title: Text(t.allowSpectators),
            value: s.allowSpectators,
            onChanged: (v) {
              notifier.setAllowSpectators(v);
              ref.read(authRepositoryProvider)?.updateSettings(
                    allowSpectators: v,
                  );
            },
          ),
          SwitchListTile(
            // Off by default and deliberately so: an app that pairs strangers
            // and hands them a free-text box is an age-rating and safety
            // problem. Emotes and quick phrases always work.
            title: Text(t.allowStrangerChat),
            subtitle: Text(t.allowStrangerChatDesc),
            value: s.allowStrangerChat,
            onChanged: (v) {
              notifier.setAllowStrangerChat(v);
              ref.read(authRepositoryProvider)?.updateSettings(
                    allowStrangerChat: v,
                  );
            },
          ),

          _Header(t.about),
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: Text(t.tutorial),
            onTap: () => context.push(Routes.tutorial),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(t.privacyPolicy),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(t.termsOfService),
            onTap: () {},
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Version'),
            trailing: Text('1.0.0'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final GamePalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 86,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.boardSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : palette.boardEdge,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 4; i++)
                      PieceIcon(
                        size: PieceSize.values[i % 3],
                        seat: i,
                        palette: palette,
                        extent: 16,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  palette.id,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: palette.isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
