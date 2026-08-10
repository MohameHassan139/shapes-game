# 05 — Firebase Backend

## 1. Service split

| Service | Used for | Why this one |
|---|---|---|
| **Auth** | Anonymous → linked Google / Apple / email | Anonymous lets a player start instantly; linking preserves their stats |
| **Firestore** | Profiles, games, moves, friends, chat, matchmaking, leaderboards | Rich queries, per-document listeners, good offline cache |
| **Cloud Functions** | Ranked move validation, rating, turn timeouts, moderation, notifications | Trusted execution. Optional: everything a casual player touches works without them (see §4) |
| **FCM** | "Your turn", invites, friend requests, chat | Async/correspondence play depends on it |
| **App Check** | Abuse prevention on Firestore + Functions | Blocks scripted clients cheaply |
| **Analytics / Crashlytics** | Funnels, crash triage | |
| **Remote Config** | AI budgets, turn timers, feature flags, daily puzzle | Lets us retune difficulty without a release |
| **Storage** | (Optional) custom avatars | Only if custom uploads ship; preset avatars need no storage |

---

## 2. Firestore schema

### 2.1 `users/{uid}`

```jsonc
{
  "displayName": "Mohamed",
  "nameLower": "mohamed",              // for prefix search
  "tag": "4821",                       // displayName#tag, so names need not be unique
  "avatarId": "fox_03",
  "countryCode": "EG",
  "locale": "ar",
  "createdAt": <ts>,
  "lastSeenAt": <ts>,
  "isAnonymous": true,

  "rating": { "casual": 1200, "ranked": 1200, "rd": 350, "vol": 0.06 },

  "stats": {
    "played": 0, "won": 0, "lost": 0, "drawn": 0,
    "streak": 0, "bestStreak": 0,
    "byPlayerCount": { "2": {"played":0,"won":0}, "3": {...}, "4": {...} },
    "winsByCondition": { "sameSize": 0, "ordered": 0, "concentric": 0 },
    "vsAi": { "easy": {...}, "medium": {...}, "hard": {...}, "veryHard": {...}, "master": {...} }
  },

  "presence": { "state": "online", "gameId": null, "updatedAt": <ts> },  // client heartbeat, §3

  "settings": {
    "sound": true, "music": true, "haptics": true,
    "theme": "classic", "colorblindGlyphs": false,
    "allowFriendRequests": true,
    "allowStrangerChat": false,        // default OFF — see doc 07
    "allowSpectators": true
  },

  "flags": { "tutorialDone": false, "banned": false, "chatMuted": false },
  "activeGameIds": ["g_..."]           // ≤ 20, for "resume game"
}
```

**Subcollections** (kept out of the main doc so a profile read stays one small document):

```
users/{uid}/friends/{friendUid}        { since, favorite, note }
users/{uid}/private/{doc}              fcmTokens, blockedUids, email — owner-read only
users/{uid}/history/{gameId}           { finishedAt, result, playerCount, mode, moves }
users/{uid}/achievements/{achId}       { unlockedAt, progress }
```

`fcmTokens` lives under `private/` so it is never readable by another player.

### 2.2 `friendRequests/{requestId}`

Top-level, not nested, so both parties can query it with one index.

```jsonc
{
  "from": "uidA", "to": "uidB",
  "status": "pending",                 // pending | accepted | declined | cancelled
  "createdAt": <ts>, "respondedAt": null,
  "participants": ["uidA", "uidB"]     // array-contains index
}
```

`requestId = "${from}_${to}"` — deterministic, so duplicate requests are impossible
without any transaction.

### 2.3 `games/{gameId}`

The hot document. One listener per participant.

