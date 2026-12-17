# Parlor: Design Language

> Less, but better. The game is the interface.

The look borrows from Braun industrial design, Swiss typography and Teenage Engineering: objects made of very few parts, each placed exactly. Premium here doesn't come from decoration. It comes from **precision, restraint and feedback you can feel.**

---

## 1. The five rules

1. **Remove until it breaks, then add one thing back.** Every element has to justify being there.
2. **Words, not icons.** "Hit", "Stand", "Back". Type is the interface. The only shapes allowed are basic ones: dot, line, square, circle.
3. **One idea per screen.** One focal point, everything else quiet.
4. **Depth comes from motion, not shadows.** No shadows, gradients, blur, glow or textures. Things feel physical because of how they move and respond.
5. **Haptics are the colour.** In a black-and-white app, the richness you'd normally get from colour comes from what you feel in your hand.

## 2. Colour

Only black and white. Levels of importance come from **opacity**, not from separate greys, so every level is a step of one white.

| Token | Value | Use |
|---|---|---|
| `ink` | `#FFFFFF` 100% | Main text, the ball, active elements |
| `ink-2` | white 56% | Secondary text, personal-best lines |
| `ink-3` | white 28% | Hints, unused states |
| `line` | white 14% | Hairline lines, outlines, the grid |
| `fill` | white 6% | Covered cells, pressed states |
| `ground` | `#000000` | Everything else |
| `signal` | `#FF3B30` | **Loss only.** The mine you hit, a bust. Covers under 1% of the screen and lasts less than a second. |

- **Paper theme:** swap the two, black ink on `#FAFAF7` (warm off-white, never pure white).
- **Wins aren't coloured.** A win is a **one-frame inversion**: the whole screen flashes to white and fades back in 240ms, timed with the success haptic. That's the only celebration the app has.

## 3. Typography

**One family, two weights.** Geist (free, open licence) for interface and titles, and Geist Mono for every number.
*(This replaces the serif from the earlier plan. A single grotesk family is stricter and more modern.)*

| Role | Size / line height | Weight | Notes |
|---|---|---|---|
| Display (launcher names) | 44 / 48 | Regular | Tracking −2% |
| Title (game header) | 22 / 28 | Medium | |
| Body / buttons | 17 / 22 | Regular | |
| Caption | 13 / 16 | Regular | `ink-2` |
| Score (mono) | 64 / 64 | Regular | Even-width digits, tracking −4% |
| Small numbers (mono) | 15 / 20 | Regular | |

- **Sentence case.** Never all caps, except card ranks (A, K, Q, J).
- **Numbers never jitter.** Digits are fixed width, so scores and timers stay still as they change. Changing numbers roll digit by digit with a spring.
- **Text sits on a 4pt grid,** measured from the baseline, not from the top of the text box.

## 4. Space and layout

- **8pt grid.** Screen margins are 24pt and space between sections is 48pt.
- **Three zones on every game screen:**
  - **top:** title on the left, score on the right, one line
  - **middle:** the game, centred, with generous margins
  - **bottom:** controls, all within thumb reach
- **Lines:** hairlines are 1 physical pixel (0.33pt on 3× screens) in `line`. Never thicker except active outlines, which are 1pt in `ink`.
- **Corners:** either sharp, or **concentric** with the phone's own screen corners. A card inside the screen uses the screen's corner radius minus its distance from the edge. Cards use 6pt radius. Buttons have no shape at all; they're just text.
- **Leave space empty.** If a screen looks finished at 60% full, stop.

## 5. Motion

Everything moves **like a physical object with weight**. Nothing appears out of nowhere.

| Use | SwiftUI animation | Feel |
|---|---|---|
| Interface (transitions, sheets) | `.spring(duration: 0.22, bounce: 0)` | Quick, no bounce |
| Cards (deal, flip) | `.spring(duration: 0.32, bounce: 0.12)` | Small settle at the end |
| Numbers rolling | `.spring(duration: 0.16, bounce: 0)` with `.contentTransition(.numericText())` | Digits roll in place |
| Pressed state | Scale to 0.97 with `.spring(duration: 0.08, bounce: 0)`, release with the interface spring | |

