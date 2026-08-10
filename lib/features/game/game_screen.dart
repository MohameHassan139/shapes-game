import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/feedback.dart';
import '../../core/settings.dart';
import '../common/game_backdrop.dart';
import '../online/online_game_controller.dart';
import '../setup/game_launch.dart';
import 'controller/game_controller.dart';
import 'controller/local_game_controller.dart';
import 'flame/shapes_flame_game.dart';
import 'widgets/game_hud.dart';
import 'widgets/result_sheet.dart';

class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key, required this.launch});

  final GameLaunch launch;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  late final GameController _controller;
  late final ShapesFlameGame _game;
  bool _resultShown = false;
  bool _followingRematch = false;

  bool get _isOnline => widget.launch.mode == LaunchMode.online;

  @override
  void initState() {
    super.initState();
    _controller = _buildController();
    final settings = ref.read(settingsProvider);
    _game = ShapesFlameGame(
      controller: _controller,
      palette: settings.palette,
      colourblindMarks: settings.colourblindMarks,
      reduceMotion: settings.reduceMotion,
      onFeedback: (e) => ref.read(feedbackProvider).board(e),
    );
    _controller.addListener(_onStateChanged);
  }

  GameController _buildController() {
    if (widget.launch.mode == LaunchMode.online) {
      return OnlineGameController(
        gameId: widget.launch.onlineGameId!,
        localSeat: widget.launch.localSeat,
        config: widget.launch.config,
        initialSeats: widget.launch.seats,
      );
    }
    return LocalGameController(
      config: widget.launch.config,
      seats: widget.launch.seats,
      allowUndo: widget.launch.mode != LaunchMode.online,
      allowHints: true,
      startingSeat: widget.launch.startingSeat,
    );
  }

  void _onStateChanged() {
    if (!mounted) return;
    _maybeFollowRematch();
    if (_controller.state.isOver && !_resultShown) {
      _resultShown = true;
      _recordOutcome();
      // Let the win animation play before the sheet covers the board.
      Future<void>.delayed(
        ref.read(settingsProvider).reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 1100),
        _showResult,
      );
    }
    if (!_controller.state.isOver) _resultShown = false;
    setState(() {});
  }

  /// Moves this device onto the rematch the host created.
  ///
  /// Routes via the lobby rather than straight to a new board: the rematch
  /// rotates the seat order, so which seat this player holds is a property of
  /// the new game document, and the lobby already resolves that from the
  /// snapshot. Building a `GameLaunch` from the old seats here would sit
  /// everyone in the wrong chair.
  ///
  /// Replaces the route so an evening of rematches does not pile up a back
  /// stack of finished games.
  void _maybeFollowRematch() {
    final next = _controller.meta.rematchGameId;
    if (next == null || _followingRematch) return;
    _followingRematch = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The result sheet is a modal route of its own and would otherwise be
      // stranded over the new board. Ask the navigator what is actually on
      // top rather than tracking it ourselves: a flag is set before the sheet
      // has been pushed, so in that window a blind pop would tear down the
      // game route itself and then push onto a dead context — which surfaces
      // as an exception during unmount rather than anywhere near here.
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        Navigator.of(context).pop();
      }
      if (mounted) context.pushReplacement('${Routes.room}/$next');
    });
  }

  /// Unlocks the next difficulty tier when the player beats the current one.
  void _recordOutcome() {
    if (widget.launch.mode != LaunchMode.vsComputer) return;
    final result = _controller.state.result;
    if (result == null) return;
    final winner = result.winnerSeat;
    if (winner == null || !_controller.meta.controls(winner)) return;
    final botLevel = _controller.meta.seats
        .firstWhere((s) => s.isBot, orElse: () => _controller.meta.seats.first)
        .botLevel;
    if (botLevel != null) {
      ref.read(settingsProvider.notifier).recordAiWin(botLevel);
    }
  }

  Future<void> _showResult() async {
    if (!mounted || !_controller.state.isOver || _followingRematch) return;
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      // The sheet paints its own gradient and confetti layer, so the default
      // surface would clip the celebration.
      backgroundColor: Colors.transparent,
      builder: (_) => ResultSheet(
        state: _controller.state,
        meta: _controller.meta,
        supportsRematch: _controller.supportsRematch,
        // Online, "play again" is a vote, not a restart: the sheet stays up
        // showing that we are waiting on the other players, and the screen
        // navigates once the host has actually created the new game.
        rematchNeedsAgreement: _isOnline,
        onRematch: () {
          if (_isOnline) {
            _controller.requestRematch();
            return;
          }
          Navigator.of(context).pop();
          _resultShown = false;
          _controller.requestRematch();
        },
        onHome: () {
          Navigator.of(context).pop();
          if (context.mounted) context.go(Routes.home);
        },
      ),
    );
  }

  Future<void> _hint() async {
    final decision = await _controller.hint();
    if (decision == null || !mounted) return;
    _game.showHint(decision.move);
    final t = L10n.of(context);
    final text = switch (decision.reason) {
      HintReason.winsNow => t.hintWinsNow,
      HintReason.blocks => t.hintBlocks,
      HintReason.createsFork => t.hintFork,
      HintReason.developsThreat => t.hintThreat,
      _ => t.hintPositional,
    };
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        duration: const Duration(seconds: 3),
      ));
  }

  Future<bool> _confirmLeave() async {
    if (_controller.state.isOver) return true;
    final t = L10n.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.quitGame),
        // Online there is a real person on the other end, and walking away
        // ends their game too — say so before it happens, not after.
        content: Text(_isOnline ? t.leaveGameForfeits : t.quitConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isOnline ? t.resign : t.quitGame),
          ),
        ],
      ),
    );
    if (leave != true) return false;

    // Forfeit rather than vanish. Abandoning the document would leave the
    // opponent watching a board that can never move again.
    if (_isOnline && !_controller.state.isOver) {
      await _controller.resign();
    }
    return true;
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onStateChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    _game
      ..palette = settings.palette
      ..colourblindMarks = settings.colourblindMarks
      ..reduceMotion = settings.reduceMotion;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && mounted) {
          if (context.mounted) context.go(Routes.home);
        }
      },
      child: Scaffold(
        body: GameBackdrop(
          palette: settings.palette,
          animate: false, // the board is the focus during play
          density: 5,
          child: SafeArea(
          child: Column(
            children: [
              GameHud(
                state: _controller.state,
                meta: _controller.meta,
                palette: settings.palette,
                onMenu: () async {
                  if (await _confirmLeave() && context.mounted) {
                    context.go(Routes.home);
                  }
                },
              ),
              Expanded(
                child: Stack(
                  children: [
                    GameWidget(game: _game),
                    if (_controller.meta.connection ==
                        NetStatus.reconnecting)
                      const _ConnectionBanner(),
                  ],
                ),
              ),
              _ActionBar(
                controller: _controller,
                onHint: _hint,
                onUndo: () => _controller.undo(),
                onResign: () async {
                  final t = L10n.of(context);
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      content: Text(t.resignConfirm),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: Text(t.cancel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: Text(t.resign),
                        ),
                      ],
                    ),
                  );
                  if (yes ?? false) await _controller.resign();
                },
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner();

  @override
  Widget build(BuildContext context) => Positioned(
        top: 8,
        left: 16,
        right: 16,
        child: Material(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Text(L10n.of(context).reconnecting),
              ],
            ),
          ),
        ),
      );
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.controller,
    required this.onHint,
    required this.onUndo,
    required this.onResign,
  });

  final GameController controller;
  final Future<void> Function() onHint;
  final VoidCallback onUndo;
  final Future<void> Function() onResign;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final over = controller.state.isOver;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _Action(
            icon: Icons.undo,
            label: t.undo,
            enabled: controller.canUndo && !over,
            onTap: onUndo,
          ),
          _Action(
            icon: Icons.lightbulb_outline,
            label: t.hint,
            enabled: controller.canHint && controller.isMyTurn && !over,
            onTap: onHint,
          ),
          _Action(
            icon: Icons.flag_outlined,
            label: t.resign,
            enabled: !over,
            onTap: onResign,
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: enabled
                    ? scheme.onSurface
                    : scheme.onSurface.withValues(alpha: 0.28),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: enabled
                      ? scheme.onSurface.withValues(alpha: 0.75)
                      : scheme.onSurface.withValues(alpha: 0.28),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
