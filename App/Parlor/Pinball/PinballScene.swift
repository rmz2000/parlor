import Observation
import ParlorCore
import SpriteKit
import UIKit

/// What the SwiftUI layer shows over the table.
@MainActor
@Observable
final class PinballState {
    enum Phase { case ready, playing, over }

    var score = 0
    var ball = 1
    let balls = 3
    var phase: Phase = .ready
    /// The table is frozen until the player taps to carry on.
    var paused = false
    /// A first game, before its first touch: the controls are being
    /// explained and no ball drops until the player tries them.
    var awaitingStart = false
    /// "Tap left or right to flip" is on screen.
    var showsFlipHint = false
    /// The player has never scored, so the island is pointed out.
    var teachesIsland = false
    /// Counts up on each saved ball, so the overlay can say so.
    var savedBalls = 0
    /// Counts up when the player scores for the first time ever.
    var firstHits = 0
    /// Shots that hit the island from below, for the 1,000.
    var islandShots = 0
    /// Identifies this game for stats, so it's recorded once.
    var gameID = UUID().uuidString
}

/// The table: solid white shapes on black and a lot of empty space. A
/// white ball with a short trail, chunky flippers and guides, three round
/// bumpers, and the Dynamic Island as the top bumper. The outer walls are
/// only a faint line, so a bounce off them is never a surprise.
///
/// Each ball enters from under the island and falls into play. Touch the
/// left half of the screen for the left flipper, the right half for the
/// right one.
final class PinballScene: SKScene {

    /// The flippers and the pills beside them, in points on a 402-point-wide
    /// screen, measured from the design reference. Everything is mirrored
    /// about the middle of the screen and scales with its width.
    private enum Lower {
        static let pivotFromCentre: CGFloat = 130.5
        static let pivotY: CGFloat = 118
        static let flipperLength: CGFloat = 107
        static let flipperBase: CGFloat = 17.7
        static let flipperTip: CGFloat = 6.1
        static let rest: CGFloat = 0.344
        static let raised: CGFloat = 0.42
        static let pillOuterFromCentre: CGFloat = 182.5
        static let pillOuterY: CGFloat = 173
        static let pillInnerFromCentre: CGFloat = 156.4
        static let pillInnerY: CGFloat = 154
        static let pillRadius: CGFloat = 15.75
        /// How fast the ball leaves a pill, measured straight off its face:
        /// a hop of a ball or two, not a launch.
        static let pillBounce: CGFloat = 400
        /// How much of its speed along the pill the ball keeps. Less than
        /// all of it, or a falling ball slides off instead of bouncing.
        static let pillSlide: CGFloat = 0.4
    }
    private static let ballRadius: CGFloat = 9.5
    private var scale: CGFloat { size.width / 402 }

    private enum Category {
        static let ball: UInt32 = 1 << 0
        static let wall: UInt32 = 1 << 1
        static let bumper: UInt32 = 1 << 2
        static let island: UInt32 = 1 << 3
        static let flipper: UInt32 = 1 << 4
        static let pill: UInt32 = 1 << 5
    }

    let state: PinballState
    let cutout: DeviceCutout
    var onGameOver: (() -> Void)?

    /// How a ball enters: it slides out from under the island, speeding
    /// up, and physics takes over at the speed it has reached.
    private enum Entrance {
        static let firstDelay: TimeInterval = 0.8
        static let nextDelay: TimeInterval = 0.9
        static let duration: TimeInterval = 0.45
        static let drop: CGFloat = 32
        /// Sideways speed at release. Enough that the ball lands on the
        /// shoulder of an upper bumper, never square on the lower one and
        /// never straight down the middle to the drain.
        static let drift: ClosedRange<CGFloat> = 84...112
    }

    /// Just under the island, on its centre line.
    private var spawnPoint: CGPoint = .zero

    private let ball = SKShapeNode(circleOfRadius: PinballScene.ballRadius)
    private var leftFlipper = SKShapeNode()
    private var rightFlipper = SKShapeNode()
    private var islandOutline = SKShapeNode()
    private var islandCentre: CGPoint = .zero
    /// Fading copies of the ball that trail it when it moves fast. Drawing only.
    private var trail: [SKShapeNode] = []
    private var trailPoints: [CGPoint] = []

