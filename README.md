# Flappy Cards

A card game homage to Flappy Bird for iOS. Take the most frantic one-tap game ever made and turn it into cards: steer a bird through a course of pipes by playing number cards that add up to (or subtract down to) the distance it has to climb or drop.

See `docs/` for the rules and design.

## Rules engine

`FlappyCardsCore` is a pure Swift package (no UI) with the game rules: decks, dealing, flap distance, play validation, draws and reshuffles, the turn timer, win and loss, and scoring. The iOS app and the simulator both build on it. Every value marked [tune] in `docs/RULES.md` lives in `GameConfig`.

```swift
import FlappyCardsCore

var game = Game(config: .standard(.normal))   // or Game(config:, seed:) for a reproducible shuffle
game.startTurn()                               // after the reveal animation; starts the clock
game.advanceTime(by: dt)                       // the engine never reads a clock
try game.draw()
try game.apply(.difference(rear: three, front: eight))   // 3 - 8 = -5
```

Run the tests with `swift test` (macOS, or Linux with a Swift 5.9+ toolchain).
