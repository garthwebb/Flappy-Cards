import SwiftUI
import FlappyCardsCore

/// A full hand with no play, on its way off the screen. The engine has already
/// dealt the new hand; the table hides it until the burst is over.
struct HandBurst {
    /// One card's flight, from where it sat on the table to above the top edge.
    struct Flight: Identifiable {
        let card: Card
        let start: CGPoint
        /// Sideways travel over the whole flight.
        let drift: CGFloat
        /// Degrees turned over the whole flight.
        let spin: Double
        let delay: Double
        let seconds: Double

        var id: Int { card.id }
    }

    /// How long the burst holds the table (and the clock) before the new hand shows.
    static let duration: Double = 1.7

    let id: Int
    let flights: [Flight]

    /// - Parameter position: where a card sits now, in the "table" space.
    init(id: Int, cards: [Card], width: CGFloat, position: (Card) -> CGPoint) {
        self.id = id
        flights = cards.map { card in
            let start = position(card)
            // Cards fan outward from the middle, each a little differently.
            let side = width > 0 ? (start.x - width / 2) / (width / 2) : 0
            return Flight(
                card: card,
                start: start,
                drift: side * 90 + .random(in: -60...60),
                spin: Double(side) * 120 + .random(in: -200...200),
                delay: .random(in: 0...0.2),
                seconds: .random(in: 0.95...1.35)
            )
        }
    }
}

/// "Max cards" with the old hand loosely exploding up and off the screen behind it.
struct HandBurstView: View {
    let burst: HandBurst

    @State private var began = Date.now
    @State private var titleScale: CGFloat = 0.3
    @State private var titleOpacity: Double = 0

    /// Far enough past the top edge to clear the status bar and a spinning card.
    private let exitY: CGFloat = -200

    var body: some View {
        GeometryReader { geo in
            ZStack {
                TimelineView(.animation) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(began)
                    ZStack {
                        ForEach(burst.flights) { flight in
                            card(flight, elapsed: elapsed)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                Text("Max cards")
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundStyle(.yellow)
                    .shadow(color: .black, radius: 0, x: 3, y: 3)
                    .shadow(color: .black.opacity(0.6), radius: 5)
                    .scaleEffect(titleScale)
                    .opacity(titleOpacity)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.45)
            }
        }
        .allowsHitTesting(false)
        .task {
            withAnimation(.spring(duration: 0.35, bounce: 0.45)) {
                titleScale = 1
                titleOpacity = 1
            }
            try? await Task.sleep(for: .seconds(HandBurst.duration - 0.3))
            withAnimation(.easeIn(duration: 0.3)) { titleOpacity = 0 }
        }
    }

    private func card(_ flight: HandBurst.Flight, elapsed: Double) -> some View {
        let t = CGFloat(max(0, min(1, (elapsed - flight.delay) / flight.seconds)))
        // Thrown: quick off the table, easing as it climbs.
        let climb = 1 - pow(1 - t, 1.7)
        return CardView(card: flight.card)
            .rotationEffect(.degrees(flight.spin * Double(t)))
            .position(x: flight.start.x + flight.drift * t,
                      y: flight.start.y + (exitY - flight.start.y) * climb)
    }
}
