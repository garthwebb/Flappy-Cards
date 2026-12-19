import SpriteKit
import FlappyCardsCore

/// The flight scene: the bird, the pipes, and the ground.
///
/// The pipe card value is the gap height (10 bands), and the card itself is
/// dealt onto its pipe, so the player reads the numbers off the course. The bird sits just past
/// the pipe it last cleared (the track card) and glides down as the turn timer
/// runs, reaching the ground exactly when time runs out. On a clear it flaps
/// (or dives) to the next gap and the course scrolls one pipe along.
///
/// The scene also drives the game clock: `update(_:)` calls `model.tick(_:)`.
final class FlightScene: SKScene {
    private let model: GameModel

    private let bird = BirdNode()
    private let ground = GroundNode()
    private let clouds = SKNode()
    private let cameraNode = SKCameraNode()
    /// [the pipe the bird just cleared, the target pipe].
    private var pipes: [PipeNode] = []

    private enum Mode { case waiting, gliding, animating, over }
    private var mode = Mode.waiting
    private var lastTime: TimeInterval = 0
    private var glideStartY: CGFloat = 0
    private var builtForSize: CGSize = .zero
    private var winPending = false

    init(model: GameModel) {
        self.model = model
        super.init(size: CGSize(width: 390, height: 400))
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = Palette.sky
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Geometry

    private var groundHeight: CGFloat { max(36, size.height * 0.11) }
    private var spacing: CGFloat { size.width * 0.62 }
    private var birdX: CGFloat { size.width * 0.32 }
    private var clearedPipeX: CGFloat { birdX - spacing * 0.35 }
    private var targetPipeX: CGFloat { clearedPipeX + spacing }
    private var band: CGFloat { (size.height - groundHeight) / 11 }
    private var gapHalf: CGFloat { max(band * 0.95, 26) }

    /// Center of the gap for a pipe value (1 = lowest, 10 = highest).
    private func gapY(_ value: Int) -> CGFloat {
        let minY = groundHeight + gapHalf + 6
        let maxY = size.height - gapHalf - 6
        let clamped = CGFloat(min(10, max(1, value)) - 1)
        return minY + (maxY - minY) * clamped / 9
    }

    private var birdRestY: CGFloat { groundHeight + bird.radius * 0.8 }

    // MARK: - Setup

    override func didMove(to view: SKView) {
        if bird.parent == nil {
            addChild(cameraNode)
            camera = cameraNode
            addChild(clouds)
            addChild(ground)
            addChild(bird)
            bird.zPosition = 20
            ground.zPosition = 10
            clouds.zPosition = -10
        }
        rebuild()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard bird.parent != nil else { return }
        rebuild()
    }

    /// Lays everything out for the current size and game state.
    private func rebuild() {
        guard size.width > 10, size.height > 10, size != builtForSize else { return }
        builtForSize = size
        cameraNode.position = CGPoint(x: size.width / 2, y: size.height / 2)

        ground.layout(width: size.width, height: groundHeight)
        buildClouds()

        pipes.forEach { $0.removeFromParent() }
        pipes = []
        let game = model.game
        if let current = game.currentPipe {
            pipes.append(makePipe(current, x: clearedPipeX))
        }
        if let target = game.targetPipe {
            pipes.append(makePipe(target, x: targetPipeX))
        }

        let y = mode == .over ? birdRestY : gapY(game.currentPipe?.value ?? 5)
        bird.position = CGPoint(x: birdX, y: y)
        glideStartY = y

        if mode == .waiting, game.phase == .revealing {
            bird.zRotation = 0
            bird.flapSlowly()
            if game.pipesCleared == 0 {
                // Deal the first two pipe cards onto their pipes.
                for (i, pipe) in pipes.enumerated() { pipe.dealCard(delay: 0.15 + 0.3 * Double(i)) }
            }
            // A beat to read the first pipes, then the clock starts.
            run(.sequence([.wait(forDuration: 1.3), .run { [weak self] in self?.model.sceneReadyForTurn() }]),
                withKey: "firstTurn")
        }
    }

    private func makePipe(_ card: Card, x: CGFloat) -> PipeNode {
        let pipe = PipeNode(
            value: card.value,
            gapY: gapY(card.value),
            gapHalf: gapHalf,
            groundHeight: groundHeight,
            sceneHeight: size.height
        )
        pipe.position = CGPoint(x: x, y: 0)
        pipe.zPosition = 5
        addChild(pipe)
        return pipe
    }

    private func buildClouds() {
        clouds.removeAllChildren()
        for i in 0..<5 {
            let cloud = CloudNode(scale: CGFloat.random(in: 0.6...1.1))
            cloud.position = CGPoint(
                x: CGFloat(i) * size.width / 4 + CGFloat.random(in: -20...20),
                y: CGFloat.random(in: (size.height * 0.45)...(size.height * 0.92))
            )
            clouds.addChild(cloud)
        }
    }

    // MARK: - Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 0 : min(currentTime - lastTime, 0.1)
        lastTime = currentTime

        model.tick(dt)
        for event in model.takeSceneEvents() {
            switch event {
            case .pipeCleared: flapThrough()
            case .won: winPending = true
            case .lost(let reason): crash(reason)
            default: break
            }
        }

        if mode == .waiting, model.game.phase == .awaitingPlay {
            mode = .gliding
            glideStartY = bird.position.y
            bird.flapSlowly()
        }

        if mode == .gliding {
            glide()
        }

        if mode != .over {
            let speed: CGFloat = mode == .animating ? 260 : 30
            ground.scroll(by: speed * dt)
            scrollClouds(by: (mode == .animating ? 40 : 8) * dt)
        }
    }

