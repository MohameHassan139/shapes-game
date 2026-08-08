# 10 — Roadmap

Nine phases. Each has **exit criteria** that are objectively checkable — a phase is done
when its criteria pass, not when it feels done.

Durations assume one full-time developer. Halve the wall-clock for two.

---

## Phase 0 — Foundations · ~3 days

Project skeleton and the pure engine. Nothing renders yet.

- Flutter project with dev/stg/prod flavors
- `packages/shapes_engine` with **zero** dependencies beyond `meta`
- `GameState`, `Move`, `PieceSize`, `GameConfig`
- The 49 win masks + `masksThrough[]`, generated and asserted
- `legalMoves`, `apply`, `isWin`, terminal detection, skip logic
- Both serialization codecs (compact + Firestore)
- CI: `dart analyze`, `dart test`, coverage gate

**Exit criteria**
- [ ] `buildWinMasks().length == 49`, and every mask has `popcount == 3`
- [ ] All worked examples from [`02-rules-spec.md`](02-rules-spec.md) §9 pass as tests, including the "near miss that is NOT a win"
- [ ] 100 000 random self-play games produce zero invariant violations (I1–I6)
- [ ] Engine test suite runs in `< 5 s`
- [ ] Engine coverage ≥ 95 %
- [ ] CI fails if any Flutter import appears in `shapes_engine`

---

## Phase 1 — Board & local play · ~1.5 weeks

The game is playable, hot-seat, on one device.

- Flame scene: board, 9 cells × 3 slots, 4 trays
- Procedural piece painter (square / ring / triangle) + engraved empty slots
- Select-then-place and drag-and-drop input
- View rotation so the local player is always at the bottom
- `LocalGameController`, pass & play for 2–4
- Placement, turn, and win animations; win-condition label
- Result sheet, rematch, undo
- Sound + haptics
- Game state persisted to Hive and restored on relaunch

**Exit criteria**
- [ ] A full 4-player game is playable start to finish with no crash
- [ ] Round-trip test: `viewCell(canonicalCell(c)) == c` for all 9 cells × 4 rotations
- [ ] All three win conditions are reachable and correctly labelled and highlighted in-app
- [ ] 60 fps sustained on a reference low-end Android during placement animations
- [ ] Kill the app mid-game → relaunch → exact state restored
- [ ] Golden tests for the board at 2/3/4 players, empty and mid-game

---

## Phase 2 — AI · ~1.5 weeks

- `Bot` interface + `DifficultyProfile`
- Tactical layer (take win / block win)
- Pattern evaluation with **reachability** (see [`04`](04-engine-and-ai.md) §2.1)
- Negamax + alpha-beta + TT + Zobrist + D₄ canonicalization (2 players)
- MCTS/UCT with per-seat reward vectors (3–4 players)
- Isolate host with wall-clock budgets and a minimum think time
- Web fallback: time-sliced main-thread search, capped at Hard
- Opening book generator + shipped book assets
- Hints

**Exit criteria**
- [ ] Win-in-1 taken in **100 %** of 5 000 generated positions (Medium and above)
- [ ] Block-in-1 made in **100 %** of 5 000 positions (Medium and above)
- [ ] Zero illegal moves across 100 000 self-play games at every tier and player count
- [ ] Ladder tournament: `Master > VeryHard > Hard > Medium > Easy`, each adjacent pair between 60 % and 80 %
- [ ] No `think()` exceeds `budget × 1.25` on the CI reference device
- [ ] No frame drop below 55 fps while the bot is thinking

---

## Phase 3 — Identity & profile · ~1 week

- Firebase init, three projects, App Check, Crashlytics, Analytics, Remote Config
- Anonymous auth on first launch; Google + Apple linking
- Onboarding: name, tag generation, avatar, language
- Profile screen with local stats
- Settings (sound, haptics, theme, language, colorblind, privacy)
- Full emulator suite running locally with seeded fixtures

**Exit criteria**
- [ ] Cold start to playable in `< 2.5 s` on the reference device
- [ ] Anonymous → Google link preserves uid and all local stats
- [ ] Offline cold start reaches offline play with no error dialog
- [ ] Firestore rules unit tests green in the emulator
- [ ] Account delete removes every document and is reachable in ≤ 3 taps

---

## Phase 4 — Online core · ~2 weeks

The first phase where two devices play each other.

- Firestore schema + indexes deployed
- `OnlineGameController` with optimistic apply and reconciliation
- Private rooms: `createRoom` / `joinRoom` callables, 6-char codes
- Deep links (`/j/:code`) including the signed-out cold-start path
- Move path: transactional casual write + `moves/` audit docs
- `onMoveWritten` verification against the TS engine mirror
- Turn timers + `sweepTurnTimeouts`
- Disconnect/reconnect grace, resume game
- Rematch across the network

**Exit criteria**
- [ ] Two physical devices complete a 2-player game; boards never diverge
- [ ] Four devices complete a 4-player game
- [ ] Airplane mode for 30 s mid-game → reconnect → correct state, no lost move
- [ ] Out-of-turn write rejected by rules (emulator test)
- [ ] Falsified win rolled back by `onMoveWritten` and flagged (emulator test)
- [ ] Duplicate move submission is a no-op
- [ ] Median move round-trip `< 250 ms` on a normal connection
- [ ] The TS mirror and the Dart engine agree on all shared rule vectors

---

## Phase 5 — Matchmaking & ranked · ~1 week

- Matchmaking tickets + `runMatchmaker` with the widening schedule
- Bot fill after 90 s
- `submitMove` callable for ranked
- Glicko-2 rating, pairwise decomposition for 3–4 players
- `onGameFinished`: stats, history, achievements, leaderboard deltas
- Leaderboards (global / country / weekly)

