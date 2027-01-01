# Flappy Cards: Initial Design

Status: draft for review. Companion to [RULES.md](RULES.md).

## Concept

Flappy Cards is a card game homage to Flappy Bird, and the joke is the point. Flappy Bird is a famously frantic one-tap arcade game, about the least card-game-like thing there is. We turn it into a card game anyway and keep it just as frantic: a bird, a run of pipes, the ground waiting below, and a clock that never stops. The comparison should be obvious in the first second of play.

Familiar tropes we keep on purpose:

- A small bird flapping through gaps between pairs of pipes.
- Pipes at varying heights, with the course scrolling sideways.
- The ground below, and the instant crash when you miss.
- The one-more-try loop: short runs, a quick restart, a score to beat.
- Fast, punchy feedback on every flap.

## Pillars

1. **Fast.** A turn should take a few seconds. Every interaction is one drag or one tap.
2. **Readable at a glance.** The scene shows the distance as a height difference, and the cards show the math. You should be able to see a play before you do the arithmetic.
3. **Proud homage, our own assets.** Lean into the Flappy Bird comparison in the tone, the tropes, and the marketing. Draw our own bird, pipes, backgrounds, and sounds rather than reusing the original sprites or audio.

## Platform and tech

- iPhone first, portrait. iPad later with the same layout scaled.
- iOS 17+, Swift, SwiftUI for menus and the card table, SpriteKit for the flight scene.
- **Rules engine as a pure Swift package** (`FlappyCardsCore`) with no UI dependencies: deck, hand, play validation, turn state machine, scoring. It is unit tested and is reused by the simulator.
- **Simulator**: a Swift command line target that plays thousands of games with bot players to tune deck makeup and timer values.

## Screen layout

```
+---------------------------+
|  score       pipes left   |
|                           |
|     flight scene          |  ~46% of the screen
|   (bird, pipes, ground,   |  pipe cards are dealt
|    [5]       [10])        |  onto the pipes
+=========timer bar=========+  on the seam
| hint      pass draw disc. |  piles row
|        play area          |  drop cards here
|                           |
|   hand (fanned, 7+ cards) |
+---------------------------+
```

## Flight scene

- **The pipe card value is the gap height.** Pipe values 1 to 10 map to 10 height bands. The bird sits at the height of the track card, and the next gap is at the height of the face-up pipe deck card. The vertical gap between them is the flap distance, so the scene shows the problem directly.
- **Pipe cards are dealt onto the pipes.** Each pipe carries its own big card right beside its gap, dealt on with a flick as the pipe scrolls in. There is no separate pipe pile on the table and no "need" number: the player reads the two cards on the pipes and works out the jump. This keeps their eyes on the bird.
- **The drift is the timer.** When a turn starts, the bird drifts slowly right toward the next pipe, timed to smack into it exactly when the timer runs out. The timer bar on the seam between the sky and the felt mirrors this for precision.
- **The bird follows the cards.** While the player builds a play, the bird flies to the height the play area makes: counted from the current gap, positive up and negative down. Lay a 10 and it climbs; stack a 9 on it and it drops back; it pins at the top or the ground rather than going off screen.
- **Success:** the bird flaps up or dives down to the gap, passes through, and the course scrolls to the next pipe set.
- **Failure:** the bird hits the pipe or the ground, with a short crash animation and screen shake, then the game over card.
- **Turbo:** when the meter fills, the bird grows a little, trails sparks, and dashes through the next 3 pipes at a steady speed, with "TURBO!" and the points on the ground strip.
- **Zero distance:** the bird glides level through the gap.
- **Character:** our own bird, drawn fresh, that reads instantly as a nod to the original. One option is a bird folded from a playing card, with pipes styled as tall card stacks or as classic pipes with card suits on them. To be settled in the art issue.

## Card interactions

