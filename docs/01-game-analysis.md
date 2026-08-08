# 01 — Game Analysis

Source: `WhatsApp Video 2026-08-08 at 3.16.37 PM.mp4` (2 min 19 s, 576×1024, 30 fps).
A retail-store recording of the physical product being unboxed and demonstrated.
Frames were sampled at 1 fps and inspected; the packaging text was cropped and upscaled
to read the printed rules.

---

## 1. Product identification

The box reads:

- **Title:** `SHAPES GAME`
- **Tagline:** `COME ON! PLAY AND SEE WHO'S NO. 1!`
- **Brand:** Yuexi Toys
- **Age:** 3+
- **Players:** 2–4 (icon on lower right of box)
- **Footer:** `4 Unique Colors in 3 Different Shapes`
- **Rules panel (read from packaging):**

  > **3 Ways to Win! Just Line Up 3 OF:**
  > 1. The same color and size.
  > 2. The same color in ascending or descending order.
  > 3. The same color, concentric size, the same spot.

This is mechanically identical to **Otrio** (Marbles Inc.). Treating it as Otrio gives
us a well-understood, fully specified ruleset — valuable, because the packaging text
alone is terse.

---

## 2. Physical components (observed)

### 2.1 The board

A white tray. The **center is a 3×3 grid of nine cells**. Each cell is a square recess
containing three *concentric* moulded seats:

```
┌─────────────────┐
│  ┌───────────┐  │   outer square rim      → LARGE  slot
│  │   ╭───╮   │  │   inner circular ring   → MEDIUM slot
│  │   │ ▲ │   │  │   center plug (triangle)→ SMALL  slot
│  │   ╰───╯   │  │
│  └───────────┘  │
└─────────────────┘
```

Around the 3×3 grid, on all four edges, are **four player trays** (one per color)
each holding **3 tiles**.

### 2.2 The pieces

Each of the 3 tiles in a player tray is itself a nested stack of three pieces:

| Size | Physical form | Count per player |
|---|---|---|
| **Large** | Open square frame | 3 |
| **Medium** | Open ring / circle | 3 |
| **Small** | Solid center plug (triangle glyph) | 3 |

→ **9 pieces per player**, in 4 colors: **red, blue, green, yellow**.

This is what `4 Unique Colors in 3 Different Shapes` means: the three *sizes* are also
three distinct *silhouettes* (square, circle, triangle). That is a deliberate
accessibility feature — the pieces remain distinguishable without relying on size
perception alone, and it is worth reproducing in the digital art.

### 2.3 Confirmed in play

At timestamp ≈ 2:08 the board shows, simultaneously:

- top-left cell: a lone **small blue** plug (medium and large slots empty)
- middle-left cell: **blue large + blue medium**, small slot empty
- bottom-left cell: **blue large + blue medium + small blue**
- bottom-middle cell: **blue large + blue medium + small YELLOW**
- top-right cell: **red large + red medium + red small**

Two facts fall out of this, and both are load-bearing for the implementation:

1. **Slots within a cell are independent.** A cell is not "owned"; each of its three
   slots is owned separately.
2. **Different players can occupy different slots of the same cell.** (Blue large +
   blue medium + *yellow* small.) There is no nesting restriction whatsoever.

---

## 3. Derived ruleset

| Aspect | Value |
|---|---|
| Board | 3×3 cells × 3 size-slots = **27 slots** |
| Players | 2, 3, or 4 |
| Pieces per player | 9 (3 × small, 3 × medium, 3 × large) |
| Turn | Place exactly one owned piece into one empty slot |
| Movement | None — pieces are never moved, captured, or removed |
| Hidden information | None — perfect information |
| Randomness | None |
| Game end | First player to complete any win pattern wins immediately |

### 3.1 The three win conditions, made precise

Let a **line** be one of the 8 standard tic-tac-toe lines (3 rows, 3 columns, 2 diagonals).

**W1 — Same color and size.**
Three pieces of your color, *all the same size*, on the three cells of a line.
→ 8 lines × 3 sizes = **24 patterns**

