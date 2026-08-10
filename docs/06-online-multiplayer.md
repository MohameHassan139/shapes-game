# 06 — Online Multiplayer

## 1. Authority model

Two paths, chosen by mode. This is a deliberate trade: casual play gets low latency and
low cost; ranked play gets correctness.

| | **Casual / private** | **Ranked** |
|---|---|---|
| Move path | Client writes directly to Firestore | `submitMove` callable Cloud Function |
| Guarded by | Security rules (structural legality) + async `onMoveWritten` verification | Full server-side engine |
| Latency | ~60–120 ms | ~180–400 ms |
| Cost per move | 2 writes | 2 writes + 1 invocation |
| Cheat exposure | A client can lie about a win; caught within seconds, rolled back, account flagged | None |

Rationale: someone playing their friend has no incentive to cheat, and making them wait
on a cold function for every move in a 20-move game is a worse product. Ranked players
do have that incentive, and they will accept 300 ms.

### 1.1 The casual write

```dart
Future<void> submitCasual(Move move) async {
  final db = FirebaseFirestore.instance;
  final gameRef = db.doc('games/$gameId');
  final moveRef = gameRef.collection('moves').doc(ply.toString().padLeft(3, '0'));

  await db.runTransaction((tx) async {
    final snap = await tx.get(gameRef);
    final g = OnlineGameDto.fromSnap(snap);
    if (g.turn != mySeat)            throw NotYourTurn();
    if (g.board.containsKey(slot))   throw SlotTaken();
    if (g.remaining[mySeat][size]==0) throw NoPiecesLeft();

    final next = engine.apply(g.toEngineState(), move);   // shapes_engine — local truth

    tx.update(gameRef, {
      'board.$slot': mySeat,
      'remaining': next.remainingAsList,
      'turn': next.turn,
      'moveCount': next.moveCount,
      'lastMoveBy': mySeat,
      'turnStartedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (next.result != null) ...{
        'status': 'finished',
        'result': next.result!.toMap(),
        'finishedAt': FieldValue.serverTimestamp(),
      },
    });
    tx.set(moveRef, {'seat': mySeat, 'slot': slot, 'at': FieldValue.serverTimestamp()});
  });
}
```

The transaction plus the deterministic move-document id make this **idempotent**: a
retried write after a flaky network fails on the `moves/{ply}` create rather than
double-applying.

### 1.2 The ranked callable

```ts
export const submitMove = onCall({ enforceAppCheck: true }, async (req) => {
  const { gameId, ply, slot } = req.data;
  const uid = req.auth?.uid; if (!uid) throw new HttpsError('unauthenticated', '');

  return db.runTransaction(async (tx) => {
    const g = (await tx.get(db.doc(`games/${gameId}`))).data()!;
    const seat = g.seats.findIndex((s: any) => s.uid === uid);

    assert(g.status === 'active',        'failed-precondition', 'game not active');
    assert(g.turn === seat,              'failed-precondition', 'not your turn');
    assert(g.moveCount === ply,          'aborted',             'stale ply');   // replay guard
    assert(!(slot in g.board),           'failed-precondition', 'slot taken');
    assert(g.remaining[seat][slot % 3] > 0, 'failed-precondition', 'no pieces');

    const next = engine.apply(engine.fromDoc(g), { seat, slot });   // TS mirror
    tx.update(...); tx.set(moveDoc, ...);
    return { ok: true, result: next.result ?? null };
  });
});
```

`moveCount === ply` is the replay guard: a duplicate submission of the same move is
rejected as stale rather than applied twice.

---

## 2. Client-side flow: `OnlineGameController`

```
       user taps a slot
              │
              ▼
   ┌──────────────────────┐
   │ local legality check │  shapes_engine — instant rejection, no round trip
   └──────────┬───────────┘
              │ legal
              ▼
   ┌──────────────────────┐
   │  OPTIMISTIC APPLY    │  piece drops immediately, rendered "pending" (85 % opacity)
   └──────────┬───────────┘
              │
              ▼
   ┌──────────────────────┐        failure
   │  write / callable    │───────────────────┐
   └──────────┬───────────┘                   │
              │ success                       ▼
              ▼                    ┌─────────────────────┐
   ┌──────────────────────┐        │ ROLL BACK + shake   │
   │ snapshot arrives     │        │ + reason toast      │
   │ → reconcile, clear   │        └─────────────────────┘
   │   pending flag       │
   └──────────────────────┘
```

**Reconciliation rule:** the Firestore snapshot is always the truth. If a snapshot
arrives that does not contain the pending move (and `moveCount` has advanced past it),
the local move is discarded and the board animates to the server state. Never merge —
merging is how boards desynchronize.

