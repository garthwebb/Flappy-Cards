import Foundation
import Observation
import FlappyCardsCore

/// How the cards in the play area are arranged.
enum PlayLayout: Equatable {
    /// Cards sit apart: their values add.
    case spread
    /// The second card sits on top of the first: rear (index 0) minus front (index 1).
    case stacked
}

/// Owns one game and everything the screen needs around it: the cards in the
/// play area, drag state, and the queue of events for the flight scene.
///
/// The flight scene drives the clock: it calls `tick(_:)` every frame and
/// drains `takeSceneEvents()` to animate clears and crashes. SwiftUI views read
/// `table` (a snapshot that only changes on real moves, not every frame) and
/// `timeFraction` for the timer bar.
@Observable
final class GameModel {
    let id = UUID()
    let difficulty: Difficulty

    /// The live engine state. Not observed directly, so the clock running every
    /// frame doesn't redraw the whole table. Views read `table` instead.
    @ObservationIgnored private(set) var game: Game
    /// Bumped on every move that changes what the table shows.
    private(set) var revision = 0

    /// The engine state, for views. Reading it subscribes to real moves only.
    var table: Game {
        _ = revision
        return game
    }

    /// Time left as a fraction of the turn's limit (1 = full, 0 = out).
    private(set) var timeFraction: Double = 1
    private(set) var secondsLeft: Double?

    // Play area.
    private(set) var playArea: [Card] = []
    private(set) var layout: PlayLayout = .spread

    // Dragging. Locations are in the "table" coordinate space.
    private(set) var dragging: Card?
    private(set) var dragLocation: CGPoint = .zero
    @ObservationIgnored var playAreaFrame: CGRect = .zero
    @ObservationIgnored var playAreaCardFrames: [Int: CGRect] = [:]

    // Feedback triggers (counters, so views can react to every change).
    private(set) var shakeCount = 0
    private(set) var flapCount = 0
    private(set) var crashCount = 0
    private(set) var drawCount = 0

    /// A short message such as an achievement, shown briefly over the scene.
    private(set) var banner: String?
    @ObservationIgnored private var bannerToken = 0

    /// True once the end animation has played and the results card should show.
    private(set) var showResults = false

    /// After a timeout crash: a play the hand could have made. The hand pops
    /// these cards up and highlights them before the results card shows.
    private(set) var missedPlay: Play?
    var missedCardIDs: Set<Int> { Set(missedPlay?.cards.map(\.id) ?? []) }

    /// Events the flight scene still has to animate.
    @ObservationIgnored private var sceneEvents: [GameEvent] = []

    init(difficulty: Difficulty, seed: UInt64? = nil) {
        self.difficulty = difficulty
        self.game = Game(config: .standard(difficulty), seed: seed)
    }

    // MARK: - Reading

    /// Hand cards not currently in the play area, smallest first.
    var handCards: [Card] {
        let inPlay = Set(playArea.map(\.id))
        return table.hand
            .filter { !inPlay.contains($0.id) }
            .sorted { (sortKey($0), $0.id) < (sortKey($1), $1.id) }
    }

    /// Wilds sort to the right end of the hand.
    private func sortKey(_ card: Card) -> Int { card.isWild ? Int.max : card.value }

    /// The play the cards in the play area make right now, if any.
    var currentPlay: Play? {
        switch playArea.count {
        case 1: playArea[0].isWild ? .wild(playArea[0]) : .single(playArea[0])
        case 2: layout == .stacked
            ? .difference(rear: playArea[0], front: playArea[1])
            : .sum(playArea[0], playArea[1])
        default: nil
        }
    }

    var isPlaying: Bool { table.phase == .awaitingPlay }

    /// The pass button shows on a zero distance.
    var canPass: Bool { isPlaying && table.distance == 0 }

    // MARK: - Clock and scene hooks (called by FlightScene)

    /// Runs the turn clock. Called every frame by the flight scene.
    func tick(_ dt: Double) {
        guard game.phase == .awaitingPlay else { return }
        let events = game.advanceTime(by: dt)
        updateClock()
        if !events.isEmpty { handle(events) }
    }

    /// Hands the scene the events it still has to animate.
    func takeSceneEvents() -> [GameEvent] {
        defer { sceneEvents.removeAll() }
        return sceneEvents
    }

    /// The scene finished showing the pipes: start the clock.
    func sceneReadyForTurn() {
        if game.phase.isOver {
            finishGame()
            return
        }
        guard game.phase == .revealing else { return }
        let events = game.startTurn()
        handle(events)
        // Cards dropped during the animation count as soon as the turn starts.
        evaluatePlayArea()
    }

    /// The scene finished its crash or victory animation. When the player had
    /// a play in hand, hold the results a moment so the highlighted cards show.
    func finishGame() {
        guard !showResults else { return }
        guard missedPlay != nil else {
            showResults = true
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            self?.showResults = true
        }
    }

    // MARK: - Player actions

    func draw() {
        guard game.phase == .awaitingPlay else { return }
        do {
            let events = try game.draw()
            drawCount += 1
            handle(events)
        } catch {
            shakeCount += 1
        }
    }

    func pass() {
        guard game.phase == .awaitingPlay else { return }
        if let events = try? game.apply(.pass) {
            returnAllToHand()
            handle(events)
        }
    }

