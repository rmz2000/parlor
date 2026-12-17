# Parlor — Game Audit

16 December 2026 · Build tested: current debug build · Device: iPhone 18 Pro simulator (iOS 27)

---

## How this was tested, and what was not

**Tested by playing in the simulator.** Every game was played. On top of that I covered:

- backgrounding mid-game, then returning to the app
- going broke in Blackjack
- going all in at Poker with side pots
- switching difficulty mid-game in Mines
- abandoning games mid-run
- the launcher's status lines

I read the source code and the save file only to confirm what I saw on screen, and changed nothing.

**Could not be tested.** All of these need a real iPhone and are marked as unverified throughout:

- **Haptics:** the simulator has none, and they carry much of this app's intended feel.
- **Real touch latency and frame rate.**
- **Pinball flipper timing:** the simulator can't press two fingers with precise timing, so I could not judge whether Pinball is skilful or random.
- **The fit of the Pinball ball against the real Dynamic Island.**
- **VoiceOver and Dynamic Type:** not exercised.
- **The 10-minute chip refill:** I saw the countdown but did not wait it out.
- **Blackjack Split:** the deals never offered one.
- **Solitaire:** the full win-and-finish animation, and Draw 3 when the stock recycles.
- **Daily Mines:** finishing a daily and the share sheet.

---

## 1. Executive summary

Parlor is a black-and-white collection of five classic games: Mines, Blackjack, Poker, Solitaire and Pinball. Its pitch is restraint: one typeface, no chrome, no ads, no currency store.

**What is genuinely strong.** The rules engines are better than most App Store competitors:

- every Mines board can be solved without guessing
- Solitaire can deal only games a solver has proven winnable
- Poker side pots were split correctly under a three-way all-in

The visual system is coherent and confident. Cards animate between piles, Mines opens in waves, and Blackjack cards flip in 3D. The save system is careful: the game resumed exactly after backgrounding.

**What holds it back.** Parlor is a set of well-made rules with almost nothing around them:

- **No sound at all**, and haptics are the only feedback channel.
- **No app icon.**
- **No first-run teaching:** Mines' hold-to-flag is never explained.
- **No stats screen**, though detailed stats are recorded in the background.
- **Wins barely register:** a Mines win is a small grey caption.

**Bugs that damage trust:**

- The Mines and Solitaire timers keep running while you are away. A fresh Solitaire deal with 2 moves showed **3:12:55**.
- Switching Mines difficulty mid-game silently counts a loss and resets your streak.

**Final score: 60 / 100, "Average".** The foundation is in the "Good foundation" range. The missing layers (sound, feedback, onboarding, progression) and a handful of trust-breaking bugs pull it down. The jump from 60 to 80 is mostly about how the game feels and how wins land, not more games or features.

---

## 2. Game overview

| | |
|---|---|
| Platform | iPhone only, portrait, SwiftUI with SpriteKit for Pinball |
| Look | Pure black and white, Geist and Geist Mono type; red appears only for loss states such as "Bust." |
| Structure | A launcher of five game names, each with one quiet status line below it (e.g. "Best 4,600", "470") |
| Economy | One shared chip bankroll (starts at 1,000) for Blackjack and Poker. Below 10 chips: "Refill in 10 min". |
| Persistence | Single save file; every game resumes exactly where you left it |
| Settings | One: "Haptics on/off" at the bottom of the launcher |

**The games:**

| Game | What's in it |
|---|---|
| **Mines** | Easy, Medium and Hard; a daily board shared by everyone; tap to open, hold to flag, tap a number to chord |
| **Blackjack** | One player against the dealer; bets of 10/50/100/500; Hit, Stand, Double (Split exists in code but was not seen) |
| **Poker** | No-limit Texas Hold'em against four computer players (Ivy, Bo, Fay, Di); buy in for 200/500/1,000; raise presets Min, ½ pot, Pot, All in |
| **Solitaire** | Klondike; Draw 1 or 3; "Winnable only" toggle; Undo, Hint, New |
| **Pinball** | A single table drawn as the outline of the phone, with the Dynamic Island as a target; three bumpers, two flippers, three balls |

