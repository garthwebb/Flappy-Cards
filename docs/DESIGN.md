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
|  score        timer bar   |
|                           |
|     flight scene          |  ~55% of the screen
|   (bird, pipes, ground)   |
|                           |
+---------------------------+
| pipe deck | track | flap  |  piles row
|   [10]    |  [5]  | deck  |
|        play area          |  drop cards here
|                           |
|   hand (fanned, 7+ cards) |
+---------------------------+
```

## Flight scene

- **The pipe card value is the gap height.** Pipe values 1 to 10 map to 10 height bands. The bird sits at the height of the track card, and the next gap is at the height of the face-up pipe deck card. The vertical gap between them is the flap distance, so the scene shows the problem directly.
- **The fall is the timer.** When a turn starts, the bird begins a slow glide downward. Its fall is timed to hit the ground (or the lower pipe) exactly when the timer runs out. The timer bar at the top mirrors this for precision.
- **Success:** the bird flaps up or dives down to the gap, passes through, and the course scrolls to the next pipe set.
- **Failure:** the bird hits the pipe or the ground, with a short crash animation and screen shake, then the game over card.
- **Zero distance:** the bird glides level through the gap.
- **Character:** our own bird, drawn fresh, that reads instantly as a nod to the original. One option is a bird folded from a playing card, with pipes styled as tall card stacks or as classic pipes with card suits on them. To be settled in the art issue.

## Card interactions

- **Play a card:** drag it from the hand into the play area.
- **Sum:** drop a second card in the play area away from the first. The cards sit apart with a visible `+` between them.
- **Difference:** drop the second card onto the first. It lands in front, offset so both values show, with a `-` badge. The card underneath is the rear and the dropped card is the front, so the value is rear - front. Tap the pair to swap which card is in front.
- **Auto resolve:** as soon as the cards in the play area equal the distance, the play resolves. No confirm button.
- **Wrong play:** if two cards are down and don't match, they shake and stay in place, and the player can drag one back or swap. Only time is lost.
- **Draw:** tap the flap deck. One card per tap.
- **Pass:** on a zero distance, a Pass button appears next to the play area.
- A live readout above the play area shows the current value against the target, for example `3 - 8 = -5 / -5`.

## Game flow

```
Title -> Difficulty select -> Deal -> [Turn loop] -> Win / Lose -> Results (score, achievements) -> Title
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

## Open items and tuning

| Item | Current value | How we decide |
|---|---|---|
| Copies per value, pipe and flap decks | 2 and 4 | Monte Carlo |
| Flap value range | 1 to 15 | Monte Carlo. Distances only reach plus or minus 9, so values over 10 are only useful in differences. |
| Single card only positive | Yes | Playtest. Garth is open to allowing negative singles if the imbalance feels odd. |
| Timer start, step, floor per difficulty | See RULES.md | Slow bot sim, then playtest |
| Score values and achievement list | See RULES.md | Playtest |
| "Nothing left to draw" loss | Only when deck and discard are both empty | Sim will show if it can ever happen. May need a reshuffle cap. |
| Auto resolve vs. confirm button | Auto resolve | Playtest |
| Course length (pipe deck size) | 20 cards | Target a 1 to 2 minute game |
| App Store name | "Flappy Cards" | Check before submission: Apple has rejected "Flappy" names in the past, and the Flappy Bird trademark has changed hands. |
