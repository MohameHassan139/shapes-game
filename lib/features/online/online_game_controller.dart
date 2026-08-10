import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../../data/game_repository.dart';
import '../../data/models.dart';
import '../game/controller/bot_runner.dart';
import '../game/controller/game_controller.dart';

/// Firestore-backed controller with optimistic local application.
///
/// The snapshot is always the truth. A pending move is shown immediately so a
/// tap never waits on a round trip, and is discarded — never merged — if the
/// server disagrees. Merging is how boards desynchronise.
class OnlineGameController extends GameController with WidgetsBindingObserver {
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
    WidgetsBinding.instance.addObserver(this);
    unawaited(_publishConnected(true));

    // A board that is waiting on somebody who has gone is the failure the
    // player actually notices, and no snapshot arrives to announce it — the
    // absence of one *is* the signal. So the check has to be on a clock.
    _watchdog = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkForAbandonment(),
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

  /// Guards against starting a second search while one is already running for
  /// the same bot seat — snapshots arrive more often than the bot thinks.
  final BotRunner _botRunner = BotRunner();
  bool _botThinking = false;

  /// Latched so a burst of snapshots cannot create several rematch games.
  bool _startingRematch = false;

  Timer? _watchdog;
  bool _claiming = false;

  /// The last snapshot, kept so the watchdog has something to reason about
  /// between updates — which is exactly when a player disappears.
  OnlineGame? _game;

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
    _game = game;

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
      rematchGameId: game.rematchGameId,
    );

    _notify();
    _maybePlayBotTurn(game);
    _maybeStartRematch(game);
  }

  /// Publishes whether this device is present, so the other side can show it.
  ///
  /// Best-effort: this is a courtesy signal, and the forfeit path below does
  /// not depend on it — a client that dies cannot set the flag, which is
  /// precisely the case that matters.
  Future<void> _publishConnected(bool connected) async {
    try {
      await _repo.setConnected(gameId, localSeat, connected);
    } catch (_) {
      // Nothing to do: the opponent falls back to the deadline.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    unawaited(_publishConnected(state == AppLifecycleState.resumed));
  }

  /// Ends the game when the player on move has clearly gone.
  ///
  /// Deliberately automatic. Offering a "claim win" button would make the
  /// player who stayed do the work of the player who left, and they cannot
  /// judge the deadline any better than the clock can.
  void _checkForAbandonment() {
    if (_disposed || _claiming) return;
    final game = _game;
    if (game == null || !game.isActive || _state.isOver) return;
    if (_state.turn == localSeat) return;

    // A stalled bot means the host that drives it has gone, so the game is
    // just as abandoned as if a human had stopped moving — claiming is what
    // unsticks it. The exception is when *this* device is the host: its own
    // bot going quiet is a local fault, and forfeiting over it would hand the
    // game away for a hiccup rather than an absence.
    final onMove =
        _state.turn < game.seats.length ? game.seats[_state.turn] : null;
    if (onMove != null && onMove.isBot && game.hostUid == _uid) return;

    final deadline = game.turnDeadline;
    if (deadline == null) return;
    if (DateTime.now()
        .isBefore(deadline.add(GameRepository.abandonGrace))) {
      return;
    }

    _claiming = true;
    unawaited(() async {
      try {
        await _repo.claimAbandonedWin(gameId, localSeat);
      } catch (_) {
        // Someone moved just in time, or the write lost a race. The next tick
        // re-evaluates against a fresh deadline.
      } finally {
        _claiming = false;
      }
    }());
  }

  /// Creates the rematch once everyone has agreed.
  ///
  /// Host only. If both clients created a game the two players would end up
  /// alone on separate boards, each waiting for the other.
  void _maybeStartRematch(OnlineGame game) {
    if (_disposed || _startingRematch) return;
    if (game.rematchGameId != null) return;
    if (game.hostUid == null || game.hostUid != _uid) return;
    if (!game.rematchAgreed) return;

    _startingRematch = true;
    unawaited(() async {
      try {
        await _repo.startRematch(game);
      } catch (_) {
        // The next snapshot re-evaluates; a failed rematch leaves the players
        // on the result sheet rather than in a broken game.
        _startingRematch = false;
      }
    }());
  }

  /// Plays a bot seat's turn, if this client is the one responsible for it.
  ///
  /// Bots that fill empty seats have nobody behind them: no Cloud Function
  /// watches the game, so if the host's client does not move for them the
  /// board simply stops. Exactly one client may do this — the host — or two
  /// devices would race to submit the same ply.
  void _maybePlayBotTurn(OnlineGame game) {
    if (_disposed || _botThinking) return;
    if (!game.isActive || _state.isOver) return;
    if (game.hostUid == null || game.hostUid != _uid) return;

    final turn = _state.turn;
    if (turn >= game.seats.length) return;
    final seat = game.seats[turn];
    if (!seat.isBot) return;

    _botThinking = true;
    final ply = _state.moveCount;
    unawaited(() async {
      try {
        final move = await _botRunner.think(
          _state,
          seat.botLevel ?? Difficulty.medium,
        );
        // The board may have moved on while the search ran.
        if (_disposed || move == null || _state.moveCount != ply) return;
        await _repo.submitMove(gameId, turn, move, asBot: true);
      } catch (_) {
        // Another client got there first, or the write failed. The next
        // snapshot re-evaluates whether a bot still owes a move.
      } finally {
        _botThinking = false;
      }
    }());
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
    _watchdog?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    // Fire-and-forget: the screen is going away and must not wait on a write.
    unawaited(_publishConnected(false));
    _sub?.cancel();
    super.dispose();
  }
}
