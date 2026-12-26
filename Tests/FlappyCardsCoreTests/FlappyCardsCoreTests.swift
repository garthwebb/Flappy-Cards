import XCTest
@testable import FlappyCardsCore

/// Makes cards with unique ids from values.
private struct CardMaker {
    var nextID = 1
    mutating func callAsFunction(_ value: Int) -> Card {
        defer { nextID += 1 }
        return Card(id: nextID, value: value)
    }
    mutating func many(_ values: [Int]) -> [Card] { values.map { self($0) } }
}

/// The v0 rules (signed distances, no wilds), untimed. Most rule tests use these.
private let untimed = GameConfig.v0()
/// The v0 rules with the original normal timer (10 s, 0.4 s per pipe, 4 s floor).
private let timedV0 = GameConfig.v0(timer: TimerConfig(start: 10, step: 0.4, floor: 4))
/// The default rules (size only, wilds), untimed.
private let untimedV1 = GameConfig(timer: nil)

/// A game with the bird at `current`, next gap at `target`, then `upcoming`
/// pipes (bottom-to-top, so `upcoming.last` is revealed after the first clear).
private func makeGame(
    current: Int, target: Int, upcoming: [Int] = [],
    hand handValues: [Int], flapDeck deckValues: [Int] = [], discard discardValues: [Int] = [],
    config: GameConfig = untimed
) -> (Game, [Card]) {
    var make = CardMaker()
    let hand = make.many(handValues)
    var game = Game(
        config: config,
        pipeDeck: make.many(upcoming) + [make(target)],
        pipeTrack: [make(current)],
        flapDeck: make.many(deckValues),
        hand: hand,
        discard: make.many(discardValues)
    )
    game.startTurn()
    return (game, hand)
}

final class DeckTests: XCTestCase {
    func testUniformComposition() {
        let deck = DeckComposition.uniform(maxValue: 15, copies: 4)
        XCTAssertEqual(deck.count, 60)
        XCTAssertEqual(deck.values, Array(1...15))
        let cards = deck.makeCards(firstID: 100)
        XCTAssertEqual(cards.count, 60)
        XCTAssertEqual(Set(cards.map(\.id)).count, 60)
        XCTAssertEqual(cards.filter { $0.value == 7 }.count, 4)
    }

    func testCustomComposition() {
        let deck = DeckComposition(copies: [1: 6, 2: 5, 3: 0, 9: 1])
        XCTAssertEqual(deck.count, 12)
        XCTAssertEqual(deck.values, [1, 2, 9])
    }

    func testSeededGeneratorIsReproducible() {
        var a = SeededGenerator(seed: 42), b = SeededGenerator(seed: 42)
        XCTAssertEqual((0..<10).map { _ in a.next() }, (0..<10).map { _ in b.next() })
    }
}

final class SetupTests: XCTestCase {
    func testDealMatchesRules() {
        let game = Game(config: .standard(), seed: 1)
        XCTAssertEqual(game.hand.count, 7)
        XCTAssertEqual(game.pipeTrack.count, 1)
        XCTAssertEqual(game.pipeDeck.count, 19)
        XCTAssertEqual(game.flapDeck.count, 57, "60 numbered cards plus 4 wilds, minus the deal")
        XCTAssertTrue(game.discard.isEmpty)
        XCTAssertEqual(game.phase, .revealing)
        XCTAssertEqual(game.distance, game.pipeDeck.last!.value - game.pipeTrack.last!.value)
        XCTAssertNil(game.timeRemaining, "The clock does not run until startTurn")
    }

    func testSameSeedSameGame() {
        XCTAssertEqual(Game(seed: 7), Game(seed: 7))
        XCTAssertNotEqual(Game(seed: 7).hand, Game(seed: 8).hand)
    }

    func testCustomDeckSizes() {
        let config = GameConfig(
            pipeDeck: .uniform(maxValue: 5, copies: 1),
            flapDeck: .uniform(maxValue: 3, copies: 1),
            handSize: 10,
            maxHandSize: nil,
            wildCards: 0
        )
        let game = Game(config: config, seed: 3)
        XCTAssertEqual(game.hand.count, 3, "Deals what there is when the flap deck is short")
        XCTAssertEqual(game.flapDeck.count, 0)
        XCTAssertEqual(game.pipeDeck.count, 4)
    }
}

final class PlayTests: XCTestCase {
    func testPlayValues() {
        var make = CardMaker()
        let three = make(3), eight = make(8)
        XCTAssertEqual(Play.single(eight).value, 8)
        XCTAssertEqual(Play.negativeSingle(eight).value, -8)
        XCTAssertEqual(Play.sum(three, eight).value, 11)
        XCTAssertEqual(Play.difference(rear: three, front: eight).value, -5)
        XCTAssertEqual(Play.difference(rear: eight, front: three).value, 5)
        XCTAssertEqual(Play.pass.value, 0)
    }

    func testDistanceSignMatters() {
        let (up, _) = makeGame(current: 5, target: 10, hand: [1])
        XCTAssertEqual(up.distance, 5)
        let (down, _) = makeGame(current: 10, target: 5, hand: [1])
        XCTAssertEqual(down.distance, -5)
    }

    func testDifferenceOrderMatters() throws {
        // Track 10, deck 5: flap -5. 3 under 8 works, 8 under 3 does not.
        let (game, hand) = makeGame(current: 10, target: 5, hand: [3, 8, 1])
        let three = hand[0], eight = hand[1]
        XCTAssertTrue(game.isLegal(.difference(rear: three, front: eight)))
        XCTAssertThrowsError(try game.validate(.difference(rear: eight, front: three))) {
            XCTAssertEqual($0 as? GameError, .wrongValue(got: 5, needed: -5))
        }
    }

