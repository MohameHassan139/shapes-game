# 11 — Testing & QA

## 1. Test pyramid

```
                  ┌──────────────────────┐
                  │  Manual / device lab │   ~20 scripted scenarios
                  ├──────────────────────┤
                  │  Integration (E2E)   │   ~30 tests, emulator + integration_test
                  ├──────────────────────┤
                  │  Widget + golden     │   ~80 tests
                  ├──────────────────────┤
                  │  Rules + Functions   │   ~60 tests (emulator suite)
                  ├──────────────────────┤
                  │  Engine unit tests   │   ~250 tests, run in < 5 s
                  └──────────────────────┘
```

The base is deliberately fat. The engine is pure, deterministic, and the source of every
gameplay bug that would otherwise be found by hand on a device — test it exhaustively and
the layers above get much cheaper.

---

## 2. Engine tests (`packages/shapes_engine/test`)

### 2.1 Win masks

```dart
test('exactly 49 win masks, each with 3 bits', () {
  expect(kWinMasks, hasLength(49));
  for (final m in kWinMasks) {
    expect(popcount(m), 3);
    expect(m & ~0x7FFFFFF, 0);            // no bits above 26
  }
  expect(kWinMasks.toSet(), hasLength(49)); // all distinct
});

test('mask families have the right counts', () {
  expect(kWinMasks.where(isSameSizePattern),  hasLength(24));
  expect(kWinMasks.where(isOrderedPattern),   hasLength(16));
  expect(kWinMasks.where(isConcentricPattern), hasLength(9));
});

test('masksThrough covers every mask exactly once per slot', () {
  for (var slot = 0; slot < 27; slot++) {
    for (final m in kWinMasks) {
      final contains = (m >> slot) & 1 == 1;
      expect(masksThrough[slot].contains(m), contains);
    }
  }
  expect(masksThrough[13].length, 7);      // center medium — the maximum
});
```

### 2.2 Win detection — exhaustive

```dart
test('every win mask is detected, and every 2-of-3 subset is not', () {
  for (final m in kWinMasks) {
    expect(isWin(m), isTrue);
    for (var b = 0; b < 27; b++) {
      if ((m >> b) & 1 == 1) expect(isWin(m & ~(1 << b)), isFalse);
    }
  }
});

test('incremental and full win checks always agree', () {
  final rng = Random(42);
  for (var i = 0; i < 200000; i++) {
    final occ = rng.nextInt(1 << 27);
    final slot = rng.nextInt(27);
    final withSlot = occ | (1 << slot);
    expect(isWinIncremental(withSlot, slot), isWin(withSlot) && !isWin(occ) || isWin(withSlot));
  }
});
```

### 2.3 Named regression cases

Every case in [`02-rules-spec.md`](02-rules-spec.md) §9 becomes a test, especially:

| Case | Expected |
|---|---|
| Same size, top row, large | **Win** |
| Ascending on the main diagonal | **Win** |
| Small–**small**–large on the diagonal | **No win** ← the classic false positive |
| Concentric in the center cell | **Win** |
| Concentric where one slot belongs to another seat | **No win** |
| Blue L + blue M + yellow S in one cell (the 2:08 video position) | Legal, **no win** |
| Same size in a "line" that is not one of the 8 lines | **No win** |
| One placement completing two patterns | Win, `patternIds.length == 2` |

### 2.4 Legality and lifecycle

- Placing on an occupied slot → rejected
- Placing a size with `remaining == 0` → rejected
- Placing after `result != null` → rejected
- Out-of-range cell/size → rejected
- 2P: pieces exhaust at ply 18 with 9 slots empty → draw
- 3P: board exactly fills at ply 27 → draw
- 4P: board fills at ply 27 with 9 pieces unplaced → draw
- A seat with only larges left and all 9 large slots full → **skipped**, not stuck
- All seats skipped → draw, no infinite loop

### 2.5 Property-based / fuzz

```dart
test('100k random self-play games maintain all invariants', () {
  for (var g = 0; g < 100000; g++) {
    final rng = Random(g);
    for (final pc in [2, 3, 4]) {
      var s = GameState.initial(playerCount: pc);
      var guard = 0;
      while (s.result == null) {
        expect(guard++, lessThan(40));                 // termination guard
        final moves = s.legalMoves();
        expect(moves, isNotEmpty);
        s = s.apply(moves[rng.nextInt(moves.length)]);
        s.assertInvariants();                          // I1–I6
      }
    }
  }
});
```

### 2.6 Serialization round-trips

