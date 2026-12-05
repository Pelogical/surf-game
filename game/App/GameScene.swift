import SpriteKit
import UIKit
import SurfCore

/// The title screen, the ride with its speed meter and score, and the results. GameFlow says which is up.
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
    private let menus = MenuScreens()
    private var flow = GameFlow()
    private var menuTouches: [ObjectIdentifier: CGPoint] = [:]     // fingers that went down on a menu, and where
    private(set) var settings = Settings.load()
    private var animator: RiderAnimator?
    private var riderFrame: RiderFrame?

    private let scoreLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let speedLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let popLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let errorLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let meterBack = SKShapeNode(), meterFill = SKShapeNode(), meterTiers = SKShapeNode(), meterCarry = SKShapeNode()

    var safeArea = UIEdgeInsets.zero { didSet { layout() } }

    private var lastTime: TimeInterval?
    private var popAge = 10.0
    private var landed: [LandedTrick] = []
    private var airLanded = false           // the next scored trick is an air
    private var kick = CameraKick()
    private var haptics: Haptics?
    private var wipeout: Wipeout?
    private var spray: Spray
    private let wipeLabel = SKLabelNode(fontNamed: "Courier-Bold")

    // What the thumb has done since launch, for the simulator UI test.
    private var seenSteerMin = 0, seenSteerMax = 0, seenAngMin = 0, seenAngMax = 0

    init(content: GameContent, size: CGSize) {
        self.content = content
        input = ThumbInput(tuning: content.surf.free.input)
        spray = Spray(tuning: content.presentation.spray)
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .black
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        guard session == nil else { return }
        do { session = try GameSession(content: content) } catch {
            errorLabel.text = "Failed to start: \(error)"
        }
        addChild(renderer)
        loadRider()
        for (node, color) in [(meterBack, SKColor(white: 0.08, alpha: 0.8)), (meterFill, .white), (meterTiers, .white), (meterCarry, .white)] {
            node.fillColor = color
            node.strokeColor = .clear
            node.zPosition = 10
            addChild(node)
        }
        for (label, size) in [(scoreLabel, 30.0), (speedLabel, 13), (popLabel, 22), (errorLabel, 14), (wipeLabel, 24)] {
            label.fontSize = size
            label.fontColor = .white
            label.zPosition = 11
            addChild(label)
        }
        scoreLabel.horizontalAlignmentMode = .left
        speedLabel.horizontalAlignmentMode = .left
        speedLabel.text = "SPEED"
        addChild(menus)
        #if DEBUG
        debug.rulesVersion = content.surf.free.rulesVersion
        addChild(debug)
        debugButton.text = "DBG"
        debugButton.fontSize = 18
        debugButton.zPosition = 21
        addChild(debugButton)
        #endif
        haptics = Haptics(view: view)
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "game"
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { layout() }

    /// The rider's sprite sheet, recoloured, and the animator that picks its drawings.
    private func loadRider() {
        let look = content.presentation.rider, free = content.surf.free
        do {
            guard let dir = Bundle.main.resourceURL else { return }
            let sprites = try RiderSprites(directory: dir, variant: look.variant, ramps: look.ramps)
            renderer.setRider(sprites, bodyHeightM: look.bodyHeightM)
            var codes: [Int: String] = [:]
            for (name, t) in free.tricks { codes[t.code] = name == "turn" ? "snap" : name }
            animator = RiderAnimator(moves: sprites.manifest.moves, config: .init(
                timingMs: look.timingMs, trickCodes: codes,
                boostTicks: free.animations.boostMs * 60 / 1000,
                floaterRideTicks: free.floater.rideTicks, floaterDropTicks: free.floater.dropTicks))
        } catch {
            errorLabel.text = "Rider: \(error)"
        }
    }

    /// Touches in view points; on a right the whole scene is mirrored, so the thumb is too.
    private func ridePoint(_ p: CGPoint) -> CGPoint { settings.mirrored ? CGPoint(x: size.width - p.x, y: p.y) : p }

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
        errorLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.5)
        wipeLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.76)
        menus.layout(size: size)
    }

    // MARK: - Touches (view points, y down)

    func touchDown(_ id: ObjectIdentifier, at p: CGPoint) {
        #if DEBUG
        // The DBG corner (view points, y down) toggles the overlay and never steers.
        if p.x > size.width - 72 && p.y < safeArea.top + 56 { debug.toggle(); return }
        #endif
        if flow.screen != .riding { menuTouches[id] = p; return }
        input.pointerDown(id, at: ridePoint(p))
    }
    func touchMove(_ id: ObjectIdentifier, at p: CGPoint) {
        if menuTouches[id] != nil { menuTouches[id] = p; return }
        input.pointerMove(id, to: ridePoint(p))
    }
    func touchUp(_ id: ObjectIdentifier) {
        // A menu acts on the lift, and only for a finger that went down on that menu.
        if let p = menuTouches.removeValue(forKey: id) {
            if flow.screen == .title, let b = menus.hit(CGPoint(x: p.x, y: size.height - p.y)) {
                switch b {
                case .stance: settings.stance = settings.stance == .regular ? .goofy : .regular
                case .wave: settings.wave = settings.wave == .left ? .right : .left
                }
                settings.save()
                return
            }
            if flow.tap() == .startRide { startRide() }
            return
        }
        input.pointerUp(id)
    }
    func touchCancel(_ id: ObjectIdentifier) {
        menuTouches.removeValue(forKey: id)
        input.pointerCancel(id)
    }
    func releaseAllTouches() {
        menuTouches = [:]
        input.releaseAll()
        lastTime = nil
        #if DEBUG
        debug.flush()
        #endif
    }

    private func startRide() {
        try? session?.restart()
        input = ThumbInput(tuning: content.surf.free.input)
        renderer.reset()
        popAge = 10
        popLabel.text = ""
        landed = []
        airLanded = false
        kick = CameraKick()
        wipeout = nil
        spray = Spray(tuning: content.presentation.spray)
        wipeLabel.text = ""
        haptics?.prepare()
        animator?.startRide(popUp: true)
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        guard let session = session else { return }
        let dt = lastTime.map { min(0.1, currentTime - $0) } ?? 0
        lastTime = currentTime

        // The rules only run while a ride is on screen; behind the menus the wave stands still.
        let events = flow.screen != .riding ? [] : session.advance(dt, input: {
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
        kick.advance(dt)
        let st = session.sim.st
        seenAngMin = min(seenAngMin, normAng(st.ang))
        seenAngMax = max(seenAngMax, normAng(st.ang))

        if flow.screen == .riding && session.finished { input.releaseAll() }
        if flow.screen == .riding && session.finished && wipeout == nil, let kind = Wipeout.kind(for: session.sim.outcome) {
            wipeout = Wipeout(kind: kind, tuning: content.presentation)
            wipeLabel.text = session.sim.outcome == "fall_lip" ? "OVER THE TOP" : session.sim.outcome == "foam" ? "CAUGHT INSIDE" : "HIT BY THE LIP"
            popLabel.text = ""
            // A splash off the lip as they go over.
            if kind == .overTop { spray.burst(at: session.pose.s, tier: 2, power: 1) }
        }
        for cue in wipeout?.advance(dt) ?? [] { haptics?.play(cue) }
        if flow.screen == .riding {
            spray.follow(st, turnCode: content.surf.free.tricks["turn"]!.code, s: session.pose.s, floaterRideTicks: content.surf.free.floater.rideTicks)
        }
        spray.advance(dt)
        flow.advance(dt, ended: session.finished ? RideResult(outcome: session.sim.outcome, scoreMilli: st.score, tricks: landed, ticks: st.tick) : nil,
                     delay: wipeout?.duration ?? GameFlow.resultsDelay)
        menus.show(flow.screen, breakName: content.wave.breakId.uppercased(), settings: settings)
        var look = WaveRenderer.RiderDraw(side: settings.side)
        if var a = animator {
            let f = flow.screen == .riding
                ? a.update(RideSnapshot(session.sim), events: events, dt: dt, wipeProgress: wipeout?.progress)
                : RiderFrame(move: "trim", index: 0, column: "trim", kind: "key", freeRide: true)
            animator = a
            riderFrame = f
            look.column = f.column
            // Plain riding: the drawing leans a little with the heading, so steering shows.
            if f.freeRide { look.lean = max(-40, min(40, Double(normAng(st.ang)) * 360 / 1024)) * 0.5 * .pi / 180 }
        }
        renderer.draw(session: session, dt: dt, time: currentTime, spray: spray, wipeout: wipeout, rider: look)
        // The kick zooms the drawing about the middle of the screen; the HUD stays put. A right is a left mirrored.
        let zoom = CGFloat(kick.scale), mirror: CGFloat = settings.mirrored ? -1 : 1
        renderer.xScale = zoom * mirror
        renderer.yScale = zoom
        renderer.position = CGPoint(x: size.width / 2 * (1 - zoom * mirror), y: size.height / 2 * (1 - zoom))
        drawHUD(session, dt: dt)
        #if DEBUG
        if let f = riderFrame { debug.riderLine = "move \(f.move) \(f.index + 1)  \(f.column) (\(f.kind))  \(settings.side)\(settings.mirrored ? " right" : " left")" }
        debug.refresh(lastSample, input, session.sim)
        #endif

        #if DEBUG
        view?.accessibilityValue = "screen=\(screenName);move=\(riderFrame?.move ?? "");column=\(riderFrame?.column ?? "");side=\(settings.side);tick=\(st.tick);outcome=\(session.sim.outcome);steerMin=\(seenSteerMin);steerMax=\(seenSteerMax);angMin=\(seenAngMin);angMax=\(seenAngMax);landed=\(landed.map(\.name).joined(separator: ","))"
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

        let riding = flow.screen == .riding
        wipeLabel.isHidden = !riding
        for node in [scoreLabel, speedLabel, popLabel, meterBack, meterFill, meterTiers, meterCarry] as [SKNode] { node.isHidden = !riding }
    }

    #if DEBUG
    private var screenName: String {
        switch flow.screen {
        case .title: return "title"
        case .riding: return "riding"
        case .results: return "results"
        }
    }
    #endif

    private func show(_ e: FreeEvent) {
        if let cue = Feedback.cue(for: e, air: airLanded, tuning: content.presentation) {
            haptics?.play(cue)
            kick.hit(zoom: cue.zoom, duration: Double(content.presentation.camera.durationMs) / 1000)
        }
        let text: String?
        switch e.type {
        case "air_landed":
            airLanded = true
            text = nil
        case "trick_scored":
            // The name shows as the trick lands.
            airLanded = false
            let points = e.pointsMilli ?? 0
            landed.append(LandedTrick(name: e.name, pointsMilli: points))
            text = e.name.uppercased() + "  +" + String(format: "%.1f", Double(points) / 1000)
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
