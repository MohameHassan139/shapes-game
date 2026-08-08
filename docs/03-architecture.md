# 03 — Architecture

## 1. Guiding decisions

| Decision | Choice | Why |
|---|---|---|
| Rules + AI location | Standalone pure-Dart package `shapes_engine` | Zero Flutter/Firebase imports ⇒ runs in plain `dart test` in milliseconds, reusable by UI, AI, replays, puzzle generator, and CLI tools |
| Rendering | **Flame** for the board scene; **Flutter widgets** for everything else | Flame gives us the animation/effects/particle layer for the board; menus, lobby and chat are ordinary app UI and should not be reimplemented in a game loop |
| Piece art | Drawn procedurally on `Canvas`, not sprites | Three concentric shapes at arbitrary sizes; vector drawing is resolution-independent, themeable, and needs no asset pipeline |
| State management | **Riverpod** | Firestore is stream-shaped; Riverpod's `StreamProvider` + `AsyncValue` maps onto it with no glue, and `ProviderContainer` makes state testable without a widget tree |
| Navigation | **go_router** | Deep links matter (invite links, `shapesgame://join/ABC123`, notification taps) |
| Models | **freezed** + `json_serializable` | Immutable state, exhaustive `switch` on sealed unions, generated (de)serialization |
| AI execution | Dart **isolates** | Master-tier search runs >1 s; it must not touch the UI thread |
| Backend | Firebase | Per the requirement |
| Server logic | Cloud Functions in **TypeScript** | Only supported first-class runtime; requires a mirror of win detection — ~120 lines, see §6 |

---

## 2. Repository layout

```
shapes_game/
├── README.md
├── docs/                                   ← this documentation
├── pubspec.yaml
│
├── packages/
│   └── shapes_engine/                      ← pure Dart, no Flutter
│       ├── pubspec.yaml
│       ├── lib/
│       │   ├── shapes_engine.dart          ← public barrel
│       │   └── src/
│       │       ├── model/
│       │       │   ├── piece_size.dart
│       │       │   ├── move.dart
│       │       │   ├── game_state.dart
│       │       │   ├── game_result.dart
│       │       │   └── game_config.dart    ← playerCount, variants
│       │       ├── rules/
│       │       │   ├── win_masks.dart      ← the 49 masks + masksThrough[]
│       │       │   ├── rules.dart          ← legality, apply, terminal
│       │       │   └── serialization.dart  ← compact + Firestore codecs
│       │       └── ai/
│       │           ├── engine.dart         ← abstract Bot
│       │           ├── difficulty.dart
│       │           ├── tactics.dart        ← win-now / block-now layer
│       │           ├── evaluation.dart     ← pattern-based eval
│       │           ├── negamax.dart        ← 2P: alpha-beta + TT + iterative deepening
│       │           ├── mcts.dart           ← 3P/4P: UCT
│       │           ├── zobrist.dart
│       │           ├── symmetry.dart       ← D4 canonicalization
│       │           └── opening_book.dart
│       └── test/
│
├── functions/                              ← Cloud Functions (TypeScript)
│   ├── src/
│   │   ├── index.ts
│   │   ├── engine/                         ← MIRROR of shapes_engine rules
│   │   │   ├── masks.ts
│   │   │   └── rules.ts
│   │   ├── game/         submitMove.ts, onGameFinished.ts, turnSweeper.ts
│   │   ├── match/        matchmaker.ts, createRoom.ts
│   │   ├── social/       presenceMirror.ts, friends.ts, chatModeration.ts
│   │   └── rating/       glicko2.ts
│   └── test/
│
├── firebase/
│   ├── firestore.rules
│   ├── firestore.indexes.json
│   ├── database.rules.json
│   └── storage.rules
│
├── lib/
│   ├── main.dart
│   ├── bootstrap.dart                      ← Firebase init, Crashlytics, AppCheck
│   │
│   ├── app/
│   │   ├── app.dart
│   │   ├── router.dart
│   │   ├── theme/            colors.dart, typography.dart, piece_theme.dart
│   │   └── l10n/             app_en.arb, app_ar.arb
│   │
│   ├── core/
│   │   ├── result.dart                     ← Result<T, Failure>
│   │   ├── failures.dart
│   │   ├── providers.dart                  ← root Riverpod providers
│   │   ├── connectivity.dart
│   │   └── extensions/
│   │
│   ├── domain/                             ← entities + repository interfaces
│   │   ├── entities/       user_profile.dart, friend.dart, online_game.dart,
│   │   │                   chat_message.dart, presence.dart, match_ticket.dart
│   │   └── repositories/   auth_repo.dart, game_repo.dart, friends_repo.dart,
│   │                       chat_repo.dart, presence_repo.dart, match_repo.dart
│   │
│   ├── data/                               ← Firebase implementations
│   │   ├── dto/
│   │   ├── mappers/
│   │   └── firebase/       firebase_auth_repo.dart, firestore_game_repo.dart,
│   │                       rtdb_presence_repo.dart, firestore_chat_repo.dart, …
│   │
│   └── features/
│       ├── onboarding/     splash, sign-in, name & avatar picker
│       ├── home/           main menu
│       ├── setup/          player count × difficulty × variant selection
│       ├── game/           ← the Flame layer, shared by local & online
│       │   ├── flame/
│       │   │   ├── shapes_flame_game.dart
│       │   │   ├── components/  board_component.dart, cell_component.dart,
│       │   │   │                slot_component.dart, piece_component.dart,
│       │   │   │                tray_component.dart, ghost_piece.dart,
│       │   │   │                win_line_component.dart, turn_ring.dart
│       │   │   ├── painters/    piece_painter.dart, board_painter.dart
│       │   │   └── effects/     place_effect.dart, win_burst.dart
│       │   ├── controller/  game_controller.dart  ← the seam (see §4)
│       │   └── ui/          hud.dart, result_sheet.dart, pause_sheet.dart,
│       │                    chat_overlay.dart, emote_bar.dart
│       ├── local_game/      pass-and-play + vs-AI drivers
│       ├── online_game/     Firestore-backed driver, reconnect, spectate
│       ├── matchmaking/     quick match, private room, invite
│       ├── friends/         list, requests, presence badges
│       ├── chat/            DM list, thread
│       ├── profile/         stats, history, replays
│       ├── leaderboard/
│       ├── tutorial/        interactive 3-win-conditions walkthrough
│       ├── puzzles/         "win in 1 / win in 2" daily challenges
│       └── settings/
│
├── assets/   images/  audio/  fonts/  puzzles/
└── test/     unit/  widget/  golden/  integration/
```

