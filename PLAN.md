# Parlor: Plan

A very minimal phone app for classic games. Black and white, quiet, premium, and fun to come back to.

---

## 1. Principles

1. **Hide everything until it's needed.** No menus, ads or badges. The launcher is just a list of games.
2. **Premium means restraint, fun means feedback.** Keep the visuals calm. Put the effort into how things feel: snappy input, haptics, sound and small physical details.
3. **Every game gets one signature moment.** One thing that makes someone want another round.
4. **Playing within 2 seconds.** Open the app and the list is already there. Tap a name and the game starts. No splash screen, login or tutorial.
5. **Every action gets a physical response.** Each tap gets a haptic, a small visual reaction and, optionally, a sound.
6. **Respect the phone.** Keep the user's music playing, keep the app small, keep the frame rate steady, and add no tracking.
7. **Same design language everywhere.** One font system, one way of moving, so it feels like one product.

## 2. Platform and tech

**Decided: iPhone only, built natively in Swift.** Portrait only. Supports iOS 18 and later. That can change if we need a newer feature.

| Need | Apple framework |
|---|---|
| Interface, launcher, card games, Mines | **SwiftUI**: native springs, `matchedGeometryEffect` for the name-to-title transition, `Canvas` for the Mines grid |
| Pinball | **SpriteKit**, hosted inside SwiftUI with `SpriteView`. Built-in physics at 120fps. |
| Haptics | **Core Haptics** for custom patterns (cascade ticks, island hit). SwiftUI's `.sensoryFeedback` for simple taps. |
| Sound | **AVAudioSession** set to `.ambient`, so the user's music keeps playing and the silent switch is respected |
| Saving and stats | **SwiftData**, or plain Codable files for game state |
| Leaderboards, achievements, challenges | **GameKit** (Game Center) |
| Daily Mines share image | SwiftUI `ImageRenderer` and `ShareLink` |
| Fonts | Geist and Geist Mono bundled in the app, scaled with `UIFontMetrics` so the iPhone's text-size setting works |

- **Dynamic Island position:** iOS has no API that returns the island's exact frame. We'll keep a small table of island and notch sizes per iPhone model, checked against the top safe-area inset, with the drawn pill as a fallback.
- **No third-party dependencies** unless one becomes truly necessary. This keeps the app small and private.
- **Size target:** under 50 MB to download (Hit the Island is 397 MB). A native app should come in far below that.
- **Testing:** Xcode's simulator for layout. A real iPhone for haptics, 120fps and the Dynamic Island, since the simulator can't reproduce any of them.

## 3. Visual system

The full spec is in **[DESIGN.md](DESIGN.md)**. The short version:

- **Colours:** black and white only, with levels set by white's opacity (100 / 56 / 28 / 14 / 6%). Red appears only on a loss.
- **Wins:** shown by a one-frame flash of the whole screen to white, not by colour.
- **Type:** one family, Geist and Geist Mono, in two weights. Numbers are fixed-width.
- **No decoration:** no shadows, gradients or icons. Depth comes from motion, and richness comes from haptics.
- **Cards:** white, court cards are just letters, suits are solid or outlined.

## 4. Launcher

- **List:** one vertical list of game names at 44pt, left-aligned in thumb reach. There are no thumbnails.
- **Personal best:** each name has one quiet line under it with your best result, for example "Best 1:42" or "2,400 chips".
- **Living Dynamic Island:** on iPhones that have one, the island slowly "breathes" with a faint white halo. It's a small hint that the phone is part of the game.
- **Opening a game:** tap a name and it expands into the game's title bar, with a light haptic.
- **Going back:** swipe down. Everything saves and resumes instantly.
- **Footer:** sound, theme and stats as small text in a corner.

## 5. Games