    private var leftTouches = Set<UITouch>()
    private var rightTouches = Set<UITouch>()
    private var leftHeld = false
    private var rightHeld = false
    private var stillSince: TimeInterval?
    /// A game to pick up where it was left, until the table is built.
    private var saved: PinballGame?
    /// How the ball was moving when the table froze.
    private var frozenVelocity: CGVector?
    /// Seconds of play left in which the first ball comes back if it drains.
    /// Only a player's very first game has any.
    private var ballSave: Double = 0
    private var lastFrame: TimeInterval?
    private var hintTime: Double = 0
    private static let firstBallSave: Double = 8

    init(size: CGSize, state: PinballState, cutout: DeviceCutout,
         resuming saved: PinballGame? = nil, firstGame: Bool = false, neverScored: Bool = false) {
        self.state = state
        self.cutout = cutout
        self.saved = saved
        state.teachesIsland = neverScored && (saved?.score ?? 0) == 0
        if let saved {
            ballSave = saved.ballSave ?? 0
            state.score = saved.score
            state.ball = min(max(saved.ball, 1), state.balls)
            state.islandShots = saved.islandShots
            state.gameID = saved.gameID
            state.paused = true
        } else if firstGame {
            ballSave = Self.firstBallSave
            state.awaitingStart = true
            state.showsFlipHint = true
        }
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .black
        anchorPoint = .zero
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        physicsWorld.gravity = CGVector(dx: 0, dy: -5.2)
        physicsWorld.contactDelegate = self
        if children.isEmpty {
            build()
            if let saved {
                self.saved = nil
                restore(saved)
            } else if state.awaitingStart {
                parkBall()
                state.phase = .ready
            } else {
                scheduleBall(after: Entrance.firstDelay)
            }
        }
    }

    // MARK: Leaving and coming back

    private func restore(_ game: PinballGame) {
        // Physics is about to freeze, so put the flippers down by hand.
        leftFlipper.zRotation = -Lower.rest
        rightFlipper.zRotation = Lower.rest
        if let motion = game.motion {
            ball.position = CGPoint(x: motion.x, y: motion.y)
            ball.alpha = 1
            ball.setScale(1)
            ball.isHidden = false
            ball.physicsBody?.isDynamic = true
            state.phase = .playing
            frozenVelocity = CGVector(dx: motion.dx, dy: motion.dy)
        } else {
            scheduleBall(after: Entrance.nextDelay)
        }
        freeze()
    }

    private func freeze() {
        state.paused = true
        speed = 0
        physicsWorld.speed = 0
        leftTouches = []
        rightTouches = []
        leftHeld = false
        rightHeld = false
    }

    /// Freezes the game where it is, for when the player leaves.
    func pause() {
        guard state.phase != .over, !state.paused, !state.awaitingStart else { return }
        if state.phase == .playing {
            frozenVelocity = ball.physicsBody?.velocity
        }
        freeze()
    }

    func resume() {
        guard state.paused else { return }
        state.paused = false
        if let velocity = frozenVelocity {
            ball.physicsBody?.velocity = velocity
        }
        frozenVelocity = nil
        stillSince = nil
        speed = 1
        physicsWorld.speed = 1
        isPaused = false
    }

    /// The game as it stands, to save. Nil if there's nothing to come back
    /// to: it's over, or the first ball hasn't dropped yet.
    func snapshot() -> PinballGame? {
        guard state.phase != .over else { return nil }
        var motion: PinballGame.Motion?
        if state.phase == .playing, let body = ball.physicsBody {
            let velocity = frozenVelocity ?? body.velocity
            let values = [ball.position.x, ball.position.y, velocity.dx, velocity.dy].map(Double.init)
            if values.allSatisfy(\.isFinite) {
                motion = .init(x: values[0], y: values[1], dx: values[2], dy: values[3])
            }
        }
        guard motion != nil || state.ball > 1 || state.score > 0 else { return nil }
        return PinballGame(score: state.score, ball: state.ball, islandShots: state.islandShots,
                           gameID: state.gameID, motion: motion,
                           ballSave: ballSave > 0 ? ballSave : nil)
    }

    // MARK: Building the table