```jsonc
{
  "mode": "casual",                    // casual | ranked | private | async
  "status": "active",                  // waiting | active | finished | aborted
  "playerCount": 4,
  "variants": { "concentric": true, "sameSize": true, "ordered": true, "teams": false },

  "seats": [
    { "seat": 0, "uid": "uidA", "name": "Mohamed", "tag": "4821",
      "avatarId": "fox_03", "isBot": false, "connected": true, "rating": 1240 },
    { "seat": 1, "uid": null, "name": "Prime", "avatarId": "bot_05",
      "isBot": true, "botLevel": "master", "connected": true }
  ],
  "playerUids": ["uidA", "uidB"],      // array-contains for "my games"; excludes bots

  "board":     { "13": 0, "4": 1, "26": 0 },   // "slot" → seat
  "remaining": [[3,2,3],[3,3,2],[3,3,3],[3,3,3]],
  "turn": 1,
  "moveCount": 3,

  "turnStartedAt": <serverTs>,
  "turnDurationSec": 60,
  "turnDeadlineAt": <ts>,              // written by server; clients only read

  "result": null,                      // { type, seat, patternIds, slots }
  "rematch": { "votes": { "uidA": true }, "nextGameId": null },

  "createdAt": <ts>, "updatedAt": <ts>, "finishedAt": null,
  "lastMoveBy": 0,
  "spectatorCount": 0
}
```

**Subcollections:**

```
games/{gameId}/moves/{000..026}        { seat, slot, at, clientTs }
games/{gameId}/chat/{msgId}            { from, type, body, at, flagged }
games/{gameId}/presence/{uid}          { connected, lastPing }   // optional heartbeat
```

The `moves` subcollection is written **in addition** to mutating `board`. It costs one
extra write per move and buys: a tamper-evident audit trail, free replays, post-game
analysis, and a way for the server to recompute the board from scratch during a dispute.
Worth it.

Document IDs in `moves` are the zero-padded ply number. This makes them ordered, and it
makes a duplicate/replayed move a **create collision** rather than a silent overwrite —
free idempotency.

### 2.4 `matchmaking/{ticketId}`

```jsonc
{
  "uid": "uidA", "playerCount": 2, "mode": "ranked",
  "rating": 1240, "ratingBand": 12,     // floor(rating / 100), for equality queries
  "region": "eu-west",
  "status": "searching",                // searching | matched | cancelled | expired
  "gameId": null,
  "createdAt": <ts>, "expiresAt": <ts>
}
```

### 2.5 `rooms/{code}`

```jsonc
{
  "code": "K7M2Q9",                     // doc id; 6 chars from an unambiguous alphabet
  "hostUid": "uidA", "gameId": "g_...",
  "playerCount": 4, "mode": "private",
  "joinedUids": ["uidA"],
  "createdAt": <ts>, "expiresAt": <ts>  // 2 hours; TTL policy deletes
}
```

Alphabet excludes `0/O/1/I/L` — six characters from a 31-symbol alphabet gives ~887 M
codes, plenty with a 2-hour lifetime.

### 2.6 `chats/{chatId}` (friend DMs)

```jsonc
{
  "chatId": "uidA_uidB",               // the two uids, sorted, joined — deterministic
  "members": ["uidA", "uidB"],
  "lastMessage": { "from": "uidA", "preview": "gg", "at": <ts> },
  "unread": { "uidA": 0, "uidB": 3 },
  "updatedAt": <ts>
}
chats/{chatId}/messages/{msgId}        { from, type, body, at, readBy: [], flagged }
```

### 2.7 `leaderboards/{scope}/entries/{uid}`

`scope ∈ {global_ranked, global_casual, country_EG, weekly_2024w31}`.
Written by a scheduled function, never by clients.

```jsonc
{ "uid": "...", "name": "Mohamed", "tag":"4821", "avatarId": "fox_03",
  "rating": 1580, "played": 214, "won": 140, "rank": 37, "updatedAt": <ts> }
```

### 2.8 Required composite indexes

```jsonc
[
  { "collection": "games",           "fields": [["playerUids","ARRAY"],["status","ASC"],["updatedAt","DESC"]] },
  { "collection": "matchmaking",     "fields": [["mode","ASC"],["playerCount","ASC"],["status","ASC"],["ratingBand","ASC"],["createdAt","ASC"]] },
  { "collection": "friendRequests",  "fields": [["participants","ARRAY"],["status","ASC"],["createdAt","DESC"]] },
  { "collection": "chats",           "fields": [["members","ARRAY"],["updatedAt","DESC"]] },
  { "collectionGroup": "history",    "fields": [["finishedAt","DESC"]] }
]
```