    func testSingleIsPositiveOnly() {
        let (game, hand) = makeGame(current: 10, target: 5, hand: [5, 9], flapDeck: [1])
        XCTAssertFalse(game.isLegal(.single(hand[0])))
        XCTAssertThrowsError(try game.validate(.negativeSingle(hand[0]))) {
            XCTAssertEqual($0 as? GameError, .negativeSingleNotAllowed)
        }
        XCTAssertFalse(game.hasLegalPlay)
    }

    func testNegativeSinglesWhenEnabled() {
        var config = untimed
        config.allowNegativeSingles = true
        let (game, hand) = makeGame(current: 10, target: 5, hand: [5, 9], config: config)
        XCTAssertTrue(game.isLegal(.negativeSingle(hand[0])))
        XCTAssertTrue(game.hasLegalPlay)
        XCTAssertEqual(game.legalPlays, [.negativeSingle(hand[0])])
    }

    func testSumAndSingle() {
        let (game, hand) = makeGame(current: 2, target: 9, hand: [3, 4, 7, 12])
        XCTAssertTrue(game.isLegal(.sum(hand[0], hand[1])))
        XCTAssertTrue(game.isLegal(.sum(hand[1], hand[0])))
        XCTAssertTrue(game.isLegal(.single(hand[2])))
        XCTAssertFalse(game.isLegal(.difference(rear: hand[3], front: hand[2])), "12 - 7 is 5, not 7")
        XCTAssertEqual(Set(game.legalPlays), [.sum(hand[0], hand[1]), .single(hand[2])])
    }

    func testIllegalCards() {
        var make = CardMaker()
        make.nextID = 999
        let stranger = make(7)
        let (game, hand) = makeGame(current: 2, target: 9, hand: [7, 3])
        XCTAssertThrowsError(try game.validate(.single(stranger))) {
            XCTAssertEqual($0 as? GameError, .cardNotInHand(stranger))
        }
        XCTAssertThrowsError(try game.validate(.difference(rear: hand[0], front: hand[0]))) {
            XCTAssertEqual($0 as? GameError, .duplicateCard)
        }
    }

    func testZeroDistancePassOrShed() throws {
        let (game, hand) = makeGame(current: 6, target: 6, upcoming: [1], hand: [4, 4, 9])
        XCTAssertEqual(game.distance, 0)
        XCTAssertTrue(game.isLegal(.pass))
        XCTAssertTrue(game.isLegal(.difference(rear: hand[0], front: hand[1])))
        XCTAssertFalse(game.isLegal(.single(hand[2])))

        var passed = game
        try passed.apply(.pass)
        XCTAssertEqual(passed.hand.count, 3)
        XCTAssertFalse(passed.score.achievements.contains(.shedPair))

        var shed = game
        try shed.apply(.difference(rear: hand[0], front: hand[1]))
        XCTAssertEqual(shed.hand, [hand[2]])
        XCTAssertTrue(shed.score.achievements.contains(.shedPair))
    }

    func testPassOnlyOnZero() {
        let (game, _) = makeGame(current: 6, target: 7, hand: [1])
        XCTAssertThrowsError(try game.validate(.pass)) {
            XCTAssertEqual($0 as? GameError, .passNotAllowed)
        }
    }

    func testLegalPlaysAgreesWithFastCheck() {
        var rng = SeededGenerator(seed: 99)
        for _ in 0..<2_000 {
            var make = CardMaker()
            let hand = (0..<Int.random(in: 0...6, using: &rng)).map { _ in make(Int.random(in: 1...15, using: &rng)) }
            let distance = Int.random(in: -9...9, using: &rng)
            for negatives in [false, true] {
                var config = untimed
                config.allowNegativeSingles = negatives
                let plays = Rules.legalPlays(distance: distance, hand: hand, config: config)
                XCTAssertEqual(!plays.isEmpty, Rules.hasLegalPlay(distance: distance, hand: hand, config: config),
                               "hand \(hand.map(\.value)) distance \(distance)")
                for play in plays {
                    XCTAssertNoThrow(try Rules.validate(play, distance: distance, hand: hand, config: config))
                }
            }
        }
    }
}

final class TurnTests: XCTestCase {
    func testClearingAPipe() throws {
        let (start, hand) = makeGame(current: 5, target: 10, upcoming: [2], hand: [3, 8, 1])
        var game = start
        let events = try game.apply(.difference(rear: hand[1], front: hand[0]))
        XCTAssertEqual(game.hand, [hand[2]])
        XCTAssertEqual(game.discard, [hand[1], hand[0]])
        XCTAssertEqual(game.pipeTrack.last?.value, 10)
        XCTAssertEqual(game.targetPipe?.value, 2)
        XCTAssertEqual(game.distance, -8)
        XCTAssertEqual(game.pipesCleared, 1)
        XCTAssertEqual(game.phase, .revealing)
        XCTAssertEqual(game.score.pipePoints, 100)
        XCTAssertTrue(events.contains(.pipeCleared(distance: 5, points: 100)))
    }