    /// The fall is the timer: the bird reaches the ground as time runs out.
    private func glide() {
        let game = model.game
        guard game.phase == .awaitingPlay, let limit = game.timeLimit, let left = game.timeRemaining, limit > 0 else { return }
        let progress = CGFloat(1 - left / limit)
        let eased = pow(progress, 1.6)
        bird.position.y = glideStartY + (birdRestY - glideStartY) * eased
        bird.zRotation = -0.15 - 0.55 * eased
    }

    private func scrollClouds(by dx: CGFloat) {
        for cloud in clouds.children {
            cloud.position.x -= dx * cloud.xScale
            if cloud.position.x < -80 { cloud.position.x += size.width + 160 }
        }
    }

    // MARK: - Animations

    /// The bird flaps (or dives) to the next gap and the course scrolls one pipe.
    private func flapThrough() {
        guard pipes.count == 2 else { return }
        mode = .animating
        removeAction(forKey: "firstTurn")
        let game = model.game
        let target = pipes[1]
        let targetY = gapY(target.value)
        let rising = targetY > bird.position.y + 1

        bird.removeAction(forKey: "move")
        bird.flapFast()
        let move = SKAction.moveTo(y: targetY, duration: 0.22)
        move.timingMode = .easeOut
        let tilt = SKAction.rotate(toAngle: rising ? 0.45 : (abs(targetY - bird.position.y) < 2 ? 0 : -0.35), duration: 0.1)
        let level = SKAction.rotate(toAngle: 0, duration: 0.25)
        bird.run(.sequence([.group([move, tilt]), level]), withKey: "move")

        // The next pipe comes in from the right, if the course goes on.
        if let next = game.targetPipe, !game.phase.isOver {
            let newPipe = makePipe(next, x: targetPipeX + spacing)
            newPipe.dealCard(delay: 0.25)
            pipes.append(newPipe)
        }

        let scroll = SKAction.moveBy(x: -spacing, y: 0, duration: 0.55)
        scroll.timingMode = .easeInEaseOut
        let cleared = pipes.removeFirst()
        cleared.run(.sequence([scroll, .removeFromParent()]))
        for pipe in pipes { pipe.run(scroll) }

        // Wait for the new pipe card to land before the clock starts.
        run(.sequence([.wait(forDuration: 0.75), .run { [weak self] in self?.afterFlap() }]))
    }

    private func afterFlap() {
        if winPending {
            flyAway()
            return
        }
        mode = .waiting
        glideStartY = bird.position.y
        model.sceneReadyForTurn()
    }

    /// Victory lap: the bird loops and flies off to the right.
    private func flyAway() {
        mode = .over
        bird.flapFast()
        let loop = SKAction.rotate(byAngle: .pi * 2, duration: 0.5)
        let up = SKAction.moveBy(x: 0, y: 40, duration: 0.5)
        up.timingMode = .easeOut
        let away = SKAction.moveTo(x: size.width + 80, duration: 0.7)
        away.timingMode = .easeIn
        bird.run(.sequence([.group([loop, up]), away]))
        run(.sequence([.wait(forDuration: 1.3), .run { [weak self] in self?.model.finishGame() }]))
    }

    /// Splat: the bird hits the ground, the screen flashes and shakes.
    private func crash(_ reason: LossReason) {
        mode = .over
        bird.removeAllActions()
        bird.stopFlapping()
        let fall = SKAction.moveTo(y: birdRestY, duration: reason == .timeout ? 0.05 : 0.35)
        fall.timingMode = .easeIn
        let nose = SKAction.rotate(toAngle: -.pi / 2, duration: 0.2)
        bird.run(.group([fall, nose]))

        let flash = SKShapeNode(rectOf: CGSize(width: size.width * 2, height: size.height * 2))
        flash.fillColor = .white
        flash.strokeColor = .clear
        flash.alpha = 0.85
        flash.zPosition = 100
        cameraNode.addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))

        let center = cameraNode.position
        var shakes: [SKAction] = []
        for i in 0..<8 {
            let amount = CGFloat(8 - i)
            shakes.append(.move(to: CGPoint(x: center.x + CGFloat.random(in: -amount...amount),
                                            y: center.y + CGFloat.random(in: -amount...amount)), duration: 0.03))
        }
        shakes.append(.move(to: center, duration: 0.03))
        cameraNode.run(.sequence(shakes))

        run(.sequence([.wait(forDuration: 1.1), .run { [weak self] in self?.model.finishGame() }]))
    }
}
