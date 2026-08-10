# 07 — Social, Presence & Chat

## 1. Identity

| Concern | Decision |
|---|---|
| First launch | **Anonymous auth** immediately, silently. No sign-in wall. |
| Display name | `Name#1234`. Names are not unique; the 4-digit tag makes them addressable. |
| Upgrading | `linkWithCredential` (Google / Apple / email) preserves uid, stats, friends, rating |
| Required for | Friends, online play, ranked. **Not** required for offline play or vs AI. |
| Anonymous limits | Cannot be added as a friend, cannot play ranked (anti-smurf), warned that data is device-bound |
| Apple Sign-In | Mandatory on iOS if Google Sign-In ships — App Store guideline 4.8 |
| Deletion | Auth `onDelete` → purge profile, friends edges, chats; anonymize move history |

---

## 2. Friends

### 2.1 Model

Friendship is symmetric and stored **denormalized on both sides** (`users/{a}/friends/{b}`
and `users/{b}/friends/{a}`), written only by a Cloud Function inside a transaction.
Denormalizing means the friends list is one collection read with no joins — the right
call for a screen that opens constantly.

### 2.2 Finding people

| Method | Notes |
|---|---|
| **Friend code** | Every profile has a shareable `Name#1234`. Primary method. |
| Name prefix search | Query on `nameLower` with a `>=`/`<` range. Rate-limited, min 3 chars. |
| Recent opponents | "You played 3 games with Sara — add friend?" — highest-converting entry point |
| Deep link / QR | `shapesgame.app/u/Name-1234`, plus an in-app QR for playing in the same room |
| Contacts | **Deliberately not implemented.** Contact upload is a privacy and review-process liability for an app with a child audience, and the friend code covers the need. |

### 2.3 Request flow

```
A sends  → callable sendFriendRequest(toUid)
           ├ reject if blocked either way
           ├ reject if already friends
           ├ reject if a pending request exists in either direction
           ├ rate limit: 20 outgoing/day, 5/minute
           └ create friendRequests/{A_B}, FCM to B
B accepts→ callable respondFriendRequest(id, 'accepted')
           └ transaction: write both friends edges, mark accepted, FCM to A
```

Deterministic request ids (`${from}_${to}`) make duplicates impossible without locking.

### 2.4 Blocking

`users/{uid}/private/blocked` holds an array of uids. Blocking:
- removes the friendship both ways
- hides both users from each other's search results
- prevents matchmaking from pairing them
- hides existing chat history from the blocker's view (messages are retained server-side
  for moderation, not deleted)

The block list lives under `private/` so a blocked user cannot see that they were blocked.

---

## 3. Presence

### 3.1 States

| State | Meaning | Badge |
|---|---|---|
| `offline` | No connected session | Grey |
| `online` | App in foreground, not playing | Green |
| `in_game` | In an active match (`gameId` set) | Blue, with "In a game" and a **Watch** button if the game allows spectators |
| `away` | Backgrounded, or 5 min idle in-app | Amber |

This directly satisfies "*see if friends is online and know if it is in a game or not*".

### 3.2 Pipeline

```
Flutter client
   │  heartbeat every 45 s while alive, plus lifecycle and game transitions
   ▼
Firestore users/{uid}.presence   { state, gameId, updatedAt }
   │
   ▼
Friends list: ONE query, N presence badges — readers age out stale heartbeats
```

**Why there is no Realtime Database in this picture:** RTDB buys `onDisconnect()`, which
Firestore lacks, but it is a second database to provision and secure, and the friends
screen wants presence on the *user document* so 60 friends render from one query. That
means RTDB only pays for itself once a Cloud Function mirrors it into Firestore — a
billing-enabled project for a coloured dot.

So the client heartbeats instead, and the **reader** decides: presence older than
`Presence.staleAfter` (3 minutes) reads as offline whatever it claims. A client that is
killed stops heartbeating and ages out by itself. The cost is that going offline can lag
by up to the stale window, which a friends list can afford.

### 3.3 Client rules

- Heartbeat every 45 s, well inside the stale window, so a couple of dropped writes
  cannot blink a live player offline.
- On `AppLifecycleState.paused` → `away`; on `detached` → `offline`.
- On entering a game → `{state: 'in_game', gameId}`; on leaving → `online`.
- Every presence write is best-effort and swallows its own errors. Presence is
  decoration and must never be able to fail the screen it is attached to — it once did:
  a presence write against a database that had never been created was what made joining
  a room report "something went wrong".

### 3.4 Privacy

`settings.presenceVisibility ∈ {friends, everyone, nobody}`, default **friends**. When
set to `nobody` the client simply publishes `offline` regardless of what it is doing.
Being able to disappear is table stakes.

---

## 4. Chat

### 4.1 Three surfaces

| Surface | Where | Who | Content |
|---|---|---|---|
| **Friend DM** | `chats/{chatId}/messages` | Accepted friends only | Free text + emoji + game invites |
| **In-match chat** | `games/{gid}/chat` | Match participants | Free text **if all participants are mutual friends**, otherwise emote-only |
| **Emote bar** | Same as in-match | Everyone, always | Fixed set of ~16 reactions |

### 4.2 The stranger-chat decision

