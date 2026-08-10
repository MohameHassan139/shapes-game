import 'package:meta/meta.dart';

/// The five tiers the player picks from. Difficulty and player count are
/// chosen independently, so all 15 combinations are reachable.
enum Difficulty {
  easy,
  medium,
  hard,
  veryHard,
  master;

  static Difficulty fromName(String s) =>
      Difficulty.values.firstWhere((d) => d.name == s, orElse: () => medium);
}

/// A difficulty is a profile, not a single dial.
@immutable
class DifficultyProfile {
  const DifficultyProfile({
    required this.difficulty,
    required this.budget,
    required this.takesWins,
    required this.blocksWins,
    required this.blunderRate,
    required this.blunderRank,
    required this.seesForks,
    required this.useOpeningBook,
    this.takeWinChance = 1.0,
    this.maxDepth = 40,
    this.maxSimulations = 40000,
    this.blunderDepth = 2,
  });

  final Difficulty difficulty;

  /// Wall-clock ceiling on thinking time.
  ///
  /// A ceiling, not the strength dial: [maxDepth] and [maxSimulations] are
  /// what separate the tiers, and at 2 players every tier finishes well inside
  /// its budget, so raising it buys nothing.
  ///
  /// It does bind at 3 and 4 players, where the branching factor is far higher
  /// — master used to spend 1.3 s per move there, which reads as the app
  /// having hung rather than as an opponent thinking. These ceilings are set
  /// to keep the worst case comfortably under a second; see the ladder bench
  /// for what that costs in strength (very little, and only at 4 players).
  final Duration budget;

  final bool takesWins;
  final bool blocksWins;

  /// Probability of deliberately choosing a non-best move.
  final double blunderRate;

  /// When blundering, choose from the top-N candidates rather than at random.
  /// Random moves read as broken; slightly inferior moves read as human.
  final int blunderRank;

  final bool seesForks;
  final bool useOpeningBook;

  /// Easy only sometimes notices a win that is right in front of it.
  final double takeWinChance;

  /// Search-depth cap. The primary strength dial at 2 players.
  final int maxDepth;

  /// Rollout cap for the 3- and 4-player MCTS. The strength dial there.
  final int maxSimulations;

  /// Depth used when producing the ranked list a blunder is drawn from.
  final int blunderDepth;

  static const _profiles = <Difficulty, DifficultyProfile>{
    Difficulty.easy: DifficultyProfile(
      difficulty: Difficulty.easy,
      budget: Duration(milliseconds: 100),
      takesWins: true,
      takeWinChance: 0.35,
      // Deliberately does not block. This is the single biggest lever for
      // making a bot beatable by a child, and it matches how beginners play.
      blocksWins: false,
      blunderRate: 0.55,
      blunderRank: 8,
      seesForks: false,
      useOpeningBook: false,
      maxDepth: 2,
      maxSimulations: 80,
      blunderDepth: 1,
    ),
    Difficulty.medium: DifficultyProfile(
      difficulty: Difficulty.medium,
      budget: Duration(milliseconds: 200),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.30,
      blunderRank: 4,
      seesForks: false,
      useOpeningBook: false,
      maxDepth: 4,
      maxSimulations: 600,
      blunderDepth: 2,
    ),
    Difficulty.hard: DifficultyProfile(
      difficulty: Difficulty.hard,
      budget: Duration(milliseconds: 300),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.10,
      blunderRank: 3,
      seesForks: true,
      useOpeningBook: false,
      maxDepth: 6,
      maxSimulations: 5000,
      blunderDepth: 3,
    ),
    Difficulty.veryHard: DifficultyProfile(
      difficulty: Difficulty.veryHard,
      budget: Duration(milliseconds: 450),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.02,
      blunderRank: 2,
      seesForks: true,
      useOpeningBook: true,
      maxDepth: 12,
      maxSimulations: 25000,
      blunderDepth: 4,
    ),
    Difficulty.master: DifficultyProfile(
      difficulty: Difficulty.master,
      budget: Duration(milliseconds: 700),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.0,
      blunderRank: 1,
      seesForks: true,
      useOpeningBook: true,
      // Unbounded: search to the end of the game if the budget allows.
      maxDepth: 40,
      maxSimulations: 120000,
    ),
  };

  static DifficultyProfile of(Difficulty d) => _profiles[d]!;

  DifficultyProfile copyWith({
    Duration? budget,
    int? maxDepth,
    int? maxSimulations,
  }) =>
      DifficultyProfile(
        difficulty: difficulty,
        budget: budget ?? this.budget,
        takesWins: takesWins,
        blocksWins: blocksWins,
        blunderRate: blunderRate,
        blunderRank: blunderRank,
        seesForks: seesForks,
        useOpeningBook: useOpeningBook,
        takeWinChance: takeWinChance,
        maxDepth: maxDepth ?? this.maxDepth,
        maxSimulations: maxSimulations ?? this.maxSimulations,
        blunderDepth: blunderDepth,
      );
}

/// Cosmetic bot identities. Same engine, different eval bias — it turns a
/// slider into a roster of opponents.
enum BotPersonality {
  pip(Difficulty.easy, 'Pip'),
  blocky(Difficulty.medium, 'Blocky'),
  ladder(Difficulty.hard, 'Ladder'),
  nest(Difficulty.veryHard, 'Nest'),
  prime(Difficulty.master, 'Prime');

  const BotPersonality(this.difficulty, this.displayName);

  final Difficulty difficulty;
  final String displayName;

  static BotPersonality forDifficulty(Difficulty d) =>
      BotPersonality.values.firstWhere((p) => p.difficulty == d);
}