- `decode(encode(state)) == state` over 50 000 random reachable states
- Compact move-stream round-trip for full games
- Firestore map round-trip, including the empty board and the full board
- A **forward-compatibility** test: a document with an unknown extra field decodes without
  throwing

### 2.7 Symmetry

```dart
test('D4 canonicalization is a valid equivalence', () {
  for (var i = 0; i < 50000; i++) {
    final occ = randomReachableOccupancy();
    for (final t in d4Transforms) {
      expect(isWin(t(occ)), isWin(occ));      // win-ness is transform-invariant
      expect(canonical(t(occ)), canonical(occ));
    }
  }
});
```

If this test ever fails, the transposition table is silently corrupting the search — and
that is invisible in normal play, which is exactly why it must be tested.

---

## 3. AI tests

| Test | Requirement |
|---|---|
| **Win-in-1** | 5 000 generated positions with ≥ 1 winning move; Medium+ must take one, **100 %** |
| **Block-in-1** | 5 000 positions with exactly one opponent threat; Medium+ must block, **100 %** |
| **No illegal moves** | 100 000 self-play games × every tier × every player count → zero |
| **Determinism** | Same seed + same state + same **node budget** ⇒ identical move. (Tests pin node counts, not wall clock — otherwise CI machine load makes the suite flaky.) |
| **Ladder** | Round-robin, 1 000 games per pairing, per player count. Adjacent tiers must land in the 60–80 % band. |
| **Fork finding** | A curated set of ~50 positions with a forced win via double threat; Hard+ must find it |
| **Endgame** | Positions ≤ 8 plies from the end are played perfectly by Very Hard and Master |
| **Latency** | No `think()` exceeds `budget × 1.25` on the reference device |
| **Easy is beatable** | A scripted "competent beginner" policy (takes wins, blocks, otherwise center-first) must beat Easy at least 60 % of the time |

That last one matters more than it looks. A bot labelled "Easy" that a child cannot beat
is a worse bug than a crash, because nobody reports it — they just stop playing.

---

## 4. Widget and golden tests

**Golden tests**

- Board empty, at 2 / 3 / 4 players
- Board mid-game with pieces at every size in shared cells
- Each of the three win presentations with its highlight
- Each theme (Classic / Dark / Neon / Wood / Candy)
- Colorblind mode on
- RTL locale (Arabic) — **asserting the board is not mirrored**
- Text scale 200 %
- Small phone (360×640) and tablet (1024×768)

**Widget tests**

- Setup screen: all 15 player-count × difficulty combinations are selectable and produce
  the right `GameConfig`
- Select-then-place: tapping a tray size highlights exactly the legal slots for that size
- Tapping an illegal cell produces no state change
- Undo restores the previous state offline and is absent online
- Result sheet shows the correct condition label and ranking
- Friend row renders each of the four presence states

---

## 5. Firestore rules tests (`@firebase/rules-unit-testing`)

Every rule gets a positive and a negative test. The negatives are the point.

```javascript
describe('games/{id} casual move', () => {
  it('allows the seat whose turn it is to fill one empty slot', …);
  it('DENIES a move when it is not your turn', …);
  it('DENIES writing two slots in one update', …);
  it('DENIES overwriting an occupied slot', …);
  it('DENIES claiming a slot for another seat', …);
  it('DENIES editing the seats array', …);
  it('DENIES editing playerCount, mode, or createdAt', …);
  it('DENIES a non-participant writing anything', …);
  it('DENIES setting status to finished directly', …);
  it('DENIES a client-supplied turnStartedAt', …);
});

describe('users/{uid}', () => {
  it('DENIES a client writing rating', …);
  it('DENIES a client writing stats', …);
  it('DENIES reading another user\'s private/ subcollection', …);
});

describe('chat', () => {
  it('DENIES free text between non-friends when allowStrangerChat is off', …);
  it('DENIES a message with from != auth.uid', …);
  it('DENIES a message over 300 chars', …);
  it('DENIES a blocked user writing to the chat', …);
});

describe('moves subcollection', () => {
  it('DENIES update and delete — append only', …);
  it('DENIES a create at the wrong ply index', …);
});
```

**CI gate:** the rules suite must be green, and a lint step must fail the build on any
`allow read, write: if true`.

---

## 6. Cloud Functions tests

