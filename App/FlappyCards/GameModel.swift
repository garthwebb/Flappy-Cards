import Foundation
import Observation
import SwiftUI
import FlappyCardsCore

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
    let level: Level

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

    /// The Turbo meter, 0 to 1. Stays full while the bird shoots through its pipes.
    private(set) var turboFraction: Double = 0
    /// The last extra time earned, for the "+5s" that pops off the clock.
    private(set) var timeBonus: TimeBonus?

    // Play area: up to three cards, in stacks. Stacks sit apart and add; the
    // cards in a stack subtract in the order they were placed (first is the base).
    private(set) var playArea: [[Card]] = []
    /// Most cards in the play area: 2 on level 1, 3 after that.
    var maxCards: Int { game.config.maxCardsPerPlay }

    /// Every card in the play area.
    var playAreaCards: [Card] { playArea.flatMap { $0 } }

    // Dragging. Locations are in the "table" coordinate space.
    private(set) var dragging: Card?
    private(set) var dragLocation: CGPoint = .zero
    @ObservationIgnored var playAreaFrame: CGRect = .zero
    @ObservationIgnored var playAreaCardFrames: [Int: CGRect] = [:]
    @ObservationIgnored var handFrame: CGRect = .zero

    // Feedback triggers (counters, so views can react to every change).
    private(set) var shakeCount = 0
    private(set) var flapCount = 0
    private(set) var crashCount = 0
    private(set) var drawCount = 0
    private(set) var burstCount = 0
    private(set) var turboCount = 0

    /// Set while a full hand with no play flies off the screen. The clock waits
    /// and the new hand stays hidden until it's done.
    private(set) var burst: HandBurst?

    /// A short message such as an achievement, shown briefly over the scene.
    /// Messages that arrive together queue up so each one gets its turn.
    private(set) var banner: Banner?
    @ObservationIgnored private var bannerQueue: [Banner] = []
    @ObservationIgnored private var bannerCount = 0

    /// Achievements earned this game, in the order they happened, for the results card.
    private(set) var earnedAchievements: [EarnedAchievement] = []

    /// True once the end animation has played and the results card should show.
    private(set) var showResults = false

    /// After a timeout crash: a play the hand could have made. The hand pops
    /// these cards up and highlights them before the results card shows.
    private(set) var missedPlay: Play?
    var missedCardIDs: Set<Int> { Set(missedPlay?.cards.map(\.id) ?? []) }

    /// Events the flight scene still has to animate.
    @ObservationIgnored private var sceneEvents: [GameEvent] = []

    /// The level this game unlocked by meeting its goal, if any.
    private(set) var unlockedLevel: Level?

    /// UserDefaults key for the highest level the player has unlocked.
    static let unlockedLevelKey = "unlockedLevel"

    init(level: Level, seed: UInt64? = nil) {
        self.level = level
        self.game = Game(config: level.config, seed: seed)
    }

    /// Level 2's draw limit, when this level has one.
    var drawLimit: Int? {
        if case .withinDraws(let limit) = game.config.cleanHandsWin { return limit }
        return nil
    }

    /// The three-card rewards, on levels where three-card plays exist.
    var turboRules: TurboConfig? { maxCards >= 3 ? game.config.turbo : nil }

    // MARK: - Reading

    /// Hand cards not currently in the play area, smallest first.
    var handCards: [Card] {
        guard burst == nil else { return [] }
        let inPlay = Set(playAreaCards.map(\.id))
        return table.hand
            .filter { !inPlay.contains($0.id) }
            .sorted(by: handOrder)
    }

    private func handOrder(_ a: Card, _ b: Card) -> Bool {
        (sortKey(a), a.id) < (sortKey(b), b.id)
    }

    /// Wilds sort to the right end of the hand.
    private func sortKey(_ card: Card) -> Int { card.isWild ? Int.max : card.value }

    /// The play the cards in the play area make right now, if any.
    var currentPlay: Play? {
        let sizes = playArea.map(\.count)
        switch sizes {
        case [1]:
            let card = playArea[0][0]
            return card.isWild ? .wild(card) : .single(card)
        case [2]: return .difference(rear: playArea[0][0], front: playArea[0][1])
        case [1, 1]: return .sum(playArea[0][0], playArea[1][0])
        case [1, 1, 1]: return .sumOfThree(playArea[0][0], playArea[1][0], playArea[2][0])
        case [3]: return .stackOfThree(base: playArea[0][0], second: playArea[0][1], third: playArea[0][2])
        case [2, 1]: return .stackPlus(rear: playArea[0][0], front: playArea[0][1], plus: playArea[1][0])
        case [1, 2]: return .stackPlus(rear: playArea[1][0], front: playArea[1][1], plus: playArea[0][0])
        default: return nil
        }
    }

    var isPlaying: Bool { table.phase == .awaitingPlay && burst == nil }

    /// The pass button shows on a zero distance.
    var canPass: Bool { isPlaying && table.distance == 0 }

    // MARK: - Clock and scene hooks (called by FlightScene)

    /// Runs the turn clock. Called every frame by the flight scene.
    func tick(_ dt: Double) {
        guard game.phase == .awaitingPlay, burst == nil else { return }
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
        turboFraction = 0
        recordUnlock()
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
        guard game.phase == .awaitingPlay, burst == nil else { return }
        do {
            let events = try game.draw()
            drawCount += 1
            handle(events)
        } catch {
            shakeCount += 1
            if error as? GameError == .handFull { showHandFull() }
        }
    }

    func pass() {
        guard game.phase == .awaitingPlay, burst == nil else { return }
        if let events = try? game.apply(.pass) {
            returnAllToHand()
            handle(events)
        }
    }

    /// Tap a hand card: drop it into the play area, apart from any cards there.
    func tapHandCard(_ card: Card) {
        guard canMove(card), playAreaCards.count < maxCards else { return }
        playArea.append([card])
        evaluatePlayArea()
    }

    /// Tap a card in the play area to send it back to the hand. (With only the
    /// size of the jump mattering, the order of a stacked pair never matters.)
    func tapPlayAreaCard(_ card: Card) {
        guard !game.phase.isOver else { return }
        remove(card)
    }

    /// Cards can move until the game ends, but not once they have burst: a drag
    /// may still be going when its card leaves the hand.
    private func canMove(_ card: Card) -> Bool {
        !game.phase.isOver && burst == nil && game.hand.contains(card)
    }

    func returnAllToHand() {
        playArea = []
    }

    private func remove(_ card: Card) {
        playArea = playArea
            .map { $0.filter { $0.id != card.id } }
            .filter { !$0.isEmpty }
    }

    func dragChanged(_ card: Card, to location: CGPoint) {
        guard canMove(card) else { return }
        dragging = card
        dragLocation = location
    }

    /// Dropping a card: on top of a card in the play area puts it on that
    /// card's stack (subtract), elsewhere in the play area starts a new stack
    /// (add), outside returns it to the hand.
    func dragEnded(_ card: Card, at location: CGPoint) {
        dragging = nil
        guard canMove(card) else { return }
        let inArea = playAreaFrame.insetBy(dx: -12, dy: -24).contains(location)
        let before = playArea
        remove(card)

        guard inArea else { return }
        guard playAreaCards.count < maxCards else {
            playArea = before // Play area full; the card snaps back.
            return
        }

        // On top of a stack?
        if let target = playArea.firstIndex(where: { stack in
            stack.contains { playAreaCardFrames[$0.id]?.insetBy(dx: -8, dy: -8).contains(location) == true }
        }) {
            playArea[target].append(card)
        } else {
            // A new stack, placed left to right by where it was dropped.
            let index = playArea.firstIndex { stack in
                guard let frame = playAreaCardFrames[stack[0].id] else { return false }
                return location.x < frame.midX
            } ?? playArea.count
            playArea.insert([card], at: index)
        }
        evaluatePlayArea()
    }

    // MARK: - Private

    /// Auto resolve: a play that matches the distance goes through at once.
    /// A full play area (three cards) that doesn't match shakes and stays put;
    /// with fewer cards the player may still be building the play.
    private func evaluatePlayArea() {
        guard game.phase == .awaitingPlay, let play = currentPlay else { return }
        if game.isLegal(play), let events = try? game.apply(play) {
            playArea = []
            handle(events)
        } else if playAreaCards.count == maxCards {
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
        let charge = game.turboCharge
        // Skip invisible changes, but always land on empty so the meter goes away.
        if abs(charge - turboFraction) > 0.004 || (charge == 0 && turboFraction != 0) { turboFraction = charge }
    }

    private func handle(_ events: [GameEvent]) {
        // Handled after the engine counts the pipes, so leave out Turbo's to
        // get the number of the pipe that was played.
        var playedPipe = game.pipesCleared
        for case .turbo(let pipes, _) in events { playedPipe -= pipes.count }
        for event in events {
            switch event {
            case .turnStarted:
                timeFraction = 1
                updateClock()
            case .pipeCleared:
                flapCount += 1
                turboFraction = game.turboCharge
                sceneEvents.append(event)
            case .turbo:
                turboCount += 1
                turboFraction = 1
                sceneEvents.append(event)
            case .timeBonus(let seconds):
                timeBonus = TimeBonus(id: (timeBonus?.id ?? 0) + 1, seconds: Int(seconds))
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
                earnedAchievements.append(EarnedAchievement(achievement: achievement, points: points, pipe: playedPipe))
                showBanner("\(achievement.displayName)! +\(points)", detail: achievement.detail(game.config.achievements),
                           achievement: achievement, points: points)
            case .reshuffled(let count):
                showBanner("Reshuffled \(count) cards")
            case .cleanHands(let bonus, _):
                showBanner("Clean Hands! +\(bonus) \u{00B7} New hand")
            case .handFull:
                showHandFull()
            case .handBurst(let discarded, _):
                startBurst(discarded)
            case .drew, .played:
                break
            }
        }
        revision += 1
    }

    /// Meeting the level's goal unlocks the next level, once.
    private func recordUnlock() {
        guard unlockedLevel == nil, level.goalMet(by: game.phase), let next = level.next else { return }
        let defaults = UserDefaults.standard
        let highest = max(1, defaults.integer(forKey: Self.unlockedLevelKey))
        if next.rawValue > highest {
            defaults.set(next.rawValue, forKey: Self.unlockedLevelKey)
            unlockedLevel = next
        }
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

    /// Throws the old hand off the screen, then shows the new one.
    private func startBurst(_ cards: [Card]) {
        dragging = nil
        let frame = handFrame
        let inPlay = Set(playAreaCards.map(\.id))
        let inHand = cards.filter { !inPlay.contains($0.id) }.sorted(by: handOrder)
        let step = CardMetrics.size.width + HandView.spacing(count: inHand.count, width: frame.width)
        burstCount += 1
        let burst = HandBurst(id: burstCount, cards: inHand + playAreaCards, width: frame.midX * 2) { card in
            guard let index = inHand.firstIndex(of: card) else {
                let placed = playAreaCardFrames[card.id] ?? playAreaFrame
                return CGPoint(x: placed.midX, y: placed.midY)
            }
            return CGPoint(x: frame.midX + step * (CGFloat(index) - CGFloat(inHand.count - 1) / 2), y: frame.midY)
        }
        returnAllToHand()
        self.burst = burst
        DispatchQueue.main.asyncAfter(deadline: .now() + HandBurst.duration) { [weak self] in
            withAnimation(.spring(duration: 0.35)) { self?.burst = nil }
        }
    }

    /// Tells the player a full hand still has a play in it. It matters right now,
    /// so it goes ahead of queued messages and replaces a plain one that is up.
    private func showHandFull() {
        let title = "Max cards - play exists!"
        guard banner?.title != title, !bannerQueue.contains(where: { $0.title == title }) else { return }
        bannerCount += 1
        bannerQueue.insert(Banner(id: bannerCount, title: title, detail: nil), at: 0)
        if banner?.achievement == nil { showNextBanner() }
    }

    /// Queues a banner. Each one stays up long enough to read, then the next shows.
    private func showBanner(_ title: String, detail: String? = nil, achievement: Achievement? = nil, points: Int = 0) {
        bannerCount += 1
        bannerQueue.append(Banner(id: bannerCount, title: title, detail: detail, achievement: achievement, points: points))
        if banner == nil { showNextBanner() }
    }

    private func showNextBanner() {
        guard !bannerQueue.isEmpty else {
            banner = nil
            return
        }
        let next = bannerQueue.removeFirst()
        banner = next
        // Achievements play a short animation (see AchievementFlourish), so they get longer.
        let seconds = next.achievement != nil ? AchievementFlourish.duration : 1.8
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.banner?.id == next.id else { return }
            self.showNextBanner()
        }
    }
}