Optimistic apply is worth the complexity here: without it, every tap has a visible
100–300 ms delay, which on a tactile board game feels broken.

---

## 3. Game lifecycle

```
                        ┌──────────┐
     quick match ──────▶│ waiting  │◀────── private room created
     friend invite ────▶└────┬─────┘
                             │ all seats filled (or bot-filled after 90 s)
                             ▼
                        ┌──────────┐
                        │  active  │◀──┐
                        └────┬─────┘   │ move
                             │         └───
        win / draw / resign / timeout / all-disconnect
                             ▼
                        ┌──────────┐        both vote          ┌──────────┐
                        │ finished │──────── rematch ─────────▶│ new game │
                        └────┬─────┘                            └──────────┘
                             │ 24 h
                             ▼
                        TTL delete (history docs persist)
```

`aborted` is a separate terminal state for games that never started (host left the
lobby, nobody joined). Aborted games do not appear in history and do not affect stats.

---

## 4. Joining a game

### 4.1 Quick match

1. Client writes a `matchmaking` ticket (`playerCount`, `mode`, `rating`, `ratingBand`).
2. Client listens to its own ticket document.
3. `runMatchmaker` groups tickets and creates the game (see [`05`](05-firebase-backend.md) §4.2).
4. Ticket flips to `matched` with `gameId`; client navigates to the game.
5. Cancel = client sets `status: cancelled`; the matchmaker skips it.

The client shows a live "searching… widening range" indicator driven by elapsed time, so
the widening schedule is visible rather than mysterious.

### 4.2 Private room (invite code)

1. Host calls `createRoom({playerCount, variants, allowBots})`.
2. Function generates a unique 6-char code, creates `rooms/{code}` and a `waiting` game.
3. Host shares via `share_plus`: `https://shapesgame.app/j/K7M2Q9` (Firebase Dynamic
   Links replacement — use App Links / Universal Links directly, since Dynamic Links is
   sunset).
4. Guest calls `joinRoom({code})`; function assigns the next free seat transactionally.
5. When seats are full — or the host taps "Start with bots" — status flips to `active`.

Deep link handling: `go_router` route `/j/:code` → if signed in, join; if not, sign in
anonymously first and then join. Never lose the code across the auth hop.

### 4.3 Direct friend invite

Host creates the room, then writes an invite that the friend receives as an FCM push
*and* an in-app banner (push may be denied). Invite expires in 5 minutes.

---

## 5. Turn timers

| Mode | Per-turn budget | On timeout |
|---|---|---|
| Blitz | 10 s | Random legal move is auto-played |
| Standard | 60 s | Random legal move is auto-played; 3 consecutive timeouts ⇒ forfeit |
| Casual/private | 120 s | Same, 3 strikes |
| Async / correspondence | 24 h | Forfeit; FCM reminder at 20 h |

Implementation:

- `turnStartedAt` is a **server** timestamp. Clients never write a client clock into it.
- Clients compute the countdown as `turnStartedAt + turnDurationSec - estimatedServerNow`,
  where `estimatedServerNow` uses an offset measured once per session by comparing the
  local clock against the server timestamp echoed back on the client's own last write.
- `sweepTurnTimeouts` runs every 60 s and is the **only** authority on timeouts. Client
  countdowns are cosmetic. A client whose clock is wrong cannot force a timeout.
- Auto-play on timeout picks a **random legal move**, not the best move — timing out
  should not be rewarded with engine-quality play.

---

## 6. Disconnect and reconnect

### 6.1 Detection

Presence ages a silent client out to offline once its heartbeat goes stale (see 07 §3.2),
and the client updates `seats[i].connected` on the game document directly while it is
alive.

### 6.2 Grace policy

```
player leaves via the UI
   → resign, immediately: the opponent wins and the game closes
player force-quits, loses signal, or backgrounds forever
   → seats[i].connected = false (best effort — a dead client cannot write it)
   → their turn timer keeps running; reconnecting inside it costs nothing
   → turnStartedAt + turnDurationSec + 20 s elapses with no move
   → the *remaining* client forfeits them and takes the win
host of a bot-filled game disappears
   → its bots stop moving, so the same deadline applies to the bot's seat
```

Disconnecting is **not** an instant loss — mobile networks drop constantly, and the
whole turn timer plus a grace period has to elapse first. Leaving deliberately is,
because at that point it is a choice.

The claim is made by the surviving client, not a server, because there is no server
(see 05 §4). That is safe because the deadline is computed from `turnStartedAt`, a
server timestamp, and the `isAbandonClaim` rule re-checks it against `request.time`
before accepting: a client cannot bring the forfeit forward by lying about its clock,
and can only ever forfeit the seat that is genuinely on move.