---

## 3. Layering

```
┌──────────────────────────────────────────────────┐
│  Presentation      Flutter widgets + Flame scene │
├──────────────────────────────────────────────────┤
│  Controllers       Riverpod notifiers            │
├──────────────────────────────────────────────────┤
│  Domain            entities, repo interfaces     │
├──────────────────────────────────────────────────┤
│  Data              Firebase repo implementations │
└──────────────────────────────────────────────────┘
                      ▲
                      │  used by controllers directly
        ┌─────────────┴──────────────┐
        │  shapes_engine (pure Dart) │
        └────────────────────────────┘
```

`shapes_engine` deliberately sits **outside** the layer stack. It has no dependencies and
everything may depend on it. It knows nothing about users, seats-as-people, networking,
or rendering — only `GameState`, `Move`, and the 49 masks.

---

## 4. The critical seam: `GameController`

Local play and online play differ **only** in where moves come from and where they go.
Everything above this interface — the Flame scene, the HUD, animations, the result
sheet — is written once.

```dart
abstract class GameController {
  /// Authoritative state. Emits on every accepted move.
  Stream<GameState> get state;

  /// Which seat this device controls. Multiple seats in pass-and-play,
  /// exactly one online, none when spectating.
  Set<int> get controlledSeats;

  /// Extra info the board needs but the engine does not model.
  Stream<GameMeta> get meta;   // player names, avatars, connection, turn deadline

  Future<MoveOutcome> submit(Move move);
  Future<void> resign();
  Future<void> requestRematch();
  void dispose();
}
```

Three implementations:

| Implementation | Source of truth | Notes |
|---|---|---|
| `LocalGameController` | In-memory `GameState` | `controlledSeats` = all human seats |
| `AiGameController` | In-memory `GameState` | Wraps local; after a human move, asks the bot isolate for the AI seats' moves |
| `OnlineGameController` | Firestore `games/{id}` snapshot stream | Optimistic local apply, reconciled on snapshot; see [`06-online-multiplayer.md`](06-online-multiplayer.md) |

**Consequence:** the online game screen is the same screen as the offline one, with a
different controller injected. Chat overlay and presence badges are the only additive UI.

---

## 5. Flame scene graph

```
ShapesFlameGame (FlameGame, HasCollisionDetection off, DragCallbacks)
│
├── BackgroundComponent
├── BoardComponent                       (3×3 layout, handles view rotation)
│   └── CellComponent × 9
│       ├── SlotComponent (large)        ← hit target + highlight ring
│       ├── SlotComponent (medium)
│       ├── SlotComponent (small)
│       └── PieceComponent × 0..3        (added on placement)
│
├── TrayComponent × playerCount          (bottom / left / top / right)
│   └── TrayStackComponent × 3           (one per size, shows remaining count)
│
├── GhostPieceComponent                  (follows finger while dragging)
├── TurnIndicatorComponent               (animated ring on the active tray)
├── WinLineComponent                     (added on win; animated stroke)
└── ParticleSystemComponent              (win burst)

Overlays (Flutter, registered on the game):
  'hud'        → turn, timer, opponent chips, menu button
  'chat'       → in-match chat / emotes
  'result'     → win / draw sheet with rematch
  'pause'
  'connection' → "reconnecting…" banner
```

### 5.1 View rotation — trays only, never the board

**Implemented decision (changed from the original plan):** the local player's tray is
always on the bottom edge, but the **3×3 grid is never rotated**.

The original plan called for rotating the board so the local player sits at the bottom.
Building it made clear that buys nothing and costs correctness:

- Cells have no orientation — a rotated 3×3 grid is indistinguishable from an unrotated
  one.
