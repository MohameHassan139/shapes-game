import 'package:meta/meta.dart';

import '../rules/win_masks.dart';

enum ForfeitReason { resign, timeout, disconnect, abandoned }

/// How a game ended.
@immutable
sealed class GameResult {
  const GameResult();

  /// The winning seat, or null for a draw.
  int? get winnerSeat;

  Map<String, Object?> toMap();

  static GameResult? fromMap(Map<String, Object?>? m) {
    if (m == null) return null;
    return switch (m['type'] as String?) {
      'win' => WinResult(
          seat: (m['seat'] as num).toInt(),
          patternIds: ((m['patternIds'] as List?) ?? const [])
              .map((e) => (e as num).toInt())
              .toList(),
        ),
      'draw' => const DrawResult(),
      'forfeit' => ForfeitResult(
          seat: (m['seat'] as num).toInt(),
          winnerSeat: (m['winnerSeat'] as num?)?.toInt(),
          reason: ForfeitReason.values.firstWhere(
            (r) => r.name == m['reason'],
            orElse: () => ForfeitReason.resign,
          ),
        ),
      _ => null,
    };
  }
}

@immutable
class WinResult extends GameResult {
  const WinResult({required this.seat, required this.patternIds});

  final int seat;

  /// Indices into [kWinPatterns]. More than one when a single placement
  /// closed several patterns at once.
  final List<int> patternIds;

  @override
  int? get winnerSeat => seat;

  List<WinPattern> get patterns =>
      patternIds.map((id) => kWinPatterns[id]).toList(growable: false);

  /// Slots to highlight in the win animation, de-duplicated.
  List<int> get slots {
    final seen = <int>{};
    for (final p in patterns) {
      seen.addAll(p.slots);
    }
    return seen.toList(growable: false);
  }

  /// The headline kind. When several fired, prefers the rarer condition,
  /// because that is the more interesting thing to tell the player about.
  WinKind get kind {
    final kinds = patterns.map((p) => p.kind).toSet();
    if (kinds.contains(WinKind.concentric)) return WinKind.concentric;
    if (kinds.contains(WinKind.ordered)) return WinKind.ordered;
    return WinKind.sameSize;
  }

  bool get isMultiPattern => patternIds.length > 1;

  @override
  Map<String, Object?> toMap() =>
      {'type': 'win', 'seat': seat, 'patternIds': patternIds};

  @override
  bool operator ==(Object other) =>
      other is WinResult &&
      other.seat == seat &&
      other.patternIds.length == patternIds.length &&
      other.patternIds.every(patternIds.contains);

  @override
  int get hashCode => Object.hash(seat, Object.hashAllUnordered(patternIds));

  @override
  String toString() => 'WinResult(seat $seat, $kind)';
}

@immutable
class DrawResult extends GameResult {
  const DrawResult();

  @override
  int? get winnerSeat => null;

  @override
  Map<String, Object?> toMap() => {'type': 'draw'};

  @override
  bool operator ==(Object other) => other is DrawResult;

  @override
  int get hashCode => 0x11A2;

  @override
  String toString() => 'DrawResult()';
}

/// Online only. [seat] gave up; [winnerSeat] is set when exactly one seat
/// remained (a 2-player game), and null otherwise.
@immutable
class ForfeitResult extends GameResult {
  const ForfeitResult({
    required this.seat,
    required this.reason,
    this.winnerSeat,
  });

  final int seat;
  final ForfeitReason reason;

  @override
  final int? winnerSeat;

  @override
  Map<String, Object?> toMap() => {
        'type': 'forfeit',
        'seat': seat,
        'winnerSeat': winnerSeat,
        'reason': reason.name,
      };

  @override
  bool operator ==(Object other) =>
      other is ForfeitResult &&
      other.seat == seat &&
      other.reason == reason &&
      other.winnerSeat == winnerSeat;

  @override
  int get hashCode => Object.hash(seat, reason, winnerSeat);

  @override
  String toString() => 'ForfeitResult(seat $seat, ${reason.name})';
}
