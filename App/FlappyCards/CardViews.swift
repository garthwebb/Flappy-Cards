import SwiftUI
import FlappyCardsCore

enum CardMetrics {
    static let size = CGSize(width: 58, height: 82)
    static let small = CGSize(width: 44, height: 62)
}

enum CardKind {
    case flap, pipe
}

/// A face-up card. Flap cards are white with a suit; pipe cards are green.
/// Values are plain numbers (1 to 15), since the game is about the math.
struct CardView: View {
    let card: Card
    var kind: CardKind = .flap
    var size: CGSize = CardMetrics.size

    private var suit: (symbol: String, color: Color) {
        switch card.id % 4 {
        case 0: ("\u{2660}", Color.black)
        case 1: ("\u{2665}", Color(red: 0.84, green: 0.2, blue: 0.2))
        case 2: ("\u{2663}", Color.black)
        default: ("\u{2666}", Color(red: 0.84, green: 0.2, blue: 0.2))
        }
    }

    var body: some View {
        if card.isWild {
            WildCardView(size: size)
        } else {
            face
        }
    }

    @ViewBuilder
    private var face: some View {
        let scale = size.width / CardMetrics.size.width
        let ink: Color = kind == .pipe ? Color(red: 0.1, green: 0.35, blue: 0.2) : suit.color
        ZStack {
            RoundedRectangle(cornerRadius: 7 * scale)
                .fill(kind == .pipe ? Color(red: 0.82, green: 0.95, blue: 0.82) : .white)
            RoundedRectangle(cornerRadius: 7 * scale)
                .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)

            // Corner index, readable even when the hand is squeezed.
            VStack(spacing: -2 * scale) {
                Text("\(card.value)")
                    .font(.system(size: 15 * scale, weight: .heavy, design: .rounded))
                Text(kind == .pipe ? "\u{2551}" : suit.symbol)
                    .font(.system(size: 11 * scale))
            }
            .foregroundStyle(ink)
            .padding(.leading, 4 * scale)
            .padding(.top, 3 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Text("\(card.value)")
                .font(.system(size: 30 * scale, weight: .black, design: .rounded))
                .foregroundStyle(ink)
                .offset(x: 4 * scale, y: 6 * scale)
        }
        .frame(width: size.width, height: size.height)
        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
    }
}

/// A wild flap card: clears any pipe when played on its own.
struct WildCardView: View {
    var size: CGSize = CardMetrics.size

    var body: some View {
        let scale = size.width / CardMetrics.size.width
        ZStack {
            RoundedRectangle(cornerRadius: 7 * scale)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.85, blue: 0.3),
                            Color(red: 1.0, green: 0.55, blue: 0.2),
                            Color(red: 0.85, green: 0.3, blue: 0.55),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: 7 * scale)
                .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
            RoundedRectangle(cornerRadius: 5 * scale)
                .strokeBorder(.white.opacity(0.8), lineWidth: 1.5)
                .padding(3 * scale)
            VStack(spacing: 0) {
                Image(systemName: "star.fill")
                    .font(.system(size: 26 * scale, weight: .black))
                Text("WILD")
                    .font(.system(size: 12 * scale, weight: .black, design: .rounded))
                    .tracking(0.5)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 0, x: 1, y: 1)
        }
        .frame(width: size.width, height: size.height)
        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
    }
}

/// The back of a flap card: our own pattern with a little wing.
struct CardBackView: View {
    var size: CGSize = CardMetrics.size

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7).fill(Color(red: 0.80, green: 0.22, blue: 0.20))
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(.white, lineWidth: 2)
                .padding(4)
            Image(systemName: "bird.fill")
                .font(.system(size: size.width * 0.38))
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(width: size.width, height: size.height)
        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
    }
}

/// An empty pile outline.
struct EmptyPileView: View {
    var size: CGSize = CardMetrics.size
    var body: some View {
        RoundedRectangle(cornerRadius: 7)
            .strokeBorder(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .frame(width: size.width, height: size.height)
    }
}

/// Our bird in SwiftUI, for the title screen. Matches BirdNode in the scene.
struct BirdBadge: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(.white)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(white: 0.15), lineWidth: 3))
                .frame(width: 70, height: 52)
            Text("\u{2665}")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color(red: 0.84, green: 0.25, blue: 0.22))
                .offset(x: -8, y: 5)
            Circle().fill(.white)
                .overlay(Circle().stroke(Color(white: 0.15), lineWidth: 2.5))
                .overlay(Circle().fill(Color(white: 0.15)).frame(width: 5, height: 5).offset(x: 2))
                .frame(width: 14, height: 14)
                .offset(x: 17, y: -10)
            Triangle()
                .fill(Color(red: 0.98, green: 0.6, blue: 0.15))
                .overlay(Triangle().stroke(Color(white: 0.15), lineWidth: 2))
                .frame(width: 22, height: 14)
                .offset(x: 44, y: 3)
            RoundedRectangle(cornerRadius: 5)
                .fill(Color(red: 0.84, green: 0.25, blue: 0.22))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white, lineWidth: 2))
                .frame(width: 36, height: 24)
                .rotationEffect(.degrees(-25), anchor: .trailing)
                .offset(x: -18, y: -4)
        }
        .frame(width: 130, height: 80)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Side-to-side shake for a wrong two-card play.
struct Shake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}
