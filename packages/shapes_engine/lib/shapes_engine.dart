/// Pure-Dart rules engine and AI for the Shapes Game.
///
/// A 3x3 board where every cell has three concentric slots (small / medium /
/// large). 2-4 players, 9 pieces each (3 per size). See `docs/02-rules-spec.md`
/// for the normative rules description.
library;

export 'src/ai/bot.dart';
export 'src/ai/difficulty.dart';
export 'src/ai/evaluation.dart';
export 'src/ai/mcts.dart';
export 'src/ai/negamax.dart';
export 'src/ai/search_node.dart';
export 'src/ai/tactics.dart';
export 'src/model/game_config.dart';
export 'src/model/game_result.dart';
export 'src/model/game_state.dart';
export 'src/model/move.dart';
export 'src/model/piece_size.dart';
export 'src/rules/bits.dart';
export 'src/rules/rules.dart';
export 'src/rules/serialization.dart';
export 'src/rules/symmetry.dart';
export 'src/rules/win_masks.dart';
