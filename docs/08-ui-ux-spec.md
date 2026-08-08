# 08 — UI / UX Specification

## 1. Screen inventory

```
Splash ─▶ (auto anonymous sign-in) ─▶ Home
│
├─ Onboarding            first run only: name, avatar, language
├─ Tutorial              interactive, teaches the 3 win conditions
│
├─ Home
│  ├─ Play Offline ──▶ Setup ──▶ Game
│  │     ├ Pass & Play      (2–4 humans, one device)
│  │     └ Vs Computer      (player count × difficulty)
│  ├─ Play Online  ──▶ Online Hub
│  │     ├ Quick Match      (2/3/4, casual | ranked)
│  │     ├ Play with Friend (friend list → invite)
│  │     ├ Private Room     (create / join by code)
│  │     └ Resume Game      (active games)
│  ├─ Puzzles            daily + graded packs
│  ├─ Friends            list / requests / add
│  ├─ Chats
│  ├─ Profile            stats, history, replays, achievements
│  ├─ Leaderboard
│  └─ Settings
│
└─ Game ──▶ Result ──▶ (Rematch | Analyze | Home)
```

---

## 2. Setup screen — the core requested flow

The requirement is that the player chooses **number of players** and **difficulty**
independently, so that "2 players hard", "3 players easy", "4 players very hard", and
"4 players master" are all reachable. Two selectors, not a preset list.

```
┌─────────────────────────────────────────┐
│  ←            Vs Computer               │
│                                         │
│  Players                                │
│  ┌─────┐ ┌─────┐ ┌─────┐                │
│  │  2  │ │  3  │ │  4  │   ← segmented  │
│  └─────┘ └─────┘ └─────┘                │
│   you + 1   you + 2   you + 3           │
│                                         │
│  Difficulty                             │
│  ┌───────────────────────────────────┐  │
│  │ ○ Easy        Learning the ropes  │  │
│  │ ○ Medium      Solid casual play   │  │
│  │ ● Hard        Punishes mistakes   │  │
│  │ ○ Very Hard   Rarely slips        │  │
│  │ ○ Master      Near perfect        │  │
│  └───────────────────────────────────┘  │
│                                         │
│  Opponents                              │
│  (bot avatars + names for the picked    │
│   count and level — "Ladder", "Prime")  │
│                                         │
│  ▸ Advanced                             │
│    Turn timer      Off ▾                │
│    Win conditions  [✓] Same size        │
│                    [✓] Ordered          │
│                    [✓] Concentric       │
│    Your color      🔴 🔵 🟢 🟡          │
│                                         │
│         ┌───────────────────┐           │
│         │      START        │           │
│         └───────────────────┘           │
└─────────────────────────────────────────┘
```

- The two selectors are **fully independent** — every one of the 15 combinations is valid.
- Difficulty rows show one line of plain-language description, not a number. Players
  cannot calibrate against "search depth 12".
- Mixed difficulty is available under Advanced for 3–4 player games (one Easy bot and one
  Master bot), which is genuinely fun and costs nothing to support.
- Last-used settings are persisted in Hive and preselected.

**Progression (Phase 7):** difficulty tiers above Medium start locked and unlock by
beating the tier below at any player count. This makes the ladder feel like an
achievement rather than a dropdown, and it stops new players from bouncing off Master on
their first game. A "skip" affordance for confident players avoids annoying anyone.

---

## 3. The board

### 3.1 Layout

```
                 ┌──────────────────┐
                 │ seat 2 tray (top)│
    ┌────┐       └──────────────────┘        ┌────┐
    │seat│      ┌───────┬───────┬───────┐    │seat│
    │  1 │      │  ▣ ◎ ▲│  ▣ ◎ ▲│  ▣ ◎ ▲│    │  3 │
    │tray│      ├───────┼───────┼───────┤    │tray│
    │(L) │      │  ▣ ◎ ▲│  ▣ ◎ ▲│  ▣ ◎ ▲│    │(R) │
    │    │      ├───────┼───────┼───────┤    │    │
    └────┘      │  ▣ ◎ ▲│  ▣ ◎ ▲│  ▣ ◎ ▲│    └────┘
                └───────┴───────┴───────┘
                 ┌──────────────────┐
                 │ YOUR tray (bottom)│
                 └──────────────────┘
```