    private func build() {
        let width = size.width, height = size.height
        // SpriteKit stops the ball about 3 points short of an edge, so the walls
        // sit that far outside the screen and the ball touches the glass.
        let cushion: CGFloat = 3
        let left = -cushion, right = width + cushion, top = height + cushion
        let centre = width / 2

        let k = scale
        func pivot(_ side: CGFloat) -> CGPoint {
            CGPoint(x: centre + side * Lower.pivotFromCentre * k, y: Lower.pivotY * k)
        }
        leftFlipper = addFlipper(at: pivot(-1), pointingRight: true)
        rightFlipper = addFlipper(at: pivot(1), pointingRight: false)

        // What the ball rolls on below the side walls: along the top of
        // each pill, then across the small gap onto the flipper. Invisible,
        // because the pills themselves are what you see.
        func funnel(_ side: CGFloat, wallX: CGFloat) -> [CGPoint] {
            let outer = CGPoint(x: centre + side * Lower.pillOuterFromCentre * k, y: Lower.pillOuterY * k)
            let inner = CGPoint(x: centre + side * Lower.pillInnerFromCentre * k, y: Lower.pillInnerY * k)
            let pill = addPill(from: outer, to: inner, radius: Lower.pillRadius * k)

            let length = hypot(inner.x - outer.x, inner.y - outer.y)
            let normal = CGVector(dx: -side * (outer.y - inner.y) / length * Lower.pillRadius * k,
                                  dy: abs(inner.x - outer.x) / length * Lower.pillRadius * k)
            let top = CGPoint(x: outer.x + normal.dx, y: outer.y + normal.dy)
            let end = CGPoint(x: inner.x + normal.dx, y: inner.y + normal.dy)
            let slope = (top.y - end.y) / abs(end.x - top.x)
            let onto = CGPoint(x: pivot(side).x - side * Lower.flipperBase * k * 0.26,
                               y: pivot(side).y + Lower.flipperBase * k * 0.966)
            let wall = CGPoint(x: wallX, y: top.y + abs(top.x - wallX) * slope)
            addWall([wall, top])
            addPillFace(from: top, to: end, pill: pill,
                        normal: CGVector(dx: normal.dx / (Lower.pillRadius * k), dy: normal.dy / (Lower.pillRadius * k)))
            addWall([end, onto])
            return [wall, top, end, onto]
        }
        let leftFunnel = funnel(-1, wallX: left), rightFunnel = funnel(1, wallX: right)

        // The sides and top are the edges of the phone, rounded like its screen.
        let corner = cutout.cornerRadius
        var outline = [leftFunnel[0], CGPoint(x: left, y: top - corner)]
        outline += arc(centre: CGPoint(x: left + corner, y: top - corner), radius: corner,
                       from: .pi, to: .pi / 2)
        outline += arc(centre: CGPoint(x: right - corner, y: top - corner), radius: corner,
                       from: .pi / 2, to: 0)
        outline.append(rightFunnel[0])
        addWall(outline)

        // Three bumpers in an equilateral triangle, pointing down the
        // island's centre line towards the drain.
        let spread: CGFloat = 76
        let upperY = height * 0.6
        for point in [CGPoint(x: centre - spread, y: upperY),
                      CGPoint(x: centre + spread, y: upperY),
                      CGPoint(x: centre, y: upperY - spread * 3.0.squareRoot())] {
            addBumper(at: point, radius: 20)
        }

        addIslandBumper()

        ball.fillColor = .white
        ball.strokeColor = .clear
        let body = SKPhysicsBody(circleOfRadius: Self.ballRadius)
        body.restitution = 0.35
        body.friction = 0.05
        body.linearDamping = 0.05
        body.angularDamping = 0.5
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = Category.ball
        body.collisionBitMask = Category.wall | Category.bumper | Category.island | Category.flipper | Category.pill
        body.contactTestBitMask = Category.bumper | Category.island | Category.pill
        body.isDynamic = false
        ball.physicsBody = body
        ball.zPosition = 2
        ball.isHidden = true
        addChild(ball)

        for _ in 0..<6 {
            let ghost = SKShapeNode(circleOfRadius: Self.ballRadius - 0.5)
            ghost.fillColor = .white
            ghost.strokeColor = .clear
            ghost.alpha = 0
            ghost.zPosition = 1.5
            addChild(ghost)
            trail.append(ghost)
        }
    }

    private func arc(centre: CGPoint, radius: CGFloat, from start: CGFloat, to end: CGFloat) -> [CGPoint] {
        (0...16).map { step in
            let angle = start + (end - start) * CGFloat(step) / 16
            return CGPoint(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius)
        }
    }

