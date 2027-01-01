/// Where a game is in its turn loop.
///
/// The design's `revealing -> awaitingPlay -> (drawing)* -> resolving -> revealing`
/// loop maps onto this as follows: `revealing` waits for the UI to finish showing
/// the new pipe and call `startTurn()`; drawing happens inside `awaitingPlay`;
/// resolving happens inside `apply(_:)` and is reported through `GameEvent`s.
public enum Phase: Hashable, Codable, Sendable {
    /// A new distance is showing; the timer has not started.
    case revealing
    /// The timer is running and the engine accepts draws and plays.
    case awaitingPlay
    case won(WinReason)
    case lost(LossReason)

    public var isOver: Bool {
        switch self {
        case .won, .lost: true
        case .revealing, .awaitingPlay: false
        }
    }
}

public enum WinReason: Hashable, Codable, Sendable {
    /// Cleared the last pipe.
    case courseCleared
    /// Played the last card in the hand ("Clean Hands"), when
    /// `GameConfig.cleanHandsWin` allows it.
    case cleanHands
}

public enum LossReason: Hashable, Codable, Sendable {
    /// The turn timer ran out.
    case timeout
    /// No legal play, and the flap deck and discard are both empty.
    case outOfCards
}

/// Things that happened, in order, for the UI to animate and the simulator to count.
public enum GameEvent: Hashable, Sendable {
    case turnStarted(distance: Int, timeLimit: Double?)
    case drew(Card)
    case reshuffled(cardCount: Int)
    /// The hand was emptied without ending the game: bonus, and a fresh hand dealt.
    case cleanHands(bonus: Int, newHand: [Card])
    /// The hand reached the limit with no legal play: it was discarded and a new one dealt.
    case handBurst(discarded: [Card], newHand: [Card])
    /// The hand is at the limit, but a legal play exists.
    case handFull
    case played(Play)
    case pipeCleared(distance: Int, points: Int)
    case achievementUnlocked(Achievement, points: Int)
    /// A three-card play earned extra time on the next turn's clock.
    case timeBonus(seconds: Double)
    /// The Turbo meter filled: the bird shoots through these pipes, in order.
    /// `points` covers the pipes and the bonus.
    case turbo(pipes: [Card], points: Int)
    case won(WinReason, bonus: Int)
    case lost(LossReason)
}

/// The full state of one game of Flappy Cards, with the rules that change it.
///
/// `Game` is a value type: copy it to explore "what if" lines (bots, hints)
/// without touching the real game. It never reads a clock; the caller reports
/// elapsed time through `advanceTime(by:)`, so the UI, tests and the simulator
/// all drive time the same way.
///
/// Typical loop:
/// ```swift
/// var game = Game(config: .standard(.normal))
/// game.startTurn()                 // after the reveal animation
/// game.advanceTime(by: dt)         // every frame
/// try game.draw()                  // player taps the flap deck
/// try game.apply(.difference(rear: three, front: eight))
/// ```
public struct Game: Hashable, Codable, Sendable {
    public let config: GameConfig
    public private(set) var phase: Phase

    /// Face-down pipe cards; `last` is the face-up target card on top of the deck.
    public private(set) var pipeDeck: [Card]
    /// Cleared pipe cards; `last` is where the bird is now.
    public private(set) var pipeTrack: [Card]
    /// Face-down flap cards; `last` is the next card drawn.
    public private(set) var flapDeck: [Card]
    public private(set) var discard: [Card]
    public private(set) var hand: [Card]

    public private(set) var pipesCleared = 0
    /// Time limit of the current turn, or `nil` when untimed or not yet started.
    public private(set) var timeLimit: Double?
    /// Seconds left this turn, or `nil` when untimed or not yet started.
    public private(set) var timeRemaining: Double?

    /// How full the Turbo meter is, from 0 to 1. Three-card plays charge it and
    /// it drains while the clock runs.
    public private(set) var turboCharge: Double = 0
    /// Seconds the last play added to the next turn's clock.
    public private(set) var bonusTime: Double = 0

    public private(set) var score = Score()
    public private(set) var stats = GameStats()

    private var rng: SeededGenerator