- **Play a card:** drag it from the hand into the play area.
- **Sum:** drop a second card in the play area away from the first. The cards sit apart with a visible `+` between them.
- **Three cards:** up to three cards per play. Three apart add; a third card dropped on a stack of two is subtracted too (first placed is the base); a stack of two plus a card apart adds the stack's size to the card.
- **Difference:** drop the second card onto the first. It lands in front, offset so both values show, with a `-` badge. The value is the bigger card minus the smaller one, since only the size of the jump matters. Tap a card in the play area to send it back to the hand.
- **Auto resolve:** as soon as the cards in the play area equal the distance, the play resolves. No confirm button.
- **Wrong play:** if three cards are down and don't match, they shake and stay in place, and the player can drag one back. With one or two cards down nothing happens, since a third card may finish the play. Only time is lost.
- **Pipes left:** a big badge in the top right. From 3 pipes left it turns yellow, pulses, and shakes as each pipe is cleared.
- **Three-card play:** "+5s" pops off the timer bar, and the Turbo meter appears just under the clock, left of the piles, with its new charge (not over the sky, where it would hide pipe cards). It shrinks with the clock and disappears when empty.
- **Missed play:** if the timer runs out while the hand held a legal play, the simplest one pops up out of the hand, highlighted, before the results card.
- **Draw:** tap the flap deck. One card per tap.
- **Pass:** on a zero distance, a Pass button appears next to the play area.
- **Wild:** a wild card dropped in the play area on its own clears the pipe.
- No readout of the target or of the play's value: the math is the player's job.

## Game flow

```
Title -> Level select (locked levels shown) -> Deal -> [Turn loop] -> Win / Lose -> Results (score, achievements) -> Title
```

Turn loop states in the rules engine: `revealing -> awaitingPlay -> (drawing)* -> resolving -> revealing`, ending in `won(reason)` or `lost(reason)`.

## Rules engine sketch

```swift
struct Card { let value: Int }          // flap or pipe

enum Play {
    case single(Card)                    // +a
    case sum(Card, Card)                 // a + b
    case difference(rear: Card, front: Card)  // rear - front
    case pass                            // only when distance == 0
}

struct GameConfig {
    var pipeMax = 10, pipeCopies = 2
    var flapMax = 15, flapCopies = 4
    var handSize = 7
    var maxHandSize: Int? = 10           // nil means no limit
    var timer: TimerConfig               // start, step, floor
}
```

Key functions: `distance()`, `isLegal(_ play:)`, `legalPlays(in hand:)` (used by hints, the bot, and the lose check), `draw()`, `apply(_ play:)`.

## Monte Carlo tuning

The simulator runs bot players over many shuffled games and reports, per configuration:

- How often the opening hand has no legal play for the first pipe.
- Average and worst case draws per pipe.
- How often the hand-empty win happens vs. the course-clear win.
- Average game length in turns, and hand size over time.
- How often the "nothing left to draw" loss is possible at all.

Bots: a **greedy** bot (plays the two-card play that sheds the most cards, else a single, else draws) and a **slow** bot (adds a modeled think time per card to estimate timer losses).

Parameters to sweep: pipe copies per value, flap copies per value, flap value range (M), hand size, and whether to weight the flap deck toward small values.

Run it with `swift run -c release FlappySim [games]`. It prints a table comparing rule sets (see the v1 results in [RULES.md](RULES.md#tuning-notes-v1)).

## Open items and tuning

| Item | Current value | How we decide |
|---|---|---|
| Copies per value, pipe and flap decks | 2 and 4 | Monte Carlo |
| Flap value range | 1 to 15 | Monte Carlo. Distances only reach plus or minus 9, so values over 10 are only useful in differences. |
| Direction of the jump | Doesn't matter (size only) since v1 | Playtest 1 showed players only subtracted, because sums can't go negative and big dives were hard. Decided 2026-12-18. |
| Wild cards in the flap deck | 4 | Monte Carlo, then playtest |
| Timer start, step, floor per difficulty | See RULES.md | Slow bot sim, then playtest |
| Score values and achievement list | See RULES.md | Playtest |
| "Nothing left to draw" loss | Only when deck and discard are both empty | Sim will show if it can ever happen. May need a reshuffle cap. |
| Auto resolve vs. confirm button | Auto resolve | Playtest |
| Course length (pipe deck size) | 20 cards | Target a 1 to 2 minute game |
| App Store name | "Flappy Cards" | Check before submission: Apple has rejected "Flappy" names in the past, and the Flappy Bird trademark has changed hands. |