    /// Walls are only physics. Nothing is drawn for them.
    private func addWall(_ points: [CGPoint]) {
        let path = CGMutablePath()
        path.addLines(between: points)
        let node = SKShapeNode(path: path)
        node.strokeColor = .clear
        let body = SKPhysicsBody(edgeChainFrom: path)
        body.categoryBitMask = Category.wall
        body.friction = 0.1
        body.restitution = 0.3
        node.physicsBody = body
        addChild(node)
    }

    /// The side of a pill the ball can hit. It bounces the ball off along `normal`.
    private func addPillFace(from start: CGPoint, to end: CGPoint, pill: SKNode, normal: CGVector) {
        let face = SKNode()
        face.userData = ["pill": pill, "nx": normal.dx, "ny": normal.dy]
        let body = SKPhysicsBody(edgeFrom: start, to: end)
        body.categoryBitMask = Category.pill
        body.friction = 0.1
        body.restitution = 0.3
        face.physicsBody = body
        addChild(face)
    }

    private func bounce(offPillFace face: SKNode) {
        guard let body = ball.physicsBody, let data = face.userData,
              let nx = data["nx"] as? CGFloat, let ny = data["ny"] as? CGFloat else { return }
        let away = body.velocity.dx * nx + body.velocity.dy * ny
        let along = CGVector(dx: body.velocity.dx - away * nx, dy: body.velocity.dy - away * ny)
        let out = max(Lower.pillBounce * scale, away)
        body.velocity = CGVector(dx: along.dx * Lower.pillSlide + nx * out,
                                 dy: along.dy * Lower.pillSlide + ny * out)
        Haptics.shared.light()
        Sounds.shared.play(.bumper, volume: 0.6)
        if let pill = data["pill"] as? SKNode {
            pill.removeAllActions()
            pill.position = .zero
            let back = SKAction.move(to: .zero, duration: 0.16)
            back.timingMode = .easeOut
            pill.run(.sequence([.moveBy(x: -nx * 3, y: -ny * 3, duration: 0.04), back]))
        }
    }

    /// One of the solid pills between a side wall and a flipper.
    private func addPill(from start: CGPoint, to end: CGPoint, radius: CGFloat) -> SKNode {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        let node = SKShapeNode(path: path.copy(strokingWithWidth: radius * 2, lineCap: .round,
                                               lineJoin: .round, miterLimit: 1))
        node.fillColor = .white
        node.strokeColor = .clear
        addChild(node)
        return node
    }

    private func addBumper(at point: CGPoint, radius: CGFloat) {
        let node = SKNode()
        node.position = point
        node.name = "bumper"
        // The drawing is a child, so it can bounce on a hit without
        // scaling the physics body.
        let disc = SKShapeNode(circleOfRadius: radius)
        disc.name = "disc"
        disc.fillColor = .white
        disc.strokeColor = .clear
        node.addChild(disc)
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.isDynamic = false
        body.categoryBitMask = Category.bumper
        body.restitution = 0.6
        node.physicsBody = body
        addChild(node)
    }

    /// The Dynamic Island (or notch, or a drawn pill) as a bumper. A hairline
    /// outline sits just outside it and pulses on every hit.
    private func addIslandBumper() {
        let frame = cutout.frame
        let rect = CGRect(x: frame.minX, y: size.height - frame.maxY, width: frame.width, height: frame.height)
        islandCentre = CGPoint(x: rect.midX, y: rect.midY)
        spawnPoint = CGPoint(x: rect.midX, y: rect.minY - 2)

        let bodyPath = CGPath(roundedRect: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2,
                              transform: nil)
        let holder = SKNode()
        let body = SKPhysicsBody(edgeLoopFrom: bodyPath)
        body.categoryBitMask = Category.island
        body.restitution = 0.6
        holder.physicsBody = body
        addChild(holder)

        let ring = rect.insetBy(dx: -3, dy: -3)
        islandOutline = SKShapeNode(path: CGPath(roundedRect: ring, cornerWidth: ring.height / 2,
                                                 cornerHeight: ring.height / 2, transform: nil))
        islandOutline.strokeColor = UIColor.white.withAlphaComponent(cutout.kind == .drawn ? 1 : 0.5)
        islandOutline.lineWidth = 1
        addChild(islandOutline)
    }

