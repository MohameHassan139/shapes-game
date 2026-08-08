import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../data/game_repository.dart';
import '../../data/models.dart';
import '../game/controller/game_controller.dart';

/// Firestore-backed controller with optimistic local application.
///
/// The snapshot is always the truth. A pending move is shown immediately so a
/// tap never waits on a round trip, and is discarded — never merged — if the
/// server disagrees. Merging is how boards desynchronise.
class OnlineGameController extends GameController {
  OnlineGameController({
    required this.gameId,
    required this.localSeat,
    required GameConfig config,
    required List<SeatInfo> initialSeats,
    GameRepository? repository,
    FirebaseAuth? auth,
  })  : _repo = repository ??
            GameRepository(FirebaseFirestore.instance, FirebaseAuth.instance),
        _state = GameState.initial(config),
        _uid = (auth ?? FirebaseAuth.instance).currentUser?.uid {
    _meta = GameMeta(
      seats: initialSeats,
      controlledSeats: {localSeat},
    );
    _sub = _repo.watchGame(gameId).listen(
          _onSnapshot,
          onError: (Object _) => _setConnection(NetStatus.reconnecting),
        );
  }

  final String gameId;
  final int localSeat;
  final GameRepository _repo;
  final String? _uid;

  StreamSubscription<OnlineGame?>? _sub;
  GameState _state;
  late GameMeta _meta;
  bool _disposed = false;

  /// The move we applied locally but the server has not echoed back yet.
  Move? _pending;
  int? _pendingPly;

  @override
  GameState get state => _state;

  @override
  GameMeta get meta => _meta;

  @override
  bool get supportsRematch => true;

  @override
  bool get canUndo => false; // never online

  @override
  bool get canHint => false; // disabled online to keep it fair

  void _onSnapshot(OnlineGame? game) {
    if (_disposed || game == null) return;

    final server = game.state;

    // Reconcile: if the server has moved past the ply our pending move would
    // have occupied, the pending move either landed or was rejected. Either
    // way the server state wins.
    if (_pendingPly != null && server.moveCount > _pendingPly!) {
      _pending = null;
      _pendingPly = null;
    }

    _state = server;

    // Reapply a still-unconfirmed move so the piece does not flicker away.
    if (_pending != null && server.isLegal(_pending!) && server.turn == localSeat) {
      _state = server.applyUnchecked(_pending!);
    }

    _meta = _meta.copyWith(
      seats: [
        for (final s in game.seats)
          SeatInfo(
            seat: s.seat,
            name: s.name,
            uid: s.uid,
            avatarId: s.avatarId,
            isBot: s.isBot,
            botLevel: s.botLevel,
            connected: s.connected,
            rating: s.rating,
          ),
      ],
      controlledSeats: {game.seatOf(_uid ?? '') ?? localSeat},
      turnDeadline: game.turnDeadline,
      clearDeadline: game.turnDeadline == null,
      connection: NetStatus.ok,
      pendingMove: _pending,
      clearPending: _pending == null,
      rematchVotes: {
        for (final s in game.seats)
          if (s.uid != null && game.rematchVotes.contains(s.uid)) s.seat,
      },
    );

    _notify();
  }

  @override
  Future<MoveOutcome> submit(Move move) async {
    if (_state.isOver) return const MoveOutcome.rejected(MoveRejection.gameOver);
    if (_state.turn != localSeat) {
      return const MoveOutcome.rejected(MoveRejection.notYourTurn);
    }
    final err = _state.legalityError(move);
    if (err != null) return MoveOutcome.rejected(MoveRejection.illegal, err);

    // Optimistic apply — the piece drops now, rendered as pending.
    final before = _state;
    _pending = move;
    _pendingPly = before.moveCount;
    _state = before.applyUnchecked(move);
    _meta = _meta.copyWith(pendingMove: move, clearError: true);
    _notify();

    try {
      await _repo.submitMove(gameId, localSeat, move);
      return const MoveOutcome.accepted();
    } catch (e) {
      // Roll back cleanly. Never merge.
      if (_disposed) return const MoveOutcome.rejected(MoveRejection.network);
      _pending = null;
      _pendingPly = null;
      _state = before;
      _meta = _meta.copyWith(
        clearPending: true,
        errorMessage: e is GameJoinException ? e.code : 'network',
      );
      _notify();
      return MoveOutcome.rejected(
        e is GameJoinException ? MoveRejection.illegal : MoveRejection.network,
        e.toString(),
      );
    }
  }

  @override
  Future<void> resign() async {
    if (_state.isOver) return;
    try {
      await _repo.resign(gameId, localSeat);
    } catch (_) {
      _setConnection(NetStatus.reconnecting);
    }
  }

  @override
  Future<void> requestRematch() async {
    try {
      await _repo.voteRematch(gameId);
    } catch (_) {
      _setConnection(NetStatus.reconnecting);
    }
  }

  void _setConnection(NetStatus c) {
    if (_disposed) return;
    _meta = _meta.copyWith(connection: c);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