    func testWrongPlayChangesNothingButCounts() {
        let (start, hand) = makeGame(current: 5, target: 10, hand: [3, 4], flapDeck: [1])
        var game = start
        XCTAssertThrowsError(try game.apply(.sum(hand[0], hand[1])))
        XCTAssertEqual(game.hand, start.hand)
        XCTAssertEqual(game.phase, .awaitingPlay)
        XCTAssertEqual(game.stats.rejectedPlays, 1)
    }

    func testNoActionsWhileRevealing() {
        var make = CardMaker()
        var game = Game(config: untimed, pipeDeck: [make(3)], pipeTrack: [make(1)],
                        flapDeck: [make(1)], hand: [make(2)])
        XCTAssertThrowsError(try game.draw()) { XCTAssertEqual($0 as? GameError, .notAwaitingPlay) }
        XCTAssertThrowsError(try game.apply(.single(game.hand[0]))) { XCTAssertEqual($0 as? GameError, .notAwaitingPlay) }
        game.startTurn()
        XCTAssertNoThrow(try game.apply(.single(game.hand[0])))
    }

    func testDrawAnytime() throws {
        let (start, _) = makeGame(current: 1, target: 3, hand: [2], flapDeck: [5, 6])
        var game = start
        XCTAssertTrue(game.hasLegalPlay)
        let events = try game.draw()
        XCTAssertEqual(game.hand.last?.value, 6, "Draws from the top (last) of the flap deck")
        XCTAssertEqual(events, [.drew(game.hand.last!)])
        XCTAssertEqual(game.stats.drawsThisTurn, 1)
    }

    func testReshuffleWhenFlapDeckEmpty() throws {
        let (start, _) = makeGame(current: 1, target: 9, hand: [1], flapDeck: [], discard: [4, 4, 2])
        var game = start
        let events = try game.draw()
        XCTAssertEqual(events.first, .reshuffled(cardCount: 3))
        XCTAssertEqual(game.hand.count, 2)
        XCTAssertEqual(game.flapDeck.count, 2)
        XCTAssertTrue(game.discard.isEmpty)
        XCTAssertEqual(game.stats.reshuffles, 1)
    }

    func testOutOfCardsLossAtTurnStart() {
        let (game, _) = makeGame(current: 1, target: 9, hand: [1], flapDeck: [], discard: [])
        XCTAssertEqual(game.phase, .lost(.outOfCards))
    }

    func testOutOfCardsLossAfterLastDraw() throws {
        let (start, _) = makeGame(current: 1, target: 9, hand: [1], flapDeck: [1])
        var game = start
        XCTAssertEqual(game.phase, .awaitingPlay)
        let events = try game.draw()
        XCTAssertEqual(events.last, .lost(.outOfCards))
        XCTAssertEqual(game.phase, .lost(.outOfCards))
    }

    func testNoLossWhileDiscardCanBeReshuffled() throws {
        let (game, _) = makeGame(current: 1, target: 9, hand: [1], flapDeck: [], discard: [3])
        XCTAssertEqual(game.phase, .awaitingPlay)
        XCTAssertTrue(game.canDraw)
    }
}

final class TimerTests: XCTestCase {
    func testTimerShrinksToFloor() {
        let timer = Difficulty.normal.timer
        XCTAssertEqual(timer.limit(pipesCleared: 0), 20)
        XCTAssertEqual(timer.limit(pipesCleared: 5), 17, accuracy: 1e-9)
        XCTAssertEqual(timer.limit(pipesCleared: 100), 9)
        XCTAssertEqual(Difficulty.easy.timer.limit(pipesCleared: 0), 25)
        XCTAssertEqual(Difficulty.hard.timer.limit(pipesCleared: 50), 6)
    }

    func testTimeoutLoses() {
        let (start, _) = makeGame(current: 1, target: 3, hand: [2], config: .v0(timer: TimerConfig(start: 8, step: 0.4, floor: 3)))
        var game = start
        XCTAssertEqual(game.timeRemaining, 8)
        game.advanceTime(by: 7.5)
        XCTAssertEqual(game.timeRemaining!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(game.advanceTime(by: 0.5), [.lost(.timeout)])
        XCTAssertEqual(game.phase, .lost(.timeout))
    }

    func testClockKeepsRunningWhileDrawing() throws {
        let (start, _) = makeGame(current: 1, target: 9, hand: [1], flapDeck: [1, 1, 1], config: timedV0)
        var game = start
        game.advanceTime(by: 3)
        try game.draw()
        try game.draw()
        XCTAssertEqual(game.timeRemaining!, 7, accuracy: 1e-9)
    }

    func testTimerShortensAfterEachPipeAndScoresTimeLeft() throws {
        let (start, hand) = makeGame(current: 1, target: 3, upcoming: [5], hand: [2, 2, 9], config: timedV0)
        var game = start
        game.advanceTime(by: 2.4) // 7.6 s left -> 7 whole seconds -> 70 points
        try game.apply(.single(hand[0]))
        XCTAssertEqual(game.score.timePoints, 70)
        XCTAssertEqual(game.score.total, 170)
        XCTAssertNil(game.timeRemaining, "Clock stops while revealing")
        game.advanceTime(by: 100)
        XCTAssertEqual(game.phase, .revealing, "No timeout while revealing")
        game.startTurn()
        XCTAssertEqual(game.timeLimit!, 9.6, accuracy: 1e-9)
    }

    func testUntimedGamesNeverTimeOut() {
        let (start, _) = makeGame(current: 1, target: 3, hand: [2])
        var game = start
        game.advanceTime(by: 1_000)
        XCTAssertEqual(game.phase, .awaitingPlay)
        XCTAssertNil(game.timeRemaining)
    }
}

final class EndAndScoringTests: XCTestCase {
    func testCourseClearedWin() throws {
        let (start, hand) = makeGame(current: 1, target: 3, hand: [2, 7])
        var game = start
        let events = try game.apply(.single(hand[0]))
        XCTAssertEqual(game.phase, .won(.courseCleared))
        XCTAssertEqual(events.last, .won(.courseCleared, bonus: 1_000))
        XCTAssertEqual(game.score.total, 1_100)
    }