---

## 3. Presence

Presence lives in Firestore, on the user document, written by the player's own client.

```jsonc
// users/{uid}.presence
{
  "state": "in_game",     // online | in_game | away | offline
  "gameId": "g_...",
  "updatedAt": <serverTimestamp>
}
```

The obvious alternative is the Realtime Database, because Firestore has no
`onDisconnect()` and RTDB does. It was not worth it here. RTDB is a second database to
provision and secure, and the friends list reads presence off the user document anyway
— so RTDB only pays for itself once a Cloud Function is mirroring one into the other,
which means a billing-enabled project for a coloured dot.

Instead the client heartbeats every 45 s while it is alive, and **readers** treat a
heartbeat older than 3 minutes as offline (`Presence.isFresh`). A client that is killed
or loses the network stops heartbeating and ages out on its own, with nothing deployed
to notice. The cost is that "offline" can lag by up to the stale window; for a friends
list that is an acceptable trade for removing an entire database from the stack.

`presence` is the one client-owned field on the user document. The rules allow it in the
update whitelist alongside `displayName` and `settings`: the worst a client can do by
lying is misreport its own dot, and readers discard the claim once it goes stale.

---

## 4. Cloud Functions

**None of these are currently deployed, and casual play does not need them.** Sign-in,
profiles, private rooms, quick match, moves, resign, rematch, presence, friends and chat
are all client writes gated by the rules in §5. Functions require a billing-enabled
project, so everything a first-time player touches was made to work without them.

Two consequences are deliberate, not oversights:

* **Quick match is client-side.** `runMatchmaker` is scheduled, so at best it paired
  players a minute after they queued. `GameRepository.quickMatch` instead claims a seat
  in the oldest open public lobby in a single transaction, and opens one to wait in if
  there is none. It is instant and needs nothing deployed.
* **Bots in an online game are driven by the host's client.** Nothing server-side moves
  them, so `OnlineGameController` plays a bot seat's turn when it is the host, and the
  `isBotMove` rule permits exactly that — host only, bot seat only, still structurally
  legal.

| Function | Trigger | Purpose |
|---|---|---|
| `runMatchmaker` | Scheduled | Pair/group tickets, create the game, flip tickets to `matched`. **Not the live path** — quick match is client-side (see below) |
| `submitMove` | HTTPS callable | **Ranked** move path — authoritative validation |
| `onMoveWritten` | Firestore `onCreate games/{gid}/moves/{ply}` | Verify the casual-path move against the TS engine mirror; roll back and flag on mismatch |
| `onGameFinished` | Firestore `onUpdate games/{gid}` where `status → finished` | Ratings, stats, history docs, achievements, leaderboard deltas, FCM |
| `sweepTurnTimeouts` | Scheduled, every 60 s | Auto-move or forfeit games past `turnDeadlineAt` |
| `sweepStale` | Scheduled, hourly | Expire matchmaking tickets, dead rooms, abandoned `waiting` games |
| `createRoom` / `joinRoom` | HTTPS callable | Generate + resolve invite codes atomically |
| `sendFriendRequest` / `respondFriendRequest` | Callable | Rate-limited, block-list aware |
| `moderateMessage` | Firestore `onCreate` on chat paths | Profanity/PII filter, flag, notify |
| `rebuildLeaderboards` | Scheduled, every 15 min | Rank snapshots |
| `notifyTurn` | Called by `onMoveWritten` | FCM "it's your turn" for async games |
| `onUserDeleted` | Auth `onDelete` | GDPR cleanup |

### 4.1 Presence debouncing matters

A player toggling network on a train can flap `online/offline` many times a minute.
Without debouncing, each flap is a Firestore write **plus** a fan-out to every friend
listening. Debounce 5 s in the function and drop no-op transitions. This is the
difference between a presence system that costs nothing and one that dominates the bill.

### 4.2 Matchmaking algorithm