**Exit criteria**
- [ ] 500 simulated concurrent tickets all resolve within 30 s
- [ ] Ratings converge: a simulated 1600-strength player reaches 1550–1650 within 20 games
- [ ] Games containing a bot never alter ranked rating
- [ ] Tampered `submitMove` payloads rejected with the correct error codes
- [ ] Leaderboard rebuild completes in `< 60 s` at 100 k profiles

---

## Phase 6 — Social layer · ~2 weeks

- RTDB presence with `onDisconnect`, multi-device sessions
- `mirrorPresence` with 5 s debouncing
- Friends: search, friend codes, QR, requests, accept/decline, block
- Friends list with presence badges and **Watch** for in-game friends
- Spectator mode
- DM chat + in-match chat + emote bar with cooldown
- Moderation function (profanity incl. Arabic/Arabizi, PII, links, flooding)
- Report and block flows
- FCM: turn, invites, requests, DMs, with caps and quiet hours
- Notification deep links including cold start

**Exit criteria**
- [ ] Presence transitions to offline within 35 s of force-quit
- [ ] Killing the app while `in_game` correctly reflects to friends
- [ ] Friends list with 100 friends renders in `< 300 ms`, one query
- [ ] Free text is impossible between non-friends when `allowStrangerChat` is off
- [ ] Emote rate limit holds under a scripted spam attempt
- [ ] Arabic and Arabizi profanity samples are caught
- [ ] Notification tap from cold start lands on the correct screen
- [ ] No user receives more than 8 notifications in 24 h under a stress scenario

---

## Phase 7 — Depth & polish · ~2 weeks

- Interactive 5-step tutorial
- Post-game analysis with blunder marking
- Replay viewer + PNG/GIF share
- Puzzle mode: generator tool, curated pack, daily puzzle
- Achievements (~40) and theme unlocks
- Bot personalities
- Themes (Classic / Dark / Neon / Wood / Candy)
- Difficulty unlock progression
- Full Arabic localization + RTL audit (board **not** mirrored)
- Accessibility pass: semantics, contrast, text scaling, reduce motion
- Async/correspondence mode
- Teams (2v2) variant

**Exit criteria**
- [ ] Tutorial completion rate ≥ 70 % in internal testing
- [ ] Every string externalized; zero hardcoded user-facing text
- [ ] RTL audit: no clipped or mirrored-board defects; diagonals verified
- [ ] TalkBack and VoiceOver can complete a full game
- [ ] All piece/board color pairs ≥ 3:1 contrast, verified programmatically
- [ ] Puzzle generator yields ≥ 500 deduplicated, graded puzzles
- [ ] Analysis correctly identifies the blunder in a hand-built regression set

---

## Phase 8 — Hardening & launch · ~1.5 weeks

- Security review of all rules; App Check enforced everywhere
- Load test: matchmaking, chat fan-out, game listeners
- Cost review against the model in [`05`](05-firebase-backend.md) §6, with alerts
- Performance: startup, memory, jank traces, APK/IPA size
- Privacy policy, terms, data safety forms, age ratings
- GDPR export + delete
- Store assets in EN and AR
- Staged rollout: internal → closed beta (~200) → 10 % → 100 %
- Monitoring dashboards + alerting on crash rate, function errors, p95 move latency

**Exit criteria**
- [ ] Crash-free sessions ≥ 99.5 % over a 1-week beta
- [ ] p95 move round-trip `< 500 ms`
- [ ] Zero P0 bugs open
- [ ] Cost per DAU within budget at projected scale
- [ ] Rules test suite green; no `allow read, write: if true` anywhere
- [ ] Store review passed on both platforms

---

## Timeline

```
Phase 0  Foundations       ███                              3 d
Phase 1  Board & local     ██████████                      1.5 w
Phase 2  AI                ██████████                      1.5 w
Phase 3  Identity          ███████                          1 w
Phase 4  Online core       ██████████████                   2 w
Phase 5  Matchmaking       ███████                          1 w
Phase 6  Social            ██████████████                   2 w
Phase 7  Polish            ██████████████                   2 w
Phase 8  Launch            ██████████                      1.5 w
                                                    ────────────
                                          ≈ 12–13 weeks solo
```

### Recommended shippable milestones

Do not wait 13 weeks for feedback.

| Milestone | After | Contents |
|---|---|---|
| **Internal alpha** | Phase 2 | Fully playable offline: pass & play + all five AI tiers. Enough to validate that the game is fun and that the difficulty ladder feels right. |
| **Closed beta** | Phase 5 | Online with friends and quick match. Enough to find the sync and reconnect bugs that only real networks produce. |
| **Public launch** | Phase 8 | Everything. |

If time pressure forces a cut, the honest ordering is: ship the offline app first
(Phases 0–3 + 7's tutorial), then add online. An offline-only board game with a great AI
ladder is a complete product. An online game with a thin single-player mode is not.

---

## Parallelization with two developers

| Dev A (client/game) | Dev B (backend/social) |
|---|---|
| Phase 0 (engine) → Phase 1 (Flame) → Phase 2 (AI) | Phase 3 (Firebase setup, auth, rules) → Phase 5 functions scaffolding |
| Phase 4 client half (`OnlineGameController`) | Phase 4 server half (rules, functions, TS mirror) |
| Phase 7 (tutorial, puzzles, themes, a11y) | Phase 6 (presence, friends, chat, moderation, FCM) |
| Phase 8 client polish | Phase 8 load/security/cost |

The interface contract between them is `GameController`
([`03-architecture.md`](03-architecture.md) §4) and the Firestore schema
([`05-firebase-backend.md`](05-firebase-backend.md) §2). Freeze both at the start of
Phase 4 and the two tracks barely need to talk.