    func testCleanHandsWin() throws {
        let (start, hand) = makeGame(current: 1, target: 4, upcoming: [2, 2], hand: [1, 2])
        var game = start
        let events = try game.apply(.sum(hand[0], hand[1]))
        XCTAssertEqual(game.phase, .won(.cleanHands))
        XCTAssertEqual(events.last, .won(.cleanHands, bonus: 2_000))
        XCTAssertEqual(game.pipesRemaining, 2)
    }

    func testCleanHandsBeatsCourseCleared() throws {
        let (start, hand) = makeGame(current: 1, target: 3, hand: [2])
        var game = start
        try game.apply(.single(hand[0]))
        XCTAssertEqual(game.phase, .won(.cleanHands))
        XCTAssertEqual(game.score.winBonus, 2_000)
    }

    func testDeepDiveAndBigFlap() throws {
        let (start, hand) = makeGame(current: 10, target: 1, upcoming: [5], hand: [2, 11, 4])
        var game = start
        let events = try game.apply(.difference(rear: hand[0], front: hand[1])) // 2 - 11 = -9
        XCTAssertEqual(game.score.achievements, [.deepDive, .bigFlap])
        XCTAssertEqual(game.score.achievementPoints, 500)
        XCTAssertTrue(events.contains(.achievementUnlocked(.deepDive, points: 250)))
    }

    func testClutch() throws {
        let (start, hand) = makeGame(current: 1, target: 3, upcoming: [5], hand: [2, 9], config: timedV0)
        var game = start
        game.advanceTime(by: 9.5)
        try game.apply(.single(hand[0]))
        XCTAssertTrue(game.score.achievements.contains(.clutch))
    }

    func testStreakAchievementsAndOneOff() throws {
        // Ten pipes, each +1, cleared with 3 - 2 so every play is two cards and nothing is drawn.
        var make = CardMaker()
        let pipes = (1...11).map { make($0) }  // track 1, then 2...11 (top of deck is 2)
        let hand = (0..<10).flatMap { _ in [make(3), make(2)] } + [make(15)]
        var game = Game(config: untimed, pipeDeck: Array(pipes.dropFirst().reversed()),
                        pipeTrack: [pipes[0]], flapDeck: [], hand: hand)
        var unlocked: [Achievement] = []
        for turn in 0..<5 {
            game.startTurn()
            let events = try game.apply(.difference(rear: hand[turn * 2], front: hand[turn * 2 + 1]))
            for case .achievementUnlocked(let a, _) in events { unlocked.append(a) }
        }
        XCTAssertEqual(Set(unlocked), [.noDraws, .twoCardStreak])
        XCTAssertEqual(unlocked.count, 2, "Each achievement unlocks once")
        game.startTurn()
        let more = try game.apply(.difference(rear: hand[10], front: hand[11]))
        XCTAssertFalse(more.contains { if case .achievementUnlocked = $0 { true } else { false } })
        XCTAssertEqual(game.stats.noDrawStreak, 6)
    }

    func testDrawingBreaksNoDrawStreak() throws {
        let (start, hand) = makeGame(current: 1, target: 2, upcoming: [3], hand: [1, 1, 1], flapDeck: [9])
        var game = start
        try game.draw()
        try game.apply(.single(hand[0]))
        XCTAssertEqual(game.stats.noDrawStreak, 0)
        XCTAssertEqual(game.stats.maxDrawsInTurn, 1)
    }
}

final class FullGameTests: XCTestCase {
    /// Plays many seeded games with a simple bot. Every game must end, and no
    /// card may be lost or duplicated along the way.
    func testRandomGamesTerminateAndConserveCards() throws {
        var outcomes: [Phase: Int] = [:]
        for seed in 0..<300 {
            var game = Game(config: untimed, seed: UInt64(seed))
            let total = game.hand.count + game.flapDeck.count
            var steps = 0
            while !game.phase.isOver {
                steps += 1
                XCTAssertLessThan(steps, 10_000, "seed \(seed) did not finish")
                if steps >= 10_000 { break }
                if game.phase == .revealing { game.startTurn(); continue }
                // Prefer the play that sheds the most cards.
                if let play = game.legalPlays.max(by: { $0.cards.count < $1.cards.count }) {
                    try game.apply(play)
                } else {
                    try game.draw()
                }
                XCTAssertEqual(game.hand.count + game.flapDeck.count + game.discard.count, total)
                XCTAssertEqual(Set((game.hand + game.flapDeck + game.discard).map(\.id)).count, total)
            }
            outcomes[game.phase, default: 0] += 1
        }
        XCTAssertEqual(outcomes.values.reduce(0, +), 300)
    }
}

final class SizeOnlyAndWildTests: XCTestCase {
    func testSizeOnlyAcceptsEitherDirection() {
        // Track 8, deck 3: a dive of 5. Under size-only rules a sum works.
        let (game, hand) = makeGame(current: 8, target: 3, hand: [2, 3, 5, 10], config: untimedV1)
        XCTAssertEqual(game.distance, -5)
        XCTAssertTrue(game.isLegal(.sum(hand[0], hand[1])))
        XCTAssertTrue(game.isLegal(.single(hand[2])))
        XCTAssertTrue(game.isLegal(.difference(rear: hand[3], front: hand[2])))
        XCTAssertTrue(game.isLegal(.difference(rear: hand[2], front: hand[3])), "Overlap order no longer matters")
        XCTAssertThrowsError(try game.validate(.sum(hand[0], hand[2]))) {
            XCTAssertEqual($0 as? GameError, .wrongValue(got: 7, needed: -5))
        }
    }

