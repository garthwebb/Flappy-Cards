import SwiftUI
import FlappyCardsCore

@main
struct FlappyCardsApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.light)
                .statusBarHidden()
        }
    }
}

/// Title screen, or a game in progress.
struct RootView: View {
    @State private var model: GameModel?
    @AppStorage("difficulty") private var difficultyRaw = Difficulty.normal.rawValue

    private var difficulty: Difficulty { Difficulty(rawValue: difficultyRaw) ?? .normal }

    var body: some View {
        ZStack {
            if let model {
                GameView(
                    model: model,
                    onRestart: { self.model = GameModel(difficulty: model.difficulty) },
                    onMenu: { self.model = nil }
                )
                .id(model.id)
                .transition(.opacity)
            } else {
                TitleView(difficultyRaw: $difficultyRaw) {
                    model = GameModel(difficulty: difficulty)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model?.id)
    }
}

struct TitleView: View {
    @Binding var difficultyRaw: String
    let onPlay: () -> Void
    @State private var bob = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.47, green: 0.78, blue: 0.93), Color(red: 0.75, green: 0.9, blue: 0.97)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()
                Text("Flappy\nCards")
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineSpacing(-8)
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 0, x: 3, y: 3)
                    .shadow(color: .black, radius: 0, x: -1, y: -1)

                BirdBadge()
                    .offset(y: bob ? -10 : 10)
                    .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: bob)
                    .onAppear { bob = true }

                Text("Yes, it's that bird game.\nNow it's a card game. Somehow just as stressful.")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(white: 0.2))

                Picker("Difficulty", selection: $difficultyRaw) {
                    ForEach(Difficulty.allCases, id: \.rawValue) { level in
                        Text(level.rawValue.capitalized).tag(level.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 40)

                Button(action: onPlay) {
                    Text("Flap!")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .frame(maxWidth: 220)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                VStack(alignment: .leading, spacing: 6) {
                    howTo("arrow.up.and.down", "Read the cards on the pipes. Make the jump between them: 8 to 3 is 5, up or down.")
                    howTo("plus", "Play up to 3 cards. Cards apart add. Tap a card to drop it in.")
                    howTo("minus", "Drag a card on top of another to subtract, in the order you stack them.")
                    howTo("hand.raised", "Empty your hand for a bonus and a fresh deal.")
                    howTo("star.fill", "A wild card clears any pipe on its own.")
                    howTo("rectangle.stack", "Stuck? Tap the deck to draw. The clock keeps falling.")
                }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color(white: 0.2))
                .padding(14)
                .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 24)

                Spacer()
            }
        }
    }

    private func howTo(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).frame(width: 18)
            Text(text)
        }
    }
}

/// Game over card: win or crash, score breakdown, and a fast restart.
struct ResultsView: View {
    let model: GameModel
    let onRestart: () -> Void
    let onMenu: () -> Void

    private var headline: (title: String, subtitle: String) {
        switch model.table.phase {
        case .won(.courseCleared): ("Course cleared!", "Every pipe, flapped.")
        case .won(.cleanHands): ("Clean Hands!", "Not a card left. Show-off.")
        case .lost(.timeout): ("Splat.", "The ground was faster.")
        case .lost(.outOfCards): ("Out of cards", "No play, and nothing left to draw.")
        default: ("Game over", "")
        }
    }

    var body: some View {
        let game = model.table
        let score = game.score
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(headline.title)
                    .font(.system(size: 36, weight: .black, design: .rounded))
                Text(headline.subtitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Text("\(score.total)")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .foregroundStyle(.orange)

                VStack(spacing: 4) {
                    row("Pipes cleared", "\(game.pipesCleared)  (\(score.pipePoints))")
                    row("Time bonus", "\(score.timePoints)")
                    if score.cleanHandsPoints > 0 {
                        row("Clean Hands \u{00D7}\(game.stats.cleanHands)", "\(score.cleanHandsPoints)")
                    }
                    if score.winBonus > 0 { row("Win bonus", "\(score.winBonus)") }
                    if score.achievementPoints > 0 { row("Achievements", "\(score.achievementPoints)") }
                    row("Cards drawn", "\(game.stats.totalDraws)")
                    if let missed = model.missedPlay {
                        row("You had", missed.displayText)
                    }
                }
                .font(.system(size: 15, weight: .medium, design: .rounded))

                if !score.achievements.isEmpty {
                    Text(score.achievements.map(\.displayName).sorted().joined(separator: " \u{00B7} "))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(red: 0.75, green: 0.5, blue: 0))
                }

                HStack(spacing: 12) {
                    Button("Menu", action: onMenu)
                        .buttonStyle(.bordered)
                    Button(action: onRestart) {
                        Text("Flap again").fontWeight(.heavy).padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
                .font(.system(.title3, design: .rounded))
                .padding(.top, 6)
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.black.opacity(0.7), lineWidth: 3))
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).fontWeight(.bold).monospacedDigit()
        }
    }
}
