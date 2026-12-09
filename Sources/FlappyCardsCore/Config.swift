/// Everything tunable about a game. Defaults match docs/RULES.md (v0).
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
    /// Turn timer. `nil` means untimed (useful for simulations and tests).
    public var timer: TimerConfig?
    /// Point values.
    public var scoring: ScoringConfig
    /// Thresholds for achievements.
    public var achievements: AchievementConfig
    /// When true, a single card may also be played as a negative value.
    /// The rules say singles are positive only; Garth is open to changing that.
    public var allowNegativeSingles: Bool

    public init(
        pipeDeck: DeckComposition = .uniform(maxValue: 10, copies: 2),
        flapDeck: DeckComposition = .uniform(maxValue: 15, copies: 4),
        handSize: Int = 7,
        timer: TimerConfig? = Difficulty.normal.timer,
        scoring: ScoringConfig = ScoringConfig(),
        achievements: AchievementConfig = AchievementConfig(),
        allowNegativeSingles: Bool = false
    ) {
        self.pipeDeck = pipeDeck
        self.flapDeck = flapDeck
        self.handSize = handSize
        self.timer = timer
        self.scoring = scoring
        self.achievements = achievements
        self.allowNegativeSingles = allowNegativeSingles
    }

    /// The default rules with a difficulty's timer.
    public static func standard(_ difficulty: Difficulty = .normal) -> GameConfig {
        GameConfig(timer: difficulty.timer)
    }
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
        case .easy: TimerConfig(start: 12, step: 0.3, floor: 6)
        case .normal: TimerConfig(start: 10, step: 0.4, floor: 4)
        case .hard: TimerConfig(start: 8, step: 0.4, floor: 3)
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
    /// Bonus for winning by emptying the hand ("Clean Hands").
    public var cleanHandsBonus: Int
    /// One-off bonus for each achievement. Missing entries score 0.
    public var achievementBonus: [Achievement: Int]

    public init(
        perPipe: Int = 100,
        perSecondLeft: Int = 10,
        courseClearBonus: Int = 1_000,
        cleanHandsBonus: Int = 2_000,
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
