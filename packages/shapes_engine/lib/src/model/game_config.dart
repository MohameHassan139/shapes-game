import 'package:meta/meta.dart';

import '../rules/win_masks.dart';

/// Which win conditions are enabled. All three on is the standard game.
@immutable
class WinConditions {
  const WinConditions({
    this.sameSize = true,
    this.ordered = true,
    this.concentric = true,
  });

  final bool sameSize;
  final bool ordered;
  final bool concentric;

  static const standard = WinConditions();

  bool allows(WinKind kind) => switch (kind) {
        WinKind.sameSize => sameSize,
        WinKind.ordered => ordered,
        WinKind.concentric => concentric,
      };

  /// At least one condition must be enabled or the game can never end in a win.
  bool get isValid => sameSize || ordered || concentric;

  Map<String, Object?> toMap() => {
        'sameSize': sameSize,
        'ordered': ordered,
        'concentric': concentric,
      };

  factory WinConditions.fromMap(Map<String, Object?> m) => WinConditions(
        sameSize: m['sameSize'] as bool? ?? true,
        ordered: m['ordered'] as bool? ?? true,
        concentric: m['concentric'] as bool? ?? true,
      );

  @override
  bool operator ==(Object other) =>
      other is WinConditions &&
      other.sameSize == sameSize &&
      other.ordered == ordered &&
      other.concentric == concentric;

  @override
  int get hashCode =>
      Object.hash(sameSize, ordered, concentric);
}

/// Everything that defines a game's rules, fixed for its whole duration.
@immutable
class GameConfig {
  const GameConfig({
    this.playerCount = 2,
    this.conditions = WinConditions.standard,
    this.teams = false,
  }) : assert(playerCount >= 2 && playerCount <= 4);

  /// 2, 3, or 4.
  final int playerCount;

  final WinConditions conditions;

  /// 2v2: seats 0+2 play against seats 1+3. Only valid at [playerCount] 4.
  final bool teams;

  static const twoPlayer = GameConfig();
  static const threePlayer = GameConfig(playerCount: 3);
  static const fourPlayer = GameConfig(playerCount: 4);

  /// Seats that share a win with [seat]. Just [seat] itself unless [teams].
  List<int> alliesOf(int seat) {
    if (!teams || playerCount != 4) return [seat];
    return seat.isEven ? const [0, 2] : const [1, 3];
  }

  int teamOf(int seat) => (teams && playerCount == 4) ? seat % 2 : seat;

  GameConfig copyWith({
    int? playerCount,
    WinConditions? conditions,
    bool? teams,
  }) =>
      GameConfig(
        playerCount: playerCount ?? this.playerCount,
        conditions: conditions ?? this.conditions,
        teams: teams ?? this.teams,
      );

  Map<String, Object?> toMap() => {
        'playerCount': playerCount,
        'conditions': conditions.toMap(),
        'teams': teams,
      };

  factory GameConfig.fromMap(Map<String, Object?> m) => GameConfig(
        playerCount: (m['playerCount'] as num?)?.toInt() ?? 2,
        conditions: m['conditions'] == null
            ? WinConditions.standard
            : WinConditions.fromMap(
                Map<String, Object?>.from(m['conditions'] as Map)),
        teams: m['teams'] as bool? ?? false,
      );

  @override
  bool operator ==(Object other) =>
      other is GameConfig &&
      other.playerCount == playerCount &&
      other.conditions == conditions &&
      other.teams == teams;

  @override
  int get hashCode => Object.hash(playerCount, conditions, teams);
}
