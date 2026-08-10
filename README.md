# Shapes Game — Flutter + Flame + Firebase

A digital adaptation of the physical board game **"SHAPES GAME"** (Yuexi Toys) — a 3×3
concentric-slot abstract strategy game for **2, 3 or 4 players**, known generically as
the *Otrio* family of games.

---

## What the game is (60-second version)

- Board is **3×3 = 9 cells**. Each cell has **3 concentric slots**: `large` (outer square
  frame), `medium` (ring), `small` (centre plug). So there are **27 placeable slots**.
- Each player owns **9 pieces**: 3 large, 3 medium, 3 small, all in their colour
  (red / blue / green / yellow).
- On your turn you place **one piece** into one **empty slot**. Pieces are never moved
  or removed. Different players may share a cell (e.g. blue large + blue medium +
  yellow small all in the same cell).
- **You win immediately** when your colour completes any of:
  1. **Same size in a line** — three of your same-size pieces on a row / column / diagonal.
  2. **Ordered line** — small → medium → large (or the reverse) across a line.
  3. **Concentric** — all three of your sizes nested in the **same cell**.

There are exactly **49 winning patterns** (24 + 16 + 9). See
[`docs/02-rules-spec.md`](docs/02-rules-spec.md).

---

## Running it

```bash
flutter pub get
```

```bash
flutter run
```

Offline play — pass-and-play and the whole AI ladder — works with **no account and no
network**. Firebase failing to initialise degrades the app; it never blocks it.

Tests:

```bash
cd packages/shapes_engine && dart test
```

```bash
flutter test
```

```bash
cd functions && npm ci && npx jest
```

Regenerate the shared rule vectors after any rules change:

```bash
dart run tool/gen_rule_vectors.dart
```

---

## Repository layout

```
packages/shapes_engine/   Pure Dart. Rules + AI. Zero dependencies, 89 tests.
lib/                      The Flutter app (Flame board, screens, Firebase repos).
functions/                TypeScript Cloud Functions, incl. the engine mirror.
firebase/                 Security rules, indexes, rules tests.
tool/                     gen_rule_vectors.dart — the cross-engine fixture generator.
test/fixtures/            rule_vectors.json — replayed by BOTH engines.
docs/                     Design documentation (see the index below).
```

### The three load-bearing design decisions

1. **`shapes_engine` is a pure-Dart package with no dependencies.** Rules and AI are
   testable in plain `dart test` in under a minute, and reused by the UI, hints,
   post-game analysis and the puzzle generator. CI fails if a Flutter or Firebase import
   ever appears in it.

2. **One `GameController` interface, three implementations.** `LocalGameController`
   (pass-and-play *and* vs-AI), `OnlineGameController` (Firestore, optimistic apply),
   and the tutorial's. The game screen, the Flame scene and every animation are written
   once and know nothing about where moves come from.

3. **The engine exists twice, and CI proves the copies agree.**
   `tool/gen_rule_vectors.dart` emits 848 `(position, move, expected)` vectors from the
   Dart engine; both `packages/shapes_engine/test/vectors_test.dart` and
   `functions/test/engine.test.ts` replay them. A client and a server disagreeing about
   whether a move won is the worst bug this system can have, and this is the cheapest
   possible insurance against it.

---

## Status

| Area | State |
|---|---|
| Rules engine + 49 win masks | **Done** — 89 tests, incl. exhaustive mask and fuzz coverage |
| AI (5 tiers, 2–4 players) | **Done** — alpha-beta for 2P, MCTS for 3–4P, isolate-hosted |
| Flame board, local & vs-AI play | **Done** |
| Setup: player count × difficulty | **Done** — all 15 combinations reachable |
| Interactive tutorial | **Done** — 5 steps, each a real board |
| Firebase auth + profile | **Done** — anonymous-first |
| Online: private rooms, sync, rematch | **Done** |
| Friends, presence, chat, emotes | **Done** |
| Security rules + indexes | **Done** — written; the rules test suite needs the emulator |
| Cloud Functions | **Written**, not deployed |
| Themes, AR/EN + RTL, colourblind mode, a11y | **Done** |
| Quick-match matchmaking | Function written; the client currently falls back to a private room |
| Ranked ratings / leaderboards | Glicko-2 written; leaderboard UI not built |
| Puzzles, replays, achievements, FCM UI | Not started — see [the backlog](docs/09-feature-backlog.md) |

### Deploying the backend

```bash
firebase deploy --only firestore:rules,firestore:indexes,database --project tajarib-6ae2a
```

```bash
cd functions && npm ci && npm run build && firebase deploy --only functions --project tajarib-6ae2a
```

Cloud Functions require the Blaze plan and are not deployed. Everything a casual player
touches works without them: sign-in, private rooms, quick match, moves, resign, rematch,
presence, friends and chat are pure client writes gated by security rules. What is left
for the server is ranked move verification, turn-timeout sweeping and ratings.

---

## Documentation index

`01` and `02` are the source of truth for game behaviour; everything else depends on them.

| # | Document | What it covers |
|---|---|---|
| 01 | [Game analysis](docs/01-game-analysis.md) | What the source video showed; the physical components; assumptions and open questions |
| 02 | [Rules specification](docs/02-rules-spec.md) | State model, the 49 win masks, legality, turn order, draw/stalemate, variants |
| 03 | [Architecture](docs/03-architecture.md) | Layers, packages, folder structure, the `GameController` seam, Flame scene graph |
| 04 | [Engine & AI](docs/04-engine-and-ai.md) | Bitboards, evaluation, MCTS + alpha-beta, the five difficulty tiers, isolates |
| 05 | [Firebase backend](docs/05-firebase-backend.md) | Firestore schema, security rules, Cloud Functions, cost model |
| 06 | [Online multiplayer](docs/06-online-multiplayer.md) | Matchmaking, turn sync, authority model, reconnect, turn timers, anti-cheat |
| 07 | [Social, presence & chat](docs/07-social-presence-chat.md) | Friends, presence pipeline, DM/in-game chat, moderation & child-safety |
| 08 | [UI/UX spec](docs/08-ui-ux-spec.md) | Screens, navigation, board interaction, seat placement, a11y, l10n |
| 09 | [Feature backlog](docs/09-feature-backlog.md) | What is left, prioritised |
| 10 | [Roadmap](docs/10-roadmap.md) | Phased plan with exit criteria |
| 11 | [Testing & QA](docs/11-testing-qa.md) | Engine tests, AI strength gates, rules tests, integration flows |

---

## A note on naming

Board game *mechanics* are not copyrightable, but the **name, box art and trade dress
are**. This project reimplements the ruleset; it should not ship using the name *Otrio*,
the Yuexi/Marbles branding, or reproductions of the packaging artwork. The working title
in code is `shapes_game`. Pick a distinct final product name before store submission.
