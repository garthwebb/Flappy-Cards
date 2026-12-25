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

## Run the app

The iOS app lives in `App/`. It needs Xcode 16 or later (the project uses folder-synced groups) and runs on iOS 17+.

1. Open `App/FlappyCards.xcodeproj` in Xcode. It picks up `FlappyCardsCore` from the repo root as a local package.
2. Pick an iPhone simulator in the toolbar and press Run (Cmd-R).
3. To run on your iPhone: the project is set to team N297J6DBN7. Turn on Developer Mode on the phone, pick it as the run destination, and trust the developer under Settings > General > VPN & Device Management on first launch. Anyone on another team changes it under Signing & Capabilities.

From the command line:

```sh
xcodebuild -project App/FlappyCards.xcodeproj -scheme FlappyCards \
  -destination 'platform=iOS Simulator,name=iPhone 16' build
```

### How to play (first playable)

- The bird is at the height of the **Bird at** pipe card. The **Next gap** card is where it has to get to. The difference is the flap you need, shown as **Need +5** or **Need −3**.
- **Tap** a hand card to drop it in the play area. Two cards sitting apart **add**.
- **Drag** a card on top of another to **subtract**: back card minus front card. Tap the pair to swap which is in front.
- The play goes through as soon as the cards match. Two cards that don't match shake; tap or drag one out to take it back.
- **Tap the deck** to draw. On a zero, a **Pass** button appears (or shed a matching pair). You can hold up to 12 cards.
- The bird drifts toward the next pipe as the timer runs, and flies to the height your cards make. Hit the pipe and it's over. Clear every pipe, or empty your hand, to win.

The art is placeholder, drawn in code: our own card-bird, suit-stamped pipes, and ground.
