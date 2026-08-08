import 'dart:math';

import '../model/game_result.dart';
import '../model/game_state.dart';
import '../model/move.dart';
import '../rules/win_masks.dart';
import 'difficulty.dart';
import 'evaluation.dart';
import 'mcts.dart';
import 'negamax.dart';
import 'search_node.dart';
import 'tactics.dart';

/// A move choice plus enough context to explain it (used by hints and by the
/// post-game analysis).
class BotDecision {
  const BotDecision(this.move, {this.score = 0, this.reason, this.stats});
  final Move move;
  final int score;
  final HintReason? reason;
  final String? stats;
}

enum HintReason { winsNow, blocks, createsFork, developsThreat, positional }

/// The AI. One entry point for every difficulty and player count.
class Bot {
  Bot(this.profile, {Random? random}) : _random = random ?? Random();

  factory Bot.of(Difficulty d, {Random? random}) =>
      Bot(DifficultyProfile.of(d), random: random);

  final DifficultyProfile profile;
  final Random _random;

  /// Choose a move for the seat to move in [state].
  ///
  /// Returns null only when the seat has no legal move, which the rules
  /// engine already prevents by skipping such seats.
  BotDecision? decide(GameState state, {Duration? budgetOverride}) {
    if (state.isOver) return null;
    final legal = state.legalMoves();
    if (legal.isEmpty) return null;
    if (legal.length == 1) {
      return BotDecision(legal.first, reason: HintReason.positional);
    }

    final node = SearchNode.from(state);
    final seat = state.turn;
    final budget = budgetOverride ?? profile.budget;

    // --- tactical pre-layer ------------------------------------------------
    final tactic = Tactics.find(node, seat);

    if (tactic.kind == TacticKind.win && tactic.move != null) {
      if (profile.takesWins && _random.nextDouble() < profile.takeWinChance) {
        return BotDecision(tactic.move!,
            score: Eval.winScore, reason: HintReason.winsNow);
      }
    }

    if (tactic.kind == TacticKind.block &&
        tactic.move != null &&
        profile.blocksWins &&
        tactic.threatSeats.length == 1) {
      // A single opponent threatening on a single slot: the block is forced.
      final threatSlots = Tactics.threatSlots(node, seat);
      if (threatSlots.length == 1) {
        return BotDecision(tactic.move!, reason: HintReason.blocks);
      }
    }

    // --- search ------------------------------------------------------------
    //
    // Strength is set primarily by **search depth**, not by the time budget.
    // Budget alone does not work here: the game is small enough that every
    // tier finishes its search well inside its budget, so giving Master more
    // milliseconds than Hard changed nothing and the whole ladder collapsed
    // into a single strength.
    final blundering = profile.blunderRate > 0 &&
        _random.nextDouble() < profile.blunderRate;

    final ScoredMove? chosen = blundering
        ? _blunderMove(state, node, budget)
        : _bestMove(state, node, budget);

    if (chosen == null) {
      return BotDecision(legal[_random.nextInt(legal.length)]);
    }
    return BotDecision(
      chosen.move,
      score: chosen.score,
      reason: _explain(state, chosen.move, chosen.score),
    );
  }

  ScoredMove? _bestMove(GameState state, SearchNode node, Duration budget) {
    if (_useNegamax(state)) {
      final nm = Negamax(
        node,
        ttBits: profile.difficulty == Difficulty.master ? 20 : 18,
      )..seesForks = profile.seesForks;
      return nm.search(budget, maxDepth: profile.maxDepth);
    }
    return _mcts(node).search(budget, maxSimulations: profile.maxSimulations);
  }

  /// A deliberately inferior move, chosen from the top N rather than at
  /// random — a random move reads as broken, a slightly worse one reads as
  /// human.
  ScoredMove? _blunderMove(GameState state, SearchNode node, Duration budget) {
    final ranked = _useNegamax(state)
        ? (Negamax(node, ttBits: 16)..seesForks = profile.seesForks)
            .rankRootMoves(budget, depth: profile.blunderDepth)
        : _mcts(node).rankRootMoves(
            budget,
            maxSimulations: profile.maxSimulations ~/ 4,
          );
    if (ranked.isEmpty) return null;
    final n = profile.blunderRank.clamp(1, ranked.length);
    return ranked[_random.nextInt(n)];
  }

  bool _useNegamax(GameState state) =>
      state.playerCount == 2 && !state.config.teams;

  MctsSearch _mcts(SearchNode node) {
    final mcts = MctsSearch(node, random: _random);
    if (profile.difficulty == Difficulty.easy) {
      // Weak rollouts as well as few of them, so Easy is beatable at 3-4
      // players too — not just at 2.
      mcts
        ..playoutWinChance = 0.35
        ..playoutBlockChance = 0.10;
    } else if (profile.difficulty == Difficulty.medium) {
      mcts
        ..playoutWinChance = 0.7
        ..playoutBlockChance = 0.45;
    }
    return mcts;
  }

  HintReason _explain(GameState state, Move move, int score) {
    if (score >= Eval.winScore - 64) return HintReason.winsNow;
    final threats = Tactics.threatSlots(SearchNode.from(state), state.turn);
    if (threats.contains(move.slot)) return HintReason.blocks;

    final after = state.applyUnchecked(move);
    final myWins = after.winningMovesFor(state.turn);
    if (myWins.length >= 2) return HintReason.createsFork;
    if (myWins.length == 1) return HintReason.developsThreat;
    return HintReason.positional;
  }

  /// Full-strength analysis of one position, for hints and post-game review.
  static BotDecision? analyse(
    GameState state, {
    Duration budget = const Duration(milliseconds: 600),
  }) =>
      Bot(DifficultyProfile.of(Difficulty.master)).decide(
        state,
        budgetOverride: budget,
      );

  /// Ranked moves for a position, best first.
  static List<ScoredMove> rankAll(
    GameState state, {
    Duration budget = const Duration(milliseconds: 400),
  }) {
    final node = SearchNode.from(state);
    if (state.playerCount == 2 && !state.config.teams) {
      return Negamax(node).rankRootMoves(budget, depth: 6);
    }
    return MctsSearch(node).rankRootMoves(budget);
  }

  /// Which win pattern a move would complete, if any. Used by the hint text.
  static WinPattern? completingPattern(GameState state, Move move) {
    if (!state.isLegal(move)) return null;
    final after = state.applyUnchecked(move);
    final r = after.result;
    if (r is WinResult) return r.patterns.first;
    return null;
  }
}