    func testWildClearsAnyPipeAlone() throws {
        var make = CardMaker()
        let wild = Card(id: 500, value: Card.wildValue)
        let seven = make(7) // needs 9; a lone 7 cannot make it
        var game = Game(config: untimedV1, pipeDeck: [make(4), make(10)], pipeTrack: [make(1)],
                        flapDeck: [], hand: [seven, wild])
        game.startTurn()
        XCTAssertTrue(game.hasLegalPlay)
        XCTAssertEqual(game.legalPlays, [.wild(wild)])
        XCTAssertThrowsError(try game.validate(.sum(wild, seven))) {
            XCTAssertEqual($0 as? GameError, .wildMustBePlayedAlone)
        }
        XCTAssertThrowsError(try game.validate(.single(wild))) {
            XCTAssertEqual($0 as? GameError, .wildMustBePlayedAlone)
        }
        XCTAssertThrowsError(try game.validate(.wild(seven))) {
            XCTAssertEqual($0 as? GameError, .notAWild)
        }
        try game.apply(.wild(wild))
        XCTAssertEqual(game.pipesCleared, 1)
        XCTAssertEqual(game.hand, [seven])
        XCTAssertEqual(game.stats.wildsPlayed, 1)
    }

    func testDefaultDeckHasWilds() {
        let game = Game(config: .standard(), seed: 5)
        let all = game.hand + game.flapDeck
        XCTAssertEqual(all.filter(\.isWild).count, 4)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
    }

    func testLegalPlaysAgreesWithFastCheckUnderAllRules() {
        var rng = SeededGenerator(seed: 7)
        for _ in 0..<2_000 {
            var make = CardMaker()
            let hand = (0..<Int.random(in: 0...6, using: &rng)).map { _ in make(Int.random(in: 0...15, using: &rng)) }
            let distance = Int.random(in: -9...9, using: &rng)
            for rule in [DistanceRule.signed, .magnitude] {
                for (negatives, maxCards) in [(false, 2), (true, 2), (false, 3), (true, 3)] {
                    var config = untimedV1
                    config.distanceRule = rule
                    config.allowNegativeSingles = negatives
                    config.maxCardsPerPlay = maxCards
                    let plays = Rules.legalPlays(distance: distance, hand: hand, config: config)
                    XCTAssertEqual(!plays.isEmpty, Rules.hasLegalPlay(distance: distance, hand: hand, config: config),
                                   "hand \(hand.map(\.value)) distance \(distance) rule \(rule)")
                    for play in plays {
                        XCTAssertNoThrow(try Rules.validate(play, distance: distance, hand: hand, config: config))
                    }
                }
            }
        }
    }
}

final class ThreeCardTests: XCTestCase {
    func testThreeCardPlays() {
        // Track 1, deck 10: a jump of 9.
        let (game, hand) = makeGame(current: 1, target: 10, hand: [2, 3, 4, 15, 14], config: untimedV1)
        let two = hand[0], three = hand[1], four = hand[2], fifteen = hand[3], fourteen = hand[4]
        XCTAssertTrue(game.isLegal(.sumOfThree(two, three, four)), "2 + 3 + 4")
        XCTAssertTrue(game.isLegal(.stackOfThree(base: fifteen, second: two, third: four)), "15 - 2 - 4")
        XCTAssertFalse(game.isLegal(.stackOfThree(base: two, second: fifteen, third: four)), "2 - 15 - 4 is 17")
        XCTAssertFalse(game.isLegal(.stackPlus(rear: fifteen, front: fourteen, plus: four)), "|15 - 14| + 4 is 5")
        XCTAssertFalse(game.isLegal(.stackPlus(rear: fourteen, front: two, plus: three)), "12 + 3 is 15")
        XCTAssertFalse(game.legalPlays.contains { $0.cards.count < 3 }, "Only three-card plays make 9 here")
    }

    func testStackPlusUsesTheStacksSize() {
        // Track 2, deck 9: a jump of 7. A 3 under a 8 is 5 either way, plus a 2 apart.
        let (game, hand) = makeGame(current: 2, target: 9, hand: [3, 8, 2], config: untimedV1)
        XCTAssertTrue(game.isLegal(.stackPlus(rear: hand[0], front: hand[1], plus: hand[2])))
        XCTAssertTrue(game.isLegal(.stackPlus(rear: hand[1], front: hand[0], plus: hand[2])))
        XCTAssertTrue(game.hasLegalPlay)
    }

    func testStackOfThreeOrderMatters() {
        // A jump of 1: 10 - 4 - 5 = 1, but 4 - 10 - 5 = -11.
        let (game, hand) = makeGame(current: 5, target: 6, hand: [10, 4, 5], flapDeck: [1], config: untimedV1)
        XCTAssertTrue(game.isLegal(.stackOfThree(base: hand[0], second: hand[1], third: hand[2])))
        XCTAssertFalse(game.isLegal(.stackOfThree(base: hand[1], second: hand[0], third: hand[2])))
    }