    /// Shuffles, deals, and flips the first two pipe cards. The game starts in
    /// `.revealing`; call `startTurn()` to start the clock.
    ///
    /// - Parameter seed: fixes the shuffle for reproducible games. Omit for a random game.
    public init(config: GameConfig = .standard(), seed: UInt64? = nil) {
        precondition(config.pipeDeck.count >= 2, "The pipe deck needs at least 2 cards")
        precondition(config.handSize >= 1, "The hand size must be at least 1")
        precondition(config.maxHandSize.map { $0 > config.handSize } ?? true, "The hand limit must be above the hand size")
        self.config = config
        self.rng = seed.map(SeededGenerator.init(seed:)) ?? SeededGenerator()

        var pipes = config.pipeDeck.makeCards(firstID: 0)
        var flaps = config.flapDeck.makeCards(firstID: 10_000)
        flaps += (0..<max(0, config.wildCards)).map { Card(id: 20_000 + $0, value: Card.wildValue) }
        pipes.shuffle(using: &rng)
        flaps.shuffle(using: &rng)

        let dealt = min(config.handSize, flaps.count)
        hand = Array(flaps.suffix(dealt).reversed())
        flaps.removeLast(dealt)

        pipeTrack = [pipes.removeLast()]
        pipeDeck = pipes
        flapDeck = flaps
        discard = []
        phase = .revealing
    }

    /// Builds a game from explicit piles, for tests and puzzle setups.
    /// Arrays are bottom-to-top: `last` is the top card.
    public init(
        config: GameConfig = .standard(),
        pipeDeck: [Card],
        pipeTrack: [Card],
        flapDeck: [Card],
        hand: [Card],
        discard: [Card] = [],
        seed: UInt64 = 0
    ) {
        precondition(!pipeDeck.isEmpty && !pipeTrack.isEmpty, "Need a pipe deck top and a track top")
        self.config = config
        self.rng = SeededGenerator(seed: seed)
        self.pipeDeck = pipeDeck
        self.pipeTrack = pipeTrack
        self.flapDeck = flapDeck
        self.hand = hand
        self.discard = discard
        self.phase = .revealing
    }

    // MARK: - Reading the table

    /// The face-up pipe card on the deck: the gap the bird must reach.
    public var targetPipe: Card? { pipeDeck.last }
    /// The top of the pipe track: where the bird is now.
    public var currentPipe: Card? { pipeTrack.last }

    /// Target minus current. Positive flaps up, negative dives down.
    public var distance: Int? {
        guard let target = targetPipe, let current = currentPipe else { return nil }
        return target.value - current.value
    }

    /// Pipes left to clear, including the one showing.
    public var pipesRemaining: Int { pipeDeck.count }

    /// True if a draw would give a card (possibly after reshuffling the discard).
    public var canDraw: Bool { !flapDeck.isEmpty || !discard.isEmpty }

    /// True when the hand is at (or over) the limit.
    public var isHandFull: Bool { config.maxHandSize.map { hand.count >= $0 } ?? false }

    /// Every legal play for the current distance with the current hand.
    public var legalPlays: [Play] {
        guard let distance else { return [] }
        return Rules.legalPlays(distance: distance, hand: hand, config: config)
    }

    /// Whether any legal play exists right now.
    public var hasLegalPlay: Bool {
        guard let distance else { return false }
        return Rules.hasLegalPlay(distance: distance, hand: hand, config: config)
    }

    // MARK: - Actions

    /// Starts the turn for the pipe now showing: sets and starts the timer.
    @discardableResult
    public mutating func startTurn() -> [GameEvent] {
        guard phase == .revealing, let distance else { return [] }
        phase = .awaitingPlay
        stats.turns += 1
        stats.drawsThisTurn = 0
        // Turbo's free pipes don't make the clock any faster.
        timeLimit = config.timer.map { $0.limit(pipesCleared: pipesCleared - stats.turboPipes) + bonusTime }
        bonusTime = 0
        timeRemaining = timeLimit
        var events: [GameEvent] = [.turnStarted(distance: distance, timeLimit: timeLimit)]
        checkHandLimit(&events)
        checkStuck(&events)
        return events
    }