| Function | Cases |
|---|---|
| `submitMove` | Valid move; not your turn; occupied slot; exhausted size; stale ply; game finished; unauthenticated; App Check failure |
| `onMoveWritten` | Valid move passes; falsified win rolls back and flags; board recomputed from `moves/` matches the stored board |
| `runMatchmaker` | Pairs 2; groups 4; widens over time; bot-fills after 90 s; skips cancelled tickets; never double-books a ticket under concurrency |
| `mirrorPresence` | Debounces flapping; no-op transitions dropped; multi-session offline only when the last session drops |
| `sweepTurnTimeouts` | Auto-moves at the deadline; forfeits on the third strike; ignores finished games |
| `onGameFinished` | Rating math matches a reference Glicko-2 implementation; bot games leave ranked rating untouched; stats and history written exactly once (idempotent on retry) |
| `moderateMessage` | English, Arabic, and Arabizi profanity samples; phone/email stripping; URL stripping from non-friends; flood muting |
| Rating decomposition | 3P and 4P results produce the expected pairwise updates |

**Shared rule vectors.** `test/fixtures/rule_vectors.json` contains ~500 `(state, move,
expected)` triples. Both the Dart engine suite and the TypeScript functions suite consume
it. Any divergence between the two engines fails CI on both sides — this is the cheapest
possible insurance against the worst class of bug in the system.

---

## 7. Integration / E2E

Run against the full emulator suite, driven by `integration_test`, with two or four
`FirebaseApp` instances simulating separate devices in one process.

The 12 scenarios in [`06-online-multiplayer.md`](06-online-multiplayer.md) §11, plus:

13. Anonymous → Google link preserves uid, stats, friends, and rating
14. Deep link `/j/CODE` while signed out: sign in, then join, code not lost
15. Notification tap from cold start lands on the correct route
16. Offline cold start reaches offline play with no error dialog
17. Local pass-and-play survives process death and restores exactly
18. Friend request → accept → both `friends` edges exist → invite → play
19. Block removes the friendship and prevents matchmaking pairing
20. Account deletion purges every document owned by the user

---

## 8. Manual device matrix

| Device class | Example | Why |
|---|---|---|
| Low-end Android | Android 9, 2 GB RAM, 720×1280 | Frame budget and AI latency floor |
| Mid Android | Android 13, 4 GB | The volume case |
| Flagship Android | Android 15, 120 Hz | High-refresh animation correctness |
| Old iPhone | iPhone SE 2, iOS 16 | Small screen — the three-slot cell is tightest here |
| Modern iPhone | iPhone 15, iOS 18 | Dynamic Island / safe areas |
| Tablet | iPad 10, Android tablet | Landscape layout |
| Foldable | Fold-class device | Hinge and resize |

Manual scripts that automation cannot cover:

1. Play a full 4-player pass-and-play with four real people around one phone — is the
   rotated tray readable from each side?
2. Play online on a moving train (real network churn), verify reconnect UX
3. Airplane-mode toggling at each stage: setup, mid-turn, on the result screen
4. Interrupt with a phone call mid-turn
5. Background the app for 30 minutes with an active game, return
6. Full game using TalkBack only, then VoiceOver only
7. Full game in Arabic with the device in RTL — verify diagonals read correctly
8. Kill the app from the recents list during the win animation
9. Rapid-tap the same slot 20 times — exactly one piece is placed
10. Two devices submit a move for the same slot within ~50 ms — exactly one wins, the
    other rolls back cleanly

Scenario 10 is the hardest real bug in the system and it will not appear in unit tests.
Script it deliberately with two devices and a shared timer.

---

## 9. CI pipeline

```yaml
on: [push, pull_request]

jobs:
  engine:      dart analyze + dart test (coverage ≥ 95 %) + assert no Flutter imports
  app:         flutter analyze + flutter test + golden diff
  functions:   npm ci + tsc --noEmit + jest (incl. shared rule vectors)
  rules:       firebase emulators:exec "npm run test:rules"
  masks:       regenerate functions/src/engine/masks.ts; fail if the diff is non-empty
  ai-fast:     win-in-1 / block-in-1 / legality gates          (every PR, ~90 s)
  ai-ladder:   full round-robin tournament                     (nightly, ~15 min)
  build:       flutter build apk --flavor dev; flutter build ios --no-codesign
```

The `masks` job is small and important: it is what stops the Dart engine and the
TypeScript mirror from drifting the moment someone edits a win pattern.

---

## 10. Definition of done (per feature)

- [ ] Unit tests for the logic, including the negative cases
- [ ] Widget or golden test if it renders
- [ ] Rules test if it touches Firestore
- [ ] Analytics events instrumented
- [ ] All strings localized (EN + AR)
- [ ] Accessible: semantics labels, ≥ 48 dp targets, reduce-motion honored
- [ ] Offline behavior defined and handled
- [ ] Error states designed — no bare exceptions reaching the user
- [ ] Verified on the low-end reference device
- [ ] Documentation updated if behavior in `docs/` changed