---

## 3. Gameplay analysis

### Mines: the strongest game

**What I tested.** Openings cascaded in three corners on the first tap. Holding a cell placed a flag and the counter changed to "9 left". Tapping a "1" whose mine was flagged opened its neighbour. Opening the last safe cell auto-flagged the mines, stopped the timer and showed "New best." with an "Again" button.

**Why it works.** No-guess boards remove the worst moment in minesweeper: a coin-flip loss at the end of a 3-minute game. That alone puts it above most free versions.

**Problems:**

- Hold-to-flag is never explained. A new player will tap a suspected mine and lose.
- Nothing shows how long you need to hold before a flag places.
- Switching difficulty mid-game silently counts as a loss (bug B-04).
- The daily board is the best retention hook in the app, but is reached through a small toggle. I did not verify how prominent it is to a new player.

### Blackjack: correct, but flat

**What I tested:**

- The saved round restored correctly.
- The 500 bet was disabled when I held only 300 chips.
- Double: hand went 15 → 17, the "×2" mark appeared, and the payout was +200.
- Betting everything (500) and losing on a 24 left 0 chips, showing "−500", "Refill in 10 min" and Back.

**Why it works.** The flow is quick and unambiguous. It is the cleanest Blackjack layout I have seen on a phone.

**Problems:**

- When the dealer busts the caption only says "Dealer · 22". The word "Bust" appears only on the player's side.
- Going broke has no weight: no pause, no line acknowledging it. It is the same screen with a smaller balance.
- There is no strategy depth beyond the rules: no shoe count shown, no hint, no insurance or surrender. For a minimal game that may be fine, but it means Blackjack carries the least interest of the five.

### Poker: impressive engine, weak storytelling

**What I tested.**

- **Deal:** Di folded first, so action came to me before Ivy, in the correct order.
- **Raise:** opened presets of Min 20, ½ pot 22, Pot 35 and All in 720.
- **All in:** both Ivy (250) and Bo (45) called all in. The board ran out automatically and every hand was shown.
- **The split, worked out by hand:**
  - Bo won the main pot of 160 with two pair.
  - Ivy won the 400 side pot with a pair of 4s and a King kicker against my Jack kicker.
  - My unmatched 470 came back.
  - Every number on screen matched. That is correct side-pot handling, which many hobby poker apps get wrong.
- **Leave:** returned the 470 to the bankroll, and the launcher showed 470.

**Problems:**

- **The showdown never says who won what.** I had to work out from the stack changes that Bo took 160 and Ivy took 400. Only hand names are shown ("Pair", "Two pair", "Pair"). For a player who doesn't already know side-pot rules, the result reads as "chips moved somewhere".
- **Players have no character.** Opponents have names but no visible personality. Nothing on screen helps you learn that Ivy calls light, so there is no reason to read the table.
- **½ pot raise of 22 is just above Min 20.** At small pot sizes the presets collapse into each other. Minor.
- **Coming back between hands shows an empty table.** The previous hand's result is gone.

### Solitaire

**What I tested.** The saved game resumed. New dealt instantly with "Winnable deal" shown. Undo was greyed out at 0 moves. I did not reach a win in this audit.

**Problems:**

- **The timer showed 3:12:55 on a game with 2 moves** (bug B-01). This is the single most visible bug in the app.
- **Abandoning a deal with New counts as "played, not won", silently.** Stats show 2 played and 0 won. That is reasonable, but the player is never told.

### Pinball: the most original, the least proven

**What I tested.** Earlier in the session I reached game over at 4,600 and the launcher showed "Best 4,600". In this audit, a hold on the right side made while the screen was still sliding in was ignored. After launching and pressing Back mid-run, the run was discarded: the stats still show 1 game played.

**Not testable:** whether the flippers feel good, whether aiming is possible, and whether a ball's survival comes from skill or luck. These decide whether Pinball is a game or a toy, and they need a device.

**Problems:**