    /// Runs the turn clock. The clock keeps running while the player draws.
    /// Ends the game with `.timeout` when time runs out, unless untimed. Also
    /// drains the Turbo meter. Does nothing when not awaiting a play.
    @discardableResult
    public mutating func advanceTime(by seconds: Double) -> [GameEvent] {
        guard phase == .awaitingPlay else { return [] }
        if let turbo = config.turbo {
            turboCharge = max(0, turboCharge - turbo.drainPerSecond * seconds)
        }
        guard let remaining = timeRemaining else { return [] }
        let left = remaining - seconds
        if left <= 0 {
            timeRemaining = 0
            phase = .lost(.timeout)
            return [.lost(.timeout)]
        }
        timeRemaining = left
        return []
    }

    /// Draws one flap card into the hand. Allowed any time during a turn, even
    /// with a legal play in hand. If the flap deck is empty, the discard is
    /// shuffled to form a new one first. Reaching the hand limit with no legal
    /// play bursts the hand (see `GameEvent.handBurst`); at the limit with a
    /// legal play, drawing is refused with `GameError.handFull`.
    @discardableResult
    public mutating func draw() throws -> [GameEvent] {
        guard phase == .awaitingPlay else { throw GameError.notAwaitingPlay }
        guard !isHandFull else { throw GameError.handFull }
        var events: [GameEvent] = []
        guard let card = takeFromFlapDeck(into: &events) else { throw GameError.nothingToDraw }
        hand.append(card)
        stats.totalDraws += 1
        stats.drawsThisTurn += 1
        stats.maxDrawsInTurn = max(stats.maxDrawsInTurn, stats.drawsThisTurn)
        events.append(.drew(card))
        checkHandLimit(&events)
        checkStuck(&events)
        return events
    }

    /// Checks a play without changing anything. Throws the reason it is illegal.
    public func validate(_ play: Play) throws {
        guard phase == .awaitingPlay, let distance else { throw GameError.notAwaitingPlay }
        try Rules.validate(play, distance: distance, hand: hand, config: config)
    }

    public func isLegal(_ play: Play) -> Bool {
        (try? validate(play)) != nil
    }

    /// Plays cards to clear the current pipe. A refused play changes nothing
    /// except `stats.rejectedPlays`; the player has only lost time.
    @discardableResult
    public mutating func apply(_ play: Play) throws -> [GameEvent] {
        do {
            try validate(play)
        } catch {
            if phase == .awaitingPlay { stats.rejectedPlays += 1 }
            throw error
        }
        guard let distance else { throw GameError.notAwaitingPlay }

        var events: [GameEvent] = [.played(play)]

        // Played cards go to the discard.
        for card in play.cards {
            if let index = hand.firstIndex(of: card) { hand.remove(at: index) }
            discard.append(card)
        }

        // Points for the pipe.
        var points = config.scoring.perPipe
        score.pipePoints += config.scoring.perPipe
        if let remaining = timeRemaining {
            let timePoints = config.scoring.perSecondLeft * Int(remaining.rounded(.down))
            score.timePoints += timePoints
            points += timePoints
        }
        events.append(.pipeCleared(distance: distance, points: points))

        // Streaks and achievements.
        stats.noDrawStreak = stats.drawsThisTurn == 0 ? stats.noDrawStreak + 1 : 0
        stats.twoCardStreak = play.isMultiCard ? stats.twoCardStreak + 1 : 0
        if case .wild = play { stats.wildsPlayed += 1 }
        for achievement in earnedAchievements(play: play, distance: distance) {
            unlock(achievement, into: &events)
        }

        // The bird moves to the target pipe; the next one is revealed.
        pipeTrack.append(pipeDeck.removeLast())
        pipesCleared += 1
        timeLimit = nil
        timeRemaining = nil

        if hand.isEmpty, cleanHandsWins {
            win(.cleanHands, into: &events)
            return events
        }
        if hand.isEmpty {
            // Clean Hands: bonus, then a fresh hand, and the flight goes on.
            let bonus = config.scoring.cleanHandsBonus
            score.cleanHandsPoints += bonus
            stats.cleanHands += 1
            dealNewHand(into: &events)
            events.append(.cleanHands(bonus: bonus, newHand: hand))
        }
        rewardThreeCardPlay(play, into: &events)
        if pipeDeck.isEmpty {
            win(.courseCleared, into: &events)
        } else {
            phase = .revealing
        }
        return events
    }

    // MARK: - Private

    /// Whether emptying the hand right now wins the game.
    private var cleanHandsWins: Bool {
        switch config.cleanHandsWin {
        case .always: true
        case .withinDraws(let limit): stats.totalDraws <= limit
        case .never: false
        }
    }

