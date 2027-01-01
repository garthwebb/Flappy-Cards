import SwiftUI
import FlappyCardsCore

/// A short full-screen animation for an achievement, different for each one:
///
/// - Deep Dive drops in from the top, bounces, then dives off the bottom.
/// - Shed a Pair grows out of nothing, then "Pair" breaks off and tumbles away.
/// - Big Flap launches up from below, flaps twice, and flies off the top.
/// - Clutch slams down from huge and shakes.
/// - No Draws slides in from the left and out the right.
/// - Two-Card Streak spins in.
///
/// The points and a one-line reason sit under the name. Touches pass through.
struct AchievementFlourish: View {
    let achievement: Achievement
    let points: Int
    let detail: String?

    /// How long the banner queue holds this before the next message.
    static let duration: Double = 2.8

    @State private var offset: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var squash: CGFloat = 1
    @State private var rotation: Double = 0
    @State private var opacity: Double = 0
    @State private var infoOpacity: Double = 0
    // The piece that breaks off ("Pair").
    @State private var tailOffset: CGSize = .zero
    @State private var tailRotation: Double = 0

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 6) {
                title
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .foregroundStyle(.yellow)
                    .shadow(color: .black, radius: 0, x: 2, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 4)
                VStack(spacing: 2) {
                    Text("+\(points)")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.orange)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                    }
                }
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                .opacity(infoOpacity)
            }
            .padding(.horizontal, 24)
            .scaleEffect(x: scale, y: scale * squash)
            .rotationEffect(.degrees(rotation))
            .offset(offset)
            .opacity(opacity)
            .position(x: geo.size.width / 2, y: geo.size.height * 0.28)
            .task { await play(in: geo.size) }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var title: some View {
        if achievement == .shedPair {
            HStack(spacing: 10) {
                Text("Shed a")
                Text("Pair")
                    .rotationEffect(.degrees(tailRotation), anchor: .bottomLeading)
                    .offset(tailOffset)
            }
        } else {
            Text(achievement.displayName)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Animation

    /// Runs one step and waits for it.
    @MainActor private func step(_ animation: Animation, _ seconds: Double, _ change: () -> Void) async {
        withAnimation(animation) { change() }
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Sets the starting pose with no animation.
    @MainActor private func start(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { change() }
    }

    @MainActor private func play(in size: CGSize) async {
        let h = size.height, w = size.width
        switch achievement {
        case .deepDive:
            start { offset = CGSize(width: 0, height: -h * 0.45); opacity = 1 }
            await step(.easeIn(duration: 0.4), 0.4) { offset = .zero }
            await step(.easeOut(duration: 0.1), 0.1) { squash = 0.7 }
            await step(.spring(duration: 0.3, bounce: 0.5), 0.3) { squash = 1; infoOpacity = 1 }
            try? await Task.sleep(for: .seconds(1.0))
            await step(.easeIn(duration: 0.55), 0.55) { offset = CGSize(width: 0, height: h); rotation = 8 }

        case .shedPair:
            start { scale = 0.01; opacity = 1 }
            await step(.spring(duration: 0.5, bounce: 0.4), 0.55) { scale = 1; infoOpacity = 1 }
            await step(.easeOut(duration: 0.15), 0.25) { tailRotation = 20 }
            await step(.easeIn(duration: 0.8), 0.6) {
                tailOffset = CGSize(width: 60, height: h)
                tailRotation = 110
            }
            await step(.easeOut(duration: 0.4), 0.4) { opacity = 0 }

        case .bigFlap:
            start { offset = CGSize(width: 0, height: h * 0.5); scale = 0.6; opacity = 1 }
            await step(.spring(duration: 0.45, bounce: 0.35), 0.45) { offset = .zero; scale = 1.1; infoOpacity = 1 }
            for _ in 0..<2 {
                await step(.easeOut(duration: 0.12), 0.12) { squash = 0.6; offset.height = -12 }
                await step(.easeIn(duration: 0.12), 0.12) { squash = 1.15; offset.height = 0 }
            }
            await step(.easeOut(duration: 0.1), 0.6) { squash = 1 }
            await step(.easeIn(duration: 0.5), 0.5) { offset = CGSize(width: 0, height: -h); scale = 0.7 }

        case .clutch:
            start { scale = 3; opacity = 0 }
            await step(.easeIn(duration: 0.22), 0.22) { scale = 1; opacity = 1 }
            for angle in [-9.0, 8, -6, 5, -3, 0] {
                await step(.linear(duration: 0.05), 0.05) { rotation = angle }
            }
            await step(.easeOut(duration: 0.2), 1.3) { infoOpacity = 1 }
            await step(.easeIn(duration: 0.3), 0.3) { opacity = 0; scale = 0.8 }

        case .noDraws:
            start { offset = CGSize(width: -w, height: 0); rotation = -6; opacity = 1 }
            await step(.spring(duration: 0.45, bounce: 0.3), 0.45) { offset = .zero; rotation = 0; infoOpacity = 1 }
            try? await Task.sleep(for: .seconds(1.3))
            await step(.easeIn(duration: 0.4), 0.4) { offset = CGSize(width: w, height: 0); rotation = 6 }

        case .twoCardStreak:
            start { scale = 0.1; rotation = -360; opacity = 1 }
            await step(.spring(duration: 0.6, bounce: 0.3), 0.6) { scale = 1; rotation = 0; infoOpacity = 1 }
            try? await Task.sleep(for: .seconds(1.3))
            await step(.easeIn(duration: 0.4), 0.4) { offset = CGSize(width: 0, height: -h * 0.2); opacity = 0 }
        }
    }
}
