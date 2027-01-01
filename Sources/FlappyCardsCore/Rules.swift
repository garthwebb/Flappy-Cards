/// Pure play rules, independent of game state. Used by `Game`, hints, and bots.
public enum Rules {
    /// Throws the reason `play` cannot make `distance` from `hand`.
    public static func validate(_ play: Play, distance: Int, hand: [Card], config: GameConfig) throws {
        switch play {
        case .pass:
            guard distance == 0 else { throw GameError.passNotAllowed }
            return
        case .wild(let card):
            guard card.isWild else { throw GameError.notAWild }
            guard hand.contains(card) else { throw GameError.cardNotInHand(card) }
            return
        case .negativeSingle:
            guard config.allowNegativeSingles else { throw GameError.negativeSingleNotAllowed }
        case .single, .sum, .difference, .sumOfThree, .stackOfThree, .stackPlus:
            break
        }

        let cards = play.cards
        if cards.count > config.maxCardsPerPlay { throw GameError.tooManyCards }
        if cards.contains(where: \.isWild) { throw GameError.wildMustBePlayedAlone }
        if Set(cards.map(\.id)).count != cards.count { throw GameError.duplicateCard }
        for card in cards where !hand.contains(card) {
            throw GameError.cardNotInHand(card)
        }
        guard config.matches(play.value, distance: distance) else {
            throw GameError.wrongValue(got: play.value, needed: distance)
        }
    }

    /// Every legal play: pass (on zero), wilds, singles, sums, and differences
    /// in both orders. Cards are distinguished by id, so duplicate values give
    /// separate entries.
    public static func legalPlays(distance: Int, hand: [Card], config: GameConfig) -> [Play] {
        var plays: [Play] = []
        if distance == 0 { plays.append(.pass) }
        let numbered = hand.filter { !$0.isWild }
        for card in hand where card.isWild { plays.append(.wild(card)) }
        let matches = { (value: Int) in config.matches(value, distance: distance) }
        for card in numbered {
            if matches(card.value) { plays.append(.single(card)) }
            if config.allowNegativeSingles, matches(-card.value) { plays.append(.negativeSingle(card)) }
        }
        for i in numbered.indices {
            for j in numbered.indices where j > i {
                let a = numbered[i], b = numbered[j]
                if matches(a.value + b.value) { plays.append(.sum(a, b)) }
                if matches(a.value - b.value) { plays.append(.difference(rear: a, front: b)) }
                if matches(b.value - a.value) { plays.append(.difference(rear: b, front: a)) }
            }
        }
        if config.maxCardsPerPlay >= 3 {
            forEachTriple(numbered) { a, b, c in
                if matches(a.value + b.value + c.value) { plays.append(.sumOfThree(a, b, c)) }
                // Each card as the base of a stack; the other two subtract in either order (same value).
                for (base, x, y) in [(a, b, c), (b, a, c), (c, a, b)] {
                    if matches(base.value - x.value - y.value) {
                        plays.append(.stackOfThree(base: base, second: x, third: y))
                    }
                }
                // Each card apart, the other two stacked (rear/front order doesn't change |rear - front|).
                for (plus, x, y) in [(a, b, c), (b, a, c), (c, a, b)] {
                    if matches(abs(x.value - y.value) + plus.value) {
                        plays.append(.stackPlus(rear: x, front: y, plus: plus))
                    }
                }
            }
        }
        return plays
    }

    /// Fast check for whether any legal play exists.
    public static func hasLegalPlay(distance: Int, hand: [Card], config: GameConfig) -> Bool {
        if distance == 0 { return true }
        var counts: [Int: Int] = [:]
        for card in hand {
            if card.isWild { return true }
            counts[card.value, default: 0] += 1
        }
        let targets = config.distanceRule == .magnitude ? [distance, -distance] : [distance]
        if config.maxCardsPerPlay >= 3 {
            var found = false
            forEachTriple(hand) { a, b, c in
                guard !found else { return }
                let values = [a.value, b.value, c.value]
                let total = values.reduce(0, +)
                for i in 0..<3 {
                    let others = total - values[i]
                    let otherPair = values.enumerated().filter { $0.offset != i }.map(\.element)
                    let candidates = [
                        total,
                        values[i] - others,
                        abs(otherPair[0] - otherPair[1]) + values[i],
                    ]
                    if candidates.contains(where: { config.matches($0, distance: distance) }) { found = true; return }
                }
            }
            if found { return true }
        }
        for target in targets {
            for (value, count) in counts {
                if value == target { return true }
                if config.allowNegativeSingles, -value == target { return true }
                // Sum: value + other == target.
                let sumPartner = target - value
                if counts[sumPartner] != nil, sumPartner != value || count >= 2 { return true }
                // Difference: value - other == target (target != 0 here, so other != value).
                if counts[value - target] != nil { return true }
            }
        }
        return false
    }

    /// Calls `body` for every unordered triple of distinct cards.
    static func forEachTriple(_ cards: [Card], _ body: (Card, Card, Card) -> Void) {
        guard cards.count >= 3 else { return }
        for i in 0..<(cards.count - 2) {
            for j in (i + 1)..<(cards.count - 1) {
                for k in (j + 1)..<cards.count {
                    body(cards[i], cards[j], cards[k])
                }
            }
        }
    }
}
