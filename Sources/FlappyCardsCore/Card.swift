/// A single card from the pipe deck or the flap deck.
///
/// Every card carries a unique `id` so that two cards with the same value
/// (decks hold several copies of each value) can still be told apart in a
/// hand, in a play, and in the UI.
public struct Card: Hashable, Codable, Sendable, CustomStringConvertible {
    public let id: Int
    public let value: Int

    public init(id: Int, value: Int) {
        self.id = id
        self.value = value
    }

    /// The value wild cards carry. A wild has no number of its own.
    public static let wildValue = 0

    /// A wild card clears any pipe when played on its own.
    public var isWild: Bool { value == Card.wildValue }

    public var description: String { isWild ? "wild#\(id)" : "\(value)#\(id)" }
}

/// How many copies of each value a deck holds.
///
/// Use `uniform(maxValue:copies:)` for the rules as written, or build a
/// custom composition (for example, weighted toward small flap values) for
/// simulator sweeps.
public struct DeckComposition: Hashable, Codable, Sendable {
    /// Number of copies keyed by card value. Values with zero copies may be omitted.
    public var copies: [Int: Int]

    public init(copies: [Int: Int]) {
        self.copies = copies
    }

    /// Values `1...maxValue`, each with the same number of copies.
    public static func uniform(maxValue: Int, copies: Int) -> DeckComposition {
        guard maxValue >= 1 else { return DeckComposition(copies: [:]) }
        var map: [Int: Int] = [:]
        for value in 1...maxValue { map[value] = copies }
        return DeckComposition(copies: map)
    }

    /// Total number of cards in the deck.
    public var count: Int { copies.values.reduce(0) { $0 + max(0, $1) } }

    /// Distinct values present in the deck, ascending.
    public var values: [Int] { copies.filter { $0.value > 0 }.keys.sorted() }

    /// Builds the (unshuffled) cards, assigning ids starting at `firstID`.
    public func makeCards(firstID: Int = 0) -> [Card] {
        var cards: [Card] = []
        cards.reserveCapacity(count)
        var nextID = firstID
        for value in values {
            for _ in 0..<copies[value, default: 0] {
                cards.append(Card(id: nextID, value: value))
                nextID += 1
            }
        }
        return cards
    }
}