This is also why `isJoin` and `isBotFill` must stamp `turnStartedAt == request.time`.
Without that a joining client could backdate the first turn and instantly claim a win
against a player who never had a chance to move — the rule that makes abandonment
claims possible is what made that stamp load-bearing.

### 6.3 Resume

`users/{uid}.activeGameIds` drives a "Resume game" card on the home screen. On app
launch, if exactly one active game exists and it was updated in the last 5 minutes, deep
link straight into it.

### 6.4 Rage-quit deterrent

Track `abandonRate` on the profile. A player who abandons more than ~20 % of ranked games
across a 20-game window is queued only with similar players. No bans, no public shaming —
just matchmaking segregation, which is the technique that actually works.

---

## 7. Spectating

Because `games/{gameId}` is world-readable to signed-in users and the whole board is in
one document, spectating is nearly free: attach the same listener, instantiate the same
Flame scene with `controlledSeats = {}`.

- Friends can spectate a friend's game if `settings.allowSpectators` is true.
- Spectators cannot write to `board` (rules enforce `seatOf(uid) != null`).
- Spectator chat is a separate subcollection so it cannot distract the players.
- `spectatorCount` is incremented by a function, debounced, purely cosmetic.

---

## 8. Rematch

```
Player A taps Rematch  → games/{id}.rematch.votes[uidA] = true
Player B taps Rematch  → the write that completes the vote set triggers
                          onRematchComplete → creates a new game with
                          the same seats, rotated so the loser moves first,
                          writes rematch.nextGameId on the old doc
Both clients            observe nextGameId and navigate
```

Rotating who moves first matters — in a 2-player abstract with no randomness, the
first-move advantage is real and alternating it is the only fair option.

A 30-second vote window; unvoted rematches expire quietly.

---

## 9. Anti-cheat

| Vector | Mitigation |
|---|---|
| Move out of turn | Security rules + server transaction |
| Overwrite an occupied slot | Security rules (`affectedKeys` diff) |
| Place a piece you no longer have | `submitMove` (ranked); `onMoveWritten` verification (casual) |
| Falsely claim a win | `onMoveWritten` recomputes the board from `moves/` and checks the 49 masks; mismatch ⇒ rollback + `flags.suspect` |
| Replay/duplicate a move | Deterministic `moves/{ply}` doc id + `moveCount === ply` guard |
| Automated/scripted clients | **App Check** (Play Integrity / DeviceCheck) on Firestore and Functions |
| Multi-accounting to farm rating | Anonymous accounts are excluded from ranked; rating gains from a single opponent are capped per day |
| Rating manipulation via collusion | Flag repeated pairings between the same two uids with lopsided results |
| Client-side engine tampering for hints | Not a threat — hints are disabled in ranked, and a modified client still cannot make an illegal move |

**Note on what is *not* preventable:** a player can always run the position through an
engine on a second device. In a 3×3 perfect-information game this is unstoppable, and
chasing it is wasted effort. Mitigate it socially (ranked is opt-in, casual is the
default) rather than technically.

---

## 10. Failure modes and what the player sees

| Failure | Handling | Player-visible |
|---|---|---|
| Write times out | Retry ×3 with exponential backoff, then roll back | "Couldn't send your move — tap to retry" |
| Snapshot shows a state that conflicts with local | Discard local, animate to server state | Piece slides to the correct position |
| `moves/{ply}` already exists | Treat as success (our move landed) | Nothing |
| Game doc deleted mid-play | Navigate out | "This game ended" |
| Ranked callable returns `unauthenticated` | Refresh token, retry once | Silent |
| App Check fails | Block, log | "Couldn't verify this device" |
| Two players' clocks disagree | Server offset + server-authoritative sweeper | Nothing |
| Offline for the whole turn | Buffer the move; send on reconnect if still valid | "Reconnecting…" banner |

---

## 11. Integration test scenarios (emulator suite)

Each of these is an automated test, not a manual checklist:

1. 2-player casual game start → finish → correct winner, correct stats.
2. 4-player game with two bots, one bot-filled after matchmaking timeout.
3. Move submitted out of turn → rejected by rules.
4. Move into an occupied slot → rejected by rules.
5. Client claims a false win → `onMoveWritten` rolls back and flags.
6. Duplicate move submission → second one is a no-op.
7. Player disconnects and reconnects within grace → game continues.
8. Player times out three times → forfeit, opponent wins, ratings update.
9. Both players vote rematch → new game created with first move rotated.
10. Private room: create, join by code, expired code rejected.
11. Spectator attaches, receives updates, cannot write.
12. Ranked game via `submitMove` with a tampered payload → rejected.
