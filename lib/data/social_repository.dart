import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/firebase_status.dart';
import 'models.dart';

class SocialException implements Exception {
  SocialException(this.code);
  final String code;
  @override
  String toString() => 'SocialException($code)';
}

/// Friends, requests, blocking and direct messages.
class SocialRepository {
  SocialRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String? get _uid => _auth.currentUser?.uid;

  /// Deterministic ids make duplicate requests impossible without locking.
  String _requestId(String from, String to) => '${from}_$to';

  /// Chat ids are the two uids sorted, so both sides derive the same one.
  static String chatIdFor(String a, String b) {
    final pair = [a, b]..sort();
    return '${pair[0]}_${pair[1]}';
  }

  // ---------------------------------------------------------------- friends

  Stream<List<String>> watchFriendUids() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('users')
        .doc(uid)
        .collection('friends')
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toList(growable: false));
  }

  /// Friends with their mirrored presence, in one query per 10 uids.
  Stream<List<UserProfile>> watchFriends() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return watchFriendUids().asyncExpand((uids) {
      if (uids.isEmpty) return Stream.value(<UserProfile>[]);
      // whereIn caps at 30; chunk and merge.
      final chunks = <List<String>>[];
      for (var i = 0; i < uids.length; i += 30) {
        chunks.add(uids.sublist(i, (i + 30).clamp(0, uids.length)));
      }
      final streams = chunks.map(
        (chunk) => _db
            .collection('users')
            .where(FieldPath.documentId, whereIn: chunk)
            .snapshots()
            .map((q) => q.docs
                .map((d) => UserProfile.fromMap(d.id, d.data()))
                .toList()),
      );
      return _combine(streams.toList());
    });
  }

  static Stream<List<UserProfile>> _combine(
      List<Stream<List<UserProfile>>> streams) {
    if (streams.length == 1) return streams.first;
    final latest = List<List<UserProfile>>.filled(streams.length, const []);
    final controller = StreamController<List<UserProfile>>();
    final subs = <StreamSubscription<List<UserProfile>>>[];
    for (var i = 0; i < streams.length; i++) {
      final index = i;
      subs.add(streams[i].listen((v) {
        latest[index] = v;
        controller.add([for (final l in latest) ...l]);
      }, onError: controller.addError));
    }
    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
    };
    return controller.stream;
  }

  Future<void> sendFriendRequest(String toUid) async {
    final uid = _uid;
    if (uid == null) throw SocialException('not-signed-in');
    if (uid == toUid) throw SocialException('self');

    final blocked = await _db
        .collection('users')
        .doc(toUid)
        .collection('private')
        .doc('blocked')
        .get();
    final list = (blocked.data()?['uids'] as List?)?.cast<String>() ?? const [];
    if (list.contains(uid)) throw SocialException('blocked');

    final already = await _db
        .collection('users')
        .doc(uid)
        .collection('friends')
        .doc(toUid)
        .get();
    if (already.exists) throw SocialException('already-friends');

    final me = await _db.collection('users').doc(uid).get();
    await _db
        .collection('friendRequests')
        .doc(_requestId(uid, toUid))
        .set({
      'from': uid,
      'to': toUid,
      'fromName': me.data()?['displayName'] ?? 'Player',
      'participants': [uid, toUid],
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<FriendRequest>> watchIncomingRequests() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('friendRequests')
        .where('to', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((q) => q.docs
            .map((d) => FriendRequest.fromMap(d.id, d.data()))
            .toList(growable: false));
  }

  Stream<List<FriendRequest>> watchOutgoingRequests() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('friendRequests')
        .where('from', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((q) => q.docs
            .map((d) => FriendRequest.fromMap(d.id, d.data()))
            .toList(growable: false));
  }

  /// Writes both friendship edges in one transaction. Denormalised on both
  /// sides so the friends screen is a single collection read with no joins.
  Future<void> respondToRequest(FriendRequest request, bool accept) async {
    final uid = _uid;
    if (uid == null || request.to != uid) throw SocialException('not-yours');

    final reqRef = _db.collection('friendRequests').doc(request.id);
    await _db.runTransaction((tx) async {
      if (!accept) {
        tx.update(reqRef, {
          'status': 'declined',
          'respondedAt': FieldValue.serverTimestamp(),
        });
        return;
      }
      final now = FieldValue.serverTimestamp();
      tx
        ..set(
          _db
              .collection('users')
              .doc(uid)
              .collection('friends')
              .doc(request.from),
          {'since': now, 'favorite': false},
        )
        ..set(
          _db
              .collection('users')
              .doc(request.from)
              .collection('friends')
              .doc(uid),
          {'since': now, 'favorite': false},
        )
        ..update(reqRef, {'status': 'accepted', 'respondedAt': now});
    });
  }

  Future<void> removeFriend(String otherUid) async {
    final uid = _uid;
    if (uid == null) return;
    final batch = _db.batch()
      ..delete(_db
          .collection('users')
          .doc(uid)
          .collection('friends')
          .doc(otherUid))
      ..delete(_db
          .collection('users')
          .doc(otherUid)
          .collection('friends')
          .doc(uid));
    await batch.commit();
  }

  /// Blocking removes the friendship, hides both users from each other and
  /// stops matchmaking pairing them. The list lives under `private/` so the
  /// blocked user cannot see that they were blocked.
  Future<void> block(String otherUid) async {
    final uid = _uid;
    if (uid == null) return;
    await removeFriend(otherUid);
    await _db
        .collection('users')
        .doc(uid)
        .collection('private')
        .doc('blocked')
        .set({
      'uids': FieldValue.arrayUnion([otherUid]),
    }, SetOptions(merge: true));
  }

  Future<void> unblock(String otherUid) async {
    final uid = _uid;
    if (uid == null) return;
    await _db
        .collection('users')
        .doc(uid)
        .collection('private')
        .doc('blocked')
        .set({
      'uids': FieldValue.arrayRemove([otherUid]),
    }, SetOptions(merge: true));
  }

  Future<Set<String>> blockedUids() async {
    final uid = _uid;
    if (uid == null) return const {};
    final d = await _db
        .collection('users')
        .doc(uid)
        .collection('private')
        .doc('blocked')
        .get();
    return ((d.data()?['uids'] as List?)?.cast<String>() ?? const [])
        .toSet();
  }

  Future<bool> areFriends(String otherUid) async {
    final uid = _uid;
    if (uid == null) return false;
    final d = await _db
        .collection('users')
        .doc(uid)
        .collection('friends')
        .doc(otherUid)
        .get();
    return d.exists;
  }

  // ------------------------------------------------------------------- chat

  Stream<List<ChatMessage>> watchMessages(String otherUid) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('chats')
        .doc(chatIdFor(uid, otherUid))
        .collection('messages')
        .orderBy('at')
        .limitToLast(200)
        .snapshots()
        .map((q) => q.docs
            .map((d) => ChatMessage.fromMap(d.id, d.data()))
            .toList(growable: false));
  }

  Future<void> sendMessage(String otherUid, String body) async {
    final uid = _uid;
    if (uid == null) return;
    final trimmed = body.trim();
    if (trimmed.isEmpty || trimmed.length > 300) return;

    // Free text is only for accepted friends. Everyone else gets emotes.
    if (!await areFriends(otherUid)) throw SocialException('not-friends');

    final chatRef = _db.collection('chats').doc(chatIdFor(uid, otherUid));
    final batch = _db.batch()
      ..set(chatRef, {
        'members': [uid, otherUid]..sort(),
        'lastMessage': {
          'from': uid,
          'preview': trimmed.substring(0, trimmed.length.clamp(0, 60)),
          'at': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
        'unread': {otherUid: FieldValue.increment(1)},
      }, SetOptions(merge: true))
      ..set(chatRef.collection('messages').doc(), {
        'from': uid,
        'type': ChatMessageType.text.name,
        'body': trimmed,
        'at': FieldValue.serverTimestamp(),
        'flagged': false,
      });
    await batch.commit();
  }

  /// How long after sending a message it can still be corrected. Mirrors the
  /// window in the security rules; the client check exists only so the option
  /// is hidden rather than offered and then rejected.
  static const editWindow = Duration(minutes: 15);

  static bool canEdit(ChatMessage m, String? myUid) =>
      m.from == myUid &&
      m.type == ChatMessageType.text &&
      m.at != null &&
      DateTime.now().difference(m.at!) < editWindow;

  Future<void> editMessage(
    String otherUid,
    String messageId,
    String body,
  ) async {
    final uid = _uid;
    if (uid == null) return;
    final trimmed = body.trim();
    if (trimmed.isEmpty || trimmed.length > 300) return;
    await _db
        .collection('chats')
        .doc(chatIdFor(uid, otherUid))
        .collection('messages')
        .doc(messageId)
        .update({
      'body': trimmed,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteMessage(String otherUid, String messageId) async {
    final uid = _uid;
    if (uid == null) return;
    await _db
        .collection('chats')
        .doc(chatIdFor(uid, otherUid))
        .collection('messages')
        .doc(messageId)
        .delete();
  }

  /// Invites [toUid] to a room, as a message in the thread you already share.
  ///
  /// An invite is a chat message rather than its own collection so it inherits
  /// the thread's membership checks, arrives on a screen the player already
  /// watches, and survives being read late — which a transient notification
  /// would not.
  Future<void> sendInvite(String toUid, String code) async {
    final uid = _uid;
    if (uid == null) throw SocialException('not-signed-in');

    final chatRef = _db.collection('chats').doc(chatIdFor(uid, toUid));
    final batch = _db.batch()
      ..set(chatRef, {
        'members': [uid, toUid]..sort(),
        'lastMessage': {
          'from': uid,
          'preview': code,
          'type': ChatMessageType.invite.name,
          'at': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
        'unread': {toUid: FieldValue.increment(1)},
      }, SetOptions(merge: true))
      ..set(chatRef.collection('messages').doc(), {
        'from': uid,
        'type': ChatMessageType.invite.name,
        'body': code,
        'at': FieldValue.serverTimestamp(),
        'flagged': false,
      });
    await batch.commit();
  }

  Future<void> markRead(String otherUid) async {
    final uid = _uid;
    if (uid == null) return;
    await _db
        .collection('chats')
        .doc(chatIdFor(uid, otherUid))
        .set({'unread': {uid: 0}}, SetOptions(merge: true));
  }

  Stream<List<ChatThreadSummary>> watchThreads() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('chats')
        .where('members', arrayContains: uid)
        .orderBy('updatedAt', descending: true)
        .limit(50)
        .snapshots()
        .map((q) => q.docs
            .map((d) => ChatThreadSummary.fromMap(d.id, uid, d.data()))
            .toList(growable: false));
  }
}

class ChatThreadSummary {
  const ChatThreadSummary({
    required this.chatId,
    required this.otherUid,
    required this.preview,
    required this.unread,
    this.lastType = ChatMessageType.text,
    this.updatedAt,
  });

  final String chatId;
  final String otherUid;
  final String preview;
  final int unread;

  /// So the row can say "invited you to a game" instead of showing a bare
  /// six-character code that means nothing out of context.
  final ChatMessageType lastType;

  final DateTime? updatedAt;

  factory ChatThreadSummary.fromMap(
    String id,
    String myUid,
    Map<String, Object?> m,
  ) {
    final members = ((m['members'] as List?) ?? const []).cast<String>();
    final last = (m['lastMessage'] as Map?) ?? const {};
    return ChatThreadSummary(
      chatId: id,
      otherUid: members.firstWhere((u) => u != myUid, orElse: () => ''),
      preview: (last['preview'] as String?) ?? '',
      unread: (((m['unread'] as Map?)?[myUid]) as num?)?.toInt() ?? 0,
      lastType: ChatMessageType.values.firstWhere(
        (t) => t.name == last['type'],
        orElse: () => ChatMessageType.text,
      ),
      updatedAt: (m['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

final socialRepositoryProvider = Provider<SocialRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return SocialRepository(FirebaseFirestore.instance, FirebaseAuth.instance);
});
