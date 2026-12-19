# Flappy Cards: Rules (v1)

Status: v1, after the first playtest (2026-12-18). Changes from v0: only the size of the jump matters, not its direction; wild cards; longer turn timers. Numbers marked **[tune]** are starting values that will be set by simulation and playtesting (see [DESIGN.md](DESIGN.md#open-items-and-tuning)).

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
| Wild | A wild card on its own | clears any pipe |

To make a jump of 5 (up or down) you could play a 5, a 2 and a 3 apart, or an 8 and a 3 overlapped in either order.

A wild card can't be combined with another card.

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
| Easy | 25 s | 0.8 s | 10 s |
| Normal | 20 s | 0.7 s | 7 s |
| Hard | 15 s | 0.6 s | 5 s |

v0 used 12/10/8 s starts, which the first playtest found too short, especially with the target number now hidden.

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

## Tuning notes (v1)

From `swift run -c release FlappySim 5000` (5,000 seeded games per setup). A greedy bot sheds as many cards as it can each turn, uses a wild only when it has no other play, and otherwise draws. "Late turns" and "games survived" use a rough human model: 5 s to think plus 1.5 s per card drawn, against each difficulty's timer (v0 timers for the signed rows, v1 timers for the rest).

| Setup | Playable without drawing | Draws/turn | Turns with 3+ draws | Clean Hands wins | Wilds/game | Late turns easy / normal / hard | Games survived easy / normal / hard |
|---|---|---|---|---|---|---|---|
| v0: signed, no wilds | 46% | 1.55 | 26% | 42% | 0.0 | 23% / 52% / 71% | 18% / 10% / 5% |
| signed + negative singles | 47% | 1.42 | 24% | 50% | 0.0 | 21% / 49% / 69% | 24% / 14% / 7% |
| size only, no wilds | 46% | 1.40 | 23% | 53% | 0.0 | 2% / 7% / 21% | 77% / 49% / 32% |
| size only + 2 wilds | 45% | 1.33 | 22% | 55% | 0.9 | 1% / 6% / 21% | 81% / 51% / 34% |
| **v1: size only + 4 wilds** | 44% | 1.28 | 20% | 54% | 1.6 | 1% / 6% / 20% | 83% / 52% / 35% |
| size only + 6 wilds | 43% | 1.23 | 19% | 56% | 2.2 | 1% / 6% / 20% | 85% / 54% / 37% |

What this says:

- The longer timers do most of the work on difficulty. The bot's model of a human goes from surviving 10% of normal games to about half.
- Size only cuts draws by about 10% for the bot. Its bigger effect is on people: no sign to juggle, and adding works for dives.
- The "out of cards" loss never happened in any setup.
- The bot empties its hand fast (about 3.6 cards at the start of a turn), so about half its wins are Clean Hands. A human who plays less greedily will hold more cards and draw less.