    func testV0AllowsTwoCardsOnly() {
        let (game, hand) = makeGame(current: 1, target: 10, hand: [2, 3, 4], flapDeck: [1])
        XCTAssertThrowsError(try game.validate(.sumOfThree(hand[0], hand[1], hand[2]))) {
            XCTAssertEqual($0 as? GameError, .tooManyCards)
        }
        XCTAssertFalse(game.hasLegalPlay)
    }

    func testThreeCardsLeaveTheHand() throws {
        let (start, hand) = makeGame(current: 1, target: 10, upcoming: [3], hand: [2, 3, 4, 9], config: untimedV1)
        var game = start
        try game.apply(.sumOfThree(hand[0], hand[1], hand[2]))
        XCTAssertEqual(game.hand, [hand[3]])
        XCTAssertEqual(game.discard.count, 3)
    }
}

final class CleanHandsRefillTests: XCTestCase {
    func testEmptyHandDealsAFreshHandAndPlaysOn() throws {
        var config = untimedV1
        config.handSize = 3
        var make = CardMaker()
        let hand = [make(2)]
        let deck = make.many([7, 8, 9, 10])
        var game = Game(config: config, pipeDeck: [make(5), make(3)], pipeTrack: [make(1)],
                        flapDeck: deck, hand: hand)
        game.startTurn()
        let events = try game.apply(.single(hand[0]))
        XCTAssertEqual(game.phase, .revealing, "The flight goes on")
        XCTAssertEqual(game.hand.map(\.value), [10, 9, 8])
        XCTAssertEqual(game.score.cleanHandsPoints, 500)
        XCTAssertEqual(game.stats.cleanHands, 1)
        XCTAssertTrue(events.contains(.cleanHands(bonus: 500, newHand: game.hand)))
    }

    func testEmptyHandOnLastPipeStillClearsTheCourse() throws {
        let (start, hand) = makeGame(current: 1, target: 3, hand: [2], flapDeck: [4, 5], config: untimedV1)
        var game = start
        try game.apply(.single(hand[0]))
        XCTAssertEqual(game.phase, .won(.courseCleared))
        XCTAssertEqual(game.score.cleanHandsPoints, 500)
    }
}


final class LevelTests: XCTestCase {
    func testLevelRules() {
        XCTAssertEqual(Level.one.config.maxCardsPerPlay, 2)
        XCTAssertEqual(Level.one.config.cleanHandsWin, .always)
        XCTAssertEqual(Level.two.config.maxCardsPerPlay, 3)
        XCTAssertEqual(Level.two.config.cleanHandsWin, .withinDraws(Level.levelTwoDrawLimit))
        XCTAssertEqual(Level.three.config.cleanHandsWin, .never)
        XCTAssertEqual(Level.one.next, .two)
        XCTAssertNil(Level.three.next)
    }

    func testGoals() {
        XCTAssertTrue(Level.one.goalMet(by: .won(.courseCleared)))
        XCTAssertTrue(Level.one.goalMet(by: .won(.cleanHands)))
        XCTAssertFalse(Level.two.goalMet(by: .won(.courseCleared)))
        XCTAssertTrue(Level.two.goalMet(by: .won(.cleanHands)))
        XCTAssertTrue(Level.three.goalMet(by: .won(.courseCleared)))
        XCTAssertFalse(Level.three.goalMet(by: .lost(.timeout)))
    }

    func testCleanHandsWithinDraws() throws {
        func game(limit: Int) -> (Game, [Card]) {
            var config = untimedV1
            config.cleanHandsWin = .withinDraws(limit)
            // A jump of 2; the flap deck's top card is a 4.
            return makeGame(current: 1, target: 3, upcoming: [5, 5], hand: [2], flapDeck: [9, 9, 9, 4], config: config)
        }

        // One draw, then 4 - 2 empties the hand: within a limit of 1, a win.
        var (allowed, hand) = game(limit: 1)
        try allowed.draw()
        try allowed.apply(.difference(rear: allowed.hand.last!, front: hand[0]))
        XCTAssertEqual(allowed.phase, .won(.cleanHands))

        // Same play with a limit of 0: a bonus and a new hand instead.
        var (over, hand2) = game(limit: 0)
        try over.draw()
        try over.apply(.difference(rear: over.hand.last!, front: hand2[0]))
        XCTAssertEqual(over.phase, .revealing)
        XCTAssertEqual(over.hand.count, 5, "Dealt the three 9s, then the reshuffled discard")
        XCTAssertEqual(over.stats.cleanHands, 1)

        // No draws at all: a win even with a limit of 0.
        var (clean, hand3) = game(limit: 0)
        try clean.apply(.single(hand3[0]))
        XCTAssertEqual(clean.phase, .won(.cleanHands))
    }
}

final class HandLimitTests: XCTestCase {
    /// Size-only rules, two cards a play, small limits so the cases stay readable.
    private func limited(_ max: Int?, deal: Int = 2) -> GameConfig {
        GameConfig(handSize: deal, maxHandSize: max, timer: nil, maxCardsPerPlay: 2)
    }

    func testDefaultLimits() {
        XCTAssertEqual(GameConfig().maxHandSize, 10)
        for level in Level.allCases { XCTAssertEqual(level.config.maxHandSize, 10) }
        XCTAssertNil(GameConfig.v0().maxHandSize)
    }