- The local player's **tray** is always at the bottom. The **board itself is never
  rotated** — cells have no orientation and both ordered directions win, so a rotation
  would buy nothing and only risk index-mapping bugs. See
  [`03-architecture.md`](03-architecture.md) §5.1.
- 2 players: bottom + top. 3 players: bottom + left + right. 4 players: all four edges.
- Portrait is the primary orientation. Landscape and tablet get a wider board with the
  trays inset.

### 3.2 Rendering the pieces

Drawn procedurally on `Canvas`, no sprites:

| Size | Shape | Radius (fraction of cell) | Stroke |
|---|---|---|---|
| Large | Rounded square outline | 0.92 | 9 % of cell |
| Medium | Ring (circle outline) | 0.60 | 9 % of cell |
| Small | Filled rounded triangle | 0.26 | filled |

This mirrors the physical toy (square / circle / triangle) and — critically — it means
**size and shape both encode the same information**. A player who cannot judge relative
size, or who is looking at a small phone, still reads the board correctly.

Empty slots render as faint engraved outlines of the same three shapes, matching the
moulded board in the source video. This teaches the geometry without a word of text.

### 3.3 Placement interaction

Three concentric tap targets in one cell is too small to hit reliably on a phone. The
solution is **select-then-place**, with drag as an alternative:

```
TAP FLOW
  1. Tap a size in your tray  → that stack lifts, badge shows remaining count
  2. Every legal slot for that size pulses across the whole board
  3. Tap a cell               → piece animates in (the size is already chosen,
                                 so the cell is one big tap target)
  4. Undo is available until you tap Confirm (offline & casual online only)

DRAG FLOW
  1. Drag a piece from your tray
  2. A ghost follows the finger; the nearest legal slot snaps and highlights
  3. Release to place; release outside to cancel
```

The key insight: **once a size is selected, the whole cell is the tap target**, not the
concentric ring. Never hit-test the rings directly.

Additional affordances:
- Long-press a cell → magnified inspector showing exactly who owns which slot.
- Illegal target → shake + a muted thud; never a modal dialog.
- Haptics: light tick on select, medium impact on place, heavy on win.

### 3.4 Turn feedback

- Animated ring around the active player's tray, with a countdown arc when a timer is on.
- The local player's tray glows on their turn; a one-time "Your turn" chip appears if
  they have not moved for 8 seconds.
- Opponent moves animate from their tray into the board over 280 ms, with a settle
  bounce, so a remote move is never a piece teleporting in.
- Bot "thinking" shows a subtle pulsing avatar for a minimum of 450 ms, regardless of how
  fast the search finished.

### 3.5 Win presentation

1. Freeze input.
2. The three winning slots pulse in sequence (140 ms apart), so the player *sees* which
   pattern fired.
3. A stroked line is drawn through the pattern — straight for lines, an expanding ring
   for concentric wins.
4. A label names the condition: **"Same size!"** / **"Ascending!"** / **"Concentric!"**
   This is how players actually internalize the three win conditions.
5. Particle burst in the winner's color, victory sound.
6. Result sheet slides up.

If more than one pattern completed at once, all are highlighted and the label reads
**"Double win!"**.

---

## 4. Result sheet

```
┌──────────────────────────────────────┐
│              🎉 You win!             │
│           Ordered · Diagonal         │
│                                      │
│   1. You         🔴   +18 rating     │
│   2. Prime (Master) 🔵               │
│   3. Sara        🟢                  │
│                                      │
│  [ Rematch ]  [ Analyze ]  [ Share ] │
│              [ Home ]                │
└──────────────────────────────────────┘
```

- **Analyze** replays the game with the engine marking blunders and showing the move that
  was available. This is the strongest retention feature in the app and it is nearly free
  once the engine exists (see [`04-engine-and-ai.md`](04-engine-and-ai.md) §6).
- **Share** renders the final board to a PNG with the win pattern highlighted.
- Rematch votes are shown live ("Sara wants a rematch").

---

## 5. Visual design

### 5.1 Palette

Taken from the physical product — it is already a well-tested set.

| Token | Hex | Use |
|---|---|---|
| `player.red` | `#E8384F` | Seat 0 |
| `player.blue` | `#4FB3E8` | Seat 1 |
| `player.green` | `#5CC63D` | Seat 2 |
| `player.yellow` | `#F5B301` | Seat 3 |
| `board.surface` | `#F4F6F8` | Board tray |
| `board.engrave` | `#DCE3E8` | Empty slot outlines |
| `brand.primary` | `#1FA9C4` | Box teal — buttons, accents |
| `bg.light` / `bg.dark` | `#FFFFFF` / `#141A1F` | Themes |

