import 'package:flutter/foundation.dart';
import 'package:shapes_engine/shapes_engine.dart';

/// Presence states shown on the friends list.
enum PresenceState { offline, online, away, inGame;

  static PresenceState fromName(String? s) => switch (s) {
        'online' => PresenceState.online,
        'away' => PresenceState.away,
        'in_game' => PresenceState.inGame,
        _ => PresenceState.offline,
      };

  String get wireName => switch (this) {
        PresenceState.offline => 'offline',
        PresenceState.online => 'online',
        PresenceState.away => 'away',
        PresenceState.inGame => 'in_game',
      };
}

@immutable
class Presence {
  const Presence({
    required this.state,
    this.gameId,
    this.updatedAt,
  });

  final PresenceState state;
  final String? gameId;
  final DateTime? updatedAt;

  static const unknown = Presence(state: PresenceState.offline);

  /// A client that is killed or loses the network stops heartbeating without
  /// getting to say goodbye, so a heartbeat this old is read as offline. The
  /// writer refreshes far more often than this; see `PresenceRepository`.
  static const staleAfter = Duration(minutes: 3);

  /// Null [updatedAt] means the server timestamp has not resolved yet — that
  /// is a write in flight, not a dead client, so it counts as fresh.
  bool get isFresh =>
      updatedAt == null ||
      DateTime.now().difference(updatedAt!).abs() < staleAfter;

  bool get isOnline => state != PresenceState.offline && isFresh;
  bool get isInGame =>
      state == PresenceState.inGame && gameId != null && isFresh;

  /// What a list row should show, after staleness is taken into account.
  PresenceState get effectiveState =>
      isFresh ? state : PresenceState.offline;

  factory Presence.fromMap(Map<String, Object?>? m) {
    if (m == null) return unknown;
    return Presence(
      state: PresenceState.fromName(m['state'] as String?),
      gameId: m['gameId'] as String?,
      updatedAt: _ts(m['updatedAt']),
    );
  }
}

@immutable
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.tag,
    this.avatarId = 'default',
    this.isAnonymous = true,
    this.rating = 1200,
    this.played = 0,
    this.won = 0,
    this.lost = 0,
    this.drawn = 0,
    this.streak = 0,
    this.bestStreak = 0,
    this.presence = Presence.unknown,
    this.allowStrangerChat = false,
    this.allowSpectators = true,
    this.locale = 'en',
    this.createdAt,
  });

  final String uid;
  final String displayName;

  /// Four digits, so display names need not be unique: `Name#4821`.
  final String tag;

  final String avatarId;
  final bool isAnonymous;
  final int rating;
  final int played;
  final int won;
  final int lost;
  final int drawn;
  final int streak;
  final int bestStreak;
  final Presence presence;
  final bool allowStrangerChat;
  final bool allowSpectators;
  final String locale;
  final DateTime? createdAt;

  /// The shareable friend code.
  String get handle => '$displayName#$tag';

  double get winRate => played == 0 ? 0 : won / played;

  factory UserProfile.fromMap(String uid, Map<String, Object?> m) =>
      UserProfile(
        uid: uid,
        displayName: m['displayName'] as String? ?? 'Player',
        tag: m['tag'] as String? ?? '0000',
        avatarId: m['avatarId'] as String? ?? 'default',
        isAnonymous: m['isAnonymous'] as bool? ?? true,
        rating: _int(_nested(m, 'rating', 'casual')) ?? 1200,
        played: _int(_nested(m, 'stats', 'played')) ?? 0,
        won: _int(_nested(m, 'stats', 'won')) ?? 0,
        lost: _int(_nested(m, 'stats', 'lost')) ?? 0,
        drawn: _int(_nested(m, 'stats', 'drawn')) ?? 0,
        streak: _int(_nested(m, 'stats', 'streak')) ?? 0,
        bestStreak: _int(_nested(m, 'stats', 'bestStreak')) ?? 0,
        presence: Presence.fromMap(
          (m['presence'] as Map?)?.cast<String, Object?>(),
        ),
        allowStrangerChat:
            _nested(m, 'settings', 'allowStrangerChat') as bool? ?? false,
        allowSpectators:
            _nested(m, 'settings', 'allowSpectators') as bool? ?? true,
        locale: m['locale'] as String? ?? 'en',
        createdAt: _ts(m['createdAt']),
      );

  Map<String, Object?> toCreateMap() => {
        'displayName': displayName,
        'nameLower': displayName.toLowerCase(),
        'tag': tag,
        'avatarId': avatarId,
        'isAnonymous': isAnonymous,
        'locale': locale,
        'rating': {'casual': 1200, 'ranked': 1200, 'rd': 350},
        'stats': {
          'played': 0,
          'won': 0,
          'lost': 0,
          'drawn': 0,
          'streak': 0,
          'bestStreak': 0,
        },
        'settings': {
          'allowStrangerChat': false,
          'allowSpectators': true,
        },
        'flags': {'tutorialDone': false, 'banned': false},
      };

  UserProfile copyWith({
    String? displayName,
    String? avatarId,
    Presence? presence,
    bool? isAnonymous,
  }) =>
      UserProfile(
        uid: uid,
        displayName: displayName ?? this.displayName,
        tag: tag,
        avatarId: avatarId ?? this.avatarId,
        isAnonymous: isAnonymous ?? this.isAnonymous,
        rating: rating,
        played: played,
        won: won,
        lost: lost,
        drawn: drawn,
        streak: streak,
        bestStreak: bestStreak,
        presence: presence ?? this.presence,
        allowStrangerChat: allowStrangerChat,
        allowSpectators: allowSpectators,
        locale: locale,
        createdAt: createdAt,
      );
}

