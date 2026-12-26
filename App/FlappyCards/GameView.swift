import SwiftUI
import SpriteKit
import FlappyCardsCore

/// The game screen: flight scene on top, card table below.
struct GameView: View {
    let model: GameModel
    let onRestart: () -> Void
    let onMenu: () -> Void
    let onPlayLevel: (Level) -> Void
    @State private var scene: FlightScene

    init(model: GameModel, onRestart: @escaping () -> Void, onMenu: @escaping () -> Void,
         onPlayLevel: @escaping (Level) -> Void) {
        self.model = model
        self.onRestart = onRestart
        self.onMenu = onMenu
        self.onPlayLevel = onPlayLevel
        _scene = State(initialValue: FlightScene(model: model))
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    SpriteView(scene: scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                        .ignoresSafeArea(edges: .top)
                    HUDView(model: model, onMenu: onMenu)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)
                    if let banner = model.banner, banner.achievement == nil {
                        VStack(spacing: 2) {
                            Text(banner.title)
                                .font(.system(.headline, design: .rounded).weight(.heavy))
                            if let detail = banner.detail {
                                Text(detail)
                                    .font(.system(.caption, design: .rounded).weight(.semibold))
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.yellow, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.black.opacity(0.6), lineWidth: 2))
                        .padding(.top, 56)
                        .padding(.horizontal, 24)
                        .id(banner.id)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(height: geo.size.height * 0.46)
                .animation(.spring(duration: 0.3), value: model.banner)

                // The clock sits on the seam between the sky and the felt.
                TimerBar(fraction: model.timeFraction, secondsLeft: model.secondsLeft)
                    // Off to the side: Turbo's title uses the middle of the ground strip.
                    .overlay(alignment: .trailing) {
                        if let bonus = model.timeBonus {
                            TimeBonusPop(seconds: bonus.seconds)
                                .id(bonus.id)
                                .padding(.trailing, 16)
                        }
                    }
                    .zIndex(1)

                TableView(model: model)
            }
        }
        .background(Color.felt)
        .overlay {
            if let card = model.dragging {
                CardView(card: card)
                    .scaleEffect(1.1)
                    .position(model.dragLocation)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if let burst = model.burst {
                HandBurstView(burst: burst)
                    .id(burst.id)
                    .transition(.identity)
            }
        }
        .coordinateSpace(name: "table")
        .overlay {
            // Achievements get the whole screen so they can fall, fly, and drop pieces.
            if let banner = model.banner, let achievement = banner.achievement {
                AchievementFlourish(achievement: achievement, points: banner.points, detail: banner.detail)
                    .id(banner.id)
            }
        }
        .overlay {
            if model.showResults {
                ResultsView(model: model, onRestart: onRestart, onMenu: onMenu, onPlayLevel: onPlayLevel)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.showResults)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.flapCount)
        .sensoryFeedback(.error, trigger: model.crashCount)
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.burstCount)
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.turboCount)
        .sensoryFeedback(.warning, trigger: model.shakeCount)
        .sensoryFeedback(.selection, trigger: model.drawCount)
    }
}

extension Color {
    static let felt = Color(red: 0.12, green: 0.42, blue: 0.30)
    static let feltDark = Color(red: 0.08, green: 0.30, blue: 0.21)
}

/// Score and pipes left. Everything stays clear of the pipe cards, which sit
/// high on the scene for some values.
struct HUDView: View {
    let model: GameModel
    let onMenu: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Button(action: onMenu) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .padding(8)
                    .background(.black.opacity(0.25), in: Circle())
            }
            .foregroundStyle(.white)
            Spacer()
            VStack(spacing: 2) {
                Text("\(model.table.score.total)")
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 0, x: 2, y: 2)
                    .contentTransition(.numericText())
                    .animation(.default, value: model.table.score.total)
                if let limit = model.drawLimit { drawsLabel(limit) }
            }
            Spacer()
            PipesLeftBadge(remaining: model.table.pipesRemaining)
        }
    }

    private func drawsLabel(_ limit: Int) -> some View {
        let drawn = model.table.stats.totalDraws
        return Text("Draws \(drawn) of \(limit)")
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(drawn > limit ? Color.red.opacity(0.85) : Color.black.opacity(0.3), in: Capsule())
    }
}

/// The Turbo meter: three-card plays fill it, the clock drains it, and it goes
/// away when empty.
struct TurboMeter: View {
    let fraction: Double