    /// A tapered flipper on a pin joint that limits its swing.
    private func addFlipper(at pivot: CGPoint, pointingRight: Bool) -> SKShapeNode {
        let length = Lower.flipperLength * scale
        let base = Lower.flipperBase * scale, tip = Lower.flipperTip * scale
        let direction: CGFloat = pointingRight ? 1 : -1
        // Where the straight sides leave the two circles.
        let taper = asin((base - tip) / length)
        let shoulder = CGFloat.pi / 2 - taper

        let path = CGMutablePath()
        if pointingRight {
            path.addArc(center: .zero, radius: base,
                        startAngle: shoulder, endAngle: 2 * .pi - shoulder, clockwise: false)
            path.addArc(center: CGPoint(x: length, y: 0), radius: tip,
                        startAngle: -shoulder, endAngle: shoulder, clockwise: false)
        } else {
            path.addArc(center: .zero, radius: base,
                        startAngle: -shoulder, endAngle: shoulder, clockwise: false)
            path.addArc(center: CGPoint(x: -length, y: 0), radius: tip,
                        startAngle: shoulder, endAngle: 2 * .pi - shoulder, clockwise: false)
        }
        path.closeSubpath()

        let node = SKShapeNode(path: path)
        node.fillColor = .white
        node.strokeColor = .clear
        node.position = pivot
        node.zPosition = 1

        // The physics body is the same shape as the drawing.
        let s = sin(taper), c = cos(taper)
        var trapezoid = [CGPoint(x: direction * base * s, y: -base * c),
                         CGPoint(x: direction * (length + tip * s), y: -tip * c),
                         CGPoint(x: direction * (length + tip * s), y: tip * c),
                         CGPoint(x: direction * base * s, y: base * c)]
        if !pointingRight { trapezoid.reverse() }
        let polygon = CGMutablePath()
        polygon.addLines(between: trapezoid)
        polygon.closeSubpath()
        let body = SKPhysicsBody(bodies: [
            SKPhysicsBody(circleOfRadius: base),
            SKPhysicsBody(circleOfRadius: tip, center: CGPoint(x: direction * length, y: 0)),
            SKPhysicsBody(polygonFrom: polygon),
        ])
        body.isDynamic = true
        body.affectedByGravity = false
        body.density = 60
        body.angularDamping = 0
        body.linearDamping = 1
        body.restitution = 0.2
        body.friction = 0.2
        body.categoryBitMask = Category.flipper
        body.collisionBitMask = Category.ball
        body.contactTestBitMask = 0
        node.physicsBody = body
        addChild(node)

        let anchor = SKNode()
        anchor.position = pivot
        let anchorBody = SKPhysicsBody(circleOfRadius: 1)
        anchorBody.isDynamic = false
        anchorBody.collisionBitMask = 0
        anchorBody.categoryBitMask = 0
        anchor.physicsBody = anchorBody
        addChild(anchor)

        let joint = SKPhysicsJointPin.joint(withBodyA: anchorBody, bodyB: body, anchor: pivot)
        joint.shouldEnableLimits = true
        // They rest further below horizontal than they swing above it.
        let rest = Lower.rest, raised = Lower.raised
        joint.lowerAngleLimit = pointingRight ? -rest : -raised
        joint.upperAngleLimit = pointingRight ? raised : rest
        physicsWorld.add(joint)
        return node
    }

    // MARK: Playing

    /// Takes the ball out of play and queues the next entrance. There is
    /// only ever one ball node and one queued entrance, so balls can't
    /// double up. Being a scene action, the wait pauses with the scene.
    private func scheduleBall(after delay: TimeInterval) {
        parkBall()
        state.phase = .ready
        run(.sequence([.wait(forDuration: delay),
                       .run { [weak self] in self?.enterBall() }]),
            withKey: "entrance")
    }

    private func parkBall() {
        removeAction(forKey: "entrance")
        ball.removeAllActions()
        ball.isHidden = true
        ball.physicsBody?.isDynamic = false
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.angularVelocity = 0
        ball.position = spawnPoint
        stillSince = nil
    }

