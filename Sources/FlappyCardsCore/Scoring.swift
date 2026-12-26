/// One-off achievements from docs/RULES.md. Each unlocks at most once per game.
public enum Achievement: String, CaseIterable, Codable, Sendable {
    /// Clear N pipes in a row without drawing.
    case noDraws
    /// Use a zero distance to shed a matched pair.
    case shedPair
    /// Clear a pipe with under 1 second left.
    case clutch
    /// Clear a distance of 8 or more in either direction.
    case bigFlap
    /// Clear N pipes in a row with two-card plays.
    case twoCardStreak
    /// Clear a negative distance using a difference play.
    case deepDive
}

/// The running score, split by source so the results screen can show it.
public struct Score: Hashable, Codable, Sendable {
    /// Points for pipes cleared.
    public internal(set) var pipePoints = 0
    /// Points for time left on the clock at each clear.
    public internal(set) var timePoints = 0
    /// Clean Hands bonuses earned mid-game (when emptying the hand deals a new one).
    public internal(set) var cleanHandsPoints = 0
    /// Bonuses for filling the Turbo meter (its pipes count in `pipePoints`).
    public internal(set) var turboPoints = 0
    /// Bonus for the way the game was won (0 until won).
    public internal(set) var winBonus = 0
    /// Bonus points from achievements.
    public internal(set) var achievementPoints = 0
    /// Achievements unlocked this game.
    public internal(set) var achievements: Set<Achievement> = []

    public init() {}

    public var total: Int { pipePoints + timePoints + cleanHandsPoints + turboPoints + winBonus + achievementPoints }
}

/// Counters the engine keeps for streaks, and the simulator reads for metrics.
public struct GameStats: Hashable, Codable, Sendable {
    /// Turns started.
    public internal(set) var turns = 0
    /// Cards drawn over the whole game (not counting the deal).
    public internal(set) var totalDraws = 0
    /// Cards drawn in the current turn.
    public internal(set) var drawsThisTurn = 0
    /// Most cards drawn in any one turn.
    public internal(set) var maxDrawsInTurn = 0
    /// Times the discard was shuffled into a new flap deck.
    public internal(set) var reshuffles = 0
    /// Pipes cleared in a row without drawing.
    public internal(set) var noDrawStreak = 0
    /// Pipes cleared in a row with two-card plays.
    public internal(set) var twoCardStreak = 0
    /// Plays refused (wrong value, bad cards). They cost only time.
    public internal(set) var rejectedPlays = 0
    /// Times the hand was emptied and dealt again.
    public internal(set) var cleanHands = 0
    /// Times a full hand with no play was thrown away and dealt again.
    public internal(set) var handBursts = 0
    /// Wild cards played.
    public internal(set) var wildsPlayed = 0
    /// Times the Turbo meter filled.
    public internal(set) var turbos = 0
    /// Pipes cleared for free by Turbo.
    public internal(set) var turboPipes = 0

    public init() {}
}