    private var full: Bool { fraction >= 1 }
    private static let width: CGFloat = 80

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(.yellow)
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.35))
                Rectangle()
                    .fill(LinearGradient(colors: [.yellow, .orange, .red], startPoint: .leading, endPoint: .trailing))
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: Self.width * min(1, max(0, fraction)))
                    }
                Text(full ? "TURBO!" : "Turbo")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 0, x: 1, y: 1)
                    .frame(maxWidth: .infinity)
            }
            .frame(width: Self.width, height: 14)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.8), lineWidth: 1.5))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.black.opacity(0.3), in: Capsule())
        .scaleEffect(full ? 1.12 : 1, anchor: .leading)
        .animation(.spring(duration: 0.3), value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Turbo meter")
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

/// "+5s" rising off the clock after a three-card play, then fading.
struct TimeBonusPop: View {
    let seconds: Int
    @State private var rise: CGFloat = 0
    @State private var scale: CGFloat = 0.3
    @State private var opacity: Double = 1

    var body: some View {
        Text("+\(seconds)s")
            .font(.system(size: 26, weight: .black, design: .rounded))
            .foregroundStyle(.green)
            .shadow(color: .black, radius: 0, x: 2, y: 2)
            .fixedSize()
            .scaleEffect(scale)
            .offset(y: rise)
            .opacity(opacity)
            .allowsHitTesting(false)
            .task {
                withAnimation(.spring(duration: 0.35, bounce: 0.5)) { scale = 1; rise = -26 }
                try? await Task.sleep(for: .seconds(1))
                withAnimation(.easeIn(duration: 0.4)) { rise = -50; opacity = 0 }
            }
    }
}

/// How many pipes are left, big enough to read mid-flap. From 3 left it
/// turns hot, pulses, and shakes each time one is cleared.
struct PipesLeftBadge: View {
    let remaining: Int
    @State private var pulse = false

    private var close: Bool { remaining <= 3 }

    var body: some View {
        VStack(spacing: -2) {
            Text("\(remaining)")
                .font(.system(size: 28, weight: .black, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
            Text(remaining == 1 ? "pipe left" : "pipes left")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(close ? .black : .white)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(close ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(Color.black.opacity(0.3)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(close ? Color.orange : Color.white.opacity(0.6), lineWidth: close ? 3 : 1.5)
        )
        .scaleEffect(close && pulse ? 1.12 : 1)
        .modifier(Shake(animatableData: close ? CGFloat(3 - remaining) : 0))
        .animation(.linear(duration: 0.4), value: remaining)
        .animation(close ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true) : .default, value: pulse)
        .onChange(of: close, initial: true) { _, isClose in pulse = isClose }
    }
}

/// A full-width bar on the line between the flight scene and the table.
struct TimerBar: View {
    let fraction: Double
    let secondsLeft: Double?

    private var color: Color {
        fraction > 0.5 ? .green : (fraction > 0.25 ? .yellow : .red)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.feltDark)
                Rectangle().fill(color)
                    .frame(width: max(0, geo.size.width * fraction))
                if let secondsLeft {
                    Text("\(Int(secondsLeft.rounded(.up)))s")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .shadow(color: .black, radius: 0, x: 1, y: 1)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 14)
        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.55)).frame(height: 2) }
        .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.35)).frame(height: 1) }
    }
}

/// Draw and discard piles, play area, and the hand. The pipe cards live on the
/// pipes in the flight scene, and there is no "need" readout: the player reads
/// the two pipe cards and does the math.
struct TableView: View {
    let model: GameModel

    var body: some View {
        VStack(spacing: 10) {
            PilesRow(model: model)
            PlayAreaView(model: model)
            Spacer(minLength: 0)
            HandView(model: model)
                .padding(.bottom, 6)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .background(
            LinearGradient(colors: [.felt, .feltDark], startPoint: .top, endPoint: .bottom)
        )
    }
}

struct PilesRow: View {
    let model: GameModel

    var body: some View {
        let game = model.table
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Up to \(model.maxCards) cards\nApart = add\nOn top = subtract")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize()
                if model.turboRules != nil {
                    // Keeps its place while empty so the hint doesn't jump.
                    TurboMeter(fraction: model.turboFraction)
                        .opacity(model.turboFraction > 0 ? 1 : 0)
                        .animation(.easeOut(duration: 0.25), value: model.turboFraction > 0)
                }
            }

            Spacer(minLength: 4)

            if model.canPass {
                Button("Pass") { model.pass() }
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .transition(.scale)
            }

            pile(title: "Draw (\(game.flapDeck.count))") {
                Button {
                    model.draw()
                } label: {
                    if game.flapDeck.isEmpty {
                        ZStack {
                            EmptyPileView(size: CardMetrics.small)
                            if !game.discard.isEmpty {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                        }
                    } else {
                        CardBackView(size: CardMetrics.small)
                    }
                }
                .buttonStyle(.plain)
                .disabled(!model.isPlaying)
            }
            pile(title: "Discard") {
                if let top = game.discard.last {
                    CardView(card: top, size: CardMetrics.small)
                } else {
                    EmptyPileView(size: CardMetrics.small)
                }
            }
        }
        .animation(.spring(duration: 0.3), value: model.canPass)
    }