/// A message over the flight scene: a headline and an optional line explaining it.
struct Banner: Equatable {
    let id: Int
    let title: String
    let detail: String?
    /// Set for achievements, which get their own animation instead of the plain banner.
    var achievement: Achievement? = nil
    var points: Int = 0
}

/// Extra clock time from a three-card play.
struct TimeBonus: Equatable {
    let id: Int
    let seconds: Int
}

/// One achievement as it happened: what, for how much, and on which pipe.
struct EarnedAchievement: Hashable {
    let achievement: Achievement
    let points: Int
    /// The pipe it was earned on, counting from 1.
    let pipe: Int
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

    /// What earned it, in a few words.
    func detail(_ thresholds: AchievementConfig) -> String {
        switch self {
        case .noDraws: "\(thresholds.noDrawsStreak) pipes in a row without drawing"
        case .shedPair: "Stacked a matched pair on a level pipe"
        case .clutch: "Cleared with under \(Self.seconds(thresholds.clutchSeconds)) left"
        case .bigFlap: "Cleared a gap of \(thresholds.bigFlapDistance) or more"
        case .twoCardStreak: "\(thresholds.twoCardStreak) pipes in a row with multi-card plays"
        case .deepDive: "Dropped to a lower pipe with a two-card stack"
        }
    }

    private static func seconds(_ value: Double) -> String {
        let whole = value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value)
        return value == 1 ? "1 second" : "\(whole) seconds"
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
        case .sumOfThree(let a, let b, let c): "\(a.value) + \(b.value) + \(c.value)"
        case .stackOfThree(let base, let second, let third): "\(base.value) \u{2212} \(second.value) \u{2212} \(third.value)"
        case .stackPlus(let rear, let front, let plus):
            "(\(max(rear.value, front.value)) \u{2212} \(min(rear.value, front.value))) + \(plus.value)"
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
