# 04 — Engine & AI

## 1. Engine performance targets

| Operation | Target |
|---|---|
| `legalMoves(state)` | < 1 µs |
| `apply(state, move)` | < 0.5 µs (returns a new immutable state) |
| `isWin(occ)` full 49-mask scan | < 0.5 µs |
| `isWinIncremental(occ, slot)` | < 0.1 µs (≤ 7 masks) |
| Negamax nodes/sec (2P, mobile) | ≥ 1.5 M |
| MCTS playouts/sec (4P, mobile) | ≥ 150 k |

These are comfortably achievable with `int` bitmasks and no allocation in the hot loop.

### 1.1 Zero-allocation search

The immutable `GameState` used by the UI is *not* what the search uses. The search
operates on a mutable scratch struct with **make/unmake**:

```dart
class SearchNode {
  final Int32List occ = Int32List(4);      // per-seat 27-bit mask
  final Int8List  rem = Int8List(4 * 3);   // per-seat per-size remaining
  int turn = 0, allOcc = 0, ply = 0;

  void make(int seat, int slot, int size) {
    occ[seat] |= 1 << slot; allOcc |= 1 << slot; rem[seat * 3 + size]--; ply++;
  }
  void unmake(int seat, int slot, int size) {
    occ[seat] &= ~(1 << slot); allOcc &= ~(1 << slot); rem[seat * 3 + size]++; ply--;
  }
}
```

No `List` growth, no object churn, no GC pressure inside the search.

### 1.2 Move generation

```dart
int emptySlots = ~allOcc & 0x7FFFFFF;
while (emptySlots != 0) {
  final slot = _trailingZeros(emptySlots);
  emptySlots &= emptySlots - 1;
  final size = slot % 3;
  if (rem[turn * 3 + size] > 0) yield slot;
}
```

`_trailingZeros` uses a de Bruijn table — `int.bitLength` and friends are slower and
behave differently on web.

---

## 2. Evaluation function

The evaluation is **pattern-based**, which is natural given the 49 masks.

### 2.1 Pattern liveness

For seat `p` and pattern mask `m`:

- `own   = popcount(occ[p] & m)`
- `alien = popcount((allOcc & ~occ[p]) & m)`

A pattern is **live** for `p` iff `alien == 0`. A dead pattern contributes nothing.

But liveness is not enough — a pattern can be live yet **unreachable** because the
player has run out of the required piece sizes. Add:

- `reachable` iff for each size `s`, `remaining[p][s] >= (slots of size s needed in m and not yet owned)`

Ignoring reachability makes the endgame evaluation badly wrong (the bot chases lines it
can no longer complete). This is the single most important correctness detail in the
eval.

### 2.2 Score

```dart
const kPatternScore = [0, 1, 12, 100000];   // by own-count 0..3

int scoreFor(int p) {
  var s = 0;
  for (var i = 0; i < 49; i++) {
    final m = kWinMasks[i];
    if ((allOcc & ~occ[p]) & m != 0) continue;   // dead
    if (!reachable(p, m)) continue;
    s += kPatternScore[popcount(occ[p] & m)];
  }
  return s;
}
```

Then add:

| Term | Weight | Rationale |
|---|---|---|
| **Fork bonus** | +45 per *distinct* empty slot that is the completion slot of ≥ 2 live patterns | A double threat is usually a forced win; the search finds it eventually, but scoring it directly makes shallow searches much stronger |
| **Center medium slot** (slot 13) | +8 | It participates in 13 of the 49 patterns — more than double any other slot |
| **Tempo** | +3 if it is `p`'s turn | Standard |
| **Size economy** | −2 per large piece spent before ply 6 | Larges are the flexible resource; spending them early is usually a mistake |

### 2.3 Slot participation table (useful for weighting and for the tutorial)

| Cell type | Small | Medium | Large |
|---|---|---|---|
| **Centre** (cell 4) | 5 | **13** | 5 |
| Corner (0, 2, 6, 8) | 7 | 4 | 7 |
| Edge (1, 3, 5, 7) | 4 | 5 | 4 |

Sums to `49 × 3 = 147`, which is the assertion the test uses.

Two non-obvious consequences worth designing around:

- **The centre medium slot is dominant at 13.** The centre is the middle cell of all four
  lines, and the middle of an ordered line is always the medium. Nothing else on the
  board comes close.
- **Corners favour small and large (7 each) over medium (4).** A medium in a corner can
  only ever contribute to same-size lines and its own concentric cell — it can never be
  part of an ordered win, because corners are always line *endpoints*.

Precompute this once; it drives both eval weights and move ordering.

