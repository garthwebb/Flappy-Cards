import SwiftUI
import SpriteKit
import FlappyCardsCore

/// The game screen: flight scene on top, card table below.
struct GameView: View {
    let model: GameModel
    let onRestart: () -> Void
    let onMenu: () -> Void
    @State private var scene: FlightScene

    init(model: GameModel, onRestart: @escaping () -> Void, onMenu: @escaping () -> Void) {
        self.model = model
        self.onRestart = onRestart
        self.onMenu = onMenu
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
                    if let banner = model.banner {
                        Text(banner)
                            .font(.system(.headline, design: .rounded).weight(.heavy))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.yellow, in: Capsule())
                            .overlay(Capsule().stroke(.black.opacity(0.6), lineWidth: 2))
                            .padding(.top, 56)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(height: geo.size.height * 0.46)
                .animation(.spring(duration: 0.3), value: model.banner)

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
        .coordinateSpace(name: "table")
        .overlay {
            if model.showResults {
                ResultsView(model: model, onRestart: onRestart, onMenu: onMenu)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.showResults)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.flapCount)
        .sensoryFeedback(.error, trigger: model.crashCount)
        .sensoryFeedback(.warning, trigger: model.shakeCount)
        .sensoryFeedback(.selection, trigger: model.drawCount)
    }
}

extension Color {
    static let felt = Color(red: 0.12, green: 0.42, blue: 0.30)
    static let feltDark = Color(red: 0.08, green: 0.30, blue: 0.21)
}

/// Score, pipes left, and the timer bar.
struct HUDView: View {
    let model: GameModel
    let onMenu: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Button(action: onMenu) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .padding(8)
                        .background(.black.opacity(0.25), in: Circle())
                }
                .foregroundStyle(.white)
                Spacer()
                Text("\(model.table.score.total)")
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 0, x: 2, y: 2)
                    .contentTransition(.numericText())
                    .animation(.default, value: model.table.score.total)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(model.table.pipesRemaining)")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                    Text("pipes left")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 0, x: 1, y: 1)
            }
            TimerBar(fraction: model.timeFraction, secondsLeft: model.secondsLeft)
        }
    }
}

struct TimerBar: View {
    let fraction: Double
    let secondsLeft: Double?

    private var color: Color {
        fraction > 0.5 ? .green : (fraction > 0.25 ? .yellow : .red)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.3))
                Capsule().fill(color)
                    .frame(width: max(0, geo.size.width * fraction))
                if let secondsLeft {
                    Text("\(Int(secondsLeft.rounded(.up)))s")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black, radius: 0, x: 1, y: 1)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 12)
        .overlay(Capsule().stroke(.white.opacity(0.8), lineWidth: 1.5))
    }
}

/// Piles row, readout, play area, and the hand.
struct TableView: View {
    let model: GameModel

    var body: some View {
        VStack(spacing: 10) {
            PilesRow(model: model)
            Readout(model: model)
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
            pile(title: "Bird at") {
                if let card = game.currentPipe {
                    CardView(card: card, kind: .pipe, size: CardMetrics.small)
                } else {
                    EmptyPileView(size: CardMetrics.small)
                }
            }
            pile(title: "Next gap") {
                if let card = game.targetPipe {
                    CardView(card: card, kind: .pipe, size: CardMetrics.small)
                        .id(card.id)
                        .transition(.asymmetric(insertion: .scale.combined(with: .opacity), removal: .opacity))
                } else {
                    EmptyPileView(size: CardMetrics.small)
                }
            }
            .animation(.spring(duration: 0.35), value: game.targetPipe?.id)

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

/// "Need +5" and the value of the cards in the play area.
struct Readout: View {
    let model: GameModel

    var body: some View {
        let distance = model.table.distance ?? 0
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: distance > 0 ? "arrow.up" : (distance < 0 ? "arrow.down" : "arrow.right"))
                Text("Need \(distance.signed)")
            }
            .font(.system(size: 22, weight: .black, design: .rounded))
            .foregroundStyle(.yellow)

            if let play = model.currentPlay {
                Text(expression(play))
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(play.value == distance ? Color.green : Color.white)
                    .monospacedDigit()
            } else if distance == 0, model.isPlaying {
                Text("Pass, or shed a pair")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func expression(_ play: Play) -> String {
        switch play {
        case .single(let card): "\(card.value) = \(play.value.signed)"
        case .sum(let a, let b): "\(a.value) + \(b.value) = \(play.value.signed)"
        case .difference(let rear, let front): "\(rear.value) \u{2212} \(front.value) = \(play.value.signed)"
        default: play.description
        }
    }
}

/// Where cards are played. Apart = add, on top = subtract (back minus front).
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
                    Text("Apart = add  \u{00B7}  On top = subtract")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.7))
            } else if model.layout == .stacked, model.playArea.count == 2 {
                stacked
            } else {
                spread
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
        .animation(.spring(duration: 0.25), value: model.layout)
    }

    private var spread: some View {
        HStack(spacing: 14) {
            ForEach(Array(model.playArea.enumerated()), id: \.element.id) { index, card in
                if index > 0 {
                    symbol("+")
                }
                playCard(card)
            }
        }
    }

    private var stacked: some View {
        ZStack(alignment: .topLeading) {
            playCard(model.playArea[0])
            playCard(model.playArea[1])
                .offset(x: 26, y: 16)
            symbol("\u{2212}")
                .offset(x: 70, y: -6)
        }
        .frame(width: CardMetrics.size.width + 26, height: CardMetrics.size.height + 16, alignment: .topLeading)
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

    var body: some View {
        GeometryReader { geo in
            let cards = model.handCards
            let width = CardMetrics.size.width
            let spacing: CGFloat = cards.count > 1
                ? min(6, (geo.size.width - width) / CGFloat(cards.count - 1) - width)
                : 0
            HStack(spacing: spacing) {
                ForEach(cards, id: \.id) { card in
                    CardView(card: card)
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
        }
        .frame(height: CardMetrics.size.height + 8)
        .overlay(alignment: .topTrailing) {
            Text("\(model.table.hand.count) in hand")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .offset(y: -14)
        }
    }
}