- **The table is sparse.** Three bumpers, two flippers and the island give the ball nothing to aim at. There are no lanes, targets, multipliers or objective beyond "score".
- **The island collider is larger than the real Dynamic Island** (bug B-03), so the ball can bounce off black space beside it. That breaks the illusion the whole game is built on.

---

## 4. Satisfaction and game feel

- **Strongest moments:**
  - the Mines cascade opening in waves
  - Solitaire cards flying between piles
  - the Blackjack 3D card flip
  - the Poker run-out dealing the board when everyone is all in

  These have real weight.
- **Weakest moment: winning.** A Mines win changes a caption to "New best." in small grey text, and the finishing time is not highlighted. Code includes a full-screen inversion flash. I could not catch it in a screenshot, so on a phone it may land better than I saw. Even so, the moment needs to hold longer.
- **No sound, anywhere.** I confirmed there are no audio files and no audio code. A minimal app can be quiet, but card games and pinball rely heavily on sound for satisfaction: the snap of a card, the click of a flag, the thud of a bumper. Right now haptics carry all of it, and I could not test them.
- **A lost tap breaks the feel.** The first tap after launching or returning to the app did nothing, three times out of three in the simulator. If this happens on a device, the app feels unresponsive on its very first interaction. That is the worst possible moment for a premium app. Unverified on device.

---

## 5. UX and usability

**What works:**

- Every screen has the same skeleton: title top-left, number top-right, actions along the bottom.
- Back is always in the same place.
- Disabled options (500 bet at 300 chips, Undo at 0 moves) are shown greyed rather than hidden, which teaches limits.
- Resuming is seamless.

**Problems:**

1. **No onboarding at all.** Hold-to-flag, chording, "Winnable only", and Pinball's hold-to-launch (shown only as a hint inside the game) are discoverable only by accident.
2. **Silent consequences.** A difficulty switch counts a loss, a New Solitaire deal counts as played, and leaving Pinball throws away the score. None of these gives any warning or message.
3. **The launcher's top third is empty, with no app name.** On a first launch it reads as unfinished, not minimal. Solitaire has no status line, so the gaps between names are uneven.
4. **The launcher says "Daily ready" while today's daily is half played.** It should say it is in progress.
5. **Stats are recorded but never shown.** Rounds, blackjacks, biggest pot, best hand, streaks and best times are all tracked and saved, and there is nowhere to see them.
6. **Accessibility (from code, not tested):** game text uses fixed font sizes, so Dynamic Type has no effect. VoiceOver labels exist in only a handful of places. Reduce Motion is respected in four games but not in Pinball.

---

## 6. Visual and audio

**Visual (strong).**

- Geist on pure black is handsome and consistent.
- Cards are drawn from type, with no images.
- Pinball's table is the outline of the phone itself, which is the best single idea in the app.
- Red is used only for losses, as intended.

**Weaknesses:**

- **Cards are white slabs with few visual differences.** In Poker, folded and losing cards fade to grey, which works. In Solitaire, face-down and face-up cards differ only by outline.
- **The Pinball table is visually thin** compared with the effort that went into the card games.
- **No app icon:** the home screen shows the blank placeholder. This also blocks App Store submission.

**Audio.** None exists. See section 4.

---

## 7. Balancing and progression

- **Chips.** One shared bankroll is a good idea. The 10-minute refill under 10 chips is gentle and not manipulative. But chips have no use beyond betting: nothing to buy, unlock, or reach for. Reaching 10,000 chips means nothing.
- **Mines** has the clearest progression (best times per difficulty, streaks, the daily), but none of it is visible except one launcher line.
- **Poker difficulty.** The computer players called a 720 all in with a 45-chip and a 250-chip stack: Bo had a weak hand and Ivy had Q-K. Calling all in with a short stack is defensible, but I can't judge their skill from one hand. More hands are needed.
- **Pinball** has only a best score. With no targets or multipliers, scoring is roughly "survive longer", so the gap between a good and a bad game is mostly luck. That needs confirming on a device.

---

## 8. Technical bug report

