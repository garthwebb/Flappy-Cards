import SpriteKit

/// Placeholder art, all drawn in code: our own bird, pipes, ground and clouds.
/// It nods to the classic bird game without reusing any of its sprites.
enum Palette {
    static let sky = SKColor(red: 0.47, green: 0.78, blue: 0.93, alpha: 1)
    static let pipe = SKColor(red: 0.30, green: 0.69, blue: 0.42, alpha: 1)
    static let pipeDark = SKColor(red: 0.13, green: 0.38, blue: 0.22, alpha: 1)
    static let pipeLight = SKColor(red: 0.55, green: 0.85, blue: 0.58, alpha: 1)
    static let sand = SKColor(red: 0.89, green: 0.79, blue: 0.55, alpha: 1)
    static let sandDark = SKColor(red: 0.82, green: 0.70, blue: 0.45, alpha: 1)
    static let grass = SKColor(red: 0.48, green: 0.75, blue: 0.26, alpha: 1)
    static let ink = SKColor(red: 0.20, green: 0.15, blue: 0.12, alpha: 1)
    static let cardRed = SKColor(red: 0.84, green: 0.25, blue: 0.22, alpha: 1)
    static let beak = SKColor(red: 0.98, green: 0.60, blue: 0.15, alpha: 1)
}

/// Our bird: a playing card that learned to fly. White card body with a heart
/// pip, a card-back wing, an orange beak.
final class BirdNode: SKNode {
    let radius: CGFloat = 15
    private let wing = SKNode()

    override init() {
        super.init()

        // Tail: two little card corners.
        for (dy, angle) in [(CGFloat(4), CGFloat(0.35)), (-4, -0.35)] {
            let tail = SKShapeNode(rectOf: CGSize(width: 10, height: 7), cornerRadius: 2)
            tail.fillColor = .white
            tail.strokeColor = Palette.ink
            tail.lineWidth = 1.5
            tail.position = CGPoint(x: -15, y: dy)
            tail.zRotation = angle
            addChild(tail)
        }

        let body = SKShapeNode(rectOf: CGSize(width: 30, height: 22), cornerRadius: 5)
        body.fillColor = .white
        body.strokeColor = Palette.ink
        body.lineWidth = 2
        addChild(body)

        let heart = SKLabelNode(text: "\u{2665}")
        heart.fontName = "HelveticaNeue-Bold"
        heart.fontSize = 13
        heart.fontColor = Palette.cardRed
        heart.verticalAlignmentMode = .center
        heart.position = CGPoint(x: -4, y: -3)
        addChild(heart)

        let beakPath = CGMutablePath()
        beakPath.move(to: CGPoint(x: 13, y: 1))
        beakPath.addLine(to: CGPoint(x: 24, y: -2))
        beakPath.addLine(to: CGPoint(x: 13, y: -6))
        beakPath.closeSubpath()
        let beak = SKShapeNode(path: beakPath)
        beak.fillColor = Palette.beak
        beak.strokeColor = Palette.ink
        beak.lineWidth = 1.5
        addChild(beak)

        let eye = SKShapeNode(circleOfRadius: 4.5)
        eye.fillColor = .white
        eye.strokeColor = Palette.ink
        eye.lineWidth = 1.5
        eye.position = CGPoint(x: 7, y: 5)
        addChild(eye)
        let pupil = SKShapeNode(circleOfRadius: 2)
        pupil.fillColor = Palette.ink
        pupil.strokeColor = .clear
        pupil.position = CGPoint(x: 8.5, y: 5)
        addChild(pupil)

        // Wing: a little card back, pivoting at its front edge.
        let wingCard = SKShapeNode(rect: CGRect(x: -17, y: -6, width: 17, height: 12), cornerRadius: 3)
        wingCard.fillColor = Palette.cardRed
        wingCard.strokeColor = .white
        wingCard.lineWidth = 1.5
        let stripe = SKShapeNode(rect: CGRect(x: -14, y: -3, width: 11, height: 6), cornerRadius: 1.5)
        stripe.fillColor = .clear
        stripe.strokeColor = .white
        stripe.lineWidth = 1
        wingCard.addChild(stripe)
        wing.addChild(wingCard)
        wing.position = CGPoint(x: 2, y: 1)
        addChild(wing)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not used") }

    func flapSlowly() { flap(period: 0.28) }
    func flapFast() { flap(period: 0.07) }

    func stopFlapping() {
        wing.removeAction(forKey: "flap")
        wing.zRotation = -0.3
    }

    private func flap(period: TimeInterval) {
        let up = SKAction.rotate(toAngle: -0.7, duration: period)
        let down = SKAction.rotate(toAngle: 0.6, duration: period)
        up.timingMode = .easeInEaseOut
        down.timingMode = .easeInEaseOut
        wing.run(.repeatForever(.sequence([up, down])), withKey: "flap")
    }
}

/// A pipe pair with a gap, stamped with card suits, with its pipe card dealt onto it.
final class PipeNode: SKNode {
    let value: Int
    private let card: PipeCardNode
    private let width: CGFloat = 52
    private let lipHeight: CGFloat = 14

