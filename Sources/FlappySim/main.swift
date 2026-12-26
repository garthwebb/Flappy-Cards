import FlappyCardsCore
import Foundation

// Monte Carlo comparison of rule sets. Run with:
//   swift run -c release FlappySim [games]
//
// A greedy bot plays every game untimed: it makes the play that sheds the
// most cards (wilds only as a last resort), otherwise draws. We then estimate
// how often a human would run out of time, assuming a turn takes
// `thinkSeconds` plus `secondsPerDraw` for each card drawn. The Turbo meter
// drains by the same estimate.

let games = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 5_000
let thinkSeconds = 5.0
let secondsPerDraw = 1.5

struct Result {
    var turns = 0, playableAtStart = 0, draws = 0, outOfCards = 0
    var handAtStart = 0
    var pipes = 0
    var handsEmptied = 0
    var cleanHands = 0, courseCleared = 0, wildsPlayed = 0
    var handBursts = 0
    var turbos = 0
    var drawsPerTurn: [Int] = []
    var turnIndexDraws: [(pipes: Int, draws: Int, bonus: Double)] = []  // pipes cleared before the turn (without Turbo's), draws, bonus seconds
    var gameStarts: [Int] = []  // index into turnIndexDraws where each game starts
}

func simulate(_ config: GameConfig) throws -> Result {
    var result = Result()
    for seed in 0..<games {
        var game = Game(config: config, seed: UInt64(seed))
        var drawsThisTurn = 0
        var bonusSeconds = 0.0
        result.gameStarts.append(result.turnIndexDraws.count)
        while !game.phase.isOver {
            if game.phase == .revealing {
                game.startTurn()
                game.advanceTime(by: thinkSeconds)
                result.turns += 1
                result.handAtStart += game.hand.count
                drawsThisTurn = 0
                if game.hasLegalPlay && !game.hand.allSatisfy(\.isWild) {
                    if game.legalPlays.contains(where: { if case .wild = $0 { false } else { true } }) {
                        result.playableAtStart += 1
                    }
                }
                continue
            }
            let plays = game.legalPlays
            let normal = plays.filter { if case .wild = $0 { false } else { true } }
            // Wilds only when there is no other play: a wild beats drawing.
            if let play = normal.max(by: { $0.cards.count < $1.cards.count }) ?? plays.first {
                let before = game.pipesCleared - game.stats.turboPipes
                try game.apply(play)
                result.drawsPerTurn.append(drawsThisTurn)
                result.turnIndexDraws.append((before, drawsThisTurn, bonusSeconds))
                bonusSeconds = play.cards.count == 3 ? config.turbo?.bonusSeconds ?? 0 : 0
            } else if game.canDraw {
                try game.draw()
                game.advanceTime(by: secondsPerDraw)
                drawsThisTurn += 1
                result.draws += 1
            } else {
                break
            }
        }
        switch game.phase {
        case .won(.cleanHands): result.cleanHands += 1; result.handsEmptied += 1
        case .won(.courseCleared): result.courseCleared += 1
        case .lost(.outOfCards): result.outOfCards += 1
        default: break
        }
        result.turbos += game.stats.turbos
        result.wildsPlayed += game.stats.wildsPlayed
        result.pipes += game.pipesCleared
        result.handBursts += game.stats.handBursts
        result.handsEmptied += game.stats.cleanHands
    }
    return result
}

func pct(_ a: Int, _ b: Int) -> String {
    let value = b == 0 ? 0 : 100 * Double(a) / Double(b)
    return String(Int(value.rounded())) + "%"
}

func timeoutRate(_ result: Result, _ timer: TimerConfig) -> String {
    let late = result.turnIndexDraws.filter { turn in
        thinkSeconds + secondsPerDraw * Double(turn.draws) > timer.limit(pipesCleared: turn.pipes) + turn.bonus
    }.count
    return pct(late, result.turnIndexDraws.count)
}

/// Share of games in which no turn would run out of time.
func survivalRate(_ result: Result, _ timer: TimerConfig) -> String {
    let bounds = result.gameStarts + [result.turnIndexDraws.count]
    var survived = 0
    for g in 0..<result.gameStarts.count {
        let turns = result.turnIndexDraws[bounds[g]..<bounds[g + 1]]
        if !turns.contains(where: { thinkSeconds + secondsPerDraw * Double($0.draws) > timer.limit(pipesCleared: $0.pipes) + $0.bonus }) {
            survived += 1
        }
    }
    return pct(survived, result.gameStarts.count)
}

