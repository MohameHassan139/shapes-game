# shapes_engine

Pure-Dart rules engine and AI for Shapes Game.

**This package must never depend on Flutter or Firebase.** That is the whole
point of it: rules and AI stay testable with plain `dart test` in well under a
minute, and are reused by the UI, hints, post-game analysis, the puzzle
generator and the benchmarking tools. `.github/workflows/ci.yml` fails the
build if a `package:flutter` or `package:firebase` import ever appears in
`lib/`.

> If you ran `flutter create` in this directory and it left a `main.dart`,
> `android/` and a `.metadata` behind — delete them. They break
> `flutter analyze` at the repo root, because this package has no Flutter
> dependency for them to resolve against.

## What it models

A 3×3 board where every cell has three concentric slots (small / medium /
large) — 27 slots in total. Two to four players, nine pieces each.

There are exactly **49 ways to win**: 24 same-size lines, 16 ordered
(small→medium→large) lines, and 9 concentric cells. Each is a 27-bit mask, so
a win check is `occupancy & mask == mask`. 27 bits fits in a signed 32-bit
integer, which means the same code is correct on web, where Dart's bitwise
operators run in 32-bit space.

## Layout

```
lib/src/model/     GameState, Move, PieceSize, GameConfig, GameResult
lib/src/rules/     win masks, legality, serialization, D4 symmetry, bit helpers
lib/src/ai/        tactics, evaluation, negamax (2P), MCTS (3-4P), difficulty
```

## Testing

```bash
dart test
```

93 tests, including exhaustive coverage of all 49 masks, 100k-game invariant
fuzzing, the cross-engine rule vectors shared with the TypeScript Cloud
Functions mirror, and the difficulty-ladder regression suite.

## A property worth knowing

At two players this game is a **proven first-player win**.
`tool/solve_opening.dart` in the repo root establishes it exhaustively — no
heuristics, no early exit. Anything that plays repeated games against the same
opponent must therefore rotate who opens, or one side wins on the coin flip
alone. `GameState.initial` takes a `startingSeat` for exactly this reason.
