import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shapes_engine/shapes_engine.dart';

import '../core/firebase_status.dart';
import 'models.dart';

class GameJoinException implements Exception {
  GameJoinException(this.code);
  final String code; // invalid-code | room-full | expired | already-started
  @override
  String toString() => 'GameJoinException($code)';
}

/// Firestore-backed online games.
///
/// Casual moves are written directly by the client inside a transaction and
/// guarded by security rules; ranked would go through a callable function.
/// See docs/06 §1 for why the two paths differ.
class GameRepository {
  GameRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String? get _uid => _auth.currentUser?.uid;

  CollectionReference<Map<String, Object?>> get _games =>
      _db.collection('games');

  Stream<OnlineGame?> watchGame(String gameId) =>
      _games.doc(gameId).snapshots().map(
            (s) => s.exists ? OnlineGame.fromMap(s.id, s.data()!) : null,
          );

  Stream<List<OnlineGame>> watchMyActiveGames() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _games
        .where('playerUids', arrayContains: uid)
        .where('status', whereIn: ['waiting', 'active'])
        .snapshots()
        .map((q) => q.docs
            .map((d) => OnlineGame.fromMap(d.id, d.data()))
            .toList(growable: false));
  }

  // ------------------------------------------------------------ create/join

  static const _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  String _newCode(Random rng) => List.generate(
        6,
        (_) => _codeAlphabet[rng.nextInt(_codeAlphabet.length)],
      ).join();

  /// Creates a private room and its waiting game.
  ///
  /// The code doc id is the code itself, so joining is a single point read and
  /// collisions are impossible without a transaction.
  Future<({String gameId, String code})> createRoom({
    required GameConfig config,
    required String hostName,
    required String hostAvatar,
    int turnSeconds = 60,
  }) async {
    final uid = _uid;
    if (uid == null) throw GameJoinException('not-signed-in');

    final rng = Random.secure();
    final gameRef = _games.doc();

    for (var attempt = 0; attempt < 6; attempt++) {
      final code = _newCode(rng);
      final roomRef = _db.collection('rooms').doc(code);
      try {
        await _db.runTransaction((tx) async {
          final existing = await tx.get(roomRef);
          if (existing.exists) throw GameJoinException('code-taken');

          tx.set(gameRef, {
            'mode': 'private',
            'status': 'waiting',
            'hostUid': uid,
            'code': code,
            'config': config.toMap(),
            'seats': [
              OnlineSeat(seat: 0, name: hostName, uid: uid, avatarId: hostAvatar)
                  .toMap(),
            ],
            'playerUids': [uid],
            'board': <String, int>{},
            'turn': 0,
            'moveCount': 0,
            'turnDurationSec': turnSeconds,
            'result': null,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          tx.set(roomRef, {
            'gameId': gameRef.id,
            'hostUid': uid,
            'createdAt': FieldValue.serverTimestamp(),
            'expiresAt': Timestamp.fromDate(
              DateTime.now().add(const Duration(hours: 2)),
            ),
          });
        });
        return (gameId: gameRef.id, code: code);
      } on GameJoinException catch (e) {
        if (e.code != 'code-taken') rethrow;
      }
    }
    throw GameJoinException('code-taken');
  }

  Future<String> joinRoom(String code, {
    required String name,
    required String avatarId,
  }) async {
    final uid = _uid;
    if (uid == null) throw GameJoinException('not-signed-in');

    final roomRef = _db.collection('rooms').doc(code.toUpperCase().trim());
    final roomSnap = await roomRef.get();
    if (!roomSnap.exists) throw GameJoinException('invalid-code');

    final gameId = roomSnap.data()!['gameId']! as String;
    await _claimSeat(_games.doc(gameId), name: name, avatarId: avatarId);
    return gameId;
  }

  /// Takes the next free seat in a waiting game, starting it once it is full.
  ///
  /// Transactional because two players racing for the last seat is the normal
  /// case in matchmaking, not an edge case.
  Future<void> _claimSeat(
    DocumentReference<Map<String, Object?>> gameRef, {
    required String name,
    required String avatarId,
  }) async {
    final uid = _uid;
    if (uid == null) throw GameJoinException('not-signed-in');

    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) throw GameJoinException('invalid-code');
      final data = snap.data()!;

      final seats = ((data['seats'] as List?) ?? [])
          .map((e) => OnlineSeat.fromMap((e as Map).cast<String, Object?>()))
          .toList();

      // Rejoining your own game is not an error — it is the reconnect path.
      if (seats.any((s) => s.uid == uid)) return;

      if (data['status'] != 'waiting') {
        throw GameJoinException('already-started');
      }
      final config = GameConfig.fromMap(
        ((data['config'] as Map?) ?? const {}).cast<String, Object?>(),
      );
      if (seats.length >= config.playerCount) {
        throw GameJoinException('room-full');
      }

      seats.add(OnlineSeat(
        seat: seats.length,
        name: name,
        uid: uid,
        avatarId: avatarId,
      ));

      final full = seats.length >= config.playerCount;
      tx.update(gameRef, {
        'seats': seats.map((s) => s.toMap()).toList(),
        'playerUids': FieldValue.arrayUnion([uid]),
        'status': full ? 'active' : 'waiting',
        if (full) 'turnStartedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ----------------------------------------------------------- quick match

  /// A waiting public lobby older than this is assumed abandoned and skipped.
  ///
  /// Without it the queue silently fills with lobbies whose host force-quit,
  /// and every new player joins a game that will never start.
  static const _lobbyMaxAge = Duration(minutes: 10);

  /// Finds a public game to join, or opens one and waits in it.
  ///
  /// Deliberately client-side. The scheduled Cloud Function matchmaker needs a
  /// billing-enabled project and, at one run per minute, made players wait up
  /// to a minute for an opponent who was already queued. Claiming a seat in an
  /// open lobby is a single transaction and is instant, and the security rules
  /// already allow exactly that (see `isJoin`).
  ///
  /// Returns the game to open; whether it is full yet is the lobby's business.
  Future<String> quickMatch({
    required GameConfig config,
    required String name,
    required String avatarId,
    int turnSeconds = 60,
  }) async {
    final uid = _uid;
    if (uid == null) throw GameJoinException('not-signed-in');

    final open = await _games
        .where('mode', isEqualTo: 'public')
        .where('status', isEqualTo: 'waiting')
        .where('config.playerCount', isEqualTo: config.playerCount)
        .orderBy('createdAt')
        .limit(10)
        .get();

    final now = DateTime.now();
    for (final doc in open.docs) {
      final data = doc.data();
      if (data['hostUid'] == uid) continue;
      final players =
          ((data['playerUids'] as List?) ?? const []).cast<String>();
      if (players.contains(uid)) continue;

      final created = (data['createdAt'] as Timestamp?)?.toDate();
      if (created != null && now.difference(created) > _lobbyMaxAge) continue;

      try {
        await _claimSeat(doc.reference, name: name, avatarId: avatarId);
        return doc.id;
      } on GameJoinException {
        // Someone took the seat between the query and the transaction. That is
        // the expected outcome of a race, so try the next lobby.
        continue;
      }
    }

    return _openPublicLobby(
      config: config,
      name: name,
      avatarId: avatarId,
      turnSeconds: turnSeconds,
    );
  }

  Future<String> _openPublicLobby({
    required GameConfig config,
    required String name,
    required String avatarId,
    required int turnSeconds,
  }) async {
    final uid = _uid!;
    final gameRef = _games.doc();
    await gameRef.set({
      'mode': 'public',
      'status': 'waiting',
      'hostUid': uid,
      'config': config.toMap(),
      'seats': [
        OnlineSeat(seat: 0, name: name, uid: uid, avatarId: avatarId).toMap(),
      ],
      'playerUids': [uid],
      'board': <String, int>{},
      'turn': 0,
      'moveCount': 0,
      'turnDurationSec': turnSeconds,
      'result': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return gameRef.id;
  }

  /// Withdraws a lobby the player opened and then gave up on.
  ///
  /// Leaves anything that has already started alone — quitting a live game is
  /// [resign], which is a different thing entirely.
  Future<void> cancelLobby(String gameId) async {
    final uid = _uid;
    if (uid == null) return;
    final gameRef = _games.doc(gameId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) return;
      final data = snap.data()!;
      if (data['status'] != 'waiting' || data['hostUid'] != uid) return;
      tx.update(gameRef, {
        'status': 'aborted',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Fills empty seats with bots and starts, for the host who is done waiting.
  Future<void> startWithBots(String gameId, Difficulty level) async {
    final gameRef = _games.doc(gameId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) return;
      final data = snap.data()!;
      if (data['status'] != 'waiting') return;

      final config = GameConfig.fromMap(
        ((data['config'] as Map?) ?? const {}).cast<String, Object?>(),
      );
      final seats = ((data['seats'] as List?) ?? [])
          .map((e) => OnlineSeat.fromMap((e as Map).cast<String, Object?>()))
          .toList();
      final personality = BotPersonality.forDifficulty(level);
      while (seats.length < config.playerCount) {
        seats.add(OnlineSeat(
          seat: seats.length,
          name: '${personality.displayName} ${seats.length}',
          isBot: true,
          botLevel: level,
          avatarId: 'bot_${level.index}',
        ));
      }
      tx.update(gameRef, {
        'seats': seats.map((s) => s.toMap()).toList(),
        'status': 'active',
        'turnStartedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ------------------------------------------------------------------ moves

  /// Submits a move transactionally.
  ///
  /// The move document id is the ply number, so a retry after a flaky network
  /// collides on create instead of applying the move twice — idempotency for
  /// free.
  ///
  /// [asBot] is the host playing a bot seat's turn. Nothing on the server
  /// moves the bots that fill empty seats, so the host's client does it; the
  /// security rules allow it only for the host and only on a genuine bot seat.
  Future<void> submitMove(
    String gameId,
    int seat,
    Move move, {
    bool asBot = false,
  }) async {
    final gameRef = _games.doc(gameId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) throw GameJoinException('invalid-code');
      final data = snap.data()!;
      if (data['status'] != 'active') {
        throw GameJoinException('not-active');
      }
      if (asBot) {
        final seats = ((data['seats'] as List?) ?? const [])
            .map((e) => OnlineSeat.fromMap((e as Map).cast<String, Object?>()))
            .toList();
        if (seat >= seats.length || !seats[seat].isBot) {
          throw GameJoinException('not-a-bot');
        }
      }

      final state = GameCodec.fromFirestore(data);
      if (state.turn != seat) throw GameJoinException('not-your-turn');
      final err = state.legalityError(move);
      if (err != null) throw GameJoinException(err);

      final next = state.apply(move);
      final moveRef = gameRef
          .collection('moves')
          .doc(state.moveCount.toString().padLeft(3, '0'));

      tx.update(gameRef, {
        'board.${move.slot}': seat,
        'turn': next.turn,
        'moveCount': next.moveCount,
        'lastSlot': move.slot,
        'lastMoveSeat': seat,
        'turnStartedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        if (next.result != null) ...{
          'status': 'finished',
          'result': next.result!.toMap(),
          'finishedAt': FieldValue.serverTimestamp(),
        },
      });
      tx.set(moveRef, {
        'seat': seat,
        'slot': move.slot,
        'at': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> resign(String gameId, int seat) async {
    final gameRef = _games.doc(gameId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) return;
      final data = snap.data()!;
      if (data['status'] != 'active') return;

      final state = GameCodec.fromFirestore(data);
      final after = state.withForfeit(seat, ForfeitReason.resign);
      tx.update(gameRef, {
        'status': 'finished',
        'result': after.result!.toMap(),
        'finishedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Grace on top of the turn timer before a silent seat can be forfeited.
  /// Must not be shorter than the window in the security rules, or the write
  /// is refused and the game stays stuck.
  static const abandonGrace = Duration(seconds: 20);

  /// Ends a game whose current player has stopped responding.
  ///
  /// The counterpart to [resign] for the case where the other player never got
  /// to say goodbye — force-quit, dead network, or an app backgrounded and
  /// never reopened. Without it their opponent waits forever on a board that
  /// cannot legally move.
  Future<void> claimAbandonedWin(String gameId, int mySeat) async {
    final gameRef = _games.doc(gameId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) return;
      final data = snap.data()!;
      if (data['status'] != 'active') return;

      final state = GameCodec.fromFirestore(data);
      // Only ever the seat on move, and never your own.
      if (state.turn == mySeat) return;

      final startedAt = (data['turnStartedAt'] as Timestamp?)?.toDate();
      final turnSeconds = (data['turnDurationSec'] as num?)?.toInt();
      if (startedAt == null || turnSeconds == null) return;
      final deadline =
          startedAt.add(Duration(seconds: turnSeconds)).add(abandonGrace);
      if (DateTime.now().isBefore(deadline)) return;

      final after = state.withForfeit(state.turn, ForfeitReason.disconnect);
      tx.update(gameRef, {
        'status': 'finished',
        'result': after.result!.toMap(),
        'finishedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> voteRematch(String gameId) async {
    final uid = _uid;
    if (uid == null) return;
    await _games.doc(gameId).update({
      'rematch.votes.$uid': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Starts the agreed rematch and points the finished game at it.
  ///
  /// Only the host calls this — two clients creating a game each would split
  /// the players across two boards. Everyone else finds the new game through
  /// `rematch.gameId` on the snapshot they are already watching.
  ///
  /// Created `waiting` because the rules require it (a client must not be able
  /// to conjure a game that is already in progress), then flipped to `active`
  /// by the host in a second write. Seats carry over, with the seat order
  /// rotated so the first-move advantage does not sit with the same player
  /// two games running.
  Future<String> startRematch(OnlineGame previous) async {
    final uid = _uid;
    if (uid == null) throw GameJoinException('not-signed-in');
    if (previous.hostUid != uid) throw GameJoinException('not-host');

    final config = previous.state.config;
    final rotated = [
      for (var i = 0; i < previous.seats.length; i++)
        previous.seats[(i + 1) % previous.seats.length],
    ];
    final seats = [
      for (var i = 0; i < rotated.length; i++)
        OnlineSeat(
          seat: i,
          name: rotated[i].name,
          uid: rotated[i].uid,
          avatarId: rotated[i].avatarId,
          isBot: rotated[i].isBot,
          botLevel: rotated[i].botLevel,
          rating: rotated[i].rating,
        ),
    ];

    final gameRef = _games.doc();
    await gameRef.set({
      'mode': previous.mode,
      'status': 'waiting',
      'hostUid': uid,
      'config': config.toMap(),
      'seats': seats.map((s) => s.toMap()).toList(),
      'playerUids': previous.humanUids.toList(),
      'board': <String, int>{},
      'turn': 0,
      'moveCount': 0,
      'turnDurationSec': previous.turnDurationSec ?? 60,
      'result': null,
      'rematchOf': previous.id,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await gameRef.update({
      'status': 'active',
      'turnStartedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await _games.doc(previous.id).update({
      'rematch.gameId': gameRef.id,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return gameRef.id;
  }

  Future<void> setConnected(String gameId, int seat, bool connected) async {
    final gameRef = _games.doc(gameId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) return;
      final seats = ((snap.data()!['seats'] as List?) ?? [])
          .map((e) => (e as Map).cast<String, Object?>())
          .toList();
      if (seat >= seats.length) return;
      seats[seat]['connected'] = connected;
      tx.update(gameRef, {'seats': seats});
    });
  }

  Stream<List<ChatMessage>> watchChat(String gameId) => _games
      .doc(gameId)
      .collection('chat')
      .orderBy('at', descending: false)
      .limitToLast(100)
      .snapshots()
      .map((q) => q.docs
          .map((d) => ChatMessage.fromMap(d.id, d.data()))
          .toList(growable: false));

  Future<void> sendGameMessage(
    String gameId, {
    required ChatMessageType type,
    required String body,
  }) async {
    final uid = _uid;
    if (uid == null) return;
    await _games.doc(gameId).collection('chat').add({
      'from': uid,
      'type': type.name,
      'body': body,
      'at': FieldValue.serverTimestamp(),
      'flagged': false,
    });
  }
}

final gameRepositoryProvider = Provider<GameRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return GameRepository(FirebaseFirestore.instance, FirebaseAuth.instance);
});
