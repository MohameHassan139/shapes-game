import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/router.dart';
import '../../core/feedback.dart';
import '../../core/settings.dart';
import '../game/controller/game_controller.dart';
import '../game/flame/shapes_flame_game.dart';

/// One tutorial step: a pre-set board and the move the player must find.
class _Step {
  const _Step({
    required this.slots,
    required this.expected,
    this.anyLegal = false,
  });

  /// slot -> seat
  final Map<int, int> slots;
  final Move? expected;

  /// First step: any legal placement counts.
  final bool anyLegal;
}

/// Five interactive steps, each a real board the player must actually
/// complete. Three simultaneous win conditions is a lot to absorb; without
/// this most new players never discover conditions 2 and 3.
final _steps = <_Step>[
  // 1. Place a piece — anything goes.
  const _Step(slots: {}, expected: null, anyLegal: true),
  // 2. Same size in a line.
  _Step(
    slots: {slotOf(0, 0): 0, slotOf(1, 0): 0, slotOf(4, 2): 1, slotOf(8, 1): 1},
    expected: const Move(2, PieceSize.small),
  ),
  // 3. Ascending order along the diagonal.
  _Step(
    slots: {slotOf(0, 0): 0, slotOf(4, 1): 0, slotOf(2, 2): 1, slotOf(6, 0): 1},
    expected: const Move(8, PieceSize.large),
  ),
  // 4. All three sizes nested in one cell.
  _Step(
    slots: {slotOf(4, 0): 0, slotOf(4, 1): 0, slotOf(0, 2): 1, slotOf(8, 2): 1},
    expected: const Move(4, PieceSize.large),
  ),
  // 5. Block: seat 1 wins next turn unless the player takes the slot.
  _Step(
    slots: {slotOf(3, 1): 1, slotOf(4, 1): 1, slotOf(0, 0): 0, slotOf(8, 0): 0},
    expected: const Move(5, PieceSize.medium),
  ),
];

/// A controller that accepts only the step's intended move.
class _TutorialController extends GameController {
  _TutorialController(this._step)
      : _state = GameState.fromSlots(GameConfig.twoPlayer, _step.slots);

  final _Step _step;
  GameState _state;
  final _meta = const GameMeta(
    seats: [
      SeatInfo(seat: 0, name: 'You'),
      SeatInfo(seat: 1, name: 'Red'),
    ],
    controlledSeats: {0},
  );

  bool solved = false;

  @override
  GameState get state => _state;

  @override
  GameMeta get meta => _meta;

  @override
  Future<MoveOutcome> submit(Move move) async {
    if (_state.isOver) return const MoveOutcome.rejected(MoveRejection.gameOver);
    if (!_state.isLegal(move)) {
      return const MoveOutcome.rejected(MoveRejection.illegal);
    }
    if (!_step.anyLegal && move != _step.expected) {
      // Wrong move: bounce it rather than letting the lesson drift.
      return const MoveOutcome.rejected(MoveRejection.illegal, 'wrong-move');
    }
    _state = _state.apply(move);
    solved = true;
    notifyListeners();
    return const MoveOutcome.accepted();
  }
}

class TutorialScreen extends ConsumerStatefulWidget {
  const TutorialScreen({super.key});

  @override
  ConsumerState<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends ConsumerState<TutorialScreen> {
  int _index = 0;
  late _TutorialController _controller;
  late ShapesFlameGame _game;

  @override
  void initState() {
    super.initState();
    _build();
  }

  void _build() {
    final settings = ref.read(settingsProvider);
    _controller = _TutorialController(_steps[_index])
      ..addListener(_onChanged);
    _game = ShapesFlameGame(
      controller: _controller,
      palette: settings.palette,
      colourblindMarks: settings.colourblindMarks,
      reduceMotion: settings.reduceMotion,
      onFeedback: (e) => ref.read(feedbackProvider).board(e),
    );
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _next() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    if (_index >= _steps.length - 1) {
      ref.read(settingsProvider.notifier).setTutorialDone(true);
      context.go(Routes.home);
      return;
    }
    setState(() {
      _index++;
      _build();
    });
  }

  void _skip() {
    ref.read(settingsProvider.notifier).setTutorialDone(true);
    context.go(Routes.home);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final (title, body) = switch (_index) {
      0 => (t.tutorialStep1Title, t.tutorialStep1Body),
      1 => (t.tutorialStep2Title, t.tutorialStep2Body),
      2 => (t.tutorialStep3Title, t.tutorialStep3Body),
      3 => (t.tutorialStep4Title, t.tutorialStep4Body),
      _ => (t.tutorialStep5Title, t.tutorialStep5Body),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text('${t.tutorial}  ${_index + 1}/${_steps.length}'),
        actions: [
          TextButton(onPressed: _skip, child: Text(t.skip)),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            LinearProgressIndicator(value: (_index + 1) / _steps.length),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Column(
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(body, textAlign: TextAlign.center),
                ],
              ),
            ),
            Expanded(child: GameWidget(game: _game)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _controller.solved ? _next : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: Text(
                  _index >= _steps.length - 1 ? t.tutorialComplete : t.next,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