let oldTimers = [
    "easy": TimerConfig(start: 12, step: 0.3, floor: 6),
    "normal": TimerConfig(start: 10, step: 0.4, floor: 4),
    "hard": TimerConfig(start: 8, step: 0.4, floor: 3),
]

let newTimers = Dictionary(uniqueKeysWithValues: Difficulty.allCases.map { ($0.rawValue, $0.timer) })

let setups: [(String, GameConfig, [String: TimerConfig])] = [
    ("v0: signed, 2 cards, no wilds", .v0(), oldTimers),
    ("size only, 2 cards, 4 wilds, empty hand wins", GameConfig(timer: nil, maxCardsPerPlay: 2, cleanHandsWin: .always), newTimers),
    ("size only, 3 cards, 4 wilds, empty hand wins", GameConfig(timer: nil, cleanHandsWin: .always), newTimers),
    ("size only, 3 cards, no wilds, new hand", GameConfig(timer: nil, wildCards: 0), newTimers),
    ("v1: size only, 3 cards, 4 wilds, new hand", GameConfig(timer: nil), newTimers),
] + Level.allCases.map { level in
    var config = level.config
    config.timer = nil
    return ("Level \(level.rawValue)", config, Dictionary(uniqueKeysWithValues: ["easy", "normal", "hard"].map { ($0, level.pace.timer) }))
}

print("\(games) games per setup. Timeout estimate: \(thinkSeconds) s to think + \(secondsPerDraw) s per draw.")
print("| Setup | Playable without drawing | Draws/turn | Turns with 3+ draws | Out of cards | Clean Hands wins | Hands emptied/game | Wilds/game | Turbos/game | Avg hand | Pipes/game | Late turns easy / normal / hard | Games survived easy / normal / hard |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
for (name, config, timers) in setups {
    let r = try simulate(config)
    let heavy = r.drawsPerTurn.filter { $0 >= 3 }.count
    let late = ["easy", "normal", "hard"].map { timeoutRate(r, timers[$0]!) }.joined(separator: " / ")
    let survive = ["easy", "normal", "hard"].map { survivalRate(r, timers[$0]!) }.joined(separator: " / ")
    let dpt = Double(r.draws) / Double(max(1, r.turns))
    let wpg = Double(r.wildsPlayed) / Double(games)
    print("| \(name) | \(pct(r.playableAtStart, r.turns)) | \(String(format: "%.2f", dpt)) | \(pct(heavy, r.drawsPerTurn.count)) | \(pct(r.outOfCards, games)) | \(pct(r.cleanHands, games)) | \(String(format: "%.1f", Double(r.handsEmptied) / Double(games))) | \(String(format: "%.1f", wpg)) | \(String(format: "%.2f", Double(r.turbos) / Double(games))) | \(String(format: "%.1f", Double(r.handAtStart) / Double(max(1, r.turns)))) | \(String(format: "%.1f", Double(r.pipes) / Double(games))) | \(late) | \(survive) |")
}

print("")
print("Level 2: share of games won by emptying the hand, by draw limit")
for limit in [4, 6, 8, 10, 12, 15] {
    var config = Level.two.config
    config.timer = nil
    config.cleanHandsWin = .withinDraws(limit)
    let r = try simulate(config)
    print("- \(limit) draws: \(pct(r.cleanHands, games)) (pipes/game \(String(format: "%.1f", Double(r.pipes) / Double(games))))")
}

print("")
print("Hand limit: times per game a full hand with no play is thrown away, by limit")
print("| Limit | Level 1 | Level 2 | Level 3 |")
print("|---|---|---|---|")
for limit in [8, 9, 10, 11, 12, 14] {
    let rates = try Level.allCases.map { level in
        var config = level.config
        config.timer = nil
        config.maxHandSize = limit
        return String(format: "%.3f", Double(try simulate(config).handBursts) / Double(games))
    }
    print("| \(limit) | \(rates.joined(separator: " | ")) |")
}

print("")
print("Turbo on level 3: how often it fires, and turns played by hand, by charge per three-card play")
for charge in [0.35, 0.4, 0.45, 0.5] {
    var config = Level.three.config
    config.timer = nil
    config.turbo?.chargePerPlay = charge
    let r = try simulate(config)
    print("- \(charge): \(String(format: "%.2f", Double(r.turbos) / Double(games))) Turbos/game, \(String(format: "%.1f", Double(r.turns) / Double(games))) turns/game")
}

print("")
print("Level 2 goal met, with and without Turbo")
for turbo in [TurboConfig(), nil] {
    var config = Level.two.config
    config.timer = nil
    config.turbo = turbo
    let r = try simulate(config)
    print("- \(turbo == nil ? "without" : "with"): \(pct(r.cleanHands, games))")
}