| Game | Signature moment | Notes |
|---|---|---|
| **Pinball (Island table)** | **The Dynamic Island is the top bumper.** The ball hits the real cutout and it pulses white, with a firm haptic. | This is the flagship and the "show a friend" moment. On notch phones the notch is the bumper. On other phones a drawn pill replaces it. One original table. |
| **Mines** | The cascade: cells open outward with a run of tiny haptic ticks | First tap is always safe. Hold to flag. Easy, Medium, Hard. |
| **Blackjack** | Dealing and flipping cards with real card motion | Hit and Stand are big buttons at the bottom. A run is one shoe (about 15–20 hands) from 1,000 chips; your score is the chips you end with. |
| **Poker** (Texas Hold'em) | The showdown: the winning five cards light up and chips slide over with ticks | A five-player sit-and-go against four computer opponents with different personalities: equal stacks, rising blinds, play until one player has every chip. Your result is your place. |
| **Solitaire** (optional) | A tasteful finishing cascade | Reuses the card engine. |

**About the Dynamic Island:** apps can't draw *inside* the island. The game reads where the cutout is on each phone model and treats it as a solid object. The pulse is a white outline drawn around it. Hit areas are matched per model so the difficulty is the same on Pro and Pro Max. Hit the Island got bad reviews for not doing this.

**Originality:** we use the island as one part of a pinball table and as launcher decoration. We are not making a Pong game aimed at the island.

## 6. Why people come back

- **Personal bests on the launcher:** you see your number every time you open the app.
- **Game Center:** a leaderboard and a few achievements per game, plus challenges you can send to friends.
- **Daily Mines board:** everyone gets the same board each day. Sharing the result creates a black-and-white image of your board, which makes free marketing.
- **Runs that end:** a Blackjack shoe and a Poker tournament each have a clear finish and a result to beat (best shoe, best finish). Chips live inside each run and never carry over, so there's no shared currency, no refill wait and no store.
- **Seasonal touches, kept quiet:** a winter card back in December, or one changed bumper on the pinball table. Never a pile of new features.
- **Short play:** everything works in 30-second visits and resumes exactly where you left off.

## 7. Business model

- **No ads, no tracking, and no virtual currency to buy.** The App Store privacy label should say "Data Not Collected". This is a selling point in itself.
- **One choice, to decide later:**
  - (a) a paid app at about $2.99, or
  - (b) free with 2 games, and one $3.99 purchase that unlocks everything forever.
- Hit the Island sells 7 separate purchases. We sell one or none.

## 8. Quality bar

- Steady 120fps on ProMotion iPhones and 60fps everywhere else. Test pinball on the oldest supported device.
- Hit areas and safe areas matched for each iPhone model, plus phones with a notch and phones with neither.
- The user's music never stops when the app opens.
- **Accessibility:**
  - VoiceOver labels on the launcher and the card games
  - Dynamic Type in menus
  - a reduce-motion setting
  - card suits that are distinguishable without colour (already the case)
- A haptics on/off setting. A sound on/off setting that respects the silent switch.

## 9. Launch and getting noticed

- **Hook:** one 5-second clip of the ball hitting the Dynamic Island in pinball. It's the first App Store preview video and the clip people share.
- **App Store page:** a short subtitle that invites people to play, for example "Classic games, quietly made". Five black-and-white screenshots, one per game, each with a 2–3 word caption.
- **Timing:** where we can, ship with a new iPhone or iOS feature. Hit the Island got free press by being first.
- **Daily Mines sharing** keeps bringing in new players after launch.

## 10. Build phases

1. **Foundation:** design tokens, the launcher, the screen transition, the haptics and sound layer, saving, and the Dynamic Island geometry helper.
2. **Mines:** proves the look and feel end to end. The daily board comes with it.
3. **Card engine and Blackjack**
4. **Poker:** betting logic, opponents, showdown.
5. **Pinball, Island table:** physics and the island bumper.
6. **Game Center, stats, accessibility, themes**
7. **App Store assets, preview video, TestFlight beta**

### Progress

- **2026-12-16: Mines rules done**, in the `Parlor/` Swift package (`ParlorCore` library). 29 tests pass.
  - Board sizes for portrait: Easy 8×10 with 10 mines, Medium 10×14 with 24, Hard 12×18 with 45.
  - The first tap is always a safe zero, so it always cascades. Flags, chording, win, loss and the timer all work. The game saves and resumes through `Codable`.
  - Each move returns its opened cells in **waves**: one animation step and one haptic tick per wave.
  - **No-guess mode:** a built-in solver proves each board can be cleared by logic alone. Hard takes about 56ms per board (debug build, Mac), so the app should generate boards off the main thread.
  - **Daily board:** Medium size, no-guess, identical for everyone on the same date, with a marked start cell. Uses its own random generator so the board can't drift between iOS versions. A test locks the 2026-12-16 layout.
- **2026-12-16: Card engine done**, in `ParlorCore/Cards`. 45 tests pass in total.
  - Cards, suits and ranks. Suits have glyphs (♠ ♣ solid, ♡ ♢ outlined), ranks have labels, and every card has a VoiceOver name like "Queen of hearts".
  - Every physical card has its own `id`, so SwiftUI can animate each card on its own, even identical cards in a multi-deck shoe.
  - A **shoe** of one or more decks: seeded shuffle, draw, and a cut card that tells the game when to reshuffle between rounds. Saving stores the shuffle state, so a resumed game deals the same cards. A test checks that the shuffle is statistically fair.
  - Short codes like `Card("Qh")` let tests set up exact hands with an arranged shoe.
- **2026-12-16: Bankroll and Blackjack rules done**, in `ParlorCore/Shared/Bankroll.swift` and `ParlorCore/Blackjack`. 69 tests pass in total.
  - **Bankroll:** starts at 1,000 chips. Below 10 chips at the end of a round, a refill to 1,000 becomes available after 10 minutes. Only the games can move chips.
  - **Table rules (decided):**
    - 6 decks, reshuffled with about a quarter left
    - dealer stands on soft 17, and peeks for blackjack
    - blackjack pays 3 to 2
    - double on any first two cards, including after a split
    - split up to 4 hands; split aces get one card each and can't be split again
    - no insurance or surrender
    - bets of 10–500 in steps of 10
  - 21 stands automatically. Every action returns an ordered list of events (deal, flip the hole card, settle) for the UI to animate one by one.
  - A simulation of 600,000 rounds with a simple strategy returned 96–97%, a normal house edge for that strategy. Chips always add up.
- **2026-12-16: Poker rules done**, in `ParlorCore/Poker`. 96 tests pass in total.
  - **Game:** no-limit Texas Hold'em, you against 4 opponents (3–5 configurable). Blinds 5/10. Buy-in 200–1,000 from the bankroll, and your stack goes back to it when you leave. Opponents start with 500, and a broke opponent is replaced by a new one so the table stays full.
  - **Rules handled:**
    - heads-up blind order
    - minimum raises
    - a short all-in that doesn't reopen betting
    - running out the board when everyone's all in
    - side pots, with odd chips to the first winner left of the button
    - uncontested pots won without showing cards
  - **Hand ranking:** checked against all 2,598,960 five-card hands. It also picks the winning five cards for the showdown highlight.
  - **Opponents:** 10 named personas in 4 styles: rock (tight-passive), shark (tight-aggressive), maniac (loose-aggressive), caller (loose-passive). They use only what a real player can see. Each decision takes about 0.4ms on the Mac (optimised build).
  - Like Blackjack, every action returns ordered events for the UI. Saving resumes a hand exactly, opponents' choices included.
- **2026-12-16: Stats and saving done**, in `ParlorCore/Stats` and `ParlorCore/Saving`. 118 tests pass in total.
  - **Records:**
    - Mines, per difficulty: played, won, best time, current and best streak.
    - Daily: one attempt per day, a streak that survives until the day is over, and a best streak.
    - Blackjack: rounds, wins, losses, pushes, blackjacks, biggest win.
    - Poker: hands, hands won, biggest pot, best winning hand.
  - Recording the same game twice counts it once. An abandoned Mines game counts as a loss.
  - **Launcher lines**, written in the app's voice:
    - Mines: "Daily ready · Best 1:42", or "Daily 2:05 · 3-day streak"
    - Blackjack: "2,400", or "Refill in 7 min"
    - Poker: "At the table · 640" while you're seated
  - **One save file** holds the chips, stats and every game in progress (Mines, today's daily, Blackjack, Poker), written in a single step. A crash mid-save keeps the previous save. A damaged file is moved aside, never deleted. A file from a newer app version is left untouched. If one game can't be read after an update, only that game is dropped and its chips go back to the bankroll.
  - **What the app must do:** call the matching `record…` method when a game, round or hand ends. Save after each round and when the app goes to the background. Sound, haptics and theme settings live in `@AppStorage`, not the save file.
- **2026-12-16: Daily share text done**, in `ParlorCore/Mines/DailyShare.swift`. 125 tests pass in total.
  - Spoiler-free, because everyone plays the same board: no mine positions and no board picture. A bar of ten black and white squares (■ □, not emoji) shows how much was cleared, followed by your time or "Missed". A streak line is added from 2 days, and an optional link goes last. The date follows the player's language.
  - Example: `Parlor Mines · Dec 16` / `■■■■■■■■■■ 2:05` / `3-day streak`.
  - The image version (a rendered card) comes with the UI, in Xcode.
- **2026-12-16: Solitaire rules done**, in `ParlorCore/Solitaire`. 145 tests pass in total.
  - **Rules:** Klondike. Draw one (the default) or three, with unlimited passes through the stock. Columns build down in alternating colours (solid ♠ ♣ against outlined ♡ ♢). Foundations build up by suit from the ace. Only kings go into empty columns. The card underneath turns up automatically.
  - **Tap to play:** one tap sends a card or run to the best place: its foundation first, then a column with cards, then an empty column.
  - **Undo** up to 200 steps, kept when the game is saved.
  - **Auto-complete** once every card is face up: the finishing cascade, lowest cards first, one event per card.
  - **Hints:** put a card away, uncover a face-down card, play from the waste, then draw. Returns nothing once a full pass of drawing changes nothing. Following the hints alone wins 8.5% of deals with draw one and 1.9% with draw three; a thinking player does much better.
  - No score: time and moves only. Stats record games played, wins, best time and fewest moves. The launcher line is "Best 3:12". Solitaire has its own save slot.
  - Not every Klondike deal can be won; see the solver below.
- **2026-12-16: Faster poker hand ranking.** 146 tests pass in total.
  - Hands are now packed into a few integers and ranked with bit masks, with no memory allocation. Opponents copy the packed known cards for each simulated deal instead of building new card arrays.
  - Optimised build on the Mac: 54 ns per hand (was 521 ns), and 0.04 ms per opponent decision (was 0.37 ms).
  - The old evaluator is kept in the tests as a reference. 300,000 random 5-, 6- and 7-card hands rank identically, so opponents make exactly the same choices as before, just faster.
  - The unoptimised test build got slower (about 32 seconds for the full run). That affects only development, not the app.
- **2026-12-17: "Winnable deals only" for Solitaire**, in `ParlorCore/Solitaire/SolitaireSolver.swift`. 154 tests pass in total.
  - A solver that knows the whole deal searches for a winning line, trying the most useful moves first. It skips repeated positions and moves that can't help. `SolitaireGame.winnable(drawMode:seed:)` deals until one is proved, and marks it `verifiedWinnable`.
  - It only makes legal moves, so "winnable" is never wrong. Every proof in testing (about 450 deals) replayed to a real win through the game's own rules. It may fail to prove some winnable deals; those are just skipped.
  - Optimised build on the Mac, with a search limit of 20,000 positions: it proves 76% of draw-one deals and 68% of draw-three. Proofs usually take about 1–2 ms. A deal it can't prove costs up to about 0.6 s before it moves on. Raising the limit to 60,000 proved only about 3% more and took up to 2.8 s.
  - **For the app:** prepare the next winnable deal in the background while the current game is played, so "New game" is instant.
- **2026-12-17: The iPhone app started**, in `App/Parlor.xcodeproj`. It uses the `Parlor/` package for all game rules.
  - **Foundation:**
    - Design tokens: the ink opacities, type, spacing and springs from DESIGN.md, all in one file.
    - A Core Haptics palette: tick, light, rigid, island, cascade, win, loss.
    - An app model that owns the save file. It saves after each game and whenever the app leaves the foreground.
  - **Launcher:** game names at 44pt, low on the screen, each with its one-line summary. A pressed row slides right. Games not built yet are dimmed and marked "Soon". The footer has a haptics on/off switch.
  - **Mines screen:**
    - Easy, Medium, Hard and Daily.
    - Tap to open, hold to flag. The cascade appears ring by ring with a haptic tick per ring.
    - On a loss, the mine turns red and the hidden mines show. A win flashes the screen inverted.
    - The timer uses fixed-width digits. The daily board has a start marker and a Share button once finished.
    - Normal boards are no-guess too.
    - Board generation runs off the main thread, so the screen never freezes.
  - **Checked in the iPhone 18 Pro simulator.** Two bugs found and fixed:
    - Holding a cell opened it instead of flagging it. One combined gesture now gives holding priority.
    - Opening today's daily board froze the screen for about a second while it was generated. It's now built in the background.
  - **Still to check on a real iPhone:** screen changes appeared up to about a second late in the simulator. That's likely the simulator's touch delivery, but it needs confirming on a device. Haptics can only be felt on a device.
  - **Not done yet:**
    - No sound or app icon yet.
    - No breathing Dynamic Island halo in the launcher yet.
- **2026-12-17: Geist bundled.** Geist and Geist Mono, Regular and Medium, from the official v1.10.0 release (vercel/geist-font, published 2026-12-10). That's four TrueType files, 548 KB in all, in `App/Parlor/Fonts/`, with the SIL Open Font License alongside as `Geist-OFL.txt`. They're registered at launch. Text sizes follow the iPhone's text-size setting, except Mines cell numbers, which are sized to their cells. Checked in the simulator.
- **2026-12-17: Blackjack screen built.** The launcher now opens it, with your chips as its line.
  - **Cards** ([App/Parlor/Cards/CardView.swift](App/Parlor/Cards/CardView.swift), shared with Poker and Solitaire later):
    - white with black ink, the rank and suit in the corner, one large suit in the middle
    - J, Q and K as large letters; ♠ ♣ solid and ♡ ♢ outlined
    - the back is black with a hairline border and one dot
    - cards turn over in 3D and slide in from the top right as if from the shoe
    - in a fanned hand only the top card shows its middle symbol
  - **Table:** no felt. "Dealer · 9" and "You · Soft 18" captions. Results as words ("You win.", "Push.", "Dealer wins."), with "Bust." the only thing in red. A net line (+150, −100, Even), and your chips at top right rolling digit by digit.
  - **Controls:** Hit and Stand large at the left and right edges, with Double and Split between them only when allowed. Bet amounts 10 / 50 / 100 / 250 / 500 as words, plus Deal. When you're out of chips, the refill countdown or a Refill button replaces the bets.
  - **Playback:** each action's steps play in order, with a haptic per card dealt and on the hole card flip. The bet leaves your chips at once; winnings land when the round settles. A winning round flashes the screen inverted. Rounds are recorded in stats and saved.
  - **Checked in the simulator:** deal, hit to bust, stand to a loss, a push, and resuming a finished round. Three issues fixed:
    - the layout jumped when results appeared
    - a sliver of a covered card's middle symbol showed between cards
    - the buttons switched to the bet row before the dealer's cards finished animating
  - **Not yet seen on screen:** a split into several hands, and the "Shuffling" moment at the cut card. The rules for both are covered by the package tests.
- **2026-12-17: Poker screen built.** The launcher line reads "At the table · 720" while you're seated.
  - **Sitting down:** buy in for 200, 500 or 1,000 from the shared chips (amounts you can't afford are dimmed). Leave takes your stack back. Rebuy appears when your stack is empty.
  - **Table:**
    - the four opponents in a row along the top: name, stack, two face-down cards, and their latest action as a word ("Call 50", "Raise 60", "Fold", "All in")
    - a small dot marks the dealer button
    - the pot and board in the middle, your two cards at the bottom
  - **Controls:** Fold, Check or Call with the amount, and Bet or Raise. Bet/Raise opens sizes as words with amounts (Min, ½ pot, Pot, All in), one tap to act. The controls sit in a fixed-height band so the table never shifts.
  - **Playback:** opponents' turns, dealt cards and pot changes are replayed from the rules package's events with pauses (about half a second per opponent), a haptic tick per opponent action, and a light one per card. Once you've folded, the rest plays about 2.5× faster.
  - **Showdown:** the hand names appear ("Two pair", "Pair"), and everything outside the winning five cards dims to 35%. Winning a hand flashes the screen inverted. Each hand is recorded in stats and saved.
  - **Checked in the simulator:**
    - sitting down, the blinds and opponents' actions
    - your call and raise sizes (Min 90 = 50 + the 40 raise; Pot 200 = 50 + 110 + 40)
    - the flop, turn and river; a showdown you won (pot correct, chips 330 + 390 = 720) and one you'd folded out of
    - resuming the seat after relaunching, with the launcher showing chips correctly split between the bankroll and the table
  - **Fixed while testing:** the board shifted when the buttons changed, and folded hands played out slowly.
  - **Not yet seen on screen:** a side pot, a split pot, rebuying, and an opponent being replaced. The rules for all of these are covered by the package tests.
- **2026-12-17: Solitaire screen built.** Four of the five games are now playable; only Pinball is left.
  - **Table:** the four foundations at top left, marked by faint suit symbols, with the waste and stock at top right under the thumb. Seven columns below, with face-down cards as thin stacked edges. Long columns squeeze to fit the screen.
  - **Playing:** tap any card or run to send it to its best place. Cards fly between piles, because each card keeps its identity across piles, and uncovered cards turn over in 3D. An illegal tap shakes the card with a firm haptic. Tap the stock to draw (one card, or a fan of three with Draw 3).
  - **Controls:** Draw 1 / Draw 3, "Winnable only" (on by default; the deal is checked by the solver in the background), Undo, Hint and New. "Finish" replaces New once every card is face up and runs the finishing cascade one card at a time with a tick each. A win flashes the screen inverted.
  - **Status:** fixed-width timer, a move count, and "Winnable deal" when the solver proved it. Games are recorded in stats and saved when dealt and finished.
  - **Checked in the simulator:**
    - a winnable deal
    - moving a card with its flip, and an illegal tap not counting as a move
    - drawing in both modes; an ace going up to its foundation
    - Hint and Undo
  - **Fixed while testing:**
    - "1 moves"
    - a covered card's corner was cut off
    - hints vanished after under a second; they now stay until your next move, with the card lifted slightly
  - **Not yet seen on screen:** the finishing cascade and the win, which would need a whole game played through. The rules behind them are covered by the package tests.
- **2026-12-17: Pinball built. All five games are now playable.** 156 package tests pass.
  - **The table** (SpriteKit, full screen with the status bar hidden):
    - white hairline walls with rounded top corners, a launch lane on the right
    - two guides down to filled white flippers, three round bumpers that flash white when hit
    - the **Dynamic Island as the top bumper**: a hairline ring just outside it pulses outward on every hit, with the heavy-tap-plus-echo haptic
  - **Controls:** the left half of the screen works the left flipper and the right half the right one, multi-touch. While the ball waits in the lane, holding the right half pulls the plunger (it visibly shortens) and letting go launches; a longer hold launches harder.
  - **Rules:** three balls. Bumpers score 100. The island scores 1,000 for a real shot from below and 100 for the glancing hit a launch makes on its way round. Floating "+100" labels in Geist Mono. A one-way gate turns a falling ball back out of the top of the lane. A stuck ball gets a nudge after 2.5 seconds, and ball speed is capped so it can't pass through walls.
  - **Island position:** `DeviceCutout` works it out from the top safe-area inset: Dynamic Island (about 125 × 37 points, 11 from the top), notch (about 162 × 32), or a drawn pill on phones without either. These sizes need checking on real iPhone models.
  - **Stats:** a best score and games played, shown in the launcher as "Best 4,600". The stats loader now accepts older saves that lack newer records. This was proven in the simulator: a save from before Pinball loaded with all chips and stats intact.
  - **Checked in the simulator:** launching, the island and bumper hits with points, a drain moving to the next ball, three balls to game over, the score saved and shown in the launcher.
  - **Fixed while testing:**
    - a ball kicked off the island could fall back into the lane
    - the launch hint overlapped a bumper, then the flippers
    - every launch scored the island's full 1,000
  - **Needs a real iPhone:** flipper feel (the simulator can't time a flip; resting angles and joint limits are correct), the island ring's exact fit around the real island, haptics, and physics tuning (gravity, kick speeds). A game in progress isn't saved; leaving ends it.
- **2026-12-16: Blackjack and Poker redesigned as finite runs** (audit change 3). The shared bankroll and the 10-minute refill are gone.
  - **Blackjack:** each run is one 2-deck shoe from 1,000 chips, ending at the cut card (16 cards from the end) or when you can't cover the 10-chip minimum. Across 300 simulated shoes a run lasted 15–18 hands (mean 16.5). Under the title: "Hand 7 · about 9 more", the run's net, and a hairline that shortens as the shoe runs down. The dealer's bust is now labelled. The result screen shows the final chips, the net on 1,000, hands, best shoe and the average.
  - **Poker:** a five-player sit-and-go, 1,000 chips each. Blinds start at 10/20 and rise every 6 hands (15/30, 25/50, 50/100 and on to 1,000/2,000). Players with no chips are out and placed in order; two out on one hand are placed by the chips they started it with. Under the title: the blinds, players left and who leads. After each hand, a line per winner ("Bo · Two pair · 160") and your own net on your row. A chip bet nobody matched is now returned rather than counted as winnings, in every case. The result screen shows your place, chips (and peak), hands, best finish and wins. A player who only folds is blinded out in 28–39 hands.
  - **Shared result screen** (`Cards/RunSummary.swift`): one large Geist Mono number, one line under it, then a hairline table. The table fades out before the result fades in.
  - **Stats:** best shoe, shoes played and average; tournaments, wins, best and average place. Records saved before this change still load.
  - **Save file version 2:** the bankroll is removed. A version 1 file loads with all stats; its old Blackjack and Poker games are dropped because their format changed.
  - **Launcher lines:** "Hand 7 · 1,240" during a run or "Best shoe 920"; "Hand 12 · 3 left" during a tournament, "Won 1 of 2", or "Best 2nd".
  - **Checked in the simulator:** a win, a loss, a double and a push; going broke ends a run; a full shoe ends after 19 hands; quitting mid-run and resuming; Again; a tournament won; a tournament lost; two players out on one hand; the blinds rising; uncontested and showdown result lines; a version 1 save migrating.
  - **Not seen on screen:** a split in the new screen, and a long tournament played to the end with real decisions. The rules for both are covered by package tests. 169 tests pass.
- **2026-12-17: One ending for all five games.** Mines, Solitaire and Pinball now end on the same result screen as Blackjack and Poker.
  - **Shared:** `ResultScreen`, `RunSummary` and `AgainButton` in `Cards/RunSummary.swift`; the pause and fade timings in `Motion`; best-comparison logic in `ParlorCore/Stats/PersonalBest.swift`.
  - **Headlines:** Mines win: the time. Mines loss: how much of the board was cleared. Solitaire: the time. Pinball: the score. Daily Mines shows Share in place of Again.
  - **Choreography:** the last moment holds for 1.6 s, the game fades out fully, then the result fades in.
  - **Checked in the simulator:** best and non-best results, a Daily loss and its share sheet, Back, Again, resuming, no double-counting after relaunch, and live endings of all five games (frame-by-frame recordings).
  - **Not checked:** Reduce Motion, a Daily win, haptics. 180 tests pass.
- **2026-12-17: Pinball redesign: top spawning, new look.**
  - **No launcher.** The lane, plunger, one-way gate and hold-to-launch are gone. Each ball slides out from under the island over 0.45 s with a slight random drift, so it lands on the shoulder of an upper bumper, then physics takes over. Entrances are scene actions, so they pause with the app.
  - **Layout:** symmetric about the island. One faint boundary line, bumpers in an equilateral triangle.
  - **Look:** solid white on black. Flippers and side pills measured from the design reference (107 pt flippers resting at 20°), with collision shapes matching the drawing; a short ball trail. HUD: Back top left, balls as three dots top right, score bottom right.
  - **Scoring:** only the island scores (1,000 from below, 100 glancing). Bumpers and the side pills bounce the ball but award nothing; a typical hop off a side pill is about 40 pt.
  - **Unchanged:** gravity, bumper and island kicks. The flippers are longer and swing a little slower.
  - **Checked in the simulator** with a temporary probe on the final code: 124 spawns (all hit a bumper first), 8 full games, no duplicate balls, escapes or stuck balls. Not yet run on a real iPhone.
- **2026-12-17: Five bugs from the audit fixed.**
  - Mines and Solitaire clocks pause while the player is away from the game or the app.
  - Mines keeps a game in progress per difficulty, so switching is no longer a loss.
  - Solitaire keeps separate records for Draw 1 and Draw 3. Older records count as Draw 1.
  - The home screen says "Daily in progress" once today's board is started.
  - The Pinball island hitbox uses the measured size for iPhone 18 Pro (94.7 x 36.7 pt). Other models still use 125 x 37 until measured; see `DeviceCutout.measuredIslands`.
- **Sound (17 Dec 2026):** 22 short sounds, synthesised by `tools/make_sounds.py` and played by `Design/Sounds.swift` beside the existing haptics. Ambient audio session (silent switch mutes it, music keeps playing), "Sound on/off" on the launcher. Losing a hand is silent. Run the script to change a sound; open `tools/listen.html` to hear them.
- **App icon (17 Dec 2026):** the white dot on black from DESIGN.md, with dark and tinted versions. Drawn by `tools/make_icon.py`. No Paper alternate yet, since the app has no Paper theme.
- **Pinball resumes (17 Dec 2026):** leaving a game (Back, switching apps, force quit) saves score, ball number and the ball's position and speed. It comes back frozen with "Tap to resume".
- **The app that lets you finish (17 Dec 2026):** Pinball teaches itself on a first game (with ball save), cards never merge, New and All in ask first, the daily Mines board is a Today section on the home screen with sharing and no streaks, and each home screen line says Continue or how long the game takes. Deals are always solver-verified.
- **Toolchain:** Xcode 27.3 is installed. `swift test` in `Parlor/` runs all 224 tests. The command line still points at the old tools, so run `sudo xcode-select -s /Applications/Xcode.app` once, or set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. The old workaround script is removed.

## 11. Open decisions

- ~~iPhone only or iPhone and Android?~~ **Decided: iPhone only, SwiftUI with SpriteKit.**
- ~~Font?~~ **Decided: Geist and Geist Mono.**
- Paid app, or free with one unlock?
- Is green allowed for wins, or wins in white only?
- Solitaire in version 1, or later?

---

*Lessons from Hit the Island (Funn Media), researched 2026-12-16: hardware novelty as the hook, playing within seconds, the island as a reacting object, and high scores with Game Center. Its weak points are what we avoid: ads and tracking, too many purchases, a 397 MB download, interrupted music, and hit areas that differ by phone model.*
