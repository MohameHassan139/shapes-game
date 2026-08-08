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
            'remaining': List.generate(
                config.playerCount, (_) => [3, 3, 3]),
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
    final gameRef = _games.doc(gameId);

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

    return gameId;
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
  Future<void> submitMove(String gameId, int seat, Move move) async {
    final gameRef = _games.doc(gameId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(gameRef);
      if (!snap.exists) throw GameJoinException('invalid-code');
      final data = snap.data()!;
      if (data['status'] != 'active') {
        throw GameJoinException('not-active');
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
        'remaining': next.remaining.map(List<int>.of).toList(),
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

  Future<void> voteRematch(String gameId) async {
    final uid = _uid;
    if (uid == null) return;
    await _games.doc(gameId).update({
      'rematch.votes.$uid': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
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