- Both ascending *and* descending orderings win, so the ordered (W2) condition is
  direction-agnostic. Rotation cannot change which patterns are reachable.
- Rotating the board means every tap has to go through a cell-index transform, and
  getting that wrong is the single most likely source of "my move landed in the wrong
  square in online 4-player" bugs.

So the whole rotation concern collapses to one function, `BoardLayout.seatAtPosition`,
which decides *which edge a tray sits on*. Seat indices, cell indices, slot indices and
everything sent to Firestore are always canonical.

```dart
// lib/features/game/flame/board_layout.dart
int seatAtPosition(int index) => (localSeat + index) % playerCount;
int positionOfSeat(int seat) => (seat - localSeat + playerCount) % playerCount;
```

Tested in `test/widget_test.dart` against three properties, for every player count and
every local seat: the local player is always on `TrayEdge.bottom`, seat↔position
round-trips, and no two seats ever share an edge.

---

## 6. The TypeScript engine mirror

Cloud Functions cannot run Dart. Server-side move validation therefore needs the rules
in TypeScript. Keep the mirror **tiny and generated**:

- `functions/src/engine/masks.ts` is **generated** by a Dart script
  (`tool/gen_ts_masks.dart`) that emits the same 49 constants from `win_masks.dart`.
  Committed to source control, regenerated by a CI step that fails if the file changes.
- `functions/src/engine/rules.ts` is hand-written but under 120 lines: legality check,
  apply, win check, terminal check.
- A **shared test vector file** (`test/fixtures/rule_vectors.json`) is consumed by both
  the Dart test suite and the TS test suite. Any divergence fails CI on both sides.

This is the cheapest defense against the classic bug where client and server disagree
about whether a move won.

---

## 7. Dependencies

```yaml
# pubspec.yaml (app)
dependencies:
  flutter: {sdk: flutter}
  flutter_localizations: {sdk: flutter}
  shapes_engine: {path: packages/shapes_engine}

  flame: ^1.18.0
  flame_audio: ^2.10.0

  flutter_riverpod: ^2.5.0
  riverpod_annotation: ^2.3.0
  go_router: ^14.0.0

  firebase_core: ^3.0.0
  firebase_auth: ^5.0.0
  cloud_firestore: ^5.0.0
  firebase_database: ^11.0.0        # presence only — onDisconnect()
  cloud_functions: ^5.0.0
  firebase_messaging: ^15.0.0
  firebase_analytics: ^11.0.0
  firebase_crashlytics: ^4.0.0
  firebase_remote_config: ^5.0.0
  firebase_app_check: ^0.3.0

  freezed_annotation: ^2.4.0
  json_annotation: ^4.9.0
  intl: any
  hive_ce: ^2.0.0                   # local settings, saved offline game, stats
  connectivity_plus: ^6.0.0
  share_plus: ^10.0.0
  google_fonts: ^6.0.0

dev_dependencies:
  build_runner: ^2.4.0
  freezed: ^2.5.0
  json_serializable: ^6.8.0
  riverpod_generator: ^2.4.0
  custom_lint / riverpod_lint
  flutter_test: {sdk: flutter}
  integration_test: {sdk: flutter}
  golden_toolkit: ^0.15.0
  fake_cloud_firestore: ^3.0.0
  mocktail: ^1.0.0
```

`shapes_engine/pubspec.yaml` depends on **nothing** except `meta`. Enforce this with a
CI check — the moment someone imports `flutter/material.dart` into the engine, the
package stops being testable in plain `dart test` and the value evaporates.

---

## 8. Isolate strategy for AI

```dart
class BotIsolate {
  static Future<BotIsolate> spawn();
  Future<Move> think(GameState state, Difficulty d, Duration budget);
  void dispose();
}
```

- One long-lived isolate, spawned when a vs-AI game starts, disposed on exit.
  Spawning costs ~10–30 ms; do not pay it per move.
- `GameState` crosses the boundary as a small record `(occupancy, remaining, turn,
  playerCount, variantFlags)` — all ints, so transfer is nearly free.
- The search respects a **wall-clock budget**, not a fixed node count, so an old
  low-end Android and a new iPhone play at the same strength.
- A **minimum think time** (~450 ms) is enforced on the UI side so easy bots don't feel
  robotic and hard bots don't feel like they cheated.
- On Flutter **web**, `Isolate.spawn` is unavailable. Fall back to a budgeted
  time-sliced search on the main thread that yields via `await Future.delayed(Duration.zero)`
  every N nodes. Cap web difficulty at Hard.

---

## 9. Offline-first behavior

| Scenario | Behavior |
|---|---|
| No network, app cold start | Local play + vs AI fully available. Sign-in screen shows "Play offline". |
| Network drops mid-online-game | `OnlineGameController` surfaces the `connection` overlay, buffers the pending move, retries with backoff, reconciles on reconnect |
| Local stats while signed out | Written to Hive; merged into the Firestore profile on first sign-in |
| Firestore offline persistence | **Enabled** for reads; writes still go through the normal path so the security rules and the turn-order check remain authoritative |
