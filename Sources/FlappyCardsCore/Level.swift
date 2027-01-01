/// The game's levels. Each one unlocks the next when its goal is met.
///
/// 1. Two cards per play; emptying your hand wins.
/// 2. Three cards per play; emptying your hand wins only if you drew no more
///    than `levelTwoDrawLimit` cards on the way. Doing that unlocks level 3.
/// 3. Three cards per play; emptying your hand deals a new one, and only
///    clearing the whole course wins.
public enum Level: Int, CaseIterable, Codable, Sendable, Comparable {
    case one = 1, two, three

    /// Most cards you may draw over a level 2 game and still win by emptying your hand. [tune]
    public static let levelTwoDrawLimit = 8

    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }

    public var next: Level? { Level(rawValue: rawValue + 1) }

    /// Turn timer pace for the level.
    public var pace: Difficulty {
        switch self {
        case .one: .easy
        case .two, .three: .normal
        }
    }

    public var config: GameConfig {
        switch self {
        case .one:
            GameConfig(timer: pace.timer, maxCardsPerPlay: 2, cleanHandsWin: .always)
        case .two:
            GameConfig(timer: pace.timer, maxCardsPerPlay: 3, cleanHandsWin: .withinDraws(Level.levelTwoDrawLimit))
        case .three:
            GameConfig(timer: pace.timer, maxCardsPerPlay: 3, cleanHandsWin: .never)
        }
    }

    /// Whether a finished game meets this level's goal (and unlocks the next).
    public func goalMet(by phase: Phase) -> Bool {
        switch (self, phase) {
        case (.one, .won): true
        case (.two, .won(.cleanHands)): true
        case (.three, .won(.courseCleared)): true
        default: false
        }
    }
}
