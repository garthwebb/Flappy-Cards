/// Pure play rules, independent of game state. Used by `Game`, hints, and bots.
public enum Rules {
    /// Throws the reason `play` cannot make `distance` from `hand`.
    public static func validate(_ play: Play, distance: Int, hand: [Card], config: GameConfig) throws {
        switch play {
        case .pass:
            guard distance == 0 else { throw GameError.passNotAllowed }
            return
        case .negativeSingle:
            guard config.allowNegativeSingles else { throw GameError.negativeSingleNotAllowed }
        case .single, .sum, .difference:
            break
        }

        let cards = play.cards
        if cards.count == 2, cards[0].id == cards[1].id { throw GameError.duplicateCard }
        for card in cards where !hand.contains(card) {
            throw GameError.cardNotInHand(card)
        }
        guard play.value == distance else {
            throw GameError.wrongValue(got: play.value, needed: distance)
        }
    }

    /// Every legal play: pass (on zero), singles, sums, and differences in
    /// both orders. Cards are distinguished by id, so duplicate values give
    /// separate entries.
    public static func legalPlays(distance: Int, hand: [Card], config: GameConfig) -> [Play] {
        var plays: [Play] = []
        if distance == 0 { plays.append(.pass) }
        for card in hand {
            if card.value == distance { plays.append(.single(card)) }
            if config.allowNegativeSingles, -card.value == distance { plays.append(.negativeSingle(card)) }
        }
        for i in hand.indices {
            for j in hand.indices where j > i {
                let a = hand[i], b = hand[j]
                if a.value + b.value == distance { plays.append(.sum(a, b)) }
                if a.value - b.value == distance { plays.append(.difference(rear: a, front: b)) }
                if b.value - a.value == distance { plays.append(.difference(rear: b, front: a)) }
            }
        }
        return plays
    }

    /// Fast check for whether any legal play exists.
    public static func hasLegalPlay(distance: Int, hand: [Card], config: GameConfig) -> Bool {
        if distance == 0 { return true }
        var counts: [Int: Int] = [:]
        for card in hand { counts[card.value, default: 0] += 1 }
        for (value, count) in counts {
            if value == distance { return true }
            if config.allowNegativeSingles, -value == distance { return true }
            // Sum: value + other == distance.
            let sumPartner = distance - value
            if counts[sumPartner] != nil, sumPartner != value || count >= 2 { return true }
            // Difference: value - other == distance (distance != 0 here, so other != value).
            if counts[value - distance] != nil { return true }
        }
        return false
    }
}
