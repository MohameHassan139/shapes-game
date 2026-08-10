import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/firebase_status.dart';
import 'models.dart';

/// Anonymous-first identity.
///
/// A sign-in wall in front of a board game costs a large share of first-run
/// users, so the app signs in anonymously and silently. Linking to Google or
/// Apple later preserves the uid, and therefore the stats, friends and rating.
class AuthRepository {
  AuthRepository(this._auth, this._db);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  User? get currentUser => _auth.currentUser;
  String? get uid => _auth.currentUser?.uid;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<User> ensureSignedIn() async {
    final existing = _auth.currentUser;
    if (existing != null) return existing;
    final cred = await _auth.signInAnonymously();
    final user = cred.user!;
    await _ensureProfile(user);
    return user;
  }

  Future<void> _ensureProfile(User user) async {
    final ref = _db.collection('users').doc(user.uid);
    final snap = await ref.get();
    if (snap.exists) return;

    final rng = Random();
    final profile = UserProfile(
      uid: user.uid,
      displayName: user.displayName ?? _randomName(rng),
      tag: (1000 + rng.nextInt(9000)).toString(),
      isAnonymous: user.isAnonymous,
    );
    await ref.set({
      ...profile.toCreateMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'lastSeenAt': FieldValue.serverTimestamp(),
    });
  }

  static const _adjectives = [
    'Swift', 'Clever', 'Bright', 'Bold', 'Calm', 'Keen', 'Lucky', 'Nimble',
  ];
  static const _nouns = [
    'Fox', 'Owl', 'Otter', 'Falcon', 'Panda', 'Tiger', 'Heron', 'Lynx',
  ];

  String _randomName(Random rng) =>
      '${_adjectives[rng.nextInt(_adjectives.length)]}'
      '${_nouns[rng.nextInt(_nouns.length)]}';

  Stream<UserProfile?> watchProfile(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((s) => s.exists ? UserProfile.fromMap(uid, s.data()!) : null);

  Future<UserProfile?> fetchProfile(String uid) async {
    final s = await _db.collection('users').doc(uid).get();
    return s.exists ? UserProfile.fromMap(uid, s.data()!) : null;
  }

  /// Only the fields the security rules allow a client to write.
  Future<void> updateProfile({String? displayName, String? avatarId}) async {
    final id = uid;
    if (id == null) return;
    await _db.collection('users').doc(id).update({
      if (displayName != null) ...{
        'displayName': displayName,
        'nameLower': displayName.toLowerCase(),
      },
      if (avatarId != null) 'avatarId': avatarId,
      'lastSeenAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateSettings({
    bool? allowStrangerChat,
    bool? allowSpectators,
    String? locale,
  }) async {
    final id = uid;
    if (id == null) return;
    await _db.collection('users').doc(id).set({
      'settings': {
        if (allowStrangerChat != null) 'allowStrangerChat': allowStrangerChat,
        if (allowSpectators != null) 'allowSpectators': allowSpectators,
      },
      if (locale != null) 'locale': locale,
    }, SetOptions(merge: true));
  }

  /// Finds a player by their `Name#1234` friend code.
  Future<UserProfile?> findByHandle(String handle) async {
    final parts = handle.trim().split('#');
    if (parts.length != 2) return null;
    final q = await _db
        .collection('users')
        .where('nameLower', isEqualTo: parts[0].toLowerCase())
        .where('tag', isEqualTo: parts[1])
        .limit(1)
        .get();
    if (q.docs.isEmpty) return null;
    return UserProfile.fromMap(q.docs.first.id, q.docs.first.data());
  }

  /// U+F8FF is the highest code point Firestore sorts, which makes
  /// [prefix, prefix + _high) the standard prefix range. Built from a code
  /// point so the character survives copy/paste, diffs and editors.
  static final _high = String.fromCharCode(0xF8FF);
  Future<List<UserProfile>> searchByName(String prefix) async {
    final p = prefix.trim().toLowerCase();
    if (p.length < 3) return const [];
    final q = await _db
        .collection('users')
        .where('nameLower', isGreaterThanOrEqualTo: p)
        .where('nameLower', isLessThan: '$p$_high')
        .limit(20)
        .get();
    return q.docs
        .map((d) => UserProfile.fromMap(d.id, d.data()))
        .toList(growable: false);
  }

  Future<void> signOut() => _auth.signOut();
}

final authRepositoryProvider = Provider<AuthRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return AuthRepository(FirebaseAuth.instance, FirebaseFirestore.instance);
});

/// Signs in anonymously on first use and exposes the uid.
final currentUidProvider = FutureProvider<String?>((ref) async {
  final repo = ref.watch(authRepositoryProvider);
  if (repo == null) return null;
  try {
    final user = await repo.ensureSignedIn();
    return user.uid;
  } catch (_) {
    return null;
  }
});

/// Another player's profile, live.
///
/// A family provider rather than a `FutureBuilder` per row: chat and friend
/// lists rebuild constantly, and a future rebuilt on every frame refetches the
/// same document forever.
final profileProvider =
    StreamProvider.family<UserProfile?, String>((ref, uid) {
  final repo = ref.watch(authRepositoryProvider);
  if (repo == null || uid.isEmpty) return Stream.value(null);
  return repo.watchProfile(uid);
});

final myProfileProvider = StreamProvider<UserProfile?>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  final uid = await ref.watch(currentUidProvider.future);
  if (repo == null || uid == null) {
    yield null;
    return;
  }
  yield* repo.watchProfile(uid);
});
