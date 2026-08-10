import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/firebase_status.dart';
import 'auth_repository.dart';
import 'models.dart';

/// Presence, written straight into `users/{uid}.presence`.
///
/// The Realtime Database would give us `onDisconnect()`, which Firestore has
/// no equivalent for. It is not worth it here: a second database has to be
/// provisioned separately, and the friends list reads presence off the user
/// document anyway, so RTDB only pays off with a Cloud Function mirroring one
/// into the other. Instead the client heartbeats while it is alive and readers
/// treat a stale heartbeat as offline — see [Presence.isOnline]. A client that
/// vanishes ages out to offline on its own, with nothing to deploy.
///
/// Every write here is best-effort. Presence is decoration; a failure to
/// publish it must never surface as an error on a screen the player cares
/// about, so [_write] swallows its exceptions by design.
class PresenceRepository with WidgetsBindingObserver {
  PresenceRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// Comfortably shorter than [Presence.staleAfter] so a couple of dropped
  /// writes on a slow network cannot blink a live player offline.
  static const _heartbeatPeriod = Duration(seconds: 45);

  Timer? _heartbeat;
  String? _gameId;
  var _visible = true;
  var _started = false;

  String? get _uid => _auth.currentUser?.uid;

  DocumentReference<Map<String, Object?>>? get _ref {
    final uid = _uid;
    return uid == null ? null : _db.collection('users').doc(uid);
  }

  Future<void> start() async {
    if (_started || _uid == null) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await _write(_currentState());
    _heartbeat = Timer.periodic(
      _heartbeatPeriod,
      (_) => _write(_currentState()),
    );
  }

  PresenceState _currentState() {
    if (_gameId != null) return PresenceState.inGame;
    return _visible ? PresenceState.online : PresenceState.away;
  }

  Future<void> _write(PresenceState state) async {
    final ref = _ref;
    if (ref == null) return;
    try {
      await ref.set({
        'presence': {
          'state': state.wireName,
          'gameId': state == PresenceState.inGame ? _gameId : null,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        'lastSeenAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      // Never fatal: the caller is showing a lobby or a board, not a presence
      // screen. Losing a heartbeat just ages the player out to offline.
      debugPrint('presence write failed: $e');
    }
  }

  Future<void> enterGame(String gameId) async {
    _gameId = gameId;
    await _write(PresenceState.inGame);
  }

  Future<void> leaveGame() async {
    _gameId = null;
    await _write(_currentState());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _visible = true;
        _write(_currentState());
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        _visible = false;
        _write(_currentState());
      case AppLifecycleState.detached:
        _write(PresenceState.offline);
    }
  }

  /// One user's live presence. Lists should read the mirrored field off the
  /// profiles they already stream instead of opening one of these per row.
  Stream<Presence> watch(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((s) => Presence.fromMap(
            (s.data()?['presence'] as Map?)?.cast<String, Object?>(),
          ));

  Future<void> stop() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
    await _write(PresenceState.offline);
  }
}

final presenceRepositoryProvider = Provider<PresenceRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final repo = PresenceRepository(
    FirebaseFirestore.instance,
    FirebaseAuth.instance,
  );
  ref.onDispose(repo.stop);
  return repo;
});

/// Starts publishing presence as soon as there is a uid to publish it under.
///
/// Nothing used to call `start()`, so every player read as permanently offline
/// to their friends. Watching this from the app root fixes that once, rather
/// than leaving each screen to remember.
final presenceBootstrapProvider = Provider<void>((ref) {
  final repo = ref.watch(presenceRepositoryProvider);
  final uid = ref.watch(currentUidProvider).valueOrNull;
  if (repo == null || uid == null) return;
  unawaited(repo.start());
});
