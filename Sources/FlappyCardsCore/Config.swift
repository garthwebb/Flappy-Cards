/// Everything tunable about a game. Defaults match docs/RULES.md (v1).
///
/// Values marked [tune] in the rules are meant to be swept by the simulator,
/// so every one of them lives here rather than in the engine.
public struct GameConfig: Hashable, Codable, Sendable {
    /// The pipe deck (the course). Default: 1...10, 2 copies each.
    public var pipeDeck: DeckComposition
    /// The flap deck (the player's cards). Default: 1...15, 4 copies each.
    public var flapDeck: DeckComposition
    /// Cards dealt at the start. Default 7.
    public var handSize: Int
    /// Most cards the hand can hold. Default 10. [tune] Reaching it with no
    /// legal play discards the hand and deals `handSize` new cards; with a legal
    /// play, drawing is refused until cards are played. `nil` means no limit.
    public var maxHandSize: Int?
    /// Turn timer. `nil` means untimed (useful for simulations and tests).
    public var timer: TimerConfig?
    /// Point values.
    public var scoring: ScoringConfig
    /// Thresholds for achievements.
    public var achievements: AchievementConfig
    /// When true, a single card may also be played as a negative value.
    /// Only matters with `DistanceRule.signed`.
    public var allowNegativeSingles: Bool
    /// Whether the player must match the flap's direction or only its size.
    public var distanceRule: DistanceRule
    /// Wild cards shuffled into the flap deck. A wild played on its own
    /// clears any pipe.
    public var wildCards: Int
    /// Most cards in one play: 2 (v0) or 3 (three spread, a stack of three,
    /// or a stack of two plus a card apart).
    public var maxCardsPerPlay: Int
    /// Whether emptying the hand wins. When it doesn't, it scores the Clean
    /// Hands bonus and deals a fresh hand, and the flight goes on.
    public var cleanHandsWin: CleanHandsWin
    /// Rewards for three-card plays: extra clock time and the Turbo meter.
    /// `nil` turns them off. Never comes up when `maxCardsPerPlay` is 2.
    public var turbo: TurboConfig?

    public init(
        pipeDeck: DeckComposition = .uniform(maxValue: 10, copies: 2),
        flapDeck: DeckComposition = .uniform(maxValue: 15, copies: 4),
        handSize: Int = 7,
        maxHandSize: Int? = 10,
        timer: TimerConfig? = Difficulty.normal.timer,
        scoring: ScoringConfig = ScoringConfig(),
        achievements: AchievementConfig = AchievementConfig(),
        allowNegativeSingles: Bool = false,
        distanceRule: DistanceRule = .magnitude,
        wildCards: Int = 4,
        maxCardsPerPlay: Int = 3,
        cleanHandsWin: CleanHandsWin = .never,
        turbo: TurboConfig? = TurboConfig()
    ) {
        self.pipeDeck = pipeDeck
        self.flapDeck = flapDeck
        self.handSize = handSize
        self.maxHandSize = maxHandSize
        self.timer = timer
        self.scoring = scoring
        self.achievements = achievements
        self.allowNegativeSingles = allowNegativeSingles
        self.distanceRule = distanceRule
        self.wildCards = wildCards
        self.maxCardsPerPlay = maxCardsPerPlay
        self.cleanHandsWin = cleanHandsWin
        self.turbo = turbo
    }

    /// The rules as first written (v0): signed distances, no wild cards, two cards at most, no hand limit.
    public static func v0(timer: TimerConfig? = nil) -> GameConfig {
        GameConfig(
            maxHandSize: nil,
            timer: timer,
            scoring: ScoringConfig(cleanHandsBonus: 2_000),
            distanceRule: .signed,
            wildCards: 0,
            maxCardsPerPlay: 2,
            cleanHandsWin: .always,
            turbo: nil
        )
    }

    /// Whether a play worth `value` clears a pipe `distance` away.
    public func matches(_ value: Int, distance: Int) -> Bool {
        switch distanceRule {
        case .signed: value == distance
        case .magnitude: abs(value) == abs(distance)
        }
    }

    /// The default rules with a difficulty's timer.
    public static func standard(_ difficulty: Difficulty = .normal) -> GameConfig {
        GameConfig(timer: difficulty.timer)
    }
}

public enum CleanHandsWin: Hashable, Codable, Sendable {
    /// Emptying the hand always wins (v0, level 1).
    case always
    /// Emptying the hand wins if no more than this many cards were drawn
    /// over the whole game (level 2). Otherwise it's a bonus and a new hand.
    case withinDraws(Int)
    /// Emptying the hand is a bonus and a new hand; only the course wins (level 3).
    case never
}

