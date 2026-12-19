/// A play the player lays down in the play area.
public enum Play: Hashable, Codable, Sendable, CustomStringConvertible {
    /// One card, worth +value.
    case single(Card)
    /// One card worth -value. Only legal when `GameConfig.allowNegativeSingles` is on.
    case negativeSingle(Card)
    /// Two cards spread apart: rear + front (order does not matter).
    case sum(Card, Card)
    /// Two cards overlapped: rear (underneath) minus front (on top).
    case difference(rear: Card, front: Card)
    /// Play nothing. Only legal on a zero distance.
    case pass
    /// One wild card on its own: clears any pipe.
    case wild(Card)

    /// The flap value this play makes. A wild has none and reports 0; use
    /// `GameConfig.matches` through `Rules.validate` rather than this value.
    public var value: Int {
        switch self {
        case .single(let card): card.value
        case .negativeSingle(let card): -card.value
        case .sum(let a, let b): a.value + b.value
        case .difference(let rear, let front): rear.value - front.value
        case .pass, .wild: 0
        }
    }

    /// The cards this play uses, rear first for a difference.
    public var cards: [Card] {
        switch self {
        case .single(let card), .negativeSingle(let card), .wild(let card): [card]
        case .sum(let a, let b): [a, b]
        case .difference(let rear, let front): [rear, front]
        case .pass: []
        }
    }

    /// True for a sum or difference.
    public var isTwoCard: Bool { cards.count == 2 }

    public var description: String {
        switch self {
        case .single(let card): "\(card.value)"
        case .negativeSingle(let card): "-\(card.value)"
        case .sum(let a, let b): "\(a.value) + \(b.value)"
        case .difference(let rear, let front): "\(rear.value) - \(front.value)"
        case .pass: "pass"
        case .wild: "wild"
        }
    }
}

/// Why a play or action was refused. A refused play costs nothing but time.
public enum GameError: Error, Hashable, Sendable {
    /// The game is not waiting for a play (still revealing, or already over).
    case notAwaitingPlay
    /// A card in the play is not in the hand.
    case cardNotInHand(Card)
    /// The same card was used twice.
    case duplicateCard
    /// Negative singles are turned off.
    case negativeSingleNotAllowed
    /// Pass is only legal on a zero distance.
    case passNotAllowed
    /// The play's value does not equal the distance.
    case wrongValue(got: Int, needed: Int)
    /// A wild card can only be played on its own, with `.wild`.
    case wildMustBePlayedAlone
    /// `.wild` was given a card that is not a wild.
    case notAWild
    /// The flap deck and discard are both empty.
    case nothingToDraw
}