**W2 — Same color, ascending or descending order.**
Your color occupying, along a line, the small slot of one end cell, the medium slot of
the middle cell, and the large slot of the other end cell.
→ 8 lines × 2 directions = **16 patterns**

**W3 — Same color, concentric, same spot.**
All three of your sizes nested in a **single cell**.
→ 9 cells = **9 patterns**

**Total: 49 winning patterns.** This number is small enough to precompute as bitmasks
and check a win in a handful of machine instructions — see
[`02-rules-spec.md`](02-rules-spec.md).

### 3.2 A convenient consequence

Every win pattern is **single-color**. A placement can therefore only ever complete a
win for the player who made it. There is no such thing as an accidental win for an
opponent, and no simultaneous-win ambiguity to resolve. This meaningfully simplifies
both the engine and the online authority model.

---

## 4. Complexity assessment

| Metric | Estimate |
|---|---|
| Slots | 27 |
| Branching factor (opening, 2P) | 27, decaying to 1 |
| Max game length | 18 plies (2P), 27 plies (3P), 27 plies (4P, board-limited) |
| Legal 2-player positions (upper bound) | ~10¹² before symmetry |
| Board symmetry group | D₄ (8-fold) — valid, since the pattern set is closed under D₄ |

The 8-fold symmetry is usable for transposition-table canonicalization: rotating or
reflecting the 3×3 grid maps rows↔columns and diagonals↔diagonals, and because both
ascending *and* descending orderings are in the pattern set, W2 survives reflection.

The state space is **too large for an exhaustive retrograde solve on device**, so the
top difficulty tier is "very deep search + opening book", not a perfect oracle. This is
stated plainly here so nobody plans around a solver that will not exist.

---

## 5. Assumptions and open questions

These are the points where the video is not fully conclusive. Each has a chosen default
so implementation is not blocked; each should be confirmed against a rulebook or a
real play session before Phase 1 exits.

| # | Question | Chosen default | Confidence |
|---|---|---|---|
| A1 | Must W2's ordered line be *strictly* small→medium→large across three distinct cells? | Yes | High — matches the box diagram, which shows a diagonal chain of three differently-sized pieces |
| A2 | Does W3 require all three pieces in one cell to be yours? | Yes | High — box text says "the same color" |
| A3 | Can you place onto a slot occupied by an opponent (covering)? | **No.** Slots are single-occupancy. | High — physically impossible with these mouldings |
| A4 | What if a player has pieces left but no legal move (e.g. only larges remain and all 9 large slots are full)? | That player is **skipped**. If nobody can move, the game is a draw. | Medium — not covered by the box |
| A5 | Does play proceed clockwise? | Yes, by seat order | Medium |
| A6 | Is there a "must place your smallest first" restriction? | **No** | High — video shows a medium placed with all smalls still in tray |
| A7 | 3-player seating on a 4-sided board | Seats at bottom / left / right; top tray unused | Low — cosmetic only, no rules impact |

> **Recommended verification task:** play three physical games (one at each player
> count) and log every move; replay the logs through the engine's rule checker. This is
> cheap and closes A1, A4 and A5 definitively.

---

## 6. What this means for the app

1. The rules engine is **small, pure, deterministic, and perfectly testable**. It should
   live in its own Dart package with zero Flutter or Firebase dependency, so it can be
   unit-tested exhaustively and reused by the AI, the UI, the replay viewer, and the
   puzzle generator.
2. Because every win is single-color and every move is a single slot write, the
   **online move payload is tiny** (`{cell, size}` — 5 bits) and server-side validation
   is trivial to implement.
3. Because the game is short (≤27 plies) and turn-based with no hidden information,
   **full move history fits in one Firestore document**, replays are free, and
   correspondence/async play is natural.
4. The concentric slot geometry is the main **UI risk**: three tap targets stacked in
   one cell on a phone screen. This must be solved with a *select-size-then-place*
   interaction rather than raw hit-testing. See [`08-ui-ux-spec.md`](08-ui-ux-spec.md).