The source product is labelled **3+**. Even if the app targets an older audience, an app
that pairs strangers and gives them a free-text box faces two hard problems: platform
age-rating rules (Apple 4.3/1.2, Google Families policy) and actual child-safety risk.

**Recommendation, and the configured default:**

- **Free text is unlocked only between accepted friends.**
- **Strangers get emotes only** — a fixed, curated, translatable set.
- A settings toggle `allowStrangerChat` exists but defaults **off**, and is hard-gated
  off entirely for accounts flagged as under-13.
- Quick phrases ("Good luck!", "Nice move!", "Good game", "Sorry!", "Rematch?") cover
  ~95 % of what players actually want to say to a stranger, and they translate cleanly
  into Arabic and every other locale.

This is not a hypothetical concern — it is the most common reason a multiplayer app with
a young-skewing audience gets rejected or age-gated into a smaller market. Building it
this way from the start costs almost nothing; retrofitting it after a rejection is
expensive.

### 4.3 Emote set

16 emotes, each with an animation on the sender's tray and a sound:

```
👍  👏  😂  😮  😢  😎  🔥  💪
❤️  🎉  🤔  😅  🙏  ⚡  🎯  🤝
```

Rate limit: **4 per 10 seconds** per player, then a 15-second cooldown, enforced
client-side and by a rules `request.time` check against the last message. Emote spam is
the main way emotes get weaponized; the cooldown is the whole mitigation.

### 4.4 Message document

```jsonc
{
  "from": "uidA",
  "type": "text",          // text | emote | quick | invite | system
  "body": "gg",            // emote id / quick-phrase key / gameId for invites
  "at": <serverTs>,
  "flagged": false,
  "clientId": "uuid"       // dedupe on retry
}
```

Validation in rules: `type` in the enum, `body` ≤ 300 chars for `text`, `from == uid()`,
`at == request.time`.

### 4.5 Moderation

`moderateMessage` (Firestore `onCreate`):

1. **Profanity filter** — per-locale word lists including Arabic and Arabizi
   (Latin-script Arabic: "5ara", "kos", digit substitutions). An English-only filter is
   worse than useless for this app's likely audience.
2. **PII detection** — phone numbers, emails, and social handles are stripped from
   stranger-visible surfaces. Protecting minors from being contacted off-platform is the
   point.
3. **Link stripping** — no URLs from non-friends, ever.
4. **Flooding** — >10 messages in 10 s ⇒ `chatMuted` for 5 minutes.
5. On a hit: `flagged: true`, body replaced with a placeholder, entry written to
   `moderation/{id}` for review.

Plus a user-facing **Report** action on any message and any player, writing to
`reports/{id}` with the surrounding 20 messages as context.

### 4.6 Unread counts

`chats/{chatId}.unread` is a map of `uid → count`, incremented by a function on message
create, zeroed by the client when the thread opens. Cheap, and it means the badge on the
home screen is one document read.

---

## 5. Notifications (FCM)

| Notification | Trigger | Default | Grouping |
|---|---|---|---|
| It's your turn | `onMoveWritten`, only for async games or when the recipient is backgrounded | On | Per game |
| Friend request | `sendFriendRequest` | On | Collapsed |
| Request accepted | `respondFriendRequest` | On | Collapsed |
| Game invite | Invite created | On | Per invite, 5 min TTL |
| DM received | Message create, recipient not in the thread | On | Per chat thread |
| Friend came online | Presence mirror, ≤ 3/day, only "favorite" friends | **Off** | Collapsed |
| Turn expiring | Async game, 20 h elapsed | On | Per game |
| Your rank changed | Weekly leaderboard rebuild | Off | — |

Rules that keep this from becoming spam:
- Never notify a user whose app is in the foreground on that screen.
- Global quiet hours from the user's locale (default 22:00–08:00), configurable.
- Hard cap of 8 notifications per user per day; excess is dropped, not queued.
- All copy is localized server-side from `users/{uid}.locale`, not client-side.
- Tokens live in `users/{uid}/private/`; stale tokens are pruned on `messaging/registration-token-not-registered`.

Deep links: every notification carries `route` (`/game/{id}`, `/chat/{id}`, `/friends`)
consumed by `go_router`, with the cold-start case handled via
`getInitialMessage()`.

---

## 6. Screens

```
Friends
├─ [tab] Friends        list, presence badge, "In a game — Watch", "Invite to play"
├─ [tab] Requests       incoming (accept/decline) + outgoing (cancel)
└─ [tab] Add            friend code entry, name search, QR, recent opponents

Chats
├─ Thread list          avatar, last message, unread badge, presence dot
└─ Thread               messages, emoji picker, "Invite to game" button, report/block

In-game overlay
├─ Emote bar            always available, 16 emotes, cooldown ring
└─ Chat sheet           free text only if all participants are mutual friends
```

### 6.1 Friend row anatomy

```
┌────────────────────────────────────────────────────────┐
│ (avatar)●  Sara#2210            ⭐             [Invite] │
│            In a game · 4 players            [ Watch ]  │
└────────────────────────────────────────────────────────┘
   ● = presence dot (grey/green/blue/amber)
   ⭐ = favorite (pins to top, enables "came online" notifications)
```

The **Watch** button is the feature that makes presence feel alive rather than
decorative — seeing "Sara is in a game" and being able to jump in as a spectator with
one tap is what turns a friends list into a reason to open the app.