### Confirmed bugs (reproduced in the simulator; root cause confirmed in code where noted)

**B-01 · High · Timers count time spent outside the app (Mines and Solitaire)**

- **Reproduce:**
  1. Start a Solitaire deal and make 2 moves.
  2. Leave the app or the game for a while.
  3. Return.
- **Expected:** the time spent playing.
- **Actual:** **3:12:55** on a 2-move game. In Mines, 0:23 showed after about 8 seconds of play. The saved best time of 69.3 s includes about 15 s in the background.
- **Cause (code):** `elapsed(at:)` returns `now − startedAt` with no pausing.
- **Fix:** store the active time played so far; pause and resume it when the app goes to the background and comes back, and when you leave the game screen.
- **Impact:** best times, the core competitive stat for Mines, are wrong.

**B-02 · Critical for release · No app icon**

- **Reproduce:** install and look at the home screen.
- **Expected:** an icon.
- **Actual:** the blank placeholder grid.
- **Cause:** the project has no asset catalog.
- **Fix:** add an asset catalog with an AppIcon. A single 1024 px image is enough.

**B-03 · Medium · Pinball island collider is larger than the real Dynamic Island**

- **Reproduce:** compare the island outline drawn in Pinball with the real Dynamic Island.
- **Expected:** they match.
- **Actual:** the code assumes 125 × 37 pt at y 11. The island measures about 94 × 36 pt at y 14 on the simulator's home screen. The collider sticks out about 15 pt on each side.
- **Fix:** measure on a real iPhone 18 Pro and use those numbers. Ideally, keep a small table of island sizes per device.
- **Device check needed.**

**B-04 · Medium · Switching Mines difficulty mid-game silently records a loss**

- **Reproduce:**
  1. Win an Easy game (streak 1).
  2. Start another Easy game and open a cell.
  3. Switch to Hard.
- **Expected:** a warning, or the game kept for later.
- **Actual:** the Easy streak drops to 0, and the abandoned game counts as played.
- **Fix:** keep one saved game per difficulty, or ask before discarding a game that's in progress.

**B-05 · Medium · Launcher says "Daily ready" while today's daily is in progress**

- **Reproduce:**
  1. Open the daily and make a few moves.
  2. Go back to the launcher.
- **Expected:** "Daily in progress" or the elapsed time.
- **Actual:** "Daily ready".
- **Cause (code):** the launcher line only checks for a finished result.
- **Fix:** also check the saved daily game slot.

**B-06 · Low · Dealer bust isn't labelled**

- **Actual:** "Dealer · 22", while the player's side says "Bust."
- **Fix:** show "Dealer · Bust".

**B-07 · Low · Poker "biggest pot" stat counts your own returned chips**

- **Reproduce:**
  1. Go all in for more than anyone can call.
  2. Lose.
- **Actual:** your unmatched 470 chips were saved as your biggest pot won.
- **Cause (code):** `recordPoker` uses `hand.won`, which includes uncalled chips returned.
- **Fix:** record only chips won from others.
- **Note:** latent, because stats are not shown yet.

**B-08 · Low · Leaving Pinball mid-run discards the run with no warning**

- **Reproduce:**
  1. Launch a ball.
  2. Press Back.
- **Actual:** the run isn't saved or counted (games played stays 1), and nothing tells the player.
- **Fix:** record the score so far when leaving, or confirm before leaving.

### Needs more testing (seen once, or simulator-only)

- **N-01: First tap ignored** after launching the app or returning to it. Seen 3 times in 3 tries in the simulator. Could be a simulator focus issue; confirm on a device.
- **N-02: Pinball hold during the screen transition ignored.** It may simply need to be blocked until the scene is ready, but the player gets no feedback.
- **N-03: Pinball doesn't pause itself when the app goes to the background.** No pause handling in the Pinball code; SpriteKit may pause by itself. Test on a device by backgrounding with the ball mid-air.
- **N-04: Poker computer players.** One hand is not enough to judge how they play; play 50 or more hands.
- **N-05: Haptics, flipper feel, frame rate, Split, the Solitaire win, the daily share sheet, the refill timer** — all untested.

