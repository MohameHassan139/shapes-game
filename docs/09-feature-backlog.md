# 09 — Feature Backlog

Everything below the line of what was explicitly requested. The brief said to "handle
other features that I don't tell you", so this is that list — prioritized by
value-per-effort rather than by wishfulness.

**Effort:** S = ≤ 2 days · M = ≤ 1 week · L = > 1 week
**Priority:** P0 = required for a credible v1 · P1 = strong v1.1 · P2 = later

---

## 1. Should be in v1 even though they weren't asked for

| Feature | P | Effort | Why it earns its place |
|---|---|---|---|
| **Interactive tutorial** | P0 | M | Three simultaneous win conditions is a lot to absorb. Without a tutorial, most new players will not understand condition 2 or 3 and will churn. |
| **Post-game analysis** | P0 | M | Replay the game, mark blunders, show the move that was there. The engine already exists; this is nearly free and it is the strongest reason to open the app again. |
| **Reconnect & resume** | P0 | M | Mobile networks drop. Without this, every dropped connection is a lost game and a bad review. |
| **Turn timers + auto-move** | P0 | S | Otherwise one AFK player deadlocks a 4-player game forever. |
| **Rematch** | P0 | S | The single highest-frequency action after a match ends. |
| **Local game persistence** | P0 | S | App killed mid pass-and-play ⇒ resume exactly where you were. Cheap; its absence is infuriating. |
| **Undo (offline only)** | P0 | S | Essential for pass-and-play with kids and for misclicks. Explicitly disabled online. |
| **Hints (offline / casual)** | P0 | S | Engine already computes the best move. |
| **Guest / offline play with no account** | P0 | S | A sign-in wall in front of a board game costs a large share of first-run users. |
| **Arabic + RTL** | P0 | M | Given the audience. Doing it at the start is a fraction of the cost of retrofitting. |
| **Colorblind mode** | P0 | S | Four saturated colors including red and green. Shape encoding does most of it; the glyph overlay finishes it. |
| **Crashlytics + Analytics** | P0 | S | You cannot fix or tune what you cannot see. |
| **Remote Config** | P0 | S | Retune AI budgets and turn timers without a store release. Also the kill switch for a broken feature. |
| **Sound + haptics** | P0 | S | A tactile board game with no tactile feedback feels dead. |

---

## 2. Strong v1.1

| Feature | P | Effort | Notes |
|---|---|---|---|
| **Puzzle mode** | P1 | M | Auto-generated from self-play: "Win in 1", "Win in 2", "Survive". Endless content, zero authoring. Daily puzzle via Remote Config drives daily returns. |
| **Achievements** | P1 | M | ~40, tied to the three win conditions ("Win by concentric 10 times"), difficulty ladder, and streaks. Rewards = themes. |
| **Ranked + Glicko-2 + leaderboards** | P1 | M | Global, country, weekly. Weekly resets keep mid-table players engaged. |
| **Bot personalities** | P1 | S | Same engine, different eval weights + names/avatars. Turns a slider into a roster. |
| **Replay viewer + share** | P1 | M | Move-by-move scrubber; export the final board as a PNG, or the whole game as an animated GIF. Organic acquisition. |
| **Spectating** | P1 | S | Almost free given the schema; makes the friends list feel alive. |
| **Async / correspondence play** | P1 | M | 24 h turns + FCM. Fits how people actually play turn-based games on phones, and it dramatically raises the ceiling on concurrent games per user. |
| **Teams (2v2)** | P1 | S | One-line change with the bitmask design (`occ[a] \| occ[b]`), and it is the most fun 4-player mode. |
| **Themes / skins** | P1 | M | Palette + painter parameters only. Achievement rewards, and the natural monetization surface if that is ever wanted. |
| **Daily challenge** | P1 | S | One shared seeded position per day, global scoreboard. |
| **Bot fill in matchmaking** | P1 | S | Necessary at launch — a 4-player ranked queue will not fill on day one. |
| **Profile stats depth** | P1 | S | Win rate by player count, by win condition, favorite opening cell, longest streak. Cheap and people love it. |

---