    init(value: Int, gapY: CGFloat, gapHalf: CGFloat, groundHeight: CGFloat, sceneHeight: CGFloat) {
        self.value = value
        self.card = PipeCardNode(value: value)
        super.init()

        let lowerTop = gapY - gapHalf
        let upperBottom = gapY + gapHalf
        let suits = ["\u{2660}", "\u{2663}", "\u{2665}", "\u{2666}"]

        // Lower pipe.
        addSegment(from: groundHeight - 4, to: lowerTop - lipHeight, suit: suits[value % 4])
        addLip(y: lowerTop - lipHeight)
        // Upper pipe.
        addSegment(from: upperBottom + lipHeight, to: sceneHeight + 20, suit: suits[(value + 2) % 4])
        addLip(y: upperBottom)

        // The pipe card itself is dealt onto whichever pipe has more room,
        // right next to the gap, so the numbers sit where the eyes already are.
        let lowerRoom = lowerTop - lipHeight - groundHeight
        let upperRoom = sceneHeight - upperBottom - lipHeight
        let cardHalfHeight = PipeCardNode.size.height / 2
        card.position = lowerRoom >= upperRoom
            ? CGPoint(x: 0, y: lowerTop - lipHeight - cardHalfHeight - 6)
            : CGPoint(x: 0, y: upperBottom + lipHeight + cardHalfHeight + 6)
        card.zPosition = 2
        addChild(card)
    }

    /// Animates the pipe card being dealt onto the pipe: it flies in from the
    /// top right, spinning, and lands with a little bounce.
    func dealCard(delay: TimeInterval = 0) {
        let home = card.position
        card.position = CGPoint(x: home.x + 90, y: home.y + 140)
        card.zRotation = 0.9
        card.setScale(0.4)
        card.alpha = 0
        let fly = SKAction.group([
            .move(to: home, duration: 0.32),
            .rotate(toAngle: 0, duration: 0.32),
            .scale(to: 1.12, duration: 0.32),
            .fadeIn(withDuration: 0.12),
        ])
        fly.timingMode = .easeOut
        card.run(.sequence([.wait(forDuration: delay), fly, .scale(to: 1, duration: 0.12)]))
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not used") }

    private func addSegment(from bottom: CGFloat, to top: CGFloat, suit: String) {
        guard top > bottom else { return }
        let rect = CGRect(x: -width / 2, y: bottom, width: width, height: top - bottom)
        let body = SKShapeNode(rect: rect)
        body.fillColor = Palette.pipe
        body.strokeColor = Palette.pipeDark
        body.lineWidth = 2
        addChild(body)

        let shine = SKShapeNode(rect: CGRect(x: -width / 2 + 6, y: bottom, width: 7, height: top - bottom))
        shine.fillColor = Palette.pipeLight
        shine.strokeColor = .clear
        body.addChild(shine)

        var y = bottom + 24
        while y < top - 12 {
            let pip = SKLabelNode(text: suit)
            pip.fontName = "HelveticaNeue-Bold"
            pip.fontSize = 16
            pip.fontColor = SKColor.white.withAlphaComponent(0.35)
            pip.verticalAlignmentMode = .center
            pip.position = CGPoint(x: 4, y: y)
            body.addChild(pip)
            y += 44
        }
    }

    private func addLip(y: CGFloat) {
        let lip = SKShapeNode(rect: CGRect(x: -width / 2 - 5, y: y, width: width + 10, height: lipHeight), cornerRadius: 3)
        lip.fillColor = Palette.pipe
        lip.strokeColor = Palette.pipeDark
        lip.lineWidth = 2
        lip.zPosition = 1
        addChild(lip)
    }
}

/// A pipe card as it sits on a pipe: big, white, and easy to read at a glance.
/// Matches the pale green pipe cards on the table.
final class PipeCardNode: SKNode {
    static let size = CGSize(width: 46, height: 64)