---

## 9. Feature recommendations (identity-preserving)

Each of these keeps the monochrome, typographic, no-store identity.

1. **A sound palette of about 12 sounds,** recorded or synthesised to match the visual language: clicks, ticks, one card snap, one bumper thud, one chord for a win. Off by default is acceptable; having none is not.
2. **A win moment for every game.** Mines: the time in large type, the inversion flash held for about 400 ms, then the "New best" comparison. Solitaire already has a finish cascade, so make sure it's visible.
3. **One line of teaching per game,** shown in the existing caption style until the player has done the thing once. For example, "Hold a cell to flag it."
4. **A stats page per game.** Long-press a game name in the launcher, or swipe it. The data already exists; show it as a quiet Swiss-style table.
5. **Poker showdown lines** such as "Bo wins 160 · Two pair", with your own net result ("−250") on your row.
6. **A daily for every game.** The infrastructure (seeded deals, a winnable-deal solver) already exists. A seeded "Today's Deal" for Solitaire and "Today's Table" for Pinball would give all of Parlor one shared reason to open it each day.
7. **Pinball depth that stays minimal:** two drop targets, one lane, and a ×2 that lights the island. That gives the player a goal beyond survival.
8. **An app name or wordmark** in the launcher's empty top third. Alternatively, move the list up. Either way, decide on purpose.

### Retention and competitive position

**Comparable apps** fall into three groups:

- **Free card-and-puzzle collections** supported by ads.
- **Single-game premium apps.**
- **Hit the Island**, which made the Dynamic Island a game (researched earlier in this project).

**What competitors do better:**

- Sound.
- Celebrating wins.
- Daily challenges across several games.
- Visible progress (stats, streaks, achievements).
- Clear first-run teaching.

**What Parlor does better:**

- No ads and no store.
- Every deal is fair.
- One coherent visual voice across five games.
- Exact resume.

**What would make it stand out.** Be the collection that respects your time:

- one daily per game
- honest stats
- no store

Pinball would be the signature game once it is deep enough. Don't add more games until the five existing ones feel finished.

---

## 10. Category scores

| Category | Score | Why |
|---|---|---|
| Overall Enjoyment | 62 | Mines and the Poker engine are genuinely good; the rest is pleasant but thin |
| Core Gameplay | 72 | Rules are correct and in places better than competitors (no-guess, winnable deals, side pots) |
| Game Feel & Responsiveness | 60 | Card motion is excellent; no sound, the lost first tap, and haptics unverified |
| Player Satisfaction | 55 | Wins barely land |
| Usability & UX | 60 | Clear, consistent layout; no onboarding and silent consequences |
| UI Design | 80 | Disciplined, consistent, distinctive |
| Visual Presentation | 72 | Strong type and cards; thin Pinball; no icon |
| Audio & Atmosphere | 5 | No audio exists |
| Progression & Balancing | 45 | Stats are recorded but invisible; chips have no purpose |
| Content & Variety | 62 | Five games and a daily; Pinball is one sparse table |
| Replayability | 55 | Mines and the daily carry it; little else to return for |
| Technical Quality | 70 | 156 passing tests and robust saving; the timer bug and island mismatch |
| Originality | 58 | Classic games; the island-as-table idea and the visual system are the original parts |
| Overall Polish | 55 | No icon, no sound, no onboarding |

## 11. Final score

Each category is weighted by how much it shapes whether people enjoy the app and come back. Weights total 100:

| Category | Weight |
|---|---|
| Core Gameplay | 15 |
| Enjoyment | 10 |
| Game Feel | 10 |
| Usability & UX | 10 |
| Satisfaction | 8 |
| Progression | 8 |
| Replayability | 7 |
| UI Design | 6 |
| Visual Presentation | 6 |
| Audio | 5 |
| Content | 5 |
| Technical Quality | 5 |
| Polish | 3 |
| Originality | 2 |

**Final score: 60 / 100, Average.**