## 3. Later

| Feature | P | Effort | Notes |
|---|---|---|---|
| Tournaments / brackets | P2 | L | 8/16-player single elimination |
| Clubs / guilds | P2 | L | Only worth it with a real community |
| Local multiplayer over LAN / Nearby | P2 | L | Fun for the same-room case; significant platform work |
| Cross-platform web build | P2 | M | Flame + Flutter web works; AI capped at Hard (no isolates) |
| AR mode | P2 | L | Point the camera at a table, place a virtual board |
| Voice chat | P2 | L | Do not do this for a young audience |
| 4×4 / 5×5 variants | P2 | M | Needs 64-bit masks; strong endgame content for veterans |
| Custom avatar upload | P2 | M | Requires image moderation — meaningful ongoing cost |
| Seasonal events | P2 | M | Themed skins, limited leaderboards |
| Twitch/YouTube spectator mode | P2 | L | Only if a scene emerges |

---

## 4. Explicitly not doing, and why

| Not doing | Reason |
|---|---|
| **Free-text chat with strangers by default** | Age rating and child-safety exposure. Emotes + quick phrases cover the need. See [`07`](07-social-presence-chat.md) §4.2. |
| **Contacts upload for friend discovery** | Privacy liability, store-review risk, and the friend code already solves it. |
| **Voice chat** | Unmoderatable at this budget, wrong for the audience. |
| **Real-money anything (loot boxes, gambling mechanics)** | Regulated, and hostile in a game that skews young. |
| **Ads in v1** | They would fire between every 2-minute game. If monetization is needed, sell themes and a "remove nothing, just support us" tip. |
| **Forcing sign-in before play** | Measurably the largest first-run drop-off in this genre. |
| **A perfect-play solver as "Master"** | The 2-player state space is ~10¹² pre-symmetry — not solvable on device. Master is deep search + opening book, and the docs say so rather than implying an oracle. |

---

## 5. Analytics events (instrument from day one)

Without these, none of the tuning decisions above can be made with evidence.

```
app_open, first_open
tutorial_step_completed  {step}          ← the most predictive funnel in the app
tutorial_skipped         {step}
game_started             {mode, playerCount, difficulty, variants}
game_finished            {mode, playerCount, difficulty, result, plies, durationSec,
                          winCondition}
move_made                {ply, size, cellType}   ← sampled at 10 %, for balance analysis
hint_used, undo_used, analysis_opened
matchmaking_started, matchmaking_matched {waitSec}, matchmaking_cancelled {waitSec}
friend_request_sent / accepted
chat_message_sent        {surface, type}
emote_sent               {emoteId}
rematch_requested / accepted
disconnect_detected, reconnect_succeeded {gapSec}
purchase_* (if ever)
```

Two derived dashboards that will actually change decisions:

1. **Win rate by seat index and player count.** If seat 0 wins materially more than
   1/playerCount, the first-move advantage needs a balancing rule (e.g. a pie-rule swap
   option). This is a real risk in a small abstract game and it must be measured, not
   assumed.
2. **Win rate by win condition.** If concentric wins are 60 % of all wins, the condition
   is too easy and the variant toggles matter more than expected.

---

## 6. Pre-launch checklist

- [ ] Privacy policy + terms, reachable from Settings and from the store listing
- [ ] Age rating questionnaires (Apple, Google, IARC) answered honestly re: chat
- [ ] Google Play **Families** policy compliance if targeting under-13
- [ ] Data safety form / App Privacy nutrition labels
- [ ] GDPR: export + delete account, both implemented and reachable in ≤ 3 taps
- [ ] App Check enforced on Firestore, RTDB, and Functions
- [ ] Firestore rules unit tests green in CI
- [ ] Crashlytics + performance monitoring live in staging for ≥ 1 week
- [ ] Store assets: icon, screenshots (EN + AR), preview video, descriptions
- [ ] Final product name cleared — **not** "Otrio", not the Yuexi branding (see README)
- [ ] Load test: 500 concurrent matchmaking tickets resolve within 30 s
- [ ] Offline-mode smoke test with airplane mode on a cold start