---

## 3. Search

Two engines, chosen by player count. Both live behind one `Bot` interface.

### 3.1 Two players — Negamax with alpha-beta

Zero-sum, so classical search applies directly.

- **Iterative deepening** to the time budget
- **Alpha-beta** with fail-soft
- **Transposition table**: 2²⁰ entries, Zobrist keys over `(slot, seat)` — 27 × 4 random
  64-bit values
- **D₄ canonicalization** before TT probe: take the minimum of the 8 symmetric
  encodings. Valid because the 49-pattern set is closed under the dihedral group
  (rows↔columns under transposition, diagonals map to diagonals, and ascending↔descending
  swap under reflection — both are present, so the set is invariant). Roughly 6–8×
  effective node reduction in the opening.
- **Move ordering**: immediate win → immediate block → fork-creating → fork-blocking →
  TT best move → killer moves → history heuristic → slot participation count
- **Mate-distance scoring**: `WIN_SCORE - ply`, so the bot prefers faster wins and
  slower losses. Without this, a winning bot will dawdle and look broken.

Practical depths within a 1.5 s budget on a mid-range phone: **12–16 plies** in the
opening, and the endgame is exhaustively solved from roughly ply 8 onward. That is
strong enough that "Master" needs no apology.

### 3.2 Three or four players — MCTS (UCT)

Multi-player games are not zero-sum; minimax does not generalize cleanly. The two
classic fixes are:

- **Paranoid** — assume all opponents cooperate against you. Simple, but produces timid,
  visibly odd play.
- **max^n** — each node maximizes its own component of a score vector. Correct in spirit,
  but pruning is weak so it stays shallow.

**Chosen: MCTS with UCT and per-seat reward vectors.** Reasons: it scales to any player
count with no rule changes, it degrades gracefully under a time budget (making
difficulty tuning trivial — just change the budget), and its playouts are extremely
cheap here because games are ≤ 27 plies.

```
selection   UCT, c = 1.35, backing up a per-seat reward vector
expansion   one child per visit
playout     heuristic-light: with p = 0.85 take an immediate win if available;
            with p = 0.65 block an immediate opponent win; else uniform random
backprop    winner seat gets 1.0, everyone else 0.0
            (draw: 1/playerCount to every seat)
```

Pure-random playouts are noticeably weaker here because immediate wins are common and a
random playout misses them; the light heuristic above roughly doubles effective strength
for ~15 % extra cost.

### 3.3 The tactical pre-layer

Before any search, at every difficulty above Easy:

1. If a legal move wins immediately → **play it**.
2. If exactly one opponent threatens an immediate win → **block it** (unless step 1 fired).
3. If two or more opponents threaten immediate wins → the position is lost; hand to
   search anyway (it may find a counter-win) but do not waste the full budget.

This is a few hundred microseconds and it guarantees the bot never commits the two
blunders that destroy player trust: missing a win-in-one and missing a block-in-one.

---

## 4. Difficulty tiers

Difficulty is a **profile**, not a single dial. The player selects player count and
difficulty independently, exactly as requested ("2 players hard", "3 players easy",
"4 players very hard", "4 players master").

```dart
class DifficultyProfile {
  final Duration budget;      // wall clock per move
  final bool takesWins;       // tactical layer, rule 1
  final bool blocksWins;      // tactical layer, rule 2
  final double blunderRate;   // p(pick a deliberately non-best move)
  final int blunderRank;      // when blundering, pick from top-N instead of best
  final bool useOpeningBook;
  final bool seesForks;       // fork term enabled in eval
}
```

Budgets are ceilings, not strength dials — `maxDepth` and `maxSimulations` separate the
tiers. At 2 players every tier finishes far inside its ceiling (easy and medium search in
2–15 ms), so the ceiling only bites at 3–4 players where the branching factor explodes.
They were cut roughly 3× after measuring: master was spending 1.3 s per move at 4
players, which reads as a hung app rather than a thinking opponent. The ladder bench
confirms the ordering survived — each tier still converts 93–100 % against the one below.

The perceived wait is `max(search, BotRunner.minThinkTime)`. That floor is 120 ms, and
exists only so a reply does not land before the player's finger has lifted; it was 450 ms,
which meant the easy bot — searching in 2 ms — spent 99 % of its "thinking" doing nothing.