    /// Tap a hand card: drop it into the play area, apart from any card there.
    func tapHandCard(_ card: Card) {
        guard !game.phase.isOver, playArea.count < 2 else { return }
        playArea.append(card)
        layout = .spread
        evaluatePlayArea()
    }

    /// Tap a card in the play area to send it back to the hand. (With only the
    /// size of the jump mattering, the order of a stacked pair never matters.)
    func tapPlayAreaCard(_ card: Card) {
        guard !game.phase.isOver else { return }
        playArea.removeAll { $0.id == card.id }
        layout = .spread
    }

    func returnAllToHand() {
        playArea = []
        layout = .spread
    }

    func dragChanged(_ card: Card, to location: CGPoint) {
        guard !game.phase.isOver else { return }
        dragging = card
        dragLocation = location
    }

    /// Dropping a card: on top of a card in the play area stacks it (difference),
    /// elsewhere in the play area spreads it (sum), outside returns it to the hand.
    func dragEnded(_ card: Card, at location: CGPoint) {
        dragging = nil
        guard !game.phase.isOver else { return }
        let fromPlayArea = playArea.contains(card)
        let inArea = playAreaFrame.insetBy(dx: -12, dy: -24).contains(location)

        guard inArea else {
            if fromPlayArea {
                playArea.removeAll { $0.id == card.id }
                layout = .spread
            }
            return
        }

        let others = playArea.filter { $0.id != card.id }
        if others.count >= 2 { return } // Play area full; the card snaps back.

        if let other = others.first {
            let otherFrame = playAreaCardFrames[other.id] ?? .zero
            if otherFrame.insetBy(dx: -8, dy: -8).contains(location) {
                playArea = [other, card]
                layout = .stacked
            } else {
                playArea = location.x < otherFrame.midX ? [card, other] : [other, card]
                layout = .spread
            }
        } else {
            playArea = [card]
            layout = .spread
        }
        evaluatePlayArea()
    }

    // MARK: - Private

    /// Auto resolve: a play that matches the distance goes through at once.
    /// Two cards that don't match shake and stay put.
    private func evaluatePlayArea() {
        guard game.phase == .awaitingPlay, let play = currentPlay else { return }
        if game.isLegal(play), let events = try? game.apply(play) {
            playArea = []
            layout = .spread
            handle(events)
        } else if playArea.count == 2 {
            shakeCount += 1
        }
    }

    private func updateClock() {
        if let left = game.timeRemaining, let limit = game.timeLimit, limit > 0 {
            let fraction = max(0, min(1, left / limit))
            // Avoid redrawing the bar for invisible changes.
            if abs(fraction - timeFraction) > 0.002 || fraction == 0 { timeFraction = fraction }
            if secondsLeft.map({ Int($0.rounded(.up)) }) != Int(left.rounded(.up)) { secondsLeft = left }
        } else if game.phase == .awaitingPlay {
            timeFraction = 1
            secondsLeft = nil
        }
    }

    private func handle(_ events: [GameEvent]) {
        for event in events {
            switch event {
            case .turnStarted:
                timeFraction = 1
                updateClock()
            case .pipeCleared:
                flapCount += 1
                sceneEvents.append(event)
            case .won:
                sceneEvents.append(event)
            case .lost(let reason):
                crashCount += 1
                dragging = nil
                if reason == .timeout {
                    missedPlay = Self.simplestPlay(game.legalPlays)
                    if missedPlay != nil { returnAllToHand() }
                }
                sceneEvents.append(event)
            case .achievementUnlocked(let achievement, let points):
                showBanner("\(achievement.displayName)! +\(points)")
            case .reshuffled(let count):
                showBanner("Reshuffled \(count) cards")
            case .drew, .played:
                break
            }
        }
        revision += 1
    }

    /// The easiest play to see: numbered cards before wilds, fewer cards first.
    private static func simplestPlay(_ plays: [Play]) -> Play? {
        plays
            .filter { if case .pass = $0 { false } else { true } }
            .min { a, b in
                let wildA = a.cards.contains(where: \.isWild), wildB = b.cards.contains(where: \.isWild)
                if wildA != wildB { return !wildA }
                return a.cards.count < b.cards.count
            }
    }

    private func showBanner(_ text: String) {
        banner = text
        bannerToken += 1
        let token = bannerToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            guard let self, self.bannerToken == token else { return }
            self.banner = nil
        }
    }
}

extension Achievement {
    var displayName: String {
        switch self {
        case .noDraws: "No Draws"
        case .shedPair: "Shed a Pair"
        case .clutch: "Clutch"
        case .bigFlap: "Big Flap"
        case .twoCardStreak: "Two-Card Streak"
        case .deepDive: "Deep Dive"
        }
    }
}

extension Play {
    /// How the play reads to a person under size-only rules: "8 \u{2212} 3",
    /// "2 + 3", "5", or "Wild".
    var displayText: String {
        switch self {
        case .single(let card), .negativeSingle(let card): "\(card.value)"
        case .sum(let a, let b): "\(a.value) + \(b.value)"
        case .difference(let a, let b): "\(max(a.value, b.value)) \u{2212} \(min(a.value, b.value))"
        case .wild: "Wild"
        case .pass: "Pass"
        }
    }
}

extension Int {
    /// "+5", "-3", "0" with a real minus sign.
    var signed: String {
        if self > 0 { return "+\(self)" }
        if self < 0 { return "\u{2212}\(-self)" }
        return "0"
    }
}
