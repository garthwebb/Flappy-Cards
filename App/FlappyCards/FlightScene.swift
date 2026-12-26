import SpriteKit
import FlappyCardsCore

/// The flight scene: the bird, the pipes, and the ground.
///
/// The pipe card value is the gap height (10 bands), and the card itself is
/// dealt onto its pipe, so the player reads the numbers off the course. The bird sits just past
/// the pipe it last cleared (the track card) and drifts right as the turn timer
/// runs, reaching the next pipe exactly when time runs out and crashing into it.
/// While the player builds a play, the bird flies to the height the cards in
/// the play area make, counted from the current gap: a positive value climbs,
/// a negative one (a stack with the bigger card on top) dives. On a clear
/// it flaps (or dives) through the gap and the course scrolls one pipe along.
/// Turbo shoots it through several pipes in a row, trailing sparks.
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
    /// Where the bird was when the clock started; it drifts right from here.
    private var glideStartX: CGFloat = 0
    /// The play value the bird last aimed at, to flap when it changes.
    private var aimedValue = 0
    private var builtForSize: CGSize = .zero
    private var winPending = false
    /// Pipes still to bring in from the right during the current animation, in order.
    private var upcomingPipes: [Card] = []
    /// Turbo pipes the bird still has to shoot through, and the points to show for them.
    private var turboLeft = 0
    private var turboPoints = 0
    private var inTurbo = false
    /// Course speed in points per second, for the ground.
    private var animationSpeed: CGFloat = 260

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

    /// Half the width of a pipe's lip, the widest part of the pipe.
    private let pipeHalfWidth: CGFloat = 31
    /// How far the beak sticks out in front of the bird's center.
    private let beakReach: CGFloat = 24
    /// Where the bird's beak touches the target pipe: the end of the drift.
    private var contactX: CGFloat { targetPipeX - pipeHalfWidth - beakReach }

    /// The height for a play value, in gap units counted from the current
    /// pipe: positive goes up, negative (a stack) goes down. Not clamped to
    /// the 1...10 gaps, so an overshoot shows; only the sky and ground stop it.
    private func aimY(for playValue: Int) -> CGFloat {
        let current = model.game.currentPipe?.value ?? 5
        let level = CGFloat(current + playValue)
        let minY = groundHeight + gapHalf + 6
        let maxY = size.height - gapHalf - 6
        let y = minY + (maxY - minY) * (level - 1) / 9
        return min(size.height - bird.radius - 4, max(groundHeight + bird.radius + 4, y))
    }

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

        if mode == .over {
            bird.position.y = birdRestY
        } else {
            let x = mode == .gliding ? bird.position.x : birdX
            bird.position = CGPoint(x: x, y: gapY(game.currentPipe?.value ?? 5))
            glideStartX = birdX
        }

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
        var clearedPipe = false
        for event in model.takeSceneEvents() {
            switch event {
            case .pipeCleared:
                clearedPipe = true
            case .turbo(let pipes, let points):
                upcomingPipes = pipes
                turboLeft = pipes.count
                turboPoints = points
            case .won: winPending = true
            case .lost(let reason): crash(reason)
            default: break
            }
        }
        if clearedPipe { startFlap() }

        if mode == .waiting, model.game.phase == .awaitingPlay {
            mode = .gliding
            glideStartX = bird.position.x
            aimedValue = 0
            bird.flapSlowly()
        }

        if mode == .gliding {
            glide(dt)
        }

        if mode != .over {
            let speed: CGFloat = mode == .animating ? animationSpeed : 30
            ground.scroll(by: speed * dt)
            scrollClouds(by: (mode == .animating ? (inTurbo ? 120 : 40) : 8) * dt)
        }
        if inTurbo { leaveSpark() }
    }

    /// The drift is the timer: the bird reaches the next pipe as time runs out.
    /// Its height follows the cards in the play area.
    private func glide(_ dt: TimeInterval) {
        let game = model.game
        guard game.phase == .awaitingPlay else { return }

        if let limit = game.timeLimit, let left = game.timeRemaining, limit > 0 {
            let progress = CGFloat(max(0, min(1, 1 - left / limit)))
            bird.position.x = glideStartX + (contactX - glideStartX) * progress
        }

        // Fly to the height the play area makes; flap hard when it changes.
        let value = model.currentPlay?.value ?? 0
        if value != aimedValue {
            aimedValue = value
            bird.flapFast()
            bird.run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.bird.flapSlowly() }]),
                     withKey: "settle")
        }
        let dy = aimY(for: value) - bird.position.y
        let step = dy * CGFloat(min(1, dt * 7))
        bird.position.y += step
        let climb = dt > 0 ? step / CGFloat(dt) : 0
        let tilt = max(-0.5, min(0.5, climb * 0.004))
        bird.zRotation += (tilt - bird.zRotation) * CGFloat(min(1, dt * 10))
    }

    private func scrollClouds(by dx: CGFloat) {
        for cloud in clouds.children {
            cloud.position.x -= dx * cloud.xScale
            if cloud.position.x < -80 { cloud.position.x += size.width + 160 }
        }
    }

    // MARK: - Animations

    /// The played pipe, then any Turbo pipes, then the next one to play.
    private func startFlap() {
        guard pipes.count == 2 else { return }
        mode = .animating
        removeAction(forKey: "firstTurn")
        if let next = model.game.targetPipe, !model.game.phase.isOver { upcomingPipes.append(next) }
        // The next pipe card needs time to land before the clock starts.
        flapThrough(seconds: 0.55, pause: 0.2)
    }

    /// The bird flaps (or dives) to the next gap and the course scrolls one pipe.
    private func flapThrough(seconds: TimeInterval, pause: TimeInterval) {
        guard pipes.count == 2 else {
            endTurbo()
            afterFlap()
            return
        }
        animationSpeed = spacing / CGFloat(seconds)
        let target = pipes[1]
        let targetY = gapY(target.value)
        let rising = targetY > bird.position.y + 1

        bird.removeAction(forKey: "move")
        bird.removeAction(forKey: "settle")
        bird.flapFast()
        let move = SKAction.moveTo(y: targetY, duration: seconds * 0.4)
        move.timingMode = .easeOut
        // Back to its spot just past the pipe, keeping pace with the scroll,
        // so it passes through the gap it just cleared.
        let back = SKAction.moveTo(x: birdX, duration: seconds)
        back.timingMode = .easeInEaseOut
        bird.run(back, withKey: "drift")
        let tilt = SKAction.rotate(toAngle: rising ? 0.45 : (abs(targetY - bird.position.y) < 2 ? 0 : -0.35), duration: 0.1)
        let level = SKAction.rotate(toAngle: 0, duration: 0.25)
        bird.run(.sequence([.group([move, tilt]), level]), withKey: "move")

        // The next pipe comes in from the right, if the course goes on.
        if !upcomingPipes.isEmpty {
            let next = upcomingPipes.removeFirst()
            let newPipe = makePipe(next, x: targetPipeX + spacing)
            // Turbo pipes go by too fast to deal onto; the next one to play gets the flourish.
            if upcomingPipes.isEmpty { newPipe.dealCard(delay: seconds * 0.45) }
            pipes.append(newPipe)
        }

        let scroll = SKAction.moveBy(x: -spacing, y: 0, duration: seconds)
        // Turbo runs at a steady speed so the pipes blur into one dash.
        scroll.timingMode = inTurbo ? .linear : .easeInEaseOut
        let cleared = pipes.removeFirst()
        cleared.run(.sequence([scroll, .removeFromParent()]))
        for pipe in pipes { pipe.run(scroll) }

        run(.sequence([.wait(forDuration: seconds + pause), .run { [weak self] in self?.nextFlap() }]))
    }

    /// Carries on through the Turbo pipes, if any are left.
    private func nextFlap() {
        guard turboLeft > 0 else {
            endTurbo()
            afterFlap()
            return
        }
        if !inTurbo { startTurbo() }
        turboLeft -= 1
        // Hold after the last one so the next pipe card can land.
        flapThrough(seconds: 0.36, pause: turboLeft == 0 ? 0.4 : 0)
    }

    private func startTurbo() {
        inTurbo = true
        bird.run(.scale(to: 1.25, duration: 0.12))

        let title = SKLabelNode(text: "TURBO! +\(turboPoints)")
        title.fontName = "HelveticaNeue-CondensedBlack"
        title.fontSize = 34
        title.fontColor = .yellow
        title.verticalAlignmentMode = .center
        title.position = CGPoint(x: size.width / 2, y: groundHeight / 2)
        title.zPosition = 50
        let shadow = SKLabelNode(text: title.text)
        shadow.fontName = title.fontName
        shadow.fontSize = title.fontSize
        shadow.fontColor = Palette.ink
        shadow.verticalAlignmentMode = .center
        shadow.position = CGPoint(x: 2, y: -2)
        shadow.zPosition = -1
        title.addChild(shadow)
        title.setScale(0.2)
        addChild(title)
        title.run(.sequence([
            .scale(to: 1.15, duration: 0.15), .scale(to: 1, duration: 0.1),
            .wait(forDuration: 1.4), .fadeOut(withDuration: 0.3), .removeFromParent(),
        ]))
    }

    private func endTurbo() {
        upcomingPipes = []
        turboLeft = 0
        guard inTurbo else { return }
        inTurbo = false
        bird.run(.scale(to: 1, duration: 0.2))
    }

    /// One spark of the trail behind a Turbo bird.
    private func leaveSpark() {
        let spark = SKShapeNode(circleOfRadius: .random(in: 4...9))
        spark.fillColor = [SKColor.yellow, .orange, Palette.cardRed].randomElement() ?? .yellow
        spark.strokeColor = .clear
        spark.position = CGPoint(x: bird.position.x - 18, y: bird.position.y + .random(in: -8...8))
        spark.zPosition = 19
        addChild(spark)
        spark.run(.sequence([
            .group([.moveBy(x: -120, y: .random(in: -14...14), duration: 0.35),
                    .scale(to: 0.1, duration: 0.35), .fadeOut(withDuration: 0.35)]),
            .removeFromParent(),
        ]))
    }

    private func afterFlap() {
        if winPending {
            flyAway()
            return
        }
        mode = .waiting
        bird.flapSlowly()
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

    /// Splat: on a timeout the bird smacks into the pipe and drops; otherwise
    /// it falls out of the sky. The screen flashes and shakes either way.
    private func crash(_ reason: LossReason) {
        mode = .over
        bird.removeAllActions()
        bird.stopFlapping()
        let fall = SKAction.moveTo(y: birdRestY, duration: 0.35)
        fall.timingMode = .easeIn
        let nose = SKAction.rotate(toAngle: -.pi / 2, duration: 0.2)
        if reason == .timeout {
            bird.position.x = contactX
            let bounce = SKAction.moveBy(x: -14, y: 6, duration: 0.12)
            bounce.timingMode = .easeOut
            let squash = SKAction.sequence([.scaleX(to: 0.7, y: 1.15, duration: 0.05), .scale(to: 1, duration: 0.1)])
            bird.run(.sequence([.group([bounce, squash]), .group([fall, nose])]))
        } else {
            bird.run(.group([fall, nose]))
        }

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