```
every 20 s, and on ticket create:
  for each (mode, playerCount) bucket:
    tickets ← searching tickets, ordered by createdAt
    widen  ← f(waitSeconds): ±100 rating at 0 s, ±200 at 15 s, ±400 at 30 s, ∞ at 60 s
    greedily group `playerCount` tickets whose ratings fit the widest applicable window
    in one transaction:
       create games/{gameId} (status: active, seats shuffled, turn: 0)
       set each ticket status = matched, gameId
  tickets older than 90 s with no group →
       offer bot fill (client already opted in) or expire
```

Bot fill after 90 s is important: at launch there will not be enough concurrent players
to fill a 4-player ranked queue. The client shows "Adding a computer player" and the
game is marked `mode: casual` so it does not affect ranked rating.

### 4.3 Rating

**Glicko-2**, not Elo — it has a rating *deviation*, so a new player's rating converges
in ~10 games instead of ~50, and it handles the long gaps between sessions that a casual
mobile game produces.

For 3–4 player games, decompose the result into pairwise outcomes: the winner beats each
other seat; non-winners are treated as mutual draws (or ranked by the survival score
from [`02-rules-spec.md`](02-rules-spec.md) §6.1 if that mode is on). Apply all pairwise
updates in a single rating period per game.

Games with any bot seat **never** affect ranked rating.

---

## 5. Security rules

Full text lives in `firebase/firestore.rules`. The shape:

```javascript
rules_version = '2';
service cloud.firestore {
  function signedIn()      { return request.auth != null; }
  function uid()           { return request.auth.uid; }
  function isAppChecked()  { return request.auth.token.firebase.sign_in_provider != null; }

  match /databases/{db}/documents {

    match /users/{userId} {
      allow read: if signedIn();
      allow create: if uid() == userId && isValidNewProfile();
      // whitelist of client-writable fields — ratings and stats are server-only
      allow update: if uid() == userId
                    && request.resource.data.diff(resource.data).affectedKeys()
                         .hasOnly(['displayName','nameLower','avatarId','locale','settings','flags','lastSeenAt']);
      allow delete: if false;

      match /private/{doc}   { allow read, write: if uid() == userId; }
      match /friends/{fid}   { allow read: if uid() == userId; allow write: if false; }  // functions only
      match /history/{gid}   { allow read: if uid() == userId; allow write: if false; }
    }

    match /games/{gameId} {
      allow read: if signedIn();                       // spectating; tighten if allowSpectators is false
      allow create: if false;                          // games are created by functions only
      allow update: if isLegalCasualMove(gameId) || isRematchVote() || isResign();
      allow delete: if false;

      match /moves/{ply} {
        allow read:   if signedIn();
        allow create: if isMyTurn() && plyMatches(ply);
        allow update, delete: if false;                 // append-only
      }

      match /chat/{msgId} {
        allow read:   if isParticipant();
        allow create: if isParticipant() && chatAllowed() && validMessage();
        allow update, delete: if false;
      }
    }

    match /matchmaking/{ticketId} {
      allow read:   if resource.data.uid == uid();
      allow create: if request.resource.data.uid == uid()
                    && request.resource.data.status == 'searching';
      allow update: if resource.data.uid == uid()
                    && request.resource.data.status == 'cancelled';  // cancel only
      allow delete: if false;
    }

    match /chats/{chatId} {
      allow read:   if uid() in resource.data.members;
      allow create: if uid() in request.resource.data.members && areFriends(chatId);
      match /messages/{msgId} {
        allow read:   if uid() in get(/databases/$(db)/documents/chats/$(chatId)).data.members;
        allow create: if isChatMember(chatId) && validMessage() && notBlocked(chatId);
        allow update, delete: if false;
      }
    }

    match /leaderboards/{scope}/entries/{uid} { allow read: if true; allow write: if false; }
    match /rooms/{code}                        { allow read: if signedIn(); allow write: if false; }
  }
}
```

### 5.1 `isLegalCasualMove` — what rules can actually enforce

Firestore rules have no loops and no bitwise operators, so they **cannot** check the 49
win patterns. They *can* check everything structural, which is where cheating would
actually happen:

