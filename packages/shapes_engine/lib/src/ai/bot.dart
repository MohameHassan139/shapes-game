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
    final ranked = _rank(state, node, budget);
    if (ranked.isEmpty) return BotDecision(legal[_random.nextInt(legal.length)]);

    final chosen = _applyBlunder(ranked);
    return BotDecision(
      chosen.move,
      score: chosen.score,
      reason: _explain(state, chosen.move, chosen.score),
    );
  }

  List<ScoredMove> _rank(GameState state, SearchNode node, Duration budget) {
    if (state.playerCount == 2 && !state.config.teams) {
      final nm = Negamax(node, ttBits: profile.difficulty == Difficulty.master ? 20 : 18)
        ..seesForks = profile.seesForks;
      if (profile.blunderRate <= 0) {
        final best = nm.search(budget, maxDepth: profile.maxDepth);
        return best == null ? const [] : [best];
      }
      // Lower tiers need a ranked list so they can blunder plausibly.
      final depth = profile.difficulty == Difficulty.easy ? 1 : 3;
      return nm.rankRootMoves(budget, depth: depth);
    }

    final mcts = MctsSearch(node, random: _random);
    if (profile.difficulty == Difficulty.easy) {
      mcts
        ..playoutWinChance = 0.4
        ..playoutBlockChance = 0.15;
    }
    if (profile.blunderRate <= 0) {
      final best = mcts.search(budget);
      return best == null ? const [] : [best];
    }
    return mcts.rankRootMoves(budget);
  }

  ScoredMove _applyBlunder(List<ScoredMove> ranked) {
    if (profile.blunderRate <= 0 || ranked.length == 1) return ranked.first;
    if (_random.nextDouble() >= profile.blunderRate) return ranked.first;
    // Choose from the top N rather than at random: a random move reads as
    // broken, a slightly inferior one reads as human.
    final n = profile.blunderRank.clamp(1, ranked.length);
    return ranked[_random.nextInt(n)];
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
