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
        case .single, .sum, .difference:
            break
        }

        let cards = play.cards
        if cards.contains(where: \.isWild) { throw GameError.wildMustBePlayedAlone }
        if cards.count == 2, cards[0].id == cards[1].id { throw GameError.duplicateCard }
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
}