```javascript
function isLegalCasualMove(gameId) {
  let before = resource.data;
  let after  = request.resource.data;
  let mySeat = seatOf(before, uid());
  let added  = after.board.diff(before.board).affectedKeys();

  return before.status == 'active'
      && before.mode != 'ranked'                          // ranked goes through submitMove
      && before.turn == mySeat
      && added.size() == 1                                 // exactly one slot added
      && !(added.toList()[0] in before.board.keys())        // and it was empty
      && after.board[added.toList()[0]] == mySeat           // claimed for yourself
      && after.moveCount == before.moveCount + 1
      && after.playerCount == before.playerCount            // immutables unchanged
      && after.seats == before.seats
      && after.turnStartedAt == request.time;
}
```

That closes: moving out of turn, overwriting an occupied slot, claiming a slot for
another seat, placing multiple pieces, editing the seat list, and rewriting history.

What it **cannot** close: falsely declaring `result.winner`, or placing a piece size the
player has exhausted (checkable but verbose). Those are caught asynchronously by
`onMoveWritten`, which runs the real TS engine, and by requiring `status: finished`
transitions to come from a function. A client that lies gets its move rolled back and
the account flagged. For a casual friendly game that is the right cost/benefit; ranked
mode uses the callable and is airtight.

### 5.2 A rules trap worth remembering

`affectedKeys()` returns a **Set**, and Sets are not indexable in the rules language.
`isLegalMove` used to pull the claimed slot out with `affectedKeys()[0]`, which is a type
error rather than a syntax error: the expression failed at evaluation time, the rule
denied, and **every online move was rejected**. The compiler only emits a warning for it.

It now names the slot via `lastSlot` and indexes the map by that string, which also forces
`lastSlot` and the board to agree. If a rule denies something that looks obviously
allowed, suspect an evaluation error before suspecting the logic — `firebase deploy`
prints these as `[W] Invalid type` warnings, and they are worth treating as failures.

---

## 6. Cost model

Assume 10 000 DAU, 6 games/day each, 20 moves/game, 3 players average.

| Item | Volume/day | Notes |
|---|---|---|
| Move writes (board update + move doc) | 10 000 × 6 × 20 ÷ 3 seats × 2 = **800 k** | The `÷3` is because each game's moves are shared across its seats |
| Move reads (listener fan-out) | 400 k moves × 3 listeners = **1.2 M** | The dominant cost |
| Presence writes | ~10 000 × 6 = 60 k | With debouncing |
| Chat | ~200 k | |
| Function invocations | ~500 k | Mostly `onMoveWritten` |

At Firestore's public pricing this lands in the low tens of dollars per day at that
scale. Three levers if it needs to come down:

1. **Don't write `moves/` subcollection docs for casual games** — reconstruct replays
   from the final board plus a compact move-order array in the game doc. Halves writes.
2. **Batch the turn timer** — don't write `turnDeadlineAt` per move; derive it on the
   client from `turnStartedAt + turnDurationSec`.
3. **Move live play to RTDB** if it ever becomes the bottleneck — RTDB bills by bandwidth,
   and a move is ~30 bytes. This is a real option but it costs the query richness, so do
   not do it preemptively.

---

## 7. Environments

Three Firebase projects: `shapes-dev`, `shapes-stg`, `shapes-prod`, selected by Flutter
build flavor. `firebase_options_*.dart` generated per flavor by FlutterFire CLI.

Local development runs the **emulator suite** (Auth, Firestore, Functions) with seeded
fixtures, so rules and functions are testable without touching a cloud project. This is
the difference between a rules file that is tested and one that is hoped about.

```bash
cd firebase/test && npm ci && npm test     # rules suite; needs a JDK for the emulator
cd firebase/test && npm run smoke          # signs in for real, checks the deployed rules
```

`npm run smoke` exists because the emulator needs Java, and the rules bug in §5.2 is
precisely the kind that only a real write reveals. It exercises every path the client
takes — profile, presence, room, join, move, resign, rematch, quick match, lobby cancel,
bot fill, friends, chat — with positive *and* negative cases, and prints the cleanup
commands for the documents it created.