    private func pile<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 3) {
            content()
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// Where cards are played: up to three. Stacks sit apart and add; cards in a
/// stack subtract in the order they were placed.
struct PlayAreaView: View {
    let model: GameModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.black.opacity(0.18))
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))

            if model.playArea.isEmpty {
                VStack(spacing: 4) {
                    Text("Drag or tap cards here")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("A \u{2605} wild clears any pipe on its own")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                    if let turbo = model.turboRules {
                        Text("3-card plays: +\(Int(turbo.bonusSeconds))s and charge Turbo")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.yellow.opacity(0.9))
                    }
                }
                .foregroundStyle(.white.opacity(0.7))
            } else {
                stacks
            }
        }
        .frame(height: CardMetrics.size.height + 34)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named("table"))
        } action: { frame in
            model.playAreaFrame = frame
        }
        .modifier(Shake(animatableData: CGFloat(model.shakeCount)))
        .animation(.linear(duration: 0.35), value: model.shakeCount)
        .animation(.spring(duration: 0.25), value: model.playArea)
    }

    /// How far each card in a stack sits from the one under it.
    private static let stackStep = CGSize(width: 22, height: 12)

    private var stacks: some View {
        HStack(spacing: 10) {
            ForEach(Array(model.playArea.enumerated()), id: \.element.first?.id) { index, stack in
                if index > 0 {
                    symbol("+")
                }
                stackView(stack)
            }
        }
    }

    private func stackView(_ stack: [Card]) -> some View {
        let step = Self.stackStep
        let extra = CGFloat(stack.count - 1)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(stack.enumerated()), id: \.element.id) { layer, card in
                playCard(card)
                    .offset(x: step.width * CGFloat(layer), y: step.height * CGFloat(layer))
                if layer > 0 {
                    symbol("\u{2212}")
                        .scaleEffect(0.8)
                        .offset(x: step.width * CGFloat(layer) + CardMetrics.size.width - 18,
                                y: step.height * CGFloat(layer) - 10)
                }
            }
        }
        .frame(width: CardMetrics.size.width + step.width * extra,
               height: CardMetrics.size.height + step.height * extra,
               alignment: .topLeading)
    }

    private func symbol(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 22, weight: .black, design: .rounded))
            .foregroundStyle(.black)
            .frame(width: 30, height: 30)
            .background(.yellow, in: Circle())
            .overlay(Circle().stroke(.black.opacity(0.5), lineWidth: 1.5))
    }

    private func playCard(_ card: Card) -> some View {
        CardView(card: card)
            .opacity(model.dragging == card ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named("table"))
            } action: { frame in
                model.playAreaCardFrames[card.id] = frame
            }
            .onTapGesture { model.tapPlayAreaCard(card) }
            .gesture(cardDrag(card))
    }

    private func cardDrag(_ card: Card) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("table"))
            .onChanged { model.dragChanged(card, to: $0.location) }
            .onEnded { model.dragEnded(card, at: $0.location) }
    }
}

/// The hand, squeezed to fit however many cards it holds. Tap a card to play
/// it apart (add), or drag it onto a card in the play area (subtract).
struct HandView: View {
    let model: GameModel

    /// Gap between hand cards; negative when they have to overlap to fit.
    static func spacing(count: Int, width: CGFloat) -> CGFloat {
        guard count > 1 else { return 0 }
        return min(6, (width - CardMetrics.size.width) / CGFloat(count - 1) - CardMetrics.size.width)
    }

    var body: some View {
        GeometryReader { geo in
            let cards = model.handCards
            HStack(spacing: Self.spacing(count: cards.count, width: geo.size.width)) {
                ForEach(cards, id: \.id) { card in
                    let missed = model.missedCardIDs.contains(card.id)
                    CardView(card: card)
                        .overlay {
                            if missed {
                                RoundedRectangle(cornerRadius: 7)
                                    .strokeBorder(.yellow, lineWidth: 4)
                                    .shadow(color: .yellow, radius: 8)
                            }
                        }
                        .scaleEffect(missed ? 1.12 : 1)
                        .offset(y: missed ? -30 : 0)
                        .zIndex(missed ? 1 : 0)
                        .opacity(model.dragging == card ? 0 : 1)
                        .onTapGesture { model.tapHandCard(card) }
                        .gesture(
                            DragGesture(minimumDistance: 4, coordinateSpace: .named("table"))
                                .onChanged { model.dragChanged(card, to: $0.location) }
                                .onEnded { model.dragEnded(card, at: $0.location) }
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.spring(duration: 0.3), value: cards.map(\.id))
            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: model.missedCardIDs)
            // A burst swaps in a fresh row, so the old cards vanish here at once
            // (HandBurstView flies them off) instead of sliding down.
            .id(model.burstCount)
            .transition(.identity)
        }
        .frame(height: CardMetrics.size.height + 8)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named("table"))
        } action: { frame in
            model.handFrame = frame
        }
        .overlay(alignment: .top) {
            if let missed = model.missedPlay {
                Text("You had it: \(missed.displayText)")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.yellow, in: Capsule())
                    .offset(y: -66)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: model.missedPlay)
        .overlay(alignment: .topTrailing) {
            Text(handCount)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .offset(y: -14)
        }
    }

    /// "7 of 10 in hand", or just the count when there is no limit.
    private var handCount: String {
        let game = model.table
        let count = model.burst == nil ? game.hand.count : 0
        guard let limit = game.config.maxHandSize else { return "\(count) in hand" }
        return "\(count) of \(limit) in hand"
    }
}
