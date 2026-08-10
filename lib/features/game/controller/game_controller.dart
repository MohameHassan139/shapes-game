import 'package:flutter/foundation.dart';
import 'package:shapes_engine/shapes_engine.dart';

/// Who is sitting in a seat. The engine models seats as indices; this is
/// everything the UI needs on top of that.
@immutable
class SeatInfo {
  const SeatInfo({
    required this.seat,
    required this.name,
    this.uid,
    this.avatarId = 'default',
    this.isBot = false,
    this.botLevel,
    this.connected = true,
    this.rating,
  });

  final int seat;
  final String name;
  final String? uid;
  final String avatarId;
  final bool isBot;
  final Difficulty? botLevel;
  final bool connected;
  final int? rating;

  SeatInfo copyWith({bool? connected, String? name}) => SeatInfo(
        seat: seat,
        name: name ?? this.name,
        uid: uid,
        avatarId: avatarId,
        isBot: isBot,
        botLevel: botLevel,
        connected: connected ?? this.connected,
        rating: rating,
      );
}

enum NetStatus { ok, reconnecting, failed }

/// Everything the board needs that the rules engine does not model.
@immutable
class GameMeta {
  const GameMeta({
    required this.seats,
    required this.controlledSeats,
    this.thinkingSeat,
    this.turnDeadline,
    this.turnDurationSec,
    this.connection = NetStatus.ok,
    this.pendingMove,
    this.errorMessage,
    this.rematchVotes = const {},
    this.rematchGameId,
    this.spectating = false,
  });

  final List<SeatInfo> seats;

  /// Seats this device may move for. Several in pass-and-play, one online,
  /// none when spectating.
  final Set<int> controlledSeats;

  /// Set while a bot (or a remote player) is deciding.
  final int? thinkingSeat;

  final DateTime? turnDeadline;
  final int? turnDurationSec;
  final NetStatus connection;

  /// A move applied optimistically that the server has not confirmed yet.
  final Move? pendingMove;

  final String? errorMessage;
  final Set<int> rematchVotes;

  /// Set once a rematch has been agreed and its game exists. The screen moves
  /// everyone across when this appears.
  final String? rematchGameId;

  final bool spectating;

  SeatInfo seatInfo(int seat) => seats[seat];

  bool controls(int seat) => controlledSeats.contains(seat);

  GameMeta copyWith({
    List<SeatInfo>? seats,
    Set<int>? controlledSeats,
    int? thinkingSeat,
    bool clearThinking = false,
    DateTime? turnDeadline,
    bool clearDeadline = false,
    NetStatus? connection,
    Move? pendingMove,
    bool clearPending = false,
    String? errorMessage,
    bool clearError = false,
    Set<int>? rematchVotes,
    String? rematchGameId,
  }) =>
      GameMeta(
        seats: seats ?? this.seats,
        controlledSeats: controlledSeats ?? this.controlledSeats,
        thinkingSeat: clearThinking ? null : (thinkingSeat ?? this.thinkingSeat),
        turnDeadline: clearDeadline ? null : (turnDeadline ?? this.turnDeadline),
        turnDurationSec: turnDurationSec,
        connection: connection ?? this.connection,
        pendingMove: clearPending ? null : (pendingMove ?? this.pendingMove),
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        rematchVotes: rematchVotes ?? this.rematchVotes,
        rematchGameId: rematchGameId ?? this.rematchGameId,
        spectating: spectating,
      );
}

/// Why a submitted move did not land.
enum MoveRejection { illegal, notYourTurn, network, gameOver }

@immutable
class MoveOutcome {
  const MoveOutcome.accepted()
      : rejection = null,
        detail = null;
  const MoveOutcome.rejected(this.rejection, [this.detail]);

  final MoveRejection? rejection;
  final String? detail;

  bool get ok => rejection == null;
}

/// The single seam between the board UI and where moves actually come from.
///
/// Local, vs-AI and online play all implement this, which is why the game
/// screen is written once.
abstract class GameController extends ChangeNotifier {
  GameState get state;
  GameMeta get meta;

  /// Highlighted after a placement, so the board can animate the last move.
  Move? get lastMove => state.lastMove;

  bool get isMyTurn =>
      !state.isOver && meta.controls(state.turn) && meta.thinkingSeat == null;

  Future<MoveOutcome> submit(Move move);

  bool get canUndo => false;
  Future<void> undo() async {}

  bool get canHint => false;
  Future<BotDecision?> hint() async => null;

  Future<void> resign() async {}

  bool get supportsRematch => false;
  Future<void> requestRematch() async {}

  /// Called by the game screen when it is disposed.
  @override
  void dispose() {
    super.dispose();
  }
}
