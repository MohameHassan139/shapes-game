import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/firebase_status.dart';
import 'models.dart';

/// Presence lives in the Realtime Database, and only presence.
///
/// Firestore has no `onDisconnect()`, so there is no alternative for detecting
/// a client that vanished without saying goodbye. A Cloud Function mirrors
/// `/status/{uid}` into `users/{uid}.presence` so a friends list is one
/// Firestore query rather than N realtime listeners.
class PresenceRepository with WidgetsBindingObserver {
  PresenceRepository(this._db, this._auth);

  final FirebaseDatabase _db;
  final FirebaseAuth _auth;

  StreamSubscription<DatabaseEvent>? _connectedSub;
  String? _gameId;
  var _visible = true;
  var _started = false;

  String? get _uid => _auth.currentUser?.uid;

  DatabaseReference? get _ref {
    final uid = _uid;
    return uid == null ? null : _db.ref('status/$uid');
  }

  Future<void> start() async {
    if (_started || _uid == null) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);

    _connectedSub =
        _db.ref('.info/connected').onValue.listen((event) async {
      if (event.snapshot.value != true) return;
      final ref = _ref;
      if (ref == null) return;

      // Arm onDisconnect BEFORE going online. A crash in the gap would
      // otherwise leave a permanently "online" ghost. onDisconnect handlers
      // are consumed once, so this must be re-armed on every reconnect.
      await ref.onDisconnect().set({
        'state': PresenceState.offline.wireName,
        'gameId': null,
        'lastChanged': ServerValue.timestamp,
      });
      await _write(_currentState());
    });
  }

  PresenceState _currentState() {
    if (_gameId != null) return PresenceState.inGame;
    return _visible ? PresenceState.online : PresenceState.away;
  }

  Future<void> _write(PresenceState state) async {
    final ref = _ref;
    if (ref == null) return;
    await ref.set({
      'state': state.wireName,
      'gameId': state == PresenceState.inGame ? _gameId : null,
      'lastChanged': ServerValue.timestamp,
    });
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

  /// Direct RTDB read of one user's presence. Prefer the mirrored Firestore
  /// field for lists; this is for a single game's opponents.
  Stream<Presence> watch(String uid) => _db.ref('status/$uid').onValue.map(
        (e) => Presence.fromMap(
          (e.snapshot.value as Map?)?.cast<String, Object?>(),
        ),
      );

  Future<void> stop() async {
    await _connectedSub?.cancel();
    _connectedSub = null;
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
    await _write(PresenceState.offline);
  }
}

final presenceRepositoryProvider = Provider<PresenceRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final repo = PresenceRepository(
    FirebaseDatabase.instance,
    FirebaseAuth.instance,
  );
  ref.onDispose(repo.stop);
  return repo;
});