@immutable
class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.from,
    required this.to,
    required this.status,
    this.fromName = '',
    this.createdAt,
  });

  final String id;
  final String from;
  final String to;
  final String status;
  final String fromName;
  final DateTime? createdAt;

  factory FriendRequest.fromMap(String id, Map<String, Object?> m) =>
      FriendRequest(
        id: id,
        from: m['from'] as String? ?? '',
        to: m['to'] as String? ?? '',
        status: m['status'] as String? ?? 'pending',
        fromName: m['fromName'] as String? ?? '',
        createdAt: _ts(m['createdAt']),
      );
}

enum ChatMessageType { text, emote, quick, invite, system }

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.from,
    required this.type,
    required this.body,
    this.at,
    this.editedAt,
    this.flagged = false,
  });

  final String id;
  final String from;
  final ChatMessageType type;
  final String body;
  final DateTime? at;

  /// Set once the author corrects the message. Shown, never hidden — a silent
  /// edit is the thing people actually object to.
  final DateTime? editedAt;

  final bool flagged;

  bool get isEdited => editedAt != null;

  factory ChatMessage.fromMap(String id, Map<String, Object?> m) => ChatMessage(
        id: id,
        from: m['from'] as String? ?? '',
        type: ChatMessageType.values.firstWhere(
          (t) => t.name == m['type'],
          orElse: () => ChatMessageType.text,
        ),
        body: m['body'] as String? ?? '',
        at: _ts(m['at']),
        editedAt: _ts(m['editedAt']),
        flagged: m['flagged'] as bool? ?? false,
      );
}

/// A live online game document.
@immutable
class OnlineGame {
  const OnlineGame({
    required this.id,
    required this.status,
    required this.mode,
    required this.state,
    required this.seats,
    this.turnStartedAt,
    this.turnDurationSec,
    this.rematchVotes = const {},
    this.rematchGameId,
    this.hostUid,
  });

  final String id;
  final String status; // waiting | active | finished | aborted
  final String mode;
  final GameState state;
  final List<OnlineSeat> seats;
  final DateTime? turnStartedAt;
  final int? turnDurationSec;
  final Set<String> rematchVotes;

  /// The game everyone moves to once a rematch is agreed. Written by the host
  /// onto the finished game so every client learns about it from the snapshot
  /// it is already watching.
  final String? rematchGameId;

  final String? hostUid;

  bool get isActive => status == 'active';
  bool get isWaiting => status == 'waiting';

  int? seatOf(String uid) {
    for (final s in seats) {
      if (s.uid == uid) return s.seat;
    }
    return null;
  }

  DateTime? get turnDeadline => (turnStartedAt == null || turnDurationSec == null)
      ? null
      : turnStartedAt!.add(Duration(seconds: turnDurationSec!));

  factory OnlineGame.fromMap(String id, Map<String, Object?> m) => OnlineGame(
        id: id,
        status: m['status'] as String? ?? 'waiting',
        mode: m['mode'] as String? ?? 'casual',
        state: GameCodec.fromFirestore(m),
        seats: ((m['seats'] as List?) ?? const [])
            .map((e) => OnlineSeat.fromMap(
                (e as Map).cast<String, Object?>()))
            .toList(),
        turnStartedAt: _ts(m['turnStartedAt']),
        turnDurationSec: _int(m['turnDurationSec']),
        rematchVotes: ((m['rematch'] as Map?)?['votes'] as Map?)
                ?.keys
                .map((e) => e as String)
                .toSet() ??
            const {},
        rematchGameId: (m['rematch'] as Map?)?['gameId'] as String?,
        hostUid: m['hostUid'] as String?,
      );

  /// Seats a rematch has to wait for. Bots have no uid and cannot vote, so
  /// requiring them would mean a rematch never starts.
  Set<String> get humanUids => {
        for (final s in seats)
          if (!s.isBot && s.uid != null) s.uid!,
      };

  bool get rematchAgreed =>
      humanUids.isNotEmpty && rematchVotes.containsAll(humanUids);
}

@immutable
class OnlineSeat {
  const OnlineSeat({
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

  factory OnlineSeat.fromMap(Map<String, Object?> m) => OnlineSeat(
        seat: _int(m['seat']) ?? 0,
        name: m['name'] as String? ?? 'Player',
        uid: m['uid'] as String?,
        avatarId: m['avatarId'] as String? ?? 'default',
        isBot: m['isBot'] as bool? ?? false,
        botLevel: m['botLevel'] == null
            ? null
            : Difficulty.fromName(m['botLevel']! as String),
        connected: m['connected'] as bool? ?? true,
        rating: _int(m['rating']),
      );

  Map<String, Object?> toMap() => {
        'seat': seat,
        'name': name,
        'uid': uid,
        'avatarId': avatarId,
        'isBot': isBot,
        if (botLevel != null) 'botLevel': botLevel!.name,
        'connected': connected,
        if (rating != null) 'rating': rating,
      };
}

// ------------------------------------------------------------------ helpers

int? _int(Object? v) => v is num ? v.toInt() : null;

Object? _nested(Map<String, Object?> m, String a, String b) =>
    (m[a] as Map?)?[b];

/// Firestore returns `Timestamp`; RTDB returns millis. Handle both without
/// importing cloud_firestore into the model layer.
DateTime? _ts(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  try {
    // ignore: avoid_dynamic_calls
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}
