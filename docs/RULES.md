# Flappy Cards: Rules (v1)

Status: v1, after the first playtest (2026-12-18). Changes from v0: only the size of the jump matters, not its direction; wild cards; up to three cards per play; emptying your hand scores a bonus and deals a fresh hand instead of ending the game; longer turn timers. Numbers marked **[tune]** are starting values that will be set by simulation and playtesting (see [DESIGN.md](DESIGN.md#open-items-and-tuning)).

## Goal

It's Flappy Bird, but with cards. Guide your bird through every pipe in the course. Each pipe sits higher or lower than the last, and you flap the bird there by playing flap cards whose math equals the size of the jump. Play fast: every turn is timed.

## Components

| Deck | Values | Copies per value | Notes |
|---|---|---|---|
| Pipe deck | 1 to N (N = 10) | **[tune]** start at 2 (20 cards) | Sets the course. One card per pipe. |
| Flap deck | 1 to M (M = 15) | **[tune]** start at 4 (60 cards) | Your hand is drawn from here. |
| Wild cards | none | **[tune]** 4, shuffled into the flap deck | Clears any pipe when played alone. |

Piles on the table:

- **Pipe deck**: face down, except its top card, which is turned face up.
- **Pipe track**: the face-up pile next to the pipe deck. Its top card is where the bird is now.
- **Flap deck**: face down draw pile.
- **Discard**: played flap cards.
- **Hand**: your flap cards, visible only to you.

## Setup

1. Shuffle both decks.
2. Deal 7 flap cards to the player.
3. Flip the top pipe card and place it face up beside the pipe deck. This starts the pipe track.
4. Turn the next pipe card face up on top of the pipe deck.

## The flap distance

The **flap distance** is the face-up card on the pipe deck minus the top card of the pipe track:

```
distance = (pipe deck top) - (pipe track top)
```

Example: track shows 5, deck shows 10, so the bird must flap up 5. Track shows 10, deck shows 5, so the bird must dive down 5.

**Only the size of the jump matters** (since v1). The bird can see which way the next gap is, so you only need to make 5 in both examples. In v0 the sign mattered, which meant sums could never make a dive and players ended up subtracting all the time.

The table shows no target number: read the two pipe cards (each is dealt onto its pipe in the flight scene) and work out the jump yourself.

## Your turn

When a new distance is revealed, the turn timer starts. Make a play whose value equals the size of the distance exactly.

### Legal plays

| Play | How it is laid out | Value |
|---|---|---|
| One card | A single card in the play area | the card |
| Sum of two | Two cards spread apart, not touching | a + b |
| Difference of two | Two cards overlapped, one on top of the other | bigger - smaller |
| Sum of three | Three cards spread apart | a + b + c |
| Stack of three | Three cards stacked | first placed - second - third (size only) |
| Stack plus one | A stack of two, and a card apart | (bigger - smaller) + the card apart |
| Wild | A wild card on its own | clears any pipe |

To make a jump of 5 (up or down) you could play a 5; a 2 and a 3 apart; an 8 and a 3 overlapped in either order; 1, 1 and 3 apart; 10 with 3 then 2 stacked on it; or 9 over 6 plus a 2 apart.

In a stack of three, the first card placed is the base and the next two are subtracted from it, so order matters: 10 - 4 - 5 = 1, but 4 - 10 - 5 = -11 (a jump of 11).

A wild card can't be combined with another card.

At most three cards may be played per turn.

### Zero distance

If both pipe cards match, the distance is 0. You may either:

- **Pass**: play nothing, and the bird glides straight through; or
- **Shed**: play a pair of equal cards overlapped (for example 4 - 4) to get rid of two cards.

### Drawing

If you can't make the distance, draw from the flap deck, one card at a time, until you can. You may draw at any time, even if you already hold a legal play. **The timer keeps running while you draw.**

When the flap deck is empty, shuffle the discard pile to form a new flap deck.

### Hand limit

You can hold at most **[tune]** 10 cards (`GameConfig.maxHandSize`). When your hand reaches the limit:

- **No play available:** the screen says "Max cards", your whole hand explodes up off the screen into the discard pile, and you are dealt a new starting hand of 7. The same turn goes on. The clock stops during the animation, then carries on from where it was. The new cards don't count as draws (for level 2's draw limit).
- **A play is available** (including a wild, or a pass on a zero distance): the screen says "Max cards - play exists!" and you can't draw again until you play.

### Clearing a pipe

When your play matches the distance:

1. The bird flaps through the gap.
2. Played cards go to the discard pile. You take no penalty cards.
3. The face-up pipe card moves onto the pipe track, becoming the bird's new position.
4. The next pipe card is turned face up, revealing the new distance, and the timer restarts.

## End of the game

**You win when** the pipe deck runs out (you cleared the last pipe), or, on levels 1 and 2, when you empty your hand (see Levels).

**Clean Hands:** when you play the last card in your hand and that doesn't win, you score the Clean Hands bonus and are dealt a fresh hand of 7, and the flight goes on.

## Levels

Levels replace the easy/normal/hard picker. Each level unlocks the next when you meet its goal.

| Level | Cards per play | Emptying your hand | Goal (unlocks the next level) | Timer |
|---|---|---|---|---|
| 1. Two Cards | up to 2 | wins | Win either way | Easy pace |
| 2. Three Cards | up to 3 | wins if you've drawn **[tune]** 8 or fewer cards this game; otherwise bonus and a new hand | Win by emptying your hand | Normal pace |
| 3. Full Flight | up to 3 | bonus and a new hand | Clear every pipe | Normal pace |

On level 2, clearing the course is still a win, but it doesn't unlock level 3. The HUD shows "Draws N of 8" on level 2.

In simulation, a greedy bot meets the level 2 goal in about 69% of games with a limit of 8 draws (49% at 4, 60% at 6, 75% at 10, 80% at 12). A person spots fewer plays than the bot, so 8 starts on the generous side.

**You lose when:**

- the turn timer runs out before you make a legal play (the bird drops and crashes); or
- you can't make the distance and there is nothing left to draw (flap deck and discard are both empty).

## Timer and difficulty

The turn timer starts long and gets shorter with each pipe cleared, down to a floor. Each level uses one of these paces, which set the starting time, the step, and the floor. Starting values **[tune]**:

| Difficulty | Start | Shorter by, per pipe | Floor |
|---|---|---|---|
| Easy | 25 s | 0.7 s | 12 s |
| Normal | 20 s | 0.6 s | 9 s |
| Hard | 15 s | 0.5 s | 6 s |

v0 used 12/10/8 s starts, which the first playtest found too short, especially with the target number now hidden.

## Scoring

A game ends in a win or a loss, and points come from pipes cleared plus achievement bonuses. Starting values **[tune]**:

| Source | Points |
|---|---|
| Each pipe cleared | 100 |
| Time left on the clock when you clear a pipe | 10 per second left, rounded down |
| Win by clearing the course | 1,000 |
| Emptying your hand ("Clean Hands"), each time | 500 |
| Each achievement below, once per game | 250 |

Achievements are one-off bonuses (list to be finalized). Each one plays its own short animation the moment it's earned (Deep Dive falls down the screen, Shed a Pair drops its "Pair", Big Flap flaps and flies off), with its points and what earned it; if several land on the same pipe they show one after another. The results card lists every achievement from the game with the pipe it came on and its points.

- **No Draws**: clear 5 pipes in a row without drawing.
- **Shed Pair**: use a zero distance to shed a matched pair.
- **Clutch**: clear a pipe with under 1 second left.
- **Big Flap**: clear a distance of 8 or more in either direction.
- **Two-Card Streak**: clear 5 pipes in a row with two-card plays.
- **Deep Dive**: clear a negative distance using a difference play.

## Tuning notes (v1)

From `swift run -c release FlappySim 5000` (5,000 seeded games per setup). A greedy bot sheds as many cards as it can each turn, uses a wild only when it has no other play, and otherwise draws. "Late turns" and "games survived" use a rough human model: 5 s to think plus 1.5 s per card drawn, against each difficulty's timer (v0 timers for the v0 row, v1 timers for the rest).

| Setup | Playable without drawing | Draws/turn | Clean Hands wins | Hands emptied/game | Wilds/game | Pipes/game | Late turns easy / normal / hard | Games survived easy / normal / hard |
|---|---|---|---|---|---|---|---|---|
| v0: signed, 2 cards, no wilds | 46% | 1.55 | 42% | 0.4 | 0.0 | 15.4 | 23% / 52% / 71% | 18% / 10% / 5% |
| size only, 2 cards, 4 wilds, empty hand wins | 44% | 1.28 | 54% | 0.5 | 1.6 | 14.1 | 1% / 3% / 14% | 91% / 65% / 39% |
| size only, 3 cards, 4 wilds, empty hand wins | 40% | 1.12 | 98% | 1.0 | 0.9 | 6.5 | 0% / 0% / 3% | 100% / 98% / 90% |
| size only, 3 cards, no wilds, new hand | 46% | 1.22 | 0% | 2.8 | 0.0 | 19.0 | 0% / 3% / 15% | 95% / 59% / 3% |
| **v1: size only, 3 cards, 4 wilds, new hand** | 44% | 1.03 | 0% | 2.6 | 2.7 | 19.0 | 0% / 2% / 12% | 97% / 68% / 9% |

What this says:

- The longer timers do most of the work on difficulty. Per-turn time-outs on normal drop from about half of turns to 2%.
- Three-card plays make the hand easy to empty. If emptying the hand still won, almost every game would end after about 6 pipes, so v1 deals a fresh hand instead and the full 19-pipe course always gets played.
- Wilds cut draws per turn by about 15%.
- "Games survived" on hard is low because the model assumes 5 s of thinking every turn and hard's floor is 6 s. Real players get faster on easy jumps; playtest before trusting that column.
- With the 10-card limit, a bot that never misses a play throws its hand away in about 1 game in 18 on level 1, and about 1 in 1,000 on levels 2 and 3. At 8 it is about 1 in 3 on level 1, at 12 about 1 in 90. The first limit was 12; playtesting (2026-12-25) found that drawing up to it always turned up a match, so it dropped to 10.
- The "out of cards" loss never happened in any setup.
