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
  });

  final Difficulty difficulty;

  /// Wall-clock thinking budget. Budget rather than node count, so an old
  /// low-end Android and a new iPhone play at the same strength.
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

  final int maxDepth;

  static const _profiles = <Difficulty, DifficultyProfile>{
    Difficulty.easy: DifficultyProfile(
      difficulty: Difficulty.easy,
      budget: Duration(milliseconds: 150),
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
    ),
    Difficulty.medium: DifficultyProfile(
      difficulty: Difficulty.medium,
      budget: Duration(milliseconds: 350),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.25,
      blunderRank: 4,
      seesForks: false,
      useOpeningBook: false,
      maxDepth: 4,
    ),
    Difficulty.hard: DifficultyProfile(
      difficulty: Difficulty.hard,
      budget: Duration(milliseconds: 800),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.06,
      blunderRank: 2,
      seesForks: true,
      useOpeningBook: false,
    ),
    Difficulty.veryHard: DifficultyProfile(
      difficulty: Difficulty.veryHard,
      budget: Duration(milliseconds: 1500),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.0,
      blunderRank: 1,
      seesForks: true,
      useOpeningBook: true,
    ),
    Difficulty.master: DifficultyProfile(
      difficulty: Difficulty.master,
      budget: Duration(milliseconds: 2500),
      takesWins: true,
      blocksWins: true,
      blunderRate: 0.0,
      blunderRank: 1,
      seesForks: true,
      useOpeningBook: true,
    ),
  };

  static DifficultyProfile of(Difficulty d) => _profiles[d]!;

  DifficultyProfile copyWith({Duration? budget, int? maxDepth}) =>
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