| Tier | Budget | Takes wins | Blocks wins | Blunder rate | Sees forks | Book | Feel |
|---|---|---|---|---|---|---|---|
| **Easy** | 100 ms | 35 % of the time | No | 0.55 | No | No | A young child or a first-timer. Loses to a beginner who is paying attention. |
| **Medium** | 200 ms | Yes | Yes | 0.25 | No | No | Solid casual player. Never hangs a win-in-one, but misses forks. |
| **Hard** | 300 ms | Yes | Yes | 0.06 | Yes | No | Beats most casual players. Occasional deliberate slip keeps it beatable. |
| **Very Hard** | 450 ms | Yes | Yes | 0.0 | Yes | Yes | Punishes every mistake. A strong human wins maybe 1 in 4. |
| **Master** | 700 ms + deeper TT | Yes | Yes | 0.0 | Yes | Yes (deeper) | Near-optimal at 2P; ruthless at 3–4P. Intended to be very hard to beat. |

### 4.1 On blundering honestly

`blunderRate` picks a move from the top-`blunderRank` candidates rather than playing a
random legal move. Random moves read as *broken*; a slightly-inferior move reads as
*human*. Easy uses `blunderRank = 8`, Medium `4`, Hard `2`.

Easy also deliberately **does not block** — this is the single biggest lever for making
a bot beatable by a child, and it maps to how beginners actually play.

### 4.2 Bot personalities (cosmetic, Phase 7)

Same engine, different `DifficultyProfile` + eval weight tweaks + name/avatar/emote set:

| Name | Twist |
|---|---|
| *Pip* (Easy) | Prefers small pieces; loves the center |
| *Blocky* (Medium) | Over-weights blocking, under-weights its own threats |
| *Ladder* (Hard) | Over-weights ordered (W2) lines — plays diagonally |
| *Nest* (Very Hard) | Over-weights concentric (W3) wins |
| *Prime* (Master) | Unweighted, pure strength |

Cheap to build and it makes the AI ladder feel like opponents rather than a slider.

### 4.3 Difficulty calibration gate

Before shipping, run a **round-robin tournament** in CI: every tier vs every tier,
1000 games per pairing, at each player count. Required outcome:

```
Master > VeryHard > Hard > Medium > Easy
```
with each adjacent pair between **60 % and 80 %** win rate for the stronger side. If any
pair is outside that band, the ladder feels wrong to players. This test is deterministic
(seeded RNG) and runs in ~2 minutes.

---

## 5. Opening book

Because of D₄ symmetry, the opening is small.

- Move 1: only **3 distinct** cells up to symmetry (corner / edge / center) × 3 sizes = 9
  distinct first moves.
- Generate the book offline with a `tool/build_book.dart` script: deep search (30 s per
  position) to depth 6 plies for 2P, depth 4 for 3P/4P.
- Ship as a compact asset: `assets/book/book_2p.bin` etc., keyed by canonical Zobrist
  hash → best move. Expect a few hundred KB at most.
- Book use is also a **speed** win: the first 3–4 moves are instant, which makes the app
  feel snappy where it matters most (start of every game).

---

## 6. Hints, analysis, and puzzles

The same engine powers three player-facing features at almost no extra cost:

**Hints** (offline and unranked online only)
Run the Master profile for 400 ms, return the best move plus a one-line reason derived
from *why* it scored well:
- completes a pattern → "This wins — same color, ascending, down the diagonal."
- blocks → "Blue wins next turn unless you take this slot."
- creates a fork → "This makes two threats at once."

**Post-game analysis**
Replay the move list, evaluate every position at 200 ms, and mark **blunders** (moves
that dropped the evaluation by more than a threshold). Show a "the winning move was…"
card. This is the highest-value retention feature in the whole backlog and it is nearly
free once the engine exists.

**Puzzle generation**
Self-play thousands of games with mixed-strength bots, harvest positions where exactly
one move wins (or exactly one move avoids a loss), deduplicate by canonical hash, and
grade by search depth required. Produces an endless supply of "Win in 1 / Win in 2 /
Survive" puzzles with no hand authoring. Ship a curated set as a JSON asset and add a
daily puzzle via Remote Config.

---

## 7. Testing the AI

See [`11-testing-qa.md`](11-testing-qa.md) for the full plan. The non-negotiable gates:

| Gate | Requirement |
|---|---|
| Win-in-1 | Medium and above must take an available immediate win in **100 %** of 5 000 generated positions |
| Block-in-1 | Medium and above must block a single immediate threat in **100 %** of 5 000 positions |
| Legality | Every bot at every tier, over 100 000 self-play games, emits **zero** illegal moves |
| Determinism | Same seed + same state + same budget ⇒ same move (budgets pinned to node counts in tests, not wall clock) |
| Ladder | The round-robin band in §4.3 |
| Latency | No `think()` call exceeds `budget × 1.25` on the CI reference device |