/// Rewards for clearing a pipe with a three-card play: more time on the next
/// turn, and charge for the Turbo meter. The meter drains while the clock runs.
/// Filling it empties it and shoots the bird through the next few pipes for a bonus.
public struct TurboConfig: Hashable, Codable, Sendable {
    /// Seconds added to the next turn's clock.
    public var bonusSeconds: Double
    /// Share of the meter one three-card play fills (1 = the whole meter).
    public var chargePerPlay: Double
    /// Share of the meter lost per second of turn time.
    public var drainPerSecond: Double
    /// Pipes the bird shoots through when the meter fills.
    public var pipes: Int
    /// Points for filling the meter, on top of the points for each pipe.
    public var bonus: Int

    public init(bonusSeconds: Double = 5, chargePerPlay: Double = 0.45, drainPerSecond: Double = 1.0 / 60,
                pipes: Int = 3, bonus: Int = 500) {
        self.bonusSeconds = bonusSeconds
        self.chargePerPlay = chargePerPlay
        self.drainPerSecond = drainPerSecond
        self.pipes = pipes
        self.bonus = bonus
    }
}

public enum DistanceRule: String, Hashable, Codable, Sendable {
    /// The play must equal the signed distance: diving needs a negative value.
    case signed
    /// The play only needs the size of the distance; the bird already knows
    /// which way to go. 8 to 3 needs 5, made any way (3 + 2, 8 - 3, 3 - 8...).
    case magnitude
}

/// The turn timer starts at `start` seconds and shrinks by `step` for each
/// pipe cleared, never going below `floor`.
public struct TimerConfig: Hashable, Codable, Sendable {
    public var start: Double
    public var step: Double
    public var floor: Double

    public init(start: Double, step: Double, floor: Double) {
        self.start = start
        self.step = step
        self.floor = floor
    }

    /// Time limit for the turn after `pipesCleared` pipes have been cleared.
    public func limit(pipesCleared: Int) -> Double {
        Swift.max(floor, start - step * Double(pipesCleared))
    }
}

public enum Difficulty: String, CaseIterable, Codable, Sendable {
    case easy, normal, hard

    public var timer: TimerConfig {
        switch self {
        case .easy: TimerConfig(start: 25, step: 0.7, floor: 12)
        case .normal: TimerConfig(start: 20, step: 0.6, floor: 9)
        case .hard: TimerConfig(start: 15, step: 0.5, floor: 6)
        }
    }
}

public struct ScoringConfig: Hashable, Codable, Sendable {
    /// Points for each pipe cleared.
    public var perPipe: Int
    /// Points per whole second left on the clock when a pipe is cleared.
    public var perSecondLeft: Int
    /// Bonus for winning by clearing the course.
    public var courseClearBonus: Int
    /// Bonus for emptying the hand ("Clean Hands"): a win in v0, a mid-game bonus in v1.
    public var cleanHandsBonus: Int
    /// One-off bonus for each achievement. Missing entries score 0.
    public var achievementBonus: [Achievement: Int]

    public init(
        perPipe: Int = 100,
        perSecondLeft: Int = 10,
        courseClearBonus: Int = 1_000,
        cleanHandsBonus: Int = 500,
        achievementBonus: [Achievement: Int] = Dictionary(uniqueKeysWithValues: Achievement.allCases.map { ($0, 250) })
    ) {
        self.perPipe = perPipe
        self.perSecondLeft = perSecondLeft
        self.courseClearBonus = courseClearBonus
        self.cleanHandsBonus = cleanHandsBonus
        self.achievementBonus = achievementBonus
    }
}

public struct AchievementConfig: Hashable, Codable, Sendable {
    /// Pipes in a row without drawing for "No Draws".
    public var noDrawsStreak: Int
    /// Seconds left under which a clear counts as "Clutch".
    public var clutchSeconds: Double
    /// Absolute distance at or above which a clear counts as "Big Flap".
    public var bigFlapDistance: Int
    /// Pipes in a row cleared with two-card plays for "Two-Card Streak".
    public var twoCardStreak: Int

    public init(noDrawsStreak: Int = 5, clutchSeconds: Double = 1, bigFlapDistance: Int = 8, twoCardStreak: Int = 5) {
        self.noDrawsStreak = noDrawsStreak
        self.clutchSeconds = clutchSeconds
        self.bigFlapDistance = bigFlapDistance
        self.twoCardStreak = twoCardStreak
    }
}