    private func enterBall() {
        let drift = CGFloat.random(in: Entrance.drift) * (Bool.random() ? 1 : -1)
        let start = spawnPoint
        let duration = CGFloat(Entrance.duration)
        ball.position = start
        ball.alpha = 0
        ball.setScale(0.4)
        ball.isHidden = false
        pulseIsland()
        Haptics.shared.tick()
        Sounds.shared.play(.drop)

        // Constant acceleration on both axes, so there's no kink in the
        // motion at the moment physics takes over.
        let slide = SKAction.customAction(withDuration: Entrance.duration) { node, elapsed in
            let t = min(elapsed / duration, 1)
            node.position = CGPoint(x: start.x + drift * duration / 2 * t * t,
                                    y: start.y - Entrance.drop * t * t)
            node.alpha = min(t * 2.5, 1)
            node.setScale(0.4 + 0.6 * min(t * 1.6, 1))
        }
        let release = SKAction.run { [weak self] in
            guard let self, let body = ball.physicsBody else { return }
            ball.position = CGPoint(x: start.x + drift * duration / 2, y: start.y - Entrance.drop)
            ball.alpha = 1
            ball.setScale(1)
            body.isDynamic = true
            body.velocity = CGVector(dx: drift, dy: -2 * Entrance.drop / duration)
            state.phase = .playing
        }
        ball.run(.sequence([slide, release]))
    }

    func newGame() {
        state.score = 0
        state.islandShots = 0
        state.ball = 1
        state.gameID = UUID().uuidString
        ballSave = 0
        state.awaitingStart = false
        state.showsFlipHint = false
        scheduleBall(after: Entrance.firstDelay)
    }

    override func update(_ currentTime: TimeInterval) {
        let frame = min(currentTime - (lastFrame ?? currentTime), 1 / 30)
        lastFrame = currentTime
        guard !state.paused else { return }
        if state.phase == .playing {
            ballSave = max(0, ballSave - frame)
            if state.showsFlipHint {
                hintTime += frame
                if hintTime > 4 { state.showsFlipHint = false }
            }
        }

        // Flippers swing up while held and fall back when released.
        leftFlipper.physicsBody?.angularVelocity = leftHeld ? 17 : -12
        rightFlipper.physicsBody?.angularVelocity = rightHeld ? -17 : 12

        updateTrail()

        guard state.phase == .playing, let body = ball.physicsBody else {
            stillSince = nil
            return
        }

        // Keep the ball from going fast enough to slip through a wall.
        let speed = hypot(body.velocity.dx, body.velocity.dy)
        if speed > 1800 {
            body.velocity = CGVector(dx: body.velocity.dx / speed * 1800, dy: body.velocity.dy / speed * 1800)
        }

        // A ball resting somewhere it can't move gets a small nudge.
        if speed < 6 {
            if let since = stillSince, currentTime - since > 2.5 {
                body.velocity = CGVector(dx: CGFloat.random(in: -120...120), dy: 260)
                stillSince = nil
            } else if stillSince == nil {
                stillSince = currentTime
            }
        } else {
            stillSince = nil
        }

        if ball.position.y < -24 {
            ballLost()
        }
    }

    private func updateTrail() {
        var strength: CGFloat = 0
        if state.phase == .playing, let velocity = ball.physicsBody?.velocity {
            trailPoints.insert(ball.position, at: 0)
            trailPoints = Array(trailPoints.prefix(trail.count + 1))
            strength = min(max((hypot(velocity.dx, velocity.dy) - 250) / 600, 0), 1)
        } else {
            trailPoints = []
        }
        for (index, ghost) in trail.enumerated() {
            guard index + 1 < trailPoints.count else {
                ghost.alpha = 0
                continue
            }
            ghost.position = trailPoints[index + 1]
            let age = CGFloat(index + 1) / CGFloat(trail.count + 1)
            ghost.alpha = 0.2 * strength * (1 - age)
            ghost.setScale(1 - age * 0.35)
        }
    }

    private func ballLost() {
        if state.ball == 1 && ballSave > 0 {
            state.savedBalls += 1
            Haptics.shared.light()
            Sounds.shared.play(.drain)
            scheduleBall(after: Entrance.nextDelay)
            return
        }
        Haptics.shared.loss()
        Sounds.shared.play(.drain)
        state.showsFlipHint = false
        if state.ball < state.balls {
            ballSave = 0
            state.ball += 1
            scheduleBall(after: Entrance.nextDelay)
        } else {
            parkBall()
            state.phase = .over
            onGameOver?()
        }
    }