    /// Three-card plays add time to the next turn and charge the Turbo meter.
    /// A full meter empties and clears the next few pipes for free.
    private mutating func rewardThreeCardPlay(_ play: Play, into events: inout [GameEvent]) {
        guard let turbo = config.turbo, play.cards.count == 3, !pipeDeck.isEmpty else { return }
        turboCharge = min(1, turboCharge + turbo.chargePerPlay)
        if turboCharge >= 1 {
            turboCharge = 0
            let count = min(turbo.pipes, pipeDeck.count)
            let passed = Array(pipeDeck.suffix(count).reversed())
            pipeDeck.removeLast(count)
            pipeTrack += passed
            pipesCleared += count
            stats.turbos += 1
            stats.turboPipes += count
            score.pipePoints += count * config.scoring.perPipe
            score.turboPoints += turbo.bonus
            events.append(.turbo(pipes: passed, points: count * config.scoring.perPipe + turbo.bonus))
        }
        if config.timer != nil, turbo.bonusSeconds > 0, !pipeDeck.isEmpty {
            bonusTime = turbo.bonusSeconds
            events.append(.timeBonus(seconds: turbo.bonusSeconds))
        }
    }

    /// Takes the top flap card, reshuffling the discard first if the deck is empty.
    private mutating func takeFromFlapDeck(into events: inout [GameEvent]) -> Card? {
        if flapDeck.isEmpty {
            guard !discard.isEmpty else { return nil }
            flapDeck = discard
            discard = []
            flapDeck.shuffle(using: &rng)
            stats.reshuffles += 1
            events.append(.reshuffled(cardCount: flapDeck.count))
        }
        return flapDeck.removeLast()
    }

    /// Replaces the hand with `handSize` cards from the flap deck.
    private mutating func dealNewHand(into events: inout [GameEvent]) {
        hand = []
        for _ in 0..<config.handSize {
            guard let card = takeFromFlapDeck(into: &events) else { break }
            hand.append(card)
        }
    }

    /// At the hand limit: with a legal play, says so; without one, the hand goes
    /// to the discard and a new one is dealt. The turn and its clock carry on,
    /// and the new cards don't count as draws.
    private mutating func checkHandLimit(_ events: inout [GameEvent]) {
        guard phase == .awaitingPlay, isHandFull else { return }
        guard !hasLegalPlay else {
            events.append(.handFull)
            return
        }
        let burst = hand
        discard += burst
        stats.handBursts += 1
        dealNewHand(into: &events)
        events.append(.handBurst(discarded: burst, newHand: hand))
    }

    private func earnedAchievements(play: Play, distance: Int) -> [Achievement] {
        let thresholds = config.achievements
        var earned: [Achievement] = []
        if stats.noDrawStreak >= thresholds.noDrawsStreak { earned.append(.noDraws) }
        if distance == 0, case .difference = play { earned.append(.shedPair) }
        if let remaining = timeRemaining, remaining < thresholds.clutchSeconds { earned.append(.clutch) }
        if abs(distance) >= thresholds.bigFlapDistance { earned.append(.bigFlap) }
        if stats.twoCardStreak >= thresholds.twoCardStreak { earned.append(.twoCardStreak) }
        if distance < 0, case .difference = play { earned.append(.deepDive) }
        return earned
    }

    private mutating func unlock(_ achievement: Achievement, into events: inout [GameEvent]) {
        guard !score.achievements.contains(achievement) else { return }
        score.achievements.insert(achievement)
        let points = config.scoring.achievementBonus[achievement, default: 0]
        score.achievementPoints += points
        events.append(.achievementUnlocked(achievement, points: points))
    }

    private mutating func win(_ reason: WinReason, into events: inout [GameEvent]) {
        let bonus = switch reason {
        case .courseCleared: config.scoring.courseClearBonus
        case .cleanHands: config.scoring.cleanHandsBonus
        }
        score.winBonus = bonus
        phase = .won(reason)
        events.append(.won(reason, bonus: bonus))
    }

    /// Loses the game if no play is possible and there is nothing left to draw.
    private mutating func checkStuck(_ events: inout [GameEvent]) {
        guard phase == .awaitingPlay, !canDraw, !hasLegalPlay else { return }
        phase = .lost(.outOfCards)
        events.append(.lost(.outOfCards))
    }
}