    init(value: Int) {
        super.init()
        let size = PipeCardNode.size
        let face = SKShapeNode(rectOf: size, cornerRadius: 6)
        face.fillColor = SKColor(red: 0.95, green: 1.0, blue: 0.95, alpha: 1)
        face.strokeColor = Palette.ink
        face.lineWidth = 2
        addChild(face)

        let ink = SKColor(red: 0.1, green: 0.35, blue: 0.2, alpha: 1)
        let big = SKLabelNode(text: "\(value)")
        big.fontName = "AvenirNext-Heavy"
        big.fontSize = value >= 10 ? 30 : 34
        big.fontColor = ink
        big.verticalAlignmentMode = .center
        big.position = CGPoint(x: 2, y: -3)
        addChild(big)

        let corner = SKLabelNode(text: "\(value)")
        corner.fontName = "AvenirNext-Heavy"
        corner.fontSize = 11
        corner.fontColor = ink
        corner.horizontalAlignmentMode = .left
        corner.verticalAlignmentMode = .top
        corner.position = CGPoint(x: -size.width / 2 + 4, y: size.height / 2 - 3)
        addChild(corner)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// Scrolling sandy ground with a grass edge.
final class GroundNode: SKNode {
    private let stripes = SKNode()
    private let stripeSpacing: CGFloat = 26
    private var offset: CGFloat = 0

    func layout(width: CGFloat, height: CGFloat) {
        removeAllChildren()
        stripes.removeAllChildren()

        let base = SKShapeNode(rect: CGRect(x: -10, y: 0, width: width + 20, height: height))
        base.fillColor = Palette.sand
        base.strokeColor = .clear
        addChild(base)

        let dirtTop = height - 10
        var x: CGFloat = -stripeSpacing * 2
        while x < width + stripeSpacing * 2 {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x + 10, y: 0))
            path.addLine(to: CGPoint(x: x + 10 + dirtTop * 0.5, y: dirtTop))
            path.addLine(to: CGPoint(x: x + dirtTop * 0.5, y: dirtTop))
            path.closeSubpath()
            let stripe = SKShapeNode(path: path)
            stripe.fillColor = Palette.sandDark
            stripe.strokeColor = .clear
            stripes.addChild(stripe)
            x += stripeSpacing
        }
        stripes.position.x = -offset
        addChild(stripes)

        let grass = SKShapeNode(rect: CGRect(x: -10, y: height - 10, width: width + 20, height: 10))
        grass.fillColor = Palette.grass
        grass.strokeColor = .clear
        addChild(grass)

        let edge = SKShapeNode(rect: CGRect(x: -10, y: height - 1, width: width + 20, height: 2))
        edge.fillColor = Palette.ink
        edge.strokeColor = .clear
        addChild(edge)
    }

    func scroll(by dx: CGFloat) {
        offset = (offset + dx).truncatingRemainder(dividingBy: stripeSpacing)
        stripes.position.x = -offset
    }
}

/// A puffy cloud made of circles.
final class CloudNode: SKNode {
    init(scale: CGFloat) {
        super.init()
        for (x, y, r) in [(-18.0, 0.0, 14.0), (0.0, 6.0, 18.0), (20.0, 0.0, 13.0), (4.0, -4.0, 14.0)] {
            let puff = SKShapeNode(circleOfRadius: r)
            puff.fillColor = SKColor.white.withAlphaComponent(0.9)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: x, y: y)
            addChild(puff)
        }
        setScale(scale)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not used") }
}