    private func award(_ points: Int, at point: CGPoint) {
        state.score += points
        let label = SKLabelNode(fontNamed: "GeistMono-Regular")
        label.text = "+\(points)"
        label.fontSize = 11
        label.fontColor = UIColor.white.withAlphaComponent(0.56)
        label.position = CGPoint(x: point.x, y: point.y + 14)
        label.zPosition = 3
        addChild(label)
        label.run(.sequence([.group([.moveBy(x: 0, y: 16, duration: 0.5), .fadeOut(withDuration: 0.5)]),
                             .removeFromParent()]))
    }

    /// Sends the ball straight away from a point at a fixed speed.
    private func kick(from point: CGPoint, speed: CGFloat, downward: Bool = false) {
        guard let body = ball.physicsBody else { return }
        var dx = ball.position.x - point.x, dy = ball.position.y - point.y
        if downward { dy = min(dy, -abs(dx) * 0.3 - 1) }
        let length = max(hypot(dx, dy), 0.001)
        dx /= length
        dy /= length
        body.velocity = CGVector(dx: dx * speed, dy: dy * speed)
    }

    /// A hairline ring that grows out from the island and fades.
    private func pulseIsland() {
        guard let path = islandOutline.path else { return }
        var toCentre = CGAffineTransform(translationX: -islandCentre.x, y: -islandCentre.y)
        guard let centred = path.copy(using: &toCentre) else { return }
        let pulse = SKShapeNode(path: centred)
        pulse.strokeColor = .white
        pulse.lineWidth = 1
        pulse.position = islandCentre
        addChild(pulse)
        pulse.run(.sequence([.group([.scale(to: 1.35, duration: 0.2), .fadeOut(withDuration: 0.2)]),
                             .removeFromParent()]))
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard state.phase != .over, !state.paused else { return }
        if state.awaitingStart {
            // The first touch tries a flipper and starts the game.
            state.awaitingStart = false
            scheduleBall(after: Entrance.firstDelay + 0.4)
        }
        for touch in touches {
            if touch.location(in: self).x < size.width / 2 {
                leftTouches.insert(touch)
            } else {
                rightTouches.insert(touch)
            }
        }
        updateFlippers()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        release(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        release(touches)
    }

    private func release(_ touches: Set<UITouch>) {
        for touch in touches {
            leftTouches.remove(touch)
            rightTouches.remove(touch)
        }
        updateFlippers()
    }

    private func updateFlippers() {
        let left = !leftTouches.isEmpty, right = !rightTouches.isEmpty
        if (left && !leftHeld) || (right && !rightHeld) {
            Haptics.shared.rigid()
            Sounds.shared.play(.paddle)
        }
        leftHeld = left
        rightHeld = right
    }
}

extension PinballScene: @preconcurrency SKPhysicsContactDelegate {
    func didBegin(_ contact: SKPhysicsContact) {
        let other = contact.bodyA.categoryBitMask == Category.ball ? contact.bodyB : contact.bodyA
        guard let node = other.node else { return }
        switch other.categoryBitMask {
        case Category.bumper:
            // Bumpers only bounce the ball. The island is the only thing that scores.
            kick(from: node.position, speed: 560)
            Haptics.shared.light()
            Sounds.shared.play(.bumper)
            if let disc = node.childNode(withName: "disc") {
                disc.removeAllActions()
                disc.setScale(1)
                let out = SKAction.scale(to: 1.16, duration: 0.05)
                let back = SKAction.scale(to: 1, duration: 0.16)
                back.timingMode = .easeOut
                disc.run(.sequence([out, back]))
            }
        case Category.pill:
            bounce(offPillFace: node)
        case Category.island:
            // The full 1,000 is for a real shot from below. A glancing hit
            // on the island's side is worth 100.
            let fromBelow = ball.position.y < islandCentre.y - cutout.frame.height / 2
            kick(from: islandCentre, speed: 680, downward: true)
            award(fromBelow ? 1_000 : 100, at: CGPoint(x: islandCentre.x, y: islandCentre.y - 40))
            if fromBelow { state.islandShots += 1 }
            Sounds.shared.play(.island)
            pulseIsland()
            if state.teachesIsland {
                // The first points ever: a second ring and a fuller tap.
                state.teachesIsland = false
                state.firstHits += 1
                Haptics.shared.win()
                run(.sequence([.wait(forDuration: 0.14), .run { [weak self] in self?.pulseIsland() },
                               .wait(forDuration: 0.14), .run { [weak self] in self?.pulseIsland() }]))
            } else {
                Haptics.shared.island()
            }
        default:
            break
        }
    }
}
