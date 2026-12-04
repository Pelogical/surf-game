import SpriteKit
import UIKit
import SurfCore

/// One screen: the ride, a speed meter and score, and "tap to ride again" when it ends.
final class GameScene: SKScene {
    private let content: GameContent
    private var session: GameSession?
    private var input: ThumbInput
    #if DEBUG
    private let debug = DebugOverlay()
    private let debugButton = SKLabelNode(fontNamed: "Courier-Bold")
    private var lastSample = FreeInput()
    #endif
    private let renderer = WaveRenderer()

    private let scoreLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let speedLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let popLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let endLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let hintLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let meterBack = SKShapeNode(), meterFill = SKShapeNode(), meterTiers = SKShapeNode(), meterCarry = SKShapeNode()

    var safeArea = UIEdgeInsets.zero { didSet { layout() } }

    private var lastTime: TimeInterval?
    private var endedAt: TimeInterval?
    private var popAge = 10.0

    // What the thumb has done since launch, for the simulator UI test.
    private var seenSteerMin = 0, seenSteerMax = 0, seenAngMin = 0, seenAngMax = 0

    init(content: GameContent, size: CGSize) {
        self.content = content
        input = ThumbInput(tuning: content.surf.free.input)
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .black
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        guard session == nil else { return }
        do { session = try GameSession(content: content) } catch {
            endLabel.text = "Failed to start: \(error)"
        }
        addChild(renderer)
        for (node, color) in [(meterBack, SKColor(white: 0.08, alpha: 0.8)), (meterFill, .white), (meterTiers, .white), (meterCarry, .white)] {
            node.fillColor = color
            node.strokeColor = .clear
            node.zPosition = 10
            addChild(node)
        }
        for (label, size) in [(scoreLabel, 30.0), (speedLabel, 13), (popLabel, 22), (endLabel, 28), (hintLabel, 16)] {
            label.fontSize = size
            label.fontColor = .white
            label.zPosition = 11
            addChild(label)
        }
        scoreLabel.horizontalAlignmentMode = .left
        speedLabel.horizontalAlignmentMode = .left
        speedLabel.text = "SPEED"
        #if DEBUG
        debug.rulesVersion = content.surf.free.rulesVersion
        addChild(debug)
        debugButton.text = "DBG"
        debugButton.fontSize = 18
        debugButton.zPosition = 21
        addChild(debugButton)
        #endif
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "game"
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { layout() }

    private var meterRect: CGRect {
        let width = size.width * 0.6
        return CGRect(x: size.width - width - 20, y: safeArea.bottom + 24, width: width, height: 12)
    }

    private func layout() {
        renderer.resize(size)
        #if DEBUG
        debug.layout(size: size, safeTop: safeArea.top)
        debugButton.position = CGPoint(x: size.width - 36, y: size.height - safeArea.top - 40)
        #endif
        scoreLabel.position = CGPoint(x: 20, y: size.height - safeArea.top - 44)
        speedLabel.position = CGPoint(x: meterRect.minX, y: meterRect.maxY + 12)
        popLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.68)
        endLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.56)
        hintLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.51)
    }

    // MARK: - Touches (view points, y down)

    func touchDown(_ id: ObjectIdentifier, at p: CGPoint) {
        #if DEBUG
        // The DBG corner (view points, y down) toggles the overlay and never steers.
        if p.x > size.width - 72 && p.y < safeArea.top + 56 { debug.toggle(); return }
        #endif
        if let session = session, session.finished {
            // A short pause so the touch that was steering does not skip the result.
            if let ended = endedAt, let now = lastTime, now - ended > 0.45 { restart() }
            return
        }
        input.pointerDown(id, at: p)
    }
    func touchMove(_ id: ObjectIdentifier, at p: CGPoint) { input.pointerMove(id, to: p) }
    func touchUp(_ id: ObjectIdentifier) { input.pointerUp(id) }
    func touchCancel(_ id: ObjectIdentifier) { input.pointerCancel(id) }
    func releaseAllTouches() {
        input.releaseAll()
        lastTime = nil
        #if DEBUG
        debug.flush()
        #endif
    }

    private func restart() {
        try? session?.restart()
        input.releaseAll()
        renderer.reset()
        endedAt = nil
        popAge = 10
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        guard let session = session else { return }
        let dt = lastTime.map { min(0.1, currentTime - $0) } ?? 0
        lastTime = currentTime

        let events = session.advance(dt, input: {
            let sample = input.sample()
            seenSteerMin = min(seenSteerMin, sample.steer ?? 0)
            seenSteerMax = max(seenSteerMax, sample.steer ?? 0)
            return sample
        }, observe: { sample, stepped in
            #if DEBUG
            lastSample = sample
            debug.record(sample, input, session.sim, stepped)
            #endif
        })
        for e in events { show(e) }
        let st = session.sim.st
        seenAngMin = min(seenAngMin, normAng(st.ang))
        seenAngMax = max(seenAngMax, normAng(st.ang))

        if session.finished && endedAt == nil { endedAt = currentTime; input.releaseAll() }
        renderer.draw(session: session, dt: dt, time: currentTime)
        drawHUD(session, dt: dt)
        #if DEBUG
        debug.refresh(lastSample, input, session.sim)
        #endif

        #if DEBUG
        view?.accessibilityValue = "tick=\(st.tick);outcome=\(session.sim.outcome);steerMin=\(seenSteerMin);steerMax=\(seenSteerMax);angMin=\(seenAngMin);angMax=\(seenAngMax)"
        #endif
    }

    private func drawHUD(_ session: GameSession, dt: Double) {
        let sim = session.sim, st = sim.st
        scoreLabel.text = String(format: "%.1f", Double(st.score) / 1000)

        let r = meterRect, cap = CGFloat(sim.F.vCapMmps)
        let tierColor = [SKColor(red: 0.39, green: 0.84, blue: 0.75, alpha: 1), SKColor(red: 0.99, green: 0.82, blue: 0.40, alpha: 1),
                         SKColor(red: 1, green: 0.36, blue: 0.48, alpha: 1)][min(2, sim.tier)]
        // The backing reaches up behind the label, so it reads over white water.
        meterBack.path = CGPath(rect: CGRect(x: r.minX - 8, y: r.minY - 9, width: r.width + 16, height: r.height + 38), transform: nil)
        meterFill.path = CGPath(rect: CGRect(x: r.minX, y: r.minY, width: r.width * min(1, CGFloat(st.v) / cap), height: r.height), transform: nil)
        meterFill.fillColor = tierColor
        let tiers = CGMutablePath()
        for t in sim.F.tierSpeedMmps.dropFirst() {
            tiers.addRect(CGRect(x: r.minX + r.width * CGFloat(t) / cap - 1, y: r.minY - 3, width: 3, height: r.height + 6))
        }
        meterTiers.path = tiers
        // The marker is the speed carried into the next trick.
        meterCarry.path = CGPath(rect: CGRect(x: r.minX + r.width * min(1, CGFloat(st.carry) / cap) - 2, y: r.minY - 7, width: 4, height: r.height + 14), transform: nil)
        meterCarry.fillColor = tierColor

        popAge += dt
        popLabel.alpha = CGFloat(max(0, 1 - popAge / 1.2))

        if session.finished {
            switch sim.outcome {
            case "completed", "closeout": endLabel.text = "RIDE COMPLETE"
            case "foam": endLabel.text = "CAUGHT INSIDE"
            case "fall_lip": endLabel.text = "OVER THE TOP"
            default: endLabel.text = "WIPEOUT"
            }
            hintLabel.text = "TAP TO RIDE AGAIN"
        } else {
            endLabel.text = ""
            hintLabel.text = ""
        }
    }

    private func show(_ e: FreeEvent) {
        let text: String?
        switch e.type {
        case "trick_started", "air_started", "trick_extended": text = e.name.uppercased()
        case "trick_scored": text = "+" + String(format: "%.1f", Double(e.pointsMilli ?? 0) / 1000)
        case "swipe_missed": text = "CLIMB FIRST"
        case "animation_too_big": text = "WAVE TOO SMALL"
        case "tube_entered": text = "BARRELED"
        default: text = nil
        }
        if let text = text {
            popLabel.text = text
            popAge = 0
        }
    }
}