Read this as a strong foundation scored against finished games. The engine and visual design belong in the 75–80 range. The score drops because of what's missing around them, and almost all of that is achievable.

---

## 12. Prioritised roadmap

| # | Problem | Solution | Player benefit | Difficulty | Priority |
|---|---|---|---|---|---|
| 1 | No app icon | Asset catalog with an AppIcon | Can ship; looks finished on the home screen | Trivial | **P0** |
| 2 | Timers include time away (B-01) | Count only active play time; pause when backgrounded and when leaving the screen | Best times become meaningful | Low | **P0** |
| 3 | Silent losses (B-04, B-08) | One game per difficulty, or a confirm prompt; record Pinball runs when leaving | Players trust their streaks | Low | **P0** |
| 4 | Lost first tap (N-01) | Confirm on device; fix the launcher's input handling | The first interaction works | Low–Med | **P0** |
| 5 | Island fit (B-03) | Measure on a real iPhone; per-device size table | Pinball's central illusion holds | Low | **P0** |
| 6 | No sound | Small sound palette with a toggle next to Haptics | Biggest single jump in feel | Medium | **P1** |
| 7 | Wins barely land | A defined win moment per game | Satisfaction, and screenshots worth sharing | Low–Med | **P1** |
| 8 | No teaching | One-line first-time hints | New players don't bounce off Mines | Low | **P1** |
| 9 | Poker results unreadable | Showdown lines with winner, amount and hand | Poker becomes understandable | Low | **P1** |
| 10 | Stats invisible | A stats page per game (fix B-07 first) | A reason to improve | Medium | **P1** |
| 11 | Daily line wrong (B-05), no "Dealer · Bust" (B-06) | Small fixes | Accuracy | Trivial | **P1** |
| 12 | One daily game | Dailies for Solitaire and Pinball | Daily habit across the whole app | Medium | **P2** |
| 13 | Pinball is shallow | Targets, a lane, an island multiplier | Skill expression, longer play | Medium–High | **P2** |
| 14 | Chips are pointless | Table stakes that unlock at bankroll milestones (no store) | Something to work toward | Medium | **P2** |
| 15 | Accessibility | Dynamic Type, VoiceOver labels for the Mines grid and cards, Reduce Motion in Pinball | Inclusive; avoids review problems | Medium | **P2** |
| 16 | Computer players have no character | Small visible tendencies (e.g. "Ivy · loose") | Poker becomes a social read | Medium | **P3** |
| 17 | Empty launcher top | A wordmark, or rebalance the list | A deliberate first impression | Trivial | **P3** |

---

## 13. Honest verdict

**1. Is it genuinely fun?** Mines is. Poker is fun once you know the rules, because the engine is honest. Blackjack and Solitaire are pleasant and correct but not special yet. Pinball's fun can't be judged without a device. As a whole package, it is not yet something people would open daily.

**2. Strongest feature.** Fairness you can trust: no-guess Mines, provably winnable Solitaire, correct side pots, exact resume. Most competitors cut corners on all of these.

**3. Biggest weakness.** It is silent and does little to reward the player. No sound, small wins, and stats that are never shown.

**4. Most frustrating part.** Losing progress without being told: a streak reset by a difficulty switch, or a timer that counted time spent in another app.

**5. Most satisfying part.** The Mines cascade, and Solitaire cards flying to the foundations.

**6. What's missing.** Sound, onboarding, a visible record of how you're doing, and a win moment.

**7. What would make players stop.** No reason to return after the novelty wears off. Beyond the Mines daily, nothing changes from day to day.

**8. What would make players recommend it.** "It's the only one without ads, and it's beautiful." That's a real pitch, but only if the first five minutes feel finished: icon, a first hint, sound.

**9. The single biggest improvement.** A sound and win-moment pass across all five games. It costs the least and changes how every session feels.

**10. Can it become genuinely great?** Yes. The hard parts — correct rules, fair deals, solid saves, a coherent look — are done, and done better than usual. What's missing is mostly work, not research. But it is not great yet. Today it is a well-engineered prototype with a premium look, not a premium game.