    func testFullHandWithNoPlayBurstsAndDealsAgain() throws {
        // Needs 9; nothing in 1, 1, 1 makes it.
        let (start, hand) = makeGame(current: 1, target: 10, hand: [1, 1], flapDeck: [4, 5, 6, 1], config: limited(3))
        var game = start
        let events = try game.draw()
        guard case .drew(let drawn) = events.first else { return XCTFail("Expected a draw first") }
        XCTAssertEqual(events, [.drew(drawn), .handBurst(discarded: hand + [drawn], newHand: game.hand)])
        XCTAssertEqual(game.hand.map(\.value), [6, 5], "Deals the starting number of cards from the deck")
        XCTAssertEqual(game.discard, hand + [drawn])
        XCTAssertEqual(game.phase, .awaitingPlay, "The turn goes on")
        XCTAssertEqual(game.stats.handBursts, 1)
        XCTAssertEqual(game.stats.totalDraws, 1, "The new hand doesn't count as draws")
    }

    func testFullHandWithAPlayIsKeptAndRefusesDraws() throws {
        // Needs 9; the third card makes 1 + 8.
        let (start, hand) = makeGame(current: 1, target: 10, upcoming: [5], hand: [1, 1], flapDeck: [4, 5, 8], config: limited(3))
        var game = start
        let events = try game.draw()
        XCTAssertEqual(events.last, .handFull)
        XCTAssertEqual(game.hand.count, 3)
        let full = game
        XCTAssertThrowsError(try game.draw()) { XCTAssertEqual($0 as? GameError, .handFull) }
        XCTAssertEqual(game, full, "A refused draw changes nothing")
        try game.apply(.sum(hand[0], game.hand[2]))
        game.startTurn()
        XCTAssertNoThrow(try game.draw(), "Playing cards makes room again")
    }

    func testBurstReshufflesWhenTheDeckIsShort() throws {
        let (start, _) = makeGame(current: 1, target: 10, hand: [1, 1], flapDeck: [1], config: limited(3))
        var game = start
        let events = try game.draw()
        XCTAssertTrue(events.contains(.reshuffled(cardCount: 3)))
        XCTAssertEqual(game.hand.count, 2)
        XCTAssertEqual(game.flapDeck.count, 1)
        XCTAssertEqual(game.phase, .awaitingPlay)
    }

    func testFullHandCarriedOverByAPassBurstsAtTurnStart() throws {
        // Fill up on a zero distance (pass is a play), pass, then face a 9 with 1, 1, 1.
        let (start, _) = makeGame(current: 1, target: 1, upcoming: [10], hand: [1, 1], flapDeck: [6, 7, 1], config: limited(3))
        var game = start
        XCTAssertEqual(try game.draw().last, .handFull)
        try game.apply(.pass)
        let events = game.startTurn()
        guard case .handBurst(_, let newHand) = events.last else { return XCTFail("Expected a burst") }
        XCTAssertEqual(newHand.count, 2)
        XCTAssertEqual(game.phase, .awaitingPlay)
    }

    func testBurstKeepsTheClock() throws {
        var config = limited(3)
        config.timer = TimerConfig(start: 10, step: 0, floor: 1)
        let (start, _) = makeGame(current: 1, target: 10, hand: [1, 1], flapDeck: [4, 5, 1], config: config)
        var game = start
        game.advanceTime(by: 4)
        try game.draw()
        XCTAssertEqual(game.stats.handBursts, 1)
        XCTAssertEqual(game.timeRemaining!, 6, accuracy: 1e-9)
    }

    func testNoLimit() throws {
        let (start, _) = makeGame(current: 1, target: 10, hand: [1, 1], flapDeck: Array(repeating: 1, count: 20), config: limited(nil))
        var game = start
        for _ in 0..<19 { try game.draw() }
        XCTAssertEqual(game.hand.count, 21)
        XCTAssertEqual(game.stats.handBursts, 0)
    }

    /// Whole games on every level, with a tight limit so bursts are common: the
    /// hand never passes the limit and no card is lost or duplicated.
    func testFullGamesRespectTheLimit() throws {
        var bursts = 0
        for level in Level.allCases {
            var config = level.config
            config.timer = nil
            config.maxHandSize = 8
            for seed in 0..<100 {
                var game = Game(config: config, seed: UInt64(seed))
                let total = game.hand.count + game.flapDeck.count
                var steps = 0
                while !game.phase.isOver, steps < 10_000 {
                    steps += 1
                    if game.phase == .revealing {
                        game.startTurn()
                    } else if let play = game.legalPlays.first {
                        try game.apply(play)
                    } else {
                        try game.draw()
                    }
                    XCTAssertLessThanOrEqual(game.hand.count, 8)
                    XCTAssertEqual(Set((game.hand + game.flapDeck + game.discard).map(\.id)).count, total)
                }
                XCTAssertTrue(game.phase.isOver, "\(level) seed \(seed) did not finish")
                bursts += game.stats.handBursts
            }
        }
        XCTAssertGreaterThan(bursts, 0)
    }
}

final class TurboTests: XCTestCase {
    /// Every pipe jump is 3, made with 1 + 1 + 1. Deals nothing extra, so each
    /// test holds exactly the cards it lists.
    private func flight(pipesAfterFirst: Int, plays: Int, config: GameConfig = GameConfig()) -> Game {
        let upcoming = (0..<pipesAfterFirst).map { $0 % 2 == 0 ? 1 : 4 }
        return makeGame(current: 1, target: 4, upcoming: Array(upcoming.reversed()),
                        hand: Array(repeating: 1, count: plays * 3) + [9], config: config).0
    }

