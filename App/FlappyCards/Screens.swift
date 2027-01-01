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
    @AppStorage("level") private var levelRaw = Level.one.rawValue
    @AppStorage(GameModel.unlockedLevelKey) private var unlockedRaw = Level.one.rawValue

    private var unlocked: Level { Level(rawValue: max(1, unlockedRaw)) ?? .three }
    private var level: Level { min(Level(rawValue: levelRaw) ?? .one, unlocked) }

    var body: some View {
        ZStack {
            if let model {
                GameView(
                    model: model,
                    onRestart: { self.model = GameModel(level: model.level) },
                    onMenu: { self.model = nil },
                    onPlayLevel: { next in
                        levelRaw = next.rawValue
                        self.model = GameModel(level: next)
                    }
                )
                .id(model.id)
                .transition(.opacity)
            } else {
                TitleView(levelRaw: $levelRaw, unlocked: unlocked) {
                    model = GameModel(level: level)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model?.id)
    }
}

struct TitleView: View {
    @Binding var levelRaw: Int
    let unlocked: Level
    let onPlay: () -> Void
    @State private var bob = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.47, green: 0.78, blue: 0.93), Color(red: 0.75, green: 0.9, blue: 0.97)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer()
                Text("Flappy\nCards")
                    .font(.system(size: 56, weight: .black, design: .rounded))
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

                HStack(spacing: 8) {
                    ForEach(Level.allCases, id: \.self) { level in
                        LevelTile(level: level, selected: level.rawValue == levelRaw,
                                  locked: level > unlocked) {
                            levelRaw = level.rawValue
                        }
                    }
                }
                .padding(.horizontal, 16)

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
                    howTo("plus", "Cards apart add. Tap a card to drop it in.")
                    howTo("minus", "Drag a card on top of another to subtract, in the order you stack them.")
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

extension Level {
    var title: String {
        switch self {
        case .one: "Two Cards"
        case .two: "Three Cards"
        case .three: "Full Flight"
        }
    }

    /// What it takes to pass the level.
    var goal: String {
        switch self {
        case .one: "Clear the course or empty your hand."
        case .two: "Empty your hand, drawing \(Level.levelTwoDrawLimit) or fewer."
        case .three: "Clear every pipe. An empty hand deals again."
        }
    }
}

/// A level on the title screen: number, name, goal, and a lock until earned.
struct LevelTile: View {
    let level: Level
    let selected: Bool
    let locked: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    if locked { Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)) }
                    Text("Level \(level.rawValue)")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                Text(level.title)
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(locked ? "Pass level \(level.rawValue - 1) to unlock" : level.goal)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(locked ? Color(white: 0.45) : Color(white: 0.12))
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .top)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(locked ? Color.white.opacity(0.35) : (selected ? Color.yellow : Color.white.opacity(0.8)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected && !locked ? Color.black.opacity(0.7) : Color.black.opacity(0.15),
                            lineWidth: selected && !locked ? 2.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(locked)
    }
}

/// Game over card: win or crash, score breakdown, and a fast restart.
struct ResultsView: View {
    let model: GameModel
    let onRestart: () -> Void
    let onMenu: () -> Void
    let onPlayLevel: (Level) -> Void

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

                if let next = model.unlockedLevel {
                    Label("Level \(next.rawValue) unlocked: \(next.title)", systemImage: "lock.open.fill")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.yellow, in: Capsule())
                } else if !model.level.goalMet(by: game.phase) {
                    Text("Level \(model.level.rawValue) goal: \(model.level.goal)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 4) {
                    row("Pipes cleared", "\(game.pipesCleared)  (\(score.pipePoints))")
                    row("Time bonus", "\(score.timePoints)")
                    if score.cleanHandsPoints > 0 {
                        row("Clean Hands \u{00D7}\(game.stats.cleanHands)", "\(score.cleanHandsPoints)")
                    }
                    if score.turboPoints > 0 {
                        row("Turbo \u{00D7}\(game.stats.turbos)", "\(score.turboPoints)")
                    }
                    if score.winBonus > 0 { row("Win bonus", "\(score.winBonus)") }
                    row("Cards drawn", "\(game.stats.totalDraws)")
                    if let missed = model.missedPlay {
                        row("You had", missed.displayText)
                    }
                }
                .font(.system(size: 15, weight: .medium, design: .rounded))

                if !model.earnedAchievements.isEmpty {
                    // Each achievement on its own line: which pipe, what for, how many points.
                    VStack(spacing: 4) {
                        ForEach(model.earnedAchievements, id: \.self) { earned in
                            VStack(spacing: 0) {
                                row("\(earned.achievement.displayName) \u{00B7} pipe \(earned.pipe)", "+\(earned.points)")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                Text(earned.achievement.detail(game.config.achievements))
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .foregroundStyle(Color(red: 0.75, green: 0.5, blue: 0))
                }

                HStack(spacing: 12) {
                    Button("Menu", action: onMenu)
                        .buttonStyle(.bordered)
                    if let next = model.unlockedLevel {
                        Button("Again", action: onRestart)
                            .buttonStyle(.bordered)
                        Button { onPlayLevel(next) } label: {
                            Text("Level \(next.rawValue)").fontWeight(.heavy).padding(.horizontal, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    } else {
                        Button(action: onRestart) {
                            Text("Flap again").fontWeight(.heavy).padding(.horizontal, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    }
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