These values are starting points to tune on a real device.

- **Spatial continuity:** things leave the way they came in. The launcher name *becomes* the game title. Cards come from the deck's position.
- **Staggering:** 24ms between items in a group (dealing, a cascade). Never more than 8 items staggered.
- **Reduce Motion setting** (read from `accessibilityReduceMotion`): springs become 150ms crossfades and the win flash becomes a slow 400ms fade.

## 6. Haptics

Made with Core Haptics. Each haptic is matched to its visual frame, within 8ms.

| Event | Haptic |
|---|---|
| Moving through the launcher list | `selection` tick |
| Opening a cell, dealing a card | light, sharpness 0.6 |
| Flipper, bumper | rigid, intensity 0.8 |
| **Ball hits the Dynamic Island** | heavy plus a tiny follow-up tick 40ms later |
| Mines cascade, counting chips | a run of light ticks, 24ms apart, fading out |
| Win | soft rise of three pulses over 300ms, timed with the inversion |
| Loss | one heavy thud, then nothing |

**Never** vibrate continuously or use haptics for decoration. If an event doesn't matter, it gets no haptic.

## 7. Sound

- Optional and quiet. The app follows the phone's silent switch and **mixes with the user's music**.
- One family of recorded real objects: paper (cards), ceramic (chips), wood (Mines cells), steel (pinball). No synthetic beeps.
- Each sound is under 120ms, with slight random pitch variation (±3%) so repeats don't sound mechanical.

## 8. Game surfaces

**Cards:** white rectangles with black ink, 6pt radius, no border.
- Rank top-left in Geist Medium, with one large suit symbol in the centre.
- **Court cards are just letters:** J, Q, K at display size. No illustrations.
- Suits: ♠ ♣ solid, ♥ ♦ outlined.
- **Card back:** black with a hairline border and a single centred dot.

**Mines:**
- **Grid:** hairline squares. Covered cells are `fill`, opened cells are `ground`.
- **Numbers:** Geist Mono. 1–2 in `ink-2`, 3+ in `ink`, 5+ in Medium.
- **Flag:** a small solid white square. **Mine:** a dot, which turns red when you lose.

**Blackjack and Poker:**
- No felt and no table edge. Play areas are marked only by placement and one caption each ("Dealer", "You").
- **Chips are numbers.** Stacks and bets are mono figures that roll when they change. There are no chip graphics.

**Pinball:**
- White hairline walls, a solid white ball, filled white flippers.
- **The Dynamic Island is the top bumper.** On a hit, a 1pt white outline pulses out from it and fades over 200ms.

## 9. Voice

- Short and calm. No exclamation marks, ever.
- A win: **"You win."** A loss: **"Bust."** A new record: **"New best."**
- Buttons are one word: Hit, Stand, Deal, Fold, Call, Raise, Again.
- Numbers do most of the talking.

## 10. App icon

- A black square with one white dot slightly above centre. That's the ball, sitting where the island would be.
- Includes the dark, tinted and Paper variants that iOS supports.

## 11. Never

- Gradients, shadows, blur, glow, textures, glossy finishes
- Confetti, fireworks, coins, stars, mascots, "AWESOME!!"
- Icons where a word works
- Colour for decoration
- Loading screens, spinners, splash screens
- Badges, red dots, notifications asking you to come back
- Ads, pop-ups asking for ratings or purchases
- More than one font family

## 12. The premium test

Every screen must pass these before it ships:
- [ ] Squint at it: is there exactly one focal point?
- [ ] Can anything be removed without losing meaning?
- [ ] Is every number fixed-width and still when it changes?
- [ ] Does every tap get a matched haptic within one frame?
- [ ] Does motion leave the way it came in?
- [ ] Does it still work with Reduce Motion and with the sound off?
- [ ] Is it a steady 120fps on ProMotion iPhones?