All four player colors must pass **3:1 contrast** against both the board surface and each
other. Red/green adjacency is the known risk; the shape encoding (§3.2) is the primary
mitigation, and an optional **colorblind mode** adds a small glyph (●▲■◆) to each piece.

### 5.2 Motion

| Interaction | Duration | Curve |
|---|---|---|
| Piece place | 280 ms | `easeOutBack` |
| Tray lift | 120 ms | `easeOut` |
| Slot highlight pulse | 900 ms loop | `easeInOut` |
| Win line draw | 500 ms | `easeInOutCubic` |
| Screen transition | 250 ms | `easeInOutCubic` |
| Result sheet | 350 ms | `easeOutCubic` |

Everything honors `MediaQuery.disableAnimations` / reduce-motion, falling back to instant
state changes with a cross-fade.

### 5.3 Themes

Classic (matches the toy), Dark, Neon, Wood, and Candy. Themes swap the palette and the
piece painter parameters only — no new assets, no code branches. Unlockable via
achievements, which gives the achievement system something to hand out.

---

## 6. Accessibility

| Requirement | Implementation |
|---|---|
| Color independence | Size **and** shape encode the piece; optional glyph overlay |
| Contrast | ≥ 3:1 for all piece/board pairs, ≥ 4.5:1 for text |
| Tap targets | ≥ 48 dp; the select-then-place flow makes cells full-size targets |
| Screen reader | Every slot has a semantic label: *"Row 2, column 3, medium slot, empty"* / *"…large slot, blue"* |
| Text scaling | Support up to 200 % without clipping; board scales independently of text |
| Reduce motion | Honored throughout |
| Sound-independent | No information conveyed by audio alone |
| One-handed | Primary actions in the bottom third |
| Turn timers | Can be disabled entirely offline; extended-time option online |

The screen-reader board summary ("Blue has two larges on the top row") is worth building —
it makes the game genuinely playable blind, and it is only a few lines given the mask
tables.

---

## 7. Localization

- Launch locales: **English** and **Arabic**. Arabic is a priority given the intended
  audience, and it forces RTL correctness early rather than as a painful retrofit.
- `flutter_localizations` + ARB files, `intl` for plurals and numbers.
- **RTL:** the entire UI mirrors, but the **board does not**. A game board is a spatial
  object; mirroring it would invert diagonals and make the ordered (W2) win conditions
  read backwards relative to a shared physical reference. Wrap the board in
  `Directionality(TextDirection.ltr, …)` and mirror everything around it. Test explicitly
  — this is the classic RTL board-game bug.
- Arabic-Indic numerals follow the locale setting.
- Bot names and quick phrases are localized; player-entered names are not touched.
- All server-generated notification text is localized from `users/{uid}.locale`.

---

## 8. Tutorial

Five interactive steps, skippable, replayable from Settings. Each step is a **real board
the player must actually complete** — not a slideshow.

1. **Place a piece.** "Tap a size, then tap a square."
2. **Win condition 1.** Board pre-set with two reds in a row; the player completes it.
3. **Win condition 2.** Board pre-set with small + medium on a diagonal; the player adds
   the large.
4. **Win condition 3.** Board pre-set with a small + medium in one cell; the player nests
   the large.
5. **Block.** Opponent threatens; the player must block. Introduces defense.

Then: a full game against the Easy bot with hints enabled.

Completion sets `flags.tutorialDone`. Instrument each step in Analytics — the drop-off
curve here predicts D1 retention better than any other signal in the app.

---

## 9. Sound

| Event | Character |
|---|---|
| Select piece | Soft click |
| Place piece | Wooden/plastic snap, pitched by size (small = higher) |
| Illegal | Muted thud |
| Turn start | Gentle chime, only when it becomes your turn |
| Opponent move | Quieter version of place |
| Threat created | Subtle tension cue (optional, off by default — some find it stressful) |
| Win / Lose / Draw | Distinct stings |
| Emote received | Per-emote sound |

Separate volume sliders for music and SFX, both persisted. Ducking when the OS is playing
other audio. Nothing plays before the player's first interaction on web.
