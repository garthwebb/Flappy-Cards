# Flappy Cards: Rules (v0)

Status: draft for review. Numbers marked **[tune]** are starting values that will be set by simulation and playtesting (see [DESIGN.md](DESIGN.md#open-items-and-tuning)).

## Goal

It's Flappy Bird, but with cards. Guide your bird through every pipe in the course. Each pipe sits higher or lower than the last, and you flap the bird there by playing flap cards whose math equals the distance. Play fast: every turn is timed.

## Components

| Deck | Values | Copies per value | Notes |
|---|---|---|---|
| Pipe deck | 1 to N (N = 10) | **[tune]** start at 2 (20 cards) | Sets the course. One card per pipe. |
| Flap deck | 1 to M (M = 15) | **[tune]** start at 4 (60 cards) | Your hand is drawn from here. |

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

Example: track shows 5, deck shows 10, so the bird must flap **+5**. Track shows 10, deck shows 5, so the bird must flap **-5**. The sign matters.

## Your turn

When a new distance is revealed, the turn timer starts. Make a play whose value equals the distance exactly.

### Legal plays

| Play | How it is laid out | Value |
|---|---|---|
| One card | A single card in the play area | +card (a single card is always positive) |
| Sum of two | Two cards spread apart, not touching | rear + front |
| Difference of two | Two cards overlapped, one in front of the other | rear - front |

For a difference, the **rear** card is the one underneath, and the **front** card is subtracted from it. To flap -5 with a 3 and an 8, put the 3 underneath and the 8 on top: 3 - 8 = -5. The same two cards the other way round (8 underneath, 3 on top) make +5.

At most two cards may be played per turn.

### Zero distance

If both pipe cards match, the distance is 0. You may either:

- **Pass**: play nothing, and the bird glides straight through; or
- **Shed**: play a pair of equal cards overlapped (for example 4 - 4) to get rid of two cards.

### Drawing

If you can't make the distance, draw from the flap deck, one card at a time, until you can. You may draw at any time, even if you already hold a legal play. **The timer keeps running while you draw.**

When the flap deck is empty, shuffle the discard pile to form a new flap deck.

### Clearing a pipe

When your play matches the distance:

1. The bird flaps through the gap.
2. Played cards go to the discard pile. You take no penalty cards.
3. The face-up pipe card moves onto the pipe track, becoming the bird's new position.
4. The next pipe card is turned face up, revealing the new distance, and the timer restarts.

## End of the game

**You win when:**

- the pipe deck runs out (you cleared the last pipe); or
- you play the last card in your hand.

**You lose when:**

- the turn timer runs out before you make a legal play (the bird drops and crashes); or
- you can't make the distance and there is nothing left to draw (flap deck and discard are both empty).

## Timer and difficulty

The turn timer starts long and gets shorter with each pipe cleared, down to a floor. Difficulty sets the starting time, the step, and the floor. Starting values **[tune]**:

| Difficulty | Start | Shorter by, per pipe | Floor |
|---|---|---|---|
| Easy | 12 s | 0.3 s | 6 s |
| Normal | 10 s | 0.4 s | 4 s |
| Hard | 8 s | 0.4 s | 3 s |

## Scoring

A game ends in a win or a loss, and points come from pipes cleared plus achievement bonuses. Starting values **[tune]**:

| Source | Points |
|---|---|
| Each pipe cleared | 100 |
| Time left on the clock when you clear a pipe | 10 per second left, rounded down |
| Win by clearing the course | 1,000 |
| Win by emptying your hand ("Clean Hands") | 2,000 |

Candidate achievements (one-off bonuses, list to be finalized):

- **No Draws**: clear 5 pipes in a row without drawing.
- **Shed Pair**: use a zero distance to shed a matched pair.
- **Clutch**: clear a pipe with under 1 second left.
- **Big Flap**: clear a distance of 8 or more in either direction.
- **Two-Card Streak**: clear 5 pipes in a row with two-card plays.
- **Deep Dive**: clear a negative distance using a difference play.