    private func playThree(_ game: inout Game) throws -> [GameEvent] {
        let ones = game.hand.filter { $0.value == 1 }
        return try game.apply(.sumOfThree(ones[0], ones[1], ones[2]))
    }

    private var roomy: GameConfig { GameConfig(maxHandSize: nil) }

    func testThreeCardPlayAddsTimeToTheNextTurnOnly() throws {
        var game = flight(pipesAfterFirst: 6, plays: 1, config: roomy)
        XCTAssertEqual(game.timeLimit!, 20, accuracy: 1e-9)
        XCTAssertTrue(try playThree(&game).contains(.timeBonus(seconds: 5)))
        game.startTurn()
        XCTAssertEqual(game.timeLimit!, 19.4 + 5, accuracy: 1e-9)
        XCTAssertEqual(game.timeRemaining, game.timeLimit)
        XCTAssertEqual(game.bonusTime, 0)
    }

    func testTwoCardPlayEarnsNothing() throws {
        let (start, hand) = makeGame(current: 1, target: 4, upcoming: [1], hand: [1, 2, 9], config: GameConfig())
        var game = start
        let events = try game.apply(.sum(hand[0], hand[1]))
        XCTAssertFalse(events.contains(.timeBonus(seconds: 5)))
        XCTAssertEqual(game.turboCharge, 0)
        game.startTurn()
        XCTAssertEqual(game.timeLimit!, 19.4, accuracy: 1e-9)
    }

    func testMeterDrainsToEmptyWithTheClock() throws {
        var game = flight(pipesAfterFirst: 6, plays: 1, config: roomy)
        _ = try playThree(&game)
        XCTAssertEqual(game.turboCharge, 0.45, accuracy: 1e-9)
        game.advanceTime(by: 5)
        XCTAssertEqual(game.turboCharge, 0.45, accuracy: 1e-9, "Holds while the next pipe is revealed")
        game.startTurn()
        game.advanceTime(by: 6)
        XCTAssertEqual(game.turboCharge, 0.35, accuracy: 1e-9)
        var untimedConfig = roomy
        untimedConfig.timer = nil
        var untimedGame = flight(pipesAfterFirst: 6, plays: 1, config: untimedConfig)
        XCTAssertEqual(try playThree(&untimedGame).filter { if case .timeBonus = $0 { true } else { false } }, [])
        untimedGame.startTurn()
        untimedGame.advanceTime(by: 100)
        XCTAssertEqual(untimedGame.turboCharge, 0)
    }

    func testThreeInARowShootsThroughThreePipes() throws {
        var game = flight(pipesAfterFirst: 8, plays: 3, config: roomy)
        for _ in 0..<2 {
            _ = try playThree(&game)
            game.startTurn()
            game.advanceTime(by: 9)
        }
        let next = Array(game.pipeDeck.dropLast().suffix(3).reversed())
        let before = game.score
        let events = try playThree(&game)
        XCTAssertTrue(events.contains(.turbo(pipes: next, points: 800)))
        XCTAssertEqual(game.pipesCleared, 6)
        XCTAssertEqual(game.pipesRemaining, 3)
        XCTAssertEqual(game.currentPipe, next.last)
        XCTAssertEqual(game.score.turboPoints, 500)
        XCTAssertEqual(game.score.pipePoints - before.pipePoints, 400)
        XCTAssertEqual(game.turboCharge, 0)
        XCTAssertEqual(game.stats.turbos, 1)
        XCTAssertEqual(game.stats.turboPipes, 3)
        XCTAssertEqual(game.phase, .revealing)
        // Three pipes were played, so the clock is on its fourth turn, plus the bonus.
        game.startTurn()
        XCTAssertEqual(game.timeLimit!, 20 - 0.6 * 3 + 5, accuracy: 1e-9)
    }

    func testSlowPlaysDoNotFillTheMeter() throws {
        var game = flight(pipesAfterFirst: 8, plays: 3, config: roomy)
        for _ in 0..<2 {
            _ = try playThree(&game)
            game.startTurn()
            game.advanceTime(by: 15)
        }
        _ = try playThree(&game)
        XCTAssertEqual(game.stats.turbos, 0)
        XCTAssertEqual(game.turboCharge, 0.85, accuracy: 1e-9)
    }

    func testTurboNearTheEndClearsTheCourse() throws {
        var game = flight(pipesAfterFirst: 4, plays: 3, config: roomy)
        for _ in 0..<2 {
            _ = try playThree(&game)
            game.startTurn()
        }
        let events = try playThree(&game)
        XCTAssertEqual(game.phase, .won(.courseCleared))
        XCTAssertEqual(game.pipesCleared, 5)
        XCTAssertEqual(game.stats.turboPipes, 2)
        XCTAssertEqual(events.last, .won(.courseCleared, bonus: 1_000))
        XCTAssertFalse(events.contains(.timeBonus(seconds: 5)), "No next turn to give time to")
    }

    func testTurboCanBeTurnedOff() throws {
        var config = roomy
        config.turbo = nil
        var game = flight(pipesAfterFirst: 6, plays: 1, config: config)
        _ = try playThree(&game)
        game.startTurn()
        XCTAssertEqual(game.turboCharge, 0)
        XCTAssertEqual(game.timeLimit!, 19.4, accuracy: 1e-9)
    }
}
