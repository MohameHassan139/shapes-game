import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/feedback.dart';
import '../../core/settings.dart';
import '../common/game_backdrop.dart';
import '../common/juicy_button.dart';
import '../game/render/piece_painter.dart';
import 'game_launch.dart';

/// Player count and difficulty are chosen **independently**, so every one of
/// the 15 combinations ("2 players hard", "4 players master", …) is reachable.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key, required this.mode});

  final LaunchMode mode;

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  late int _playerCount;
  late Difficulty _difficulty;
  var _conditions = WinConditions.standard;
  var _teams = false;
  int? _turnSeconds;
  var _showAdvanced = false;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _playerCount = s.lastPlayerCount;
    _difficulty = s.lastDifficulty;
  }

  bool get _vsComputer => widget.mode == LaunchMode.vsComputer;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final palette = ref.watch(paletteProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(_vsComputer ? t.vsComputer : t.passAndPlay),
      ),
      body: GameBackdrop(
        palette: palette,
        animate: false,
        density: 5,
        child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _SectionLabel(t.players),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final n in [2, 3, 4]) ...[
                  Expanded(
                    child: _CountChip(
                      count: n,
                      selected: _playerCount == n,
                      palette: palette,
                      subtitle: _vsComputer
                          ? t.youPlusBots(n - 1)
                          : t.playerCountLabel(n),
                      onTap: () {
                        ref.read(feedbackProvider).tap();
                        setState(() {
                          _playerCount = n;
                          if (n != 4) _teams = false;
                        });
                      },
                    ),
                  ),
                  if (n != 4) const SizedBox(width: 10),
                ],
              ],
            ),

            if (_vsComputer) ...[
              const SizedBox(height: 28),
              _SectionLabel(t.difficulty),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    for (final d in Difficulty.values)
                      _DifficultyRow(
                        difficulty: d,
                        selected: _difficulty == d,
                        onTap: () {
                          ref.read(feedbackProvider).tap();
                          setState(() => _difficulty = d);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _SectionLabel(t.opponents),
              const SizedBox(height: 10),
              _OpponentPreview(
                playerCount: _playerCount,
                difficulty: _difficulty,
                palette: palette,
              ),
            ],

            const SizedBox(height: 24),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(t.advanced),
                    trailing: Icon(_showAdvanced
                        ? Icons.expand_less
                        : Icons.expand_more),
                    onTap: () => setState(() => _showAdvanced = !_showAdvanced),
                  ),
                  if (_showAdvanced) ...[
                    const Divider(height: 1),
                    ListTile(
                      title: Text(t.turnTimer),
                      trailing: DropdownButton<int?>(
                        value: _turnSeconds,
                        underline: const SizedBox.shrink(),
                        items: [
                          DropdownMenuItem(value: null, child: Text(t.timerOff)),
                          for (final s in [10, 30, 60, 120])
                            DropdownMenuItem(
                                value: s, child: Text(t.timerSeconds(s))),
                        ],
                        onChanged: (v) => setState(() => _turnSeconds = v),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(t.winConditions,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                    _ConditionSwitch(
                      label: t.conditionSameSize,
                      value: _conditions.sameSize,
                      onChanged: (v) => _setCondition(sameSize: v),
                    ),
                    _ConditionSwitch(
                      label: t.conditionOrdered,
                      value: _conditions.ordered,
                      onChanged: (v) => _setCondition(ordered: v),
                    ),
                    _ConditionSwitch(
                      label: t.conditionConcentric,
                      value: _conditions.concentric,
                      onChanged: (v) => _setCondition(concentric: v),
                    ),
                    if (_playerCount == 4) ...[
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(t.teamsMode),
                        value: _teams,
                        onChanged: (v) => setState(() => _teams = v),
                      ),
                    ],
                  ],
                ],
              ),
            ),

            const SizedBox(height: 28),
            JuicyButton(
              label: t.start,
              icon: Icons.play_arrow_rounded,
              color: scheme.primary,
              height: 68,
              fontSize: 22,
              onPressed: _start,
            ),
            const SizedBox(height: 8),
          ],
        ),
        ),
      ),
    );
  }

  void _setCondition({bool? sameSize, bool? ordered, bool? concentric}) {
    final next = WinConditions(
      sameSize: sameSize ?? _conditions.sameSize,
      ordered: ordered ?? _conditions.ordered,
      concentric: concentric ?? _conditions.concentric,
    );
    if (!next.isValid) {
      // Turning off the last condition would make the game unwinnable.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(L10n.of(context).conditionsAtLeastOne)),
        );
      return;
    }
    setState(() => _conditions = next);
  }

  void _start() {
    final notifier = ref.read(settingsProvider.notifier)
      ..rememberSetup(_playerCount, _difficulty);
    // Alternate who opens. Moving first is a proven forced win at 2 players,
    // so always letting the human start makes every difficulty beatable.
    final startingSeat = notifier.nextStartingSeat(_playerCount);
    final launch = GameLaunch(
      mode: widget.mode,
      config: GameConfig(
        playerCount: _playerCount,
        conditions: _conditions,
        teams: _teams && _playerCount == 4,
      ),
      seats: GameLaunch.offlineSeats(
        mode: widget.mode,
        playerCount: _playerCount,
        difficulty: _difficulty,
        humanName: 'You',
      ),
      turnSeconds: _turnSeconds,
      startingSeat: startingSeat,
    );
    context.pushReplacement(Routes.game, extra: launch);
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      );
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.count,
    required this.selected,
    required this.subtitle,
    required this.palette,
    required this.onTap,
  });

  final int count;
  final bool selected;
  final String subtitle;
  final dynamic palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: subtitle,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              // Show one piece per seat colour: the count is also the roster.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < count; i++)
                    PieceIcon(
                      size: PieceSize.medium,
                      seat: i,
                      palette: palette,
                      extent: count == 4 ? 18 : 22,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$count',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w800, height: 1),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: scheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DifficultyRow extends StatelessWidget {
  const _DifficultyRow({
    required this.difficulty,
    required this.selected,
    required this.onTap,
  });

  final Difficulty difficulty;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final (name, desc) = switch (difficulty) {
      Difficulty.easy => (t.difficultyEasy, t.difficultyEasyDesc),
      Difficulty.medium => (t.difficultyMedium, t.difficultyMediumDesc),
      Difficulty.hard => (t.difficultyHard, t.difficultyHardDesc),
      Difficulty.veryHard => (t.difficultyVeryHard, t.difficultyVeryHardDesc),
      Difficulty.master => (t.difficultyMaster, t.difficultyMasterDesc),
    };
    return ListTile(
      onTap: onTap,
      selected: selected,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      // Plain language, never "search depth 12" — players cannot calibrate
      // against a number.
      subtitle: Text(desc),
    );
  }
}

class _OpponentPreview extends StatelessWidget {
  const _OpponentPreview({
    required this.playerCount,
    required this.difficulty,
    required this.palette,
  });

  final int playerCount;
  final Difficulty difficulty;
  final dynamic palette;

  @override
  Widget build(BuildContext context) {
    final personality = BotPersonality.forDifficulty(difficulty);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            for (var seat = 1; seat < playerCount; seat++) ...[
              Expanded(
                child: Column(
                  children: [
                    PieceIcon(
                      size: PieceSize.large,
                      seat: seat,
                      palette: palette,
                      extent: 40,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      playerCount > 2
                          ? '${personality.displayName} $seat'
                          : personality.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConditionSwitch extends StatelessWidget {
  const _ConditionSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => CheckboxListTile(
        dense: true,
        title: Text(label, style: const TextStyle(fontSize: 14)),
        value: value,
        onChanged: (v) => onChanged(v ?? false),
      );
}
