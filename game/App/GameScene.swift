import SpriteKit
import UIKit
import SurfCore
import SurfMeta
import SurfRide
import SurfFrontEnd

/// The title screen, the ride with its speed meter and score, and the results. GameFlow says which is up.
final class GameScene: SKScene {
    private let content: GameContent
    private var session: GameSession?
    private var input: ThumbInput
    #if DEBUG
    private let debug = DebugOverlay()
    private let debugButton = SKLabelNode(fontNamed: "Courier-Bold")
    private var lastSample = FreeInput()
    private var lastFrameInterval = 0.0
    #endif
    private let renderer: WaveRenderer
    /// The side-on landscape ride (owner 2026-12-20: "side on view, but a slight down the line angle", Ski Safari /
    /// Jetpack Joyride feel) is the default: WaveRenderer's side camera draws the ride, there is no lineup or takeoff
    /// cutscene (the ride starts on the wave), and the barrel is drawn in the same view. The launch argument
    /// `-view behind` (UserDefaults "view") brings back the behind-the-rider view and its portrait ride.
    let sideView: Bool
    /// The side-on ride reads the thumb on the diagonal (owner 2026-12-21: "up and left, vs down and right").
    let diagonalThumb: Bool
    static func wantsSideView(_ p: Presentation, defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: "view") != "behind" && p.sideView != nil
    }
    /// Asks the view controller for a landscape (true) or portrait (false) screen. The side view rides in landscape.
    var onLandscape: ((Bool) -> Void)?
    /// Seconds a side-view ride has waited for the screen to turn to landscape (the rules wait, at most `landscapeWaitMax`).
    private var landscapeWait = 0.0
    private static let landscapeWaitMax = 1.5
    /// The approved behind view (RideView) draws the ride: on unless the side view or `-oldRidingView` is up.
    private var rideViewDraws: Bool { RideView.enabled && !sideView }
    /// The approved look (SurfRide), drawn from the rules; replaces `renderer` and `barrelView` while RideView.enabled.
    private let rideView = RideView()
    /// Sprint A: the barrel view, the tell drawn over the riding view, and the moment's clock.
    private let barrelView: BarrelRenderer
    private let tell: BarrelTell
    private var moment: BarrelMoment
    private var slow: SlowMotion
    private var barrelHaptics: BarrelHaptics?
    private var barrelsThisSession = 0
    private var tellTicks = 0
    private var barrelAheadSent = false
    private let potLabel = HUDLabel(), potStrike = SKShapeNode()
    /// The judged barrel has popped (name and number): the banking counter hides so the number isn't on screen 3 times.
    private var tubePopped = false
    private let lineupView = LineupRenderer()
    private var lineup: Lineup?
    private var lineupPose: LineupPose?
    private var lineupFrame: (move: String, index: Int, column: String)?
    /// Seconds left of the camera moving from the lineup into the riding view; the rules wait until it ends.
    private var takeoffHold = 0.0
    private var takeoffTotal = 1.0
    private let turnButton = SKShapeNode(), turnLabel = HUDLabel()
    private let lineupHint = HUDLabel()
    private let strokeBack = SKShapeNode(), strokeFill = SKShapeNode()
    private let menus = MenuScreens()
    // GameHost (game/App/Ride/GameHost.swift): set by the front end.
    var onRideFinished: ((RideSummary, RidePayout?) -> Void)?
    var onRideEvent: ((RideEvent) -> Void)?
    var frontEndDriven = false
    /// First five minutes: the next ride's curated wave id, the source that turns an id into a wave (the wave-design
    /// thread's WaveDesign.curated), whether a tap may skip the cutscene, and a hand-off still to report.
    private var curatedWaveId: String?
    /// Curated waves by id (data/wave_design.json "curated"), pinned for a new player's first rides.
    var curatedWaveSource: ((String) -> Wave?)? = { id in RideView.waveDesign.flatMap { WaveDesign.curated($0, id) } }
    /// The forward-drive assist for the next ride (FreeOptions.assistQ10), from the session config; nil = normal.
    private var rideAssistQ10: Int?
    private var takeoffSkippable = true
    private var controlPending = false
    private var flow = GameFlow()
    private var menuTouches: [ObjectIdentifier: CGPoint] = [:]     // fingers that went down on a menu, and where
    private(set) var settings = Settings.load()
    /// Capture mode (tapes for marketing footage and visual QA): game/App/Capture, launch args -captureTape / -recordTape.
    let capture = CaptureDirector.fromLaunch()
    /// Founder feedback reports (internal builds only): game/App/Playtest. Records the ride on screen; shake to report.
    let founder = FounderReporter()
    /// Level, stat tokens, coins and boards, saved on the phone. Nil only if the bundled progression data is missing.
    let progress = PlayerProgress.bundled()
    /// The ride whose rewards have been paid, so each ride pays once.
    private var paidRide: RideResult?
    private var animator: RiderAnimator?
    private var riderFrame: RiderFrame?

    private let scoreLabel = HUDLabel()
    private let speedLabel = HUDLabel()
    private let popLabel = HUDLabel()
    private let errorLabel = SKLabelNode(fontNamed: "Courier-Bold")
    private let meterBack = SKShapeNode(), meterFill = SKShapeNode(), meterTiers = SKShapeNode(), meterCarry = SKShapeNode()

    var safeArea = UIEdgeInsets.zero { didSet { layout() } }

    private var lastTime: TimeInterval?
    private var popAge = 10.0
    private var meterMom: CGFloat = -1      // momentum bar as shown: eased toward the reserve
    private var meterGhost: CGFloat = 0     // where it stood before a loss, draining away
    private var landed: [LandedTrick] = []
    // The lineup on the catch rules (SurfCore CatchLineup), drawn by RideView. The old Lineup stays for -oldRidingView.
    private var catchLineup: CatchLineup?
    private var catchStrokes = 0
    private var catchSinceStroke: Double?
    /// Fingers down in the lineup and how long each has been down; one held past holdDelay is the pop-up hold.
    private var catchTouches: [ObjectIdentifier: Double] = [:]
    private var catchHeld = false
    private static let catchHoldDelay = 0.16
    /// Arcade (the Free Surf default once the front end picks it): the surfer commits and paddles by themself.
    var autoPaddle = false
    private var lateDrop = 0.0
    /// Owner 2026-12-09: every wave starts with a takeoff cutscene (SurfRide TakeoffCutscene) instead of the
    /// interactive lineup. The rules wait (takeoffHold) while it plays; a tap skips to the hand-off once it may.
    /// `-interactiveLineup YES` brings back the old lineup (kept for its tests and for comparison).
    private var cutscene: TakeoffCutscene?
    private let cutsceneOn = !UserDefaults.standard.bool(forKey: "interactiveLineup")
    /// The caught wave's catch record, for the cutscene's lip.
    private var cutsceneWave: CatchWave?
    private var cutscenesThisSession = 0
    private var cutsceneFrom = 0.0
    private var lastRideWiped = false
    /// Plays the ride's sounds and haptic patterns (the front end's shared audio service). While it is set, the
    /// built-in impact haptics for tricks stay quiet so nothing doubles.
    weak var cueSink: CueSink?
    private lazy var catchConfig: WaveCatchConfig? = Bundle.main.url(forResource: "wave_catching", withExtension: "json").flatMap { try? WaveCatchConfig.load($0) }
    private lazy var judgeData: JudgeData? = Bundle.main.url(forResource: "trick_scoring", withExtension: "json").flatMap { try? JudgeData.load($0) }
    /// Game feel (WS04): every ride event becomes one beat that drives the camera, spray, sound, haptic and HUD pop
    /// together (SurfRide/Feel.swift, data/feel.json). Nil without the file: the older per-channel cues play instead.
    private lazy var feel: FeelDirector? = {
        guard let d = Bundle.main.url(forResource: "feel", withExtension: "json").flatMap({ try? Data(contentsOf: $0) }),
              let t = try? FeelTuning.load(d) else { return nil }
        var f = FeelDirector(tuning: t)
        f.airIds = Set(self.content.surf.free.air.names)
        return f
    }()
    /// What the ride HUD shows. The onboarding flow can hide parts for a new player's first rides.
    struct HUDReveal { var score = true, momentumBar = true, pops = true }
    var hudReveal = HUDReveal()
    /// The barrel's sound cover 0 (open) ... 1 (covered), eased so the mix closes in and opens out over a moment.
    private var cover = 0.0
    /// How deep in the tube (tubeView depthQ10, eased 0...1): the roar and the haptic rumble build with it.
    private var tubeDepth = 0.0
    /// The pop's rank (0 small, 1 normal, 2 big) and how long it stays.
    private var popFade = 1.2
    /// Names and scores the ride 0-10 (the score on screen and in the results); FreeSim's own points stay raw.
    private var judge: RideJudge?
    private var judgedShown = 0
    private var lineupPlace: LineupBreak? {
        guard let cfg = catchConfig, let c = cfg.breaks?["newport"],
              let b = Bundle.main.url(forResource: "breaks", withExtension: "json").flatMap({ try? WaveGen.loadBreaks($0) })?.first(where: { $0.id == "newport" })
        else { return nil }
        return LineupBreak(id: b.id, kind: c.kind, swellFt: Double(c.swellFtPermille) / 1000, ride: b.generator, sectionTypes: content.surf.sectionTypes)
    }
    private var airLanded = false           // the next scored trick is an air
    private var kick = CameraKick()
    private var haptics: Haptics?
    private var wipeout: Wipeout?
    private var spray: Spray
    private let wipeLabel = HUDLabel()

    // The arcade run (owner 2026-12-20: classic indie arcade surfing; game/App/Arcade). Fed once per rules tick from
    // the ride's own events, so its score and clock replay with the ride; drawn by ArcadeHUD. Nil outside a run.
    private var arcade: ArcadeRide?
    private let arcadeHUD = ArcadeHUD()
    /// Screen shake and the zoom pulse on the ride's drawing (presentation only).
    private var arcadePunch = ArcadePunch()
    private lazy var arcadeConfig = ArcadeConfig.bundled()
    /// What the run reported this frame, for the pop-ups and sounds.
    private var arcadeEvents: [ArcadeEvent] = []
    private var arcadeTickSecond = -1
    private var arcadeWipesShown = 0
    private var arcadeOverSent = false
    /// The run's time is up (GameHost): the front end shows the results card. The rules stop until the next run.
    var onArcadeOver: ((ArcadeRun) -> Void)?
    #if DEBUG
    /// UI tests: `-arcadeBot YES` steers and flicks with ordinary inputs (ArcadeBot) so a run lands moves.
    private lazy var arcadeBotOn = UserDefaults.standard.bool(forKey: "arcadeBot")
    #endif

    #if DEBUG
    // Test hooks for the barrel screenshots (BarrelScreenshotUITests): a bot that submits ordinary steer inputs in
    // place of the thumb, and a state to freeze the frame on. Debug builds only.
    private lazy var barrelBot: ((FreeSim) -> FreeInput)? = {
        guard let kind = UserDefaults.standard.string(forKey: "barrelBot") else { return nil }
        let shot = UserDefaults.standard.string(forKey: "barrelShot")
        return { sim in BarrelBots.input(kind: kind, shot: shot, sim: sim) }   // SurfCore, proven by BarrelBotTests
    }()
    private lazy var barrelShot = UserDefaults.standard.string(forKey: "barrelShot")
    private var frozen = false
    private var lastDepth = 0.0

    /// The frame `barrelShot` names is on screen.
    private func shotReady(_ st: FreeState, _ sim: FreeSim) -> Bool {
        switch barrelShot {
        case "entry": return moment.phase == .covered && moment.view > 0.55 && moment.view < 0.8
        case "shallow": return moment.phase == .covered && moment.view >= 0.999
        case "deep": return moment.phase == .covered && moment.view >= 0.999 && st.tubeT > sim.tubePullTicks + 30 && lastDepth > 0.55
        case "edgeHigh": return moment.phase == .covered && moment.view >= 0.999 && st.tubeSide > 0
        case "edgeLow": return moment.phase == .covered && moment.view >= 0.999 && st.tubeSide < 0
        case "exit": return moment.phase == .exitPause
        case "fallHigh", "fallLow", "fallFoam": return moment.phase == .falling && moment.t > 0.2
        case "tell": return !tell.isHidden && tellTicks >= 3
        default: return false
        }
    }
    #endif

    // What the thumb has done since launch, for the simulator UI test.
    private var seenSteerMin = 0, seenSteerMax = 0, seenAngMin = 0, seenAngMax = 0

    init(content: GameContent, size: CGSize) {
        self.content = content
        sideView = Self.wantsSideView(content.presentation)
        diagonalThumb = sideView && content.surf.free.input.sideSteerAxis == "diagonal"
        renderer = WaveRenderer(presentation: content.presentation, side: sideView)
        barrelView = BarrelRenderer(presentation: content.presentation)
        tell = BarrelTell(presentation: content.presentation)
        moment = BarrelMoment(look: content.presentation.barrel)
        slow = SlowMotion(tuning: content.presentation.slowMotion)
        input = ThumbInput(tuning: content.surf.free.input, diagonal: diagonalThumb)
        spray = Spray(tuning: content.presentation.spray)
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .black
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        guard session == nil else { return }
        progress?.defaultTurns = content.surf.free.loadout.turn
        do { session = try GameSession(content: content, options: progress?.rideOptions ?? FreeOptions(assistedBarrel: PlaytestSwitches.assistedBarrel, freeMovement: PlaytestSwitches.freeMovement)) } catch {
            errorLabel.text = "Failed to start: \(error)"
        }
        addChild(renderer)
        addChild(rideView)
        tell.zPosition = 3
        addChild(tell)
        barrelView.zPosition = 4
        barrelView.isHidden = true
        addChild(barrelView)
        lineupView.zPosition = 5
        lineupView.isHidden = true
        addChild(lineupView)
        for n in [turnButton, strokeBack, strokeFill] { n.zPosition = 12; addChild(n) }
        turnButton.fillColor = SKColor(white: 0, alpha: 0.4)
        turnButton.strokeColor = SKColor(white: 1, alpha: 0.8)
        turnButton.lineWidth = 1.5
        strokeBack.fillColor = SKColor(white: 0.08, alpha: 0.8); strokeBack.strokeColor = .clear
        strokeFill.fillColor = .white; strokeFill.strokeColor = .clear
        for (l, size) in [(turnLabel, 20.0), (lineupHint, 18.0)] {
            l.fontSize = size
            l.fontColor = .white
            l.verticalAlignmentMode = .center
            l.zPosition = 13
            addChild(l)
        }
        turnLabel.text = "TURN AROUND"
        loadRider()
        for (node, color) in [(meterBack, SKColor(white: 0.08, alpha: 0.8)), (meterFill, .white), (meterTiers, .white), (meterCarry, .white)] {
            node.fillColor = color
            node.strokeColor = .clear
            node.zPosition = 10
            addChild(node)
        }
        errorLabel.fontSize = 14
        errorLabel.fontColor = .white
        errorLabel.zPosition = 11
        addChild(errorLabel)
        for (label, size) in [(scoreLabel, 30.0), (speedLabel, 13), (popLabel, 22), (wipeLabel, 24), (potLabel, 40)] {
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
        barrelHaptics = BarrelHaptics(tuning: content.presentation.barrelHaptics, taps: haptics)
        potStrike.strokeColor = .clear
        potStrike.zPosition = 11
        addChild(potStrike)
        arcadeHUD.zPosition = 15
        arcadeHUD.isHidden = true
        addChild(arcadeHUD)
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "game"
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { layout() }

    /// The rider's sprite sheet, recoloured, and the animator that picks its drawings.
    private func loadRider() {
        let look = content.presentation.rider
        do {
            guard let dir = Bundle.main.resourceURL else { return }
            let sprites = try RiderSprites(directory: dir, variant: look.variant, ramps: look.ramps)
            // The side camera draws the side-on sheets (art/sprites/side, same columns); the rest keep the behind sheets.
            let riding = try sideView ? RiderSprites(directory: dir.appendingPathComponent("side"), variant: look.variant, ramps: look.ramps) : sprites
            renderer.setRider(riding, bodyHeightM: look.bodyHeightM)
            barrelView.setRider(sprites)
            lineupView.setRider(sprites)
            lineupPose = LineupPose(moves: sprites.manifest.moves, timingMs: look.timingMs)
            animator = RiderAnimator(manifest: sprites.manifest, config: .init(content))
        } catch {
            errorLabel.text = "Rider: \(error)"
        }
    }

    /// Touches in view points; on a right the whole scene is mirrored, so the thumb is too.
    private func ridePoint(_ p: CGPoint) -> CGPoint { settings.mirrored ? CGPoint(x: size.width - p.x, y: p.y) : p }

    /// The screen is wider than tall (the side view's landscape ride).
    private var landscape: Bool { size.width > size.height }

    private var meterRect: CGRect {
        // Landscape: a short bar top left under the score, clear of the notch; the rider rides the bottom of the screen
        // on either side (rights are mirrored), so the bottom corners are theirs.
        if landscape {
            return CGRect(x: safeArea.left + 20, y: size.height - safeArea.top - 100, width: min(size.width * 0.24, 200), height: 12)
        }
        let width = size.width * 0.6
        return CGRect(x: size.width - width - 20, y: safeArea.bottom + 24, width: width, height: 12)
    }

    private var turnRect: CGRect { CGRect(x: size.width / 2 - 110, y: safeArea.bottom + 40, width: 220, height: 52) }

    private func layout() {
        renderer.resize(size)
        barrelView.resize(size)
        tell.resize(size)
        lineupView.resize(size)
        turnButton.path = CGPath(rect: turnRect, transform: nil)
        turnLabel.position = CGPoint(x: turnRect.midX, y: turnRect.midY)
        lineupHint.position = CGPoint(x: size.width / 2, y: size.height - safeArea.top - 90)
        #if DEBUG
        debug.layout(size: size, safeTop: safeArea.top)
        debugButton.position = CGPoint(x: size.width - safeArea.right - 36, y: size.height - safeArea.top - 40)
        #endif
        scoreLabel.position = CGPoint(x: safeArea.left + 20, y: size.height - safeArea.top - 44)
        speedLabel.position = CGPoint(x: meterRect.minX, y: meterRect.maxY + 12)
        popLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.68)
        errorLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.5)
        wipeLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.76)
        // Landscape: the barrel's number sits top centre, level with the score (the sky band is short).
        potLabel.position = CGPoint(x: size.width / 2, y: size.height - safeArea.top - (landscape ? 52 : 110))
        menus.layout(size: size)
        arcadeHUD.layout(size: size, safe: safeArea)
    }

    // MARK: - Touches (view points, y down)

    func touchDown(_ id: ObjectIdentifier, at p: CGPoint) {
        #if DEBUG
        // The DBG corner (view points, y down) toggles the overlay and never steers.
        if p.x > size.width - safeArea.right - 72 && p.y < safeArea.top + 56 { debug.toggle(); return }
        #endif
        if flow.screen == .lineup, var l = catchLineup {
            // Every touch is a tap (commit, then strokes); one held down is the pop-up hold.
            let tapped = l.tap()
            for c in RideCues.cues(for: tapped, stroke: catchStrokes) { cueSink?.play(c) }
            switch tapped {
            case .stroke: catchStrokes += 1; catchSinceStroke = 0
            case .committed: catchStrokes = 0; catchSinceStroke = nil; catchLast = ""; haptics?.play(Feedback.Cue(strength: 0.35, style: .light, zoom: 0))
            default: break
            }
            catchLineup = l
            catchTouches[id] = 0
            return
        }
        if flow.screen == .lineup, var l = lineup {
            // Seated: only the button acts. Turned round: every touch is a stroke, and holding it pops up.
            if l.phase == .seated {
                if turnRect.insetBy(dx: -10, dy: -10).contains(CGPoint(x: p.x, y: size.height - p.y)) { l.turn() }
            } else {
                l.touchDown()
                lineupTouches.insert(id)
            }
            lineup = l
            return
        }
        if flow.screen != .riding { menuTouches[id] = p; return }
        if takeoffHold > 0 {
            // The cutscene: a tap skips to the hand-off (same wave, same start), and that thumb steers from there.
            guard takeoffSkippable, let c = cutscene, takeoffTotal - takeoffHold - cutsceneFrom >= c.skipAfter else { return }
            takeoffHold = 0
        }
        input.pointerDown(id, at: ridePoint(p))
    }
    func touchMove(_ id: ObjectIdentifier, at p: CGPoint) {
        if menuTouches[id] != nil { menuTouches[id] = p; return }
        input.pointerMove(id, to: ridePoint(p))
    }
    private var lineupTouches = Set<ObjectIdentifier>()

    func touchUp(_ id: ObjectIdentifier) {
        if catchTouches.removeValue(forKey: id) != nil {
            if catchTouches.isEmpty { catchLineup?.holdUp(); catchHeld = false }
            return
        }
        if lineupTouches.remove(id) != nil {
            if lineupTouches.isEmpty { lineup?.touchUp() }
            return
        }
        // A menu acts on the lift, and only for a finger that went down on that menu.
        if let p = menuTouches.removeValue(forKey: id) {
            if frontEndDriven { return }     // the front end draws and owns every menu
            if flow.screen == .title, let b = menus.hit(CGPoint(x: p.x, y: size.height - p.y)) {
                switch b {
                case .stance: settings.stance = settings.stance == .regular ? .goofy : .regular
                case .wave: settings.wave = settings.wave == .left ? .right : .left
                case .practice: settings.practice.toggle()
                case .spot: settings.spot = settings.spot.next
                case .quiver: menus.page = .quiver; menus.quiverOffset = 0
                case .surfer: menus.page = .surfer
                case .packs: menus.page = .packs; menus.showOdds = false; progress?.clearPack()
                case .stat(let i):
                    if let p = progress, i < p.rules.stats.count { p.spendToken(on: p.rules.stats[i].id) }
                case .reset: progress?.resetTokens()
                case .nextClass: progress?.nextRideClass(); menus.quiverOffset = 0
                case .design(let i):
                    if let p = progress {
                        let boards = p.quiverBoards
                        if menus.quiverOffset + i < boards.count { p.equip(boards[menus.quiverOffset + i].id) }
                    }
                case .more: menus.quiverOffset += 4
                case .buy(let i):
                    if let p = progress, let packs = p.packRules, i < packs.packs.count { menus.showOdds = false; p.openPack(packs.packs[i].id) }
                case .odds: menus.showOdds.toggle()
                case .turn: progress?.nextTurn()
                case .back: menus.page = .main
                }
                settings.save()
                return
            }
            // The surfer, quiver and packs pages only close with BACK: a stray tap there never starts a ride.
            if flow.screen == .title && menus.page != .main { return }
            switch flow.tap(practice: settings.practice) {
            case .startRide: startRide()
            case .showLineup: openLineup()
            default: break
            }
            return
        }
        input.pointerUp(id)
    }
    func touchCancel(_ id: ObjectIdentifier) {
        menuTouches.removeValue(forKey: id)
        if catchTouches.removeValue(forKey: id) != nil, catchTouches.isEmpty { catchLineup?.holdUp(); catchHeld = false }
        if lineupTouches.remove(id) != nil, lineupTouches.isEmpty { lineup?.touchUp() }
        input.pointerCancel(id)
    }
    func releaseAllTouches() {
        menuTouches = [:]
        lineupTouches = []
        lineup?.touchUp()
        catchTouches = [:]
        catchLineup?.holdUp()
        catchHeld = false
        input.releaseAll()
        lastTime = nil
        #if DEBUG
        debug.flush()
        #endif
    }

    /// Capture mode: start the waiting tape's ride from whatever screen is up (title or results), with the tape's
    /// wave, surfer, stance and direction. Settings changed here are not saved.
    private func startCaptureRide() {
        switch flow.screen {
        case .results: _ = flow.tap(practice: true)
        case .title:
            guard flow.tap(practice: true) == .startRide,
                  let t = capture.rideStarting(rulesVersion: content.surf.free.rulesVersion) else { return }
            settings.stance = Settings.Stance(rawValue: t.stance) ?? .regular
            settings.wave = Settings.Direction(rawValue: t.direction) ?? .left
            startRide(content: content.riding(tape: t))
            var o = t.options
            if t.rideOptions == nil { o.waveLife = capture.waveLife }   // a report tape rides the options it was played with
            try? session?.restart(options: o)
        default: break
        }
    }

    /// Sitting out the back, waves on their way in.
    private func openLineup() {
        if RideView.enabled || sideView, let cfg = catchConfig, let place = lineupPlace {
            // One lineup for the whole session: coming back from a ride, the next wave shows a moment later.
            let streakSet = catchLineup != nil && streakSetNext
            if var l = catchLineup { l.rideEnded(wiped: lastRideWiped, setNext: streakSetNext); catchLineup = l }
            else { waveDirector = nil; catchLineup = CatchLineup(cfg: cfg, place: place, seed: Int(Date().timeIntervalSince1970) & 0xFFFFFF,
                                             stoke: progress.map { $0.surferStats.speed } ?? 0, auto: autoPaddle) }
            catchTouches = [:]; catchHeld = false; catchStrokes = 0; catchSinceStroke = nil
            dressRider()
            if sideView || (cutsceneOn && RideView.cutsceneData != nil), var l = catchLineup {
                // No lineup to play: the next wave is caught in the cutscene, on its own record. The side view has no
                // cutscene either (arcade): the same wave starts with the rider already on its face.
                let play = !sideView
                lateDrop = 0
                flow.caught()
                // A new player's first waves are curated (first five minutes); otherwise the stream deals the next one.
                if let id = curatedWaveId, let wave = curatedWaveSource?(id) {
                    curatedWaveId = nil
                    cutsceneWave = nil
                    startRide(content: content.riding(wave: wave), fromLineup: play, cutscene: play)
                    return
                }
                let w = l.takeNext()
                catchLineup = l
                cutsceneWave = w.wave
                startRide(content: content.riding(wave: designedRide(l, w, streakSet: streakSet)), fromLineup: play, cutscene: play)
            }
            return
        }
        lineup = Lineup(config: content.lineup, heightsMm: content.lineupWaves.map { $0.wave.heightMm })
        lineupTouches = []
        if let p = lineupPose { lineupPose = LineupPose(moves: p.moves, timingMs: p.timingMs) }
    }

    /// Lineup wave `k` caught: ride that WaveRecord, and move the camera into the riding view while the takeoff plays.
    private func rideCaught(_ k: Int, record: Int) {
        flow.caught()
        startRide(content: content.riding(lineupWave: record), fromLineup: true)
    }

    /// Wave design (workstream 02): composed rides when data/wave_design.json says enabled, or with the launch argument
    /// `-waveDesign YES` (before/after filming). The director picks each wave's tier and Newport condition for the session.
    private let waveDesignOn = (RideView.waveDesign?.enabled ?? false) || UserDefaults.standard.bool(forKey: "waveDesign")
    private var waveDirector: WaveDirector?
    /// A Career stop's waves (campaign.json waveCondition / waveMm): the condition holds for the whole session and heights
    /// stay inside the band. nil in Free Surf. Set before the session's first wave; clearing it starts a new director.
    var sessionWaves: (condition: String?, band: [Int]?)? { didSet { waveDirector = nil } }
    private func designedRide(_ l: CatchLineup, _ w: IncomingWave, streakSet: Bool) -> Wave {
        let band = sessionWaves?.band
        // Lower Trestles (Jack 2026-12-11): with free movement every ride is a composed Trestles wave, 8-12 ft; a right or a
        // left by the wave setting. Off = build 7's Newport waves.
        if PlaytestSwitches.freeMovement, let D = RideView.waveDesign {
            if !Self.argPinned("-wave") { settings.wave = Self.trestlesSide(seed: w.rideSeed) }
            if let t = D.trestles(seed: w.rideSeed, right: settings.mirrored) { return t }
        }
        guard waveDesignOn, let D = RideView.waveDesign else { return l.rideWave(w, heightBand: band) }
        if waveDirector == nil {
            let c = sessionWaves?.condition
            waveDirector = WaveDirector(cfg: D, seed: w.rideSeed, firstCondition: c, holdCondition: c != nil)
        }
        let plan = waveDirector!.plan(isSet: w.wave.set, streakSet: streakSet)
        return l.rideWave(w, design: D, plan: plan, heightBand: band)
    }

    /// The break's name as the player sees it (owner 2026-12-20: no real spot name on screen): the play break by the
    /// product scope's name, any other by its id in capitals.
    static func shownBreakName(_ id: String, scope: ProductScope?) -> String {
        if let s = scope, id == s.playBreak { return s.playBreakName.uppercased() }
        return id.replacingOccurrences(of: "_", with: " ").uppercased()
    }

    /// Lower Trestles is a peak (launch review 2026-12-20): every free-movement wave is a right or a left, rights 6 in 10
    /// (the longer wall). Picked from the wave's own seed, so a replay of that wave keeps its side. The choice is not
    /// saved: it only mirrors the scene and the thumb for this wave, the same as the old wave setting did.
    static func trestlesSide(seed: Int) -> Settings.Direction {
        hashInt(hashInt(hashInit(), seed), 0x7E57) % 10 < 6 ? .right : .left
    }
    /// A launch argument (UI tests, capture, filming) fixes this setting: keep it instead of choosing per wave.
    static func argPinned(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    /// Practice starts already riding: a Lower Trestles wave too (it used to ride the old Newport file).
    private var practiceSeed = Int(Date().timeIntervalSince1970) & 0xFFFFF
    private func practiceContent() -> GameContent {
        if PlaytestSwitches.freeMovement, !Self.argPinned("-spot"), let D = RideView.waveDesign {
            practiceSeed &+= 7919
            if !Self.argPinned("-wave") { settings.wave = Self.trestlesSide(seed: practiceSeed) }
            if let t = D.trestles(seed: practiceSeed, right: settings.mirrored) { return content.riding(wave: t) }
        }
        return content.riding(practice: settings.spot.file)
    }

    /// Free Surf's streak reward: every Nth wave of a streak is a set wave (data/wave_catching.json streakSetEvery).
    private var streakSetNext: Bool {
        guard let every = catchConfig?.generator.streakSetEvery, every > 0, let w = progress?.lastWave, !lastRideWiped else { return false }
        return (w.stepAfter + 1) % every == 0
    }

    private func startRide(content next: GameContent? = nil, fromLineup: Bool = false, cutscene playCutscene: Bool = false) {
        // Practice rides the chosen spot; the lineup brings its own wave.
        try? session?.restart(content: next ?? (settings.practice ? practiceContent() : content),
                              options: progress.map { p -> FreeOptions in
                                  var o = p.rideOptions
                                  if let a = rideAssistQ10 { o.assistQ10 = a }
                                  return o
                              })
        moment.reset()
        // The side view rides in landscape (the menus stay portrait); the behind view stays portrait.
        if sideView { onLandscape?(true) }
        landscapeWait = 0
        slow = SlowMotion(tuning: content.presentation.slowMotion)
        barrelView.reset()
        barrelHaptics?.stopTexture()
        tellTicks = 0
        barrelAheadSent = false
        takeoffTotal = Double(content.lineup.popMs) / 1000
        takeoffHold = fromLineup ? takeoffTotal : 0
        cutscene = nil
        if playCutscene, let s = session, let c = rideView.beginCutscene(session: s, hollow: cutsceneWave?.hollow) {
            cutscene = c
            takeoffTotal = c.total
            // The first wave of a session plays it whole; the next ones start partway through the paddle.
            cutsceneFrom = cutscenesThisSession > 0 ? c.repeatStart : 0
            takeoffHold = c.total - cutsceneFrom
            cutscenesThisSession += 1
        }
        input = ThumbInput(tuning: content.surf.free.input, diagonal: diagonalThumb)
        controlPending = true
        renderer.reset()
        popAge = 10
        popLabel.text = ""
        landed = []
        judgedShown = 0
        if let d = judgeData {
            let sim = session?.sim
            judgedTubeMilli = 0
            judge = RideJudge(data: d, wave: sim?.wave ?? content.wave, boardClass: progress?.profile.rideClass ?? "shortboard",
                              backside: (settings.stance == .regular) != settings.mirrored, lateDrop: fromLineup ? lateDrop : 0,
                              tierSpeeds: content.surf.free.tierSpeedMmps, assisted: sim?.pocketDriveOn ?? false)
        }
        lateDrop = 0
        dressRider()
        airLanded = false
        kick = CameraKick()
        feel?.reset()
        cover = 0; tubeDepth = 0
        if let t = feel?.tuning { rideView.ride.maxParticles = t.spray.maxParticles; rideView.ride.weakTurnLoad = t.spray.weakTurnLoad }
        rideView.boardClass = progress?.profile.rideClass ?? "shortboard"
        wipeout = nil
        spray = Spray(tuning: content.presentation.spray)
        wipeLabel.text = ""
        haptics?.prepare()
        if !capture.replaying, let s = session { capture.playerRideStarted(content: s.content, settings: settings, options: s.options) }
        if !capture.replaying, let s = session {
            founder.rideStarted(session: s, settings: settings, boardClass: progress?.profile.rideClass ?? "shortboard", boardDesign: nil,
                                waveSource: settings.practice ? "practice:" + settings.spot.file : fromLineup ? "lineup" : "default",
                                extraSwitches: ["gpuRidingView": "\(GPURideHost.wanted)", "rideView": "\(RideView.enabled)"])
        }
        #if DEBUG
        if let s = session { debug.rulesVersion = s.sim.rulesStamp }
        #endif
        animator?.startRide(popUp: true, from: fromLineup ? 0 : 2)
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        guard let session = session else { return }
        #if DEBUG
        let workStart = CACurrentMediaTime()
        defer { debug.frameTime(interval: lastFrameInterval, work: CACurrentMediaTime() - workStart) }
        lastFrameInterval = lastTime.map { currentTime - $0 } ?? 0
        #endif
        var dt = lastTime.map { min(0.1, currentTime - $0) } ?? 0
        lastTime = currentTime
        #if DEBUG
        if frozen { dt = 0 }
        #endif
        dt = capture.frameStep(dt)
        if capture.wantsRide { startCaptureRide() }

        updateLineup(dt, time: currentTime)
        // The rules only run while a ride is on screen; behind the menus the wave stands still. Coming in from the
        // lineup they also wait while the camera moves into the riding view.
        takeoffHold = max(0, takeoffHold - (flow.screen == .riding ? dt : takeoffHold))
        // The side view's ride waits (a moment at most) for the screen to finish turning to landscape.
        let turning = sideView && flow.screen == .riding && !landscape && landscapeWait < Self.landscapeWaitMax
        if turning { landscapeWait += dt }
        // An arcade run whose time is up holds the ride where it stands until the next run (or the menu).
        let ruling = flow.screen == .riding && takeoffHold == 0 && !turning && !(arcade?.over ?? false)
        if ruling && controlPending { controlPending = false; onRideEvent?(.controlGiven) }
        // Slow motion runs fewer rules ticks per real second; each tick still reads the thumb once.
        // Free movement: the barrel's subtle dilation by phase (data/barrel_flow.json) replaces the 0.4x pull-in slow motion.
        let barrelSlow = RideView.enabled && PlaytestSwitches.freeMovement ? rideView.barrelTimeScale : slow.scale
        // The maneuver camera's slowdown belongs to the approved behind view; the side view keeps only the barrel's.
        session.timeScale = RideView.enabled ? min(barrelSlow, rideViewDraws ? rideView.maneuverTimeScale : 1) : slow.scale
        let events = !ruling ? [] : session.advance(dt, input: {
            if let taped = capture.nextInput() { return taped }
            #if DEBUG
            if let bot = barrelBot { return bot(session.sim) }
            if arcade != nil && arcadeBotOn { return ArcadeBot.input(tick: session.sim.st.tick) }
            #endif
            let sample = input.sample()
            seenSteerMin = min(seenSteerMin, sample.steer ?? 0)
            seenSteerMax = max(seenSteerMax, sample.steer ?? 0)
            return sample
        }, observe: { sample, stepped in
            judge?.observe(session.sim.st, stepped)
            if RideView.enabled { rideView.observeTick(session.sim, stepped) }
            capture.observe(sample)
            founder.observe(sample, stepped, sim: session.sim)
            if let got = arcade?.tick(stepped) { arcadeEvents += got }
            #if DEBUG
            lastSample = sample
            debug.record(sample, input, session.sim, stepped)
            #endif
        })
        for e in events { show(e) }
        showJudged()
        presentArcade(dt)
        let ridingNow = flow.screen == .riding && !session.finished
        cover += ((session.sim.st.inTube != 0 && ridingNow ? 1 : 0) - cover) * min(1, dt * (session.sim.st.inTube != 0 ? 7 : 3))
        let depthNow = session.sim.st.inTube != 0 && ridingNow ? Double(session.sim.tubeView.depthQ10) / 1024 : 0
        tubeDepth += (min(1, max(0, depthNow)) - tubeDepth) * min(1, dt * 4)
        cueSink?.setLoops(RideCues.loops(session.sim.st, riding: ridingNow, vCapMmps: session.sim.F.vCapMmps, covered: cover, depth: tubeDepth))
        cueSink?.setCover(cover)
        let hapticsOn = cueSink?.hapticsOn ?? true
        haptics?.enabled = hapticsOn
        barrelHaptics?.enabled = hapticsOn
        if var f = feel {
            let beats = f.frame(momentum: Double(session.sim.st.mom) / 65536, riding: ridingNow && session.sim.rhythmOn, dtMs: dt * 1000)
            feel = f
            for b in beats { play(b) }
        }
        kick.advance(dt)
        let st = session.sim.st
        updateBarrel(session, dt: dt, time: currentTime)
        seenAngMin = min(seenAngMin, normAng(st.ang))
        seenAngMax = max(seenAngMax, normAng(st.ang))

        if flow.screen == .riding && session.finished { input.releaseAll() }
        // A fall in the barrel plays its own drawing first; the white-water wipeout follows.
        let barrelFalling = session.sim.outcome == "fall_tube" && !moment.fallOver
        if founder.enabled && flow.screen == .riding {
            let c = rideView.ride.world.cam
            founder.camera(.init(x: c.x, y: c.y, z: c.z, yaw: c.yaw, pitch: c.pitch, focal: c.F, inHollow: rideView.ride.rs.camInHollow,
                                 barrel: "\(moment.phase)", barrelView: moment.view, slow: slow.scale, zoom: kick.scale))
        }
        if flow.screen == .riding && session.finished && moment.phase == .covered { moment.endQuietly() }
        if flow.screen == .riding && session.finished && wipeout == nil && !barrelFalling, let kind = Wipeout.kind(for: session.sim.outcome) {
            wipeout = Wipeout(kind: kind, tuning: content.presentation)
            wipeLabel.text = session.sim.outcome == "fall_lip" ? "OVER THE TOP" : session.sim.outcome == "foam" ? "CAUGHT INSIDE" : "HIT BY THE LIP"
            popLabel.text = ""
            // A splash off the lip as they go over.
            if kind == .overTop { spray.burst(at: session.pose.s, tier: 2, power: 1) }
        }
        // The wipeout's tumble taps stand in only without the pattern player (it already plays the wipeout pattern).
        for cue in wipeout?.advance(dt) ?? [] where cueSink == nil { haptics?.play(cue) }
        if flow.screen == .riding {
            spray.follow(st, turnCode: content.surf.free.tricks["turn"]!.code, s: session.pose.s, floaterRideTicks: content.surf.free.floater.rideTicks)
        }
        spray.advance(dt)
        flow.advance(dt, ended: session.finished && !barrelFalling ? RideResult(outcome: session.sim.outcome, scoreMilli: st.score, tricks: landed, ticks: st.tick, judgedMilli: judge?.scoreMilli) : nil,
                     delay: wipeout?.duration ?? Double(content.presentation.finish.durationMs) / 1000)
        capture.frame(dt, rideFinished: session.finished, sim: session.sim)
        if session.finished { capture.playerRideEnded(sim: session.sim) }
        if session.finished && !barrelFalling { founder.rideEnded(sim: session.sim, wipeout: wipeLabel.text.flatMap { $0.isEmpty ? nil : $0 }) }
        // A replayed tape never pays: it is not the player's ride.
        if case .results(let r) = flow.screen, paidRide != r, capture.mode != .replay {
            paidRide = r
            lastRideWiped = !["completed", "closeout"].contains(r.outcome)
            progress?.finish(r, at: session.content.wave.breakId)
            if frontEndDriven { reportRide(r) }
        }
        if flow.screen == .title { paidRide = nil }
        menus.show(flow.screen, breakName: Self.shownBreakName(session.content.wave.breakId, scope: progress?.scope), settings: settings, progress: progress)
        if frontEndDriven { menus.isHidden = true }
        var look = WaveRenderer.RiderDraw(side: settings.side)
        if var a = animator {
            a.barrelView = !sideView && moment.view > 0.5     // the side sheets have no barrel-camera drawings
            let f = flow.screen == .riding
                ? a.update(RideSnapshot(session.sim), events: events, dt: dt, wipeProgress: wipeout?.progress)
                : RiderFrame(move: "trim", index: 0, column: "trim", kind: "key", freeRide: true)
            animator = a
            if flow.screen != .lineup { riderFrame = f }
            look.column = f.column
        }
        // The renderers switch over on the pull-in and back on the exit: the riding view is not drawn while the
        // barrel view covers the screen, and the two cross-fade while the camera swings.
        // The side view never switches: it draws the barrel itself (WaveRenderer, side camera).
        let barrelUp = !sideView && flow.screen == .riding && moment.showing
        renderer.isHidden = barrelUp && moment.view >= 0.999
        if !renderer.isHidden && !rideViewDraws { renderer.draw(session: session, dt: dt, time: currentTime, spray: spray, wipeout: wipeout, rider: look) }
        barrelView.isHidden = !barrelUp
        if barrelUp && !RideView.enabled { drawBarrel(session, column: look.column, dt: dt, time: currentTime) }
        #if DEBUG
        // The barrel screenshot test reads the depth whichever view draws the barrel (RideView never calls drawBarrel).
        lastDepth = flow.screen == .riding && moment.showing ? barrelDepth(session) : 0     // the side view draws it too
        #endif
        rideView.isHidden = !rideViewDraws
        // The side view draws the ride itself; the barrel's time dilation (free movement) still steps once a frame.
        if sideView && RideView.enabled && flow.screen == .riding { rideView.stepBarrelTime(session: session, dt: dt) }
        if rideViewDraws {
            renderer.isHidden = true; barrelView.isHidden = true
            if flow.screen == .riding, cutscene != nil, takeoffHold > 0 {
                rideView.drawCutscene(at: takeoffTotal - takeoffHold, goofy: settings.stance == .goofy, right: settings.mirrored, dt: dt, size: size)
            } else if flow.screen != .lineup {
                rideView.draw(session: session, dt: dt, goofy: settings.stance == .goofy, right: settings.mirrored, size: size)
            }
        }
        // The kick zooms the drawing about the middle of the screen; the HUD stays put. A right is a left mirrored.
        // Coming in from the lineup the riding view starts pulled back and closes in. At rest the scale is exactly 1
        // (exactly -1 across when mirrored), so the rider's art pixels sit on the screen's 2-point grid.
        let pull = takeoffHold > 0 ? 1 - takeoffHold / takeoffTotal : 1, settle = pull * pull * (3 - 2 * pull)
        let zoom = CGFloat(kick.scale * (0.7 + 0.3 * settle)), mirror: CGFloat = settings.mirrored ? -1 : 1
        lineupView.xScale = mirror
        lineupView.position = CGPoint(x: settings.mirrored ? size.width : 0, y: 0)
        lineupView.alpha = flow.screen == .lineup ? 1 : CGFloat(1 - settle)
        lineupView.isHidden = RideView.enabled || !(flow.screen == .lineup || (flow.screen == .riding && takeoffHold > 0))
        // The arcade punch (shake, zoom pulse) adds to the kick; at rest it is exactly nothing.
        let punched = zoom * CGFloat(1 + arcadePunch.zoom), shake = arcadePunch.offset
        renderer.xScale = punched * mirror
        renderer.yScale = punched
        renderer.position = CGPoint(x: size.width / 2 * (1 - punched * mirror) + shake.x, y: size.height / 2 * (1 - punched) + shake.y)
        // The barrel view and the tell are mirrored with the scene, never zoomed: their pixels stay on the grid.
        for n in [barrelView, tell] as [SKNode] { n.xScale = mirror; n.position = CGPoint(x: settings.mirrored ? size.width : 0, y: 0) }
        barrelView.alpha = CGFloat(min(1, moment.view * 1.4))
        drawHUD(session, dt: dt)
        #if DEBUG
        if barrelShot != nil, !frozen, flow.screen == .riding, shotReady(st, session.sim) { frozen = true }
        if let f = riderFrame { debug.riderLine = "move \(f.move) \(f.index + 1)  \(f.column) (\(f.kind))  \(settings.side)\(settings.mirrored ? " right" : " left")" }
        debug.refresh(lastSample, input, session.sim)
        #endif

        #if DEBUG
        view?.accessibilityValue = GameViewController.testState("screen=\(screenName);viewMode=\(sideView ? "side" : "behind");size=\(Int(size.width))x\(Int(size.height));cut=\(cutscene == nil ? "none" : takeoffHold > 0 ? "playing" : "done");lineup=\(lineupName);catch=\(catchLast);power=\(String(format: "%.2f", lineup?.power ?? 0));needed=\(lineup?.needed ?? 0);lclock=\(String(format: "%.1f", lineup?.clock ?? 0));move=\(riderFrame?.move ?? "");column=\(riderFrame?.column ?? "");side=\(settings.side);tick=\(st.tick);outcome=\(session.sim.outcome);steerMin=\(seenSteerMin);steerMax=\(seenSteerMax);angMin=\(seenAngMin);angMax=\(seenAngMax);landed=\(landed.map(\.name).joined(separator: ","));barrel=\(moment.phase);view=\(String(format: "%.2f", moment.view));slow=\(String(format: "%.2f", slow.scale));inTube=\(st.inTube);tell=\(tell.isHidden ? 0 : 1);frozen=\(frozen ? 1 : 0);\(arcadeState);\(capture.state)")
        #endif
    }

    /// The lineup on the catch rules: 60 Hz ticks, the hold, cues, and the drawing. A pop-up starts the ride on the
    /// caught wave's own record.
    private var catchAcc = 0.0
    /// The barrel's worth on the judged 0-10 scale while in the tube, kept for the banking display after the exit.
    private var judgedTubeMilli = 0
    /// The last way a catch attempt ended (missed, early, overTheFalls), for the UI tests' state string.
    private var catchLast = ""
    private func updateCatchLineup(_ dt: Double) {
        guard var l = catchLineup else { return }
        for k in catchTouches.keys { catchTouches[k]! += dt }
        if !catchHeld, catchTouches.values.contains(where: { $0 >= Self.catchHoldDelay }) { catchHeld = true; l.holdDown() }
        catchSinceStroke = catchSinceStroke.map { $0 + dt }
        var scale = 1.0
        #if DEBUG
        // Test hook: the simulator UI test runs the lineup slower, because synthesised touches arrive late.
        let asked = UserDefaults.standard.double(forKey: "lineupTimeScale")
        if asked > 0 { scale = asked }
        #endif
        catchAcc += dt * scale
        let tick = 1 / Double(l.cfg.tickHz)
        var popped: Double?
        while catchAcc >= tick {
            catchAcc -= tick
            let e = l.step()
            for c in RideCues.cues(for: e, stroke: catchStrokes) { cueSink?.play(c) }
            switch e {
            case .ready: haptics?.play(Feedback.Cue(strength: 0.2, style: .light, zoom: 0))
            case .caught: haptics?.play(Feedback.Cue(strength: 0.6, style: .medium, zoom: 0))
            case .overTheFalls: haptics?.play(Feedback.Cue(strength: 1, style: .heavy, zoom: 0)); popLabel.text = "OVER THE FALLS"; popAge = 0; catchLast = "overTheFalls"
            case .missed: popLabel.text = "MISSED IT"; popAge = 0; catchLast = "missed"
            case .early: popLabel.text = "TOO EARLY"; popAge = 0; catchLast = "early"
            case .committed: catchStrokes = 0; catchSinceStroke = nil
            case .popped(let late): popped = late
            default: break
            }
            if popped != nil { break }
        }
        catchLineup = l
        _ = rideView.drawCatch(l, strokes: catchStrokes, sinceStroke: catchSinceStroke, goofy: settings.stance == .goofy,
                               right: settings.mirrored, dt: dt, size: size)
        lineupView.isHidden = true
        lineupHint.isHidden = false
        switch l.phase {
        case .watching: lineupHint.text = l.ready ? "TAP TO PADDLE" : ""
        case .attempt: lineupHint.text = l.live?.caught == true ? "HOLD TO POP UP" : autoPaddle ? "" : "PADDLE"
        default: lineupHint.text = ""
        }
        if let late = popped, let w = l.target {
            lateDrop = late
            flow.caught()
            startRide(content: content.riding(wave: designedRide(l, w, streakSet: false)), fromLineup: true)
        }
    }

    /// The lineup's clock, its drawing and its prompts. A caught wave starts the ride.
    private func updateLineup(_ dt: Double, time: TimeInterval) {
        let showing = flow.screen == .lineup
        for n in [turnButton, turnLabel, lineupHint, strokeBack, strokeFill] as [SKNode] { n.isHidden = true }
        if showing, catchLineup != nil { updateCatchLineup(dt); return }
        guard showing, var l = lineup else { return }
        var scale = 1.0
        #if DEBUG
        // Test hook: the simulator UI test runs the lineup slower, because synthesised touches arrive late.
        let asked = UserDefaults.standard.double(forKey: "lineupTimeScale")
        if asked > 0 { scale = asked }
        #endif
        let event = l.advance(dt * scale)
        lineup = l
        if case .caught(let k) = event { rideCaught(k, record: l.record(k)); return }
        if var p = lineupPose {
            let f = p.update(l, dt: dt)
            lineupPose = p
            lineupFrame = f
            if !(RideView.enabled && rideView.drawLineup(l, goofy: settings.stance == .goofy, right: settings.mirrored,
                                                          waveHeightMm: l.height(l.target ?? l.next), dt: dt, size: size)) {
                lineupView.draw(l, side: settings.side, column: f.column, time: time)
            } else { lineupView.isHidden = true }
            riderFrame = RiderFrame(move: f.move, index: f.index, column: f.column, kind: "", freeRide: false)
        }
        turnButton.isHidden = l.phase != .seated
        turnLabel.isHidden = turnButton.isHidden
        lineupHint.isHidden = false
        switch l.phase {
        case .seated: lineupHint.text = l.visible.isEmpty ? "WAITING FOR A SET" : "WAVE COMING"
        case .turning: lineupHint.text = ""
        case .paddling: lineupHint.text = l.ready ? "HOLD TO POP UP" : l.inWindow ? "PADDLE!" : "TAP TO PADDLE"
        case .popping: lineupHint.text = ""
        case .paddleOut: lineupHint.text = "MISSED IT"
        }
        // How hard you are paddling against what this wave needs.
        if l.phase == .paddling, l.needed > 0 {
            let r = CGRect(x: size.width / 2 - 90, y: safeArea.bottom + 56, width: 180, height: 10)
            strokeBack.path = CGPath(rect: r.insetBy(dx: -6, dy: -6), transform: nil)
            strokeFill.path = CGPath(rect: CGRect(x: r.minX, y: r.minY, width: r.width * CGFloat(min(1, l.power / Double(l.needed))), height: r.height), transform: nil)
            strokeFill.fillColor = l.ready ? SKColor(red: 0.99, green: 0.82, blue: 0.40, alpha: 1) : .white
            strokeBack.isHidden = false
            strokeFill.isHidden = false
        }
    }

    private func drawHUD(_ session: GameSession, dt: Double) {
        let sim = session.sim, st = sim.st
        // A banked barrel counts into the score on screen.
        scoreLabel.text = judge.map { String(format: "%.1f", Double($0.scoreMilli) / 1000) }
            ?? String(format: "%.1f", (Double(st.score) - moment.unbanked) / 1000)
        potStrike.path = nil
        if st.inTube != 0, let j = judge { judgedTubeMilli = j.tubePreviewMilli(ticks: st.tubeT) }
        // Once the barrel's pop names it with its number, the banking counter steps aside (one number, not three).
        if let p = moment.potText, !(tubePopped && p.state == "banking") {
            // With the judge, the barrel counts on the same 0-10 scale as the ride score (the rules' pot is raw points).
            let value = judge != nil ? Double(judgedTubeMilli) : p.value
            potLabel.text = (p.state == "banking" ? "+" : "") + String(format: "%.1f", value / 1000)
            potLabel.fontColor = p.state == "lost" ? SKColor(red: 0.91, green: 0.38, blue: 0.37, alpha: 1)
                : p.state == "banking" ? SKColor(red: 0.99, green: 0.82, blue: 0.40, alpha: 1) : .white
            if p.state == "lost" {
                let w = potLabel.frame.width + 12
                potStrike.path = CGPath(rect: CGRect(x: potLabel.position.x - w / 2, y: potLabel.position.y + 12, width: w, height: 4), transform: nil)
                potStrike.fillColor = potLabel.fontColor ?? .white
            }
        } else { potLabel.text = "" }

        let r = meterRect, cap = CGFloat(sim.F.vCapMmps)
        let tierColor = [SKColor(red: 0.39, green: 0.84, blue: 0.75, alpha: 1), SKColor(red: 0.99, green: 0.82, blue: 0.40, alpha: 1),
                         SKColor(red: 1, green: 0.36, blue: 0.48, alpha: 1)][min(2, sim.tier)]
        // The backing reaches up behind the label, so it reads over white water.
        meterBack.path = CGPath(rect: CGRect(x: r.minX - 8, y: r.minY - 9, width: r.width + 16, height: r.height + 38), transform: nil)
        let tiers = CGMutablePath()
        if sim.rhythmOn, let M = sim.F.momentum {
            // The bar is the momentum reserve: built by pumping and landed turns, slow to fill and slow to lose
            // (SurfCore Rhythm.swift). Tier marks sit where the reserve stands for each trick tier's speed.
            let lo = CGFloat(M.speedByMomQ10.first![1]), hi = CGFloat(M.speedByMomQ10.last![1])
            // Shown eased (gains over about a quarter second), and a loss leaves a marker at the old level that
            // drains away over about a second, so a mistake reads as "lost some" rather than a flicker.
            let target = min(1, CGFloat(st.mom) / CGFloat(MOM_MAX))
            if meterMom < 0 || st.tick < 2 { meterMom = target; meterGhost = target }
            meterMom += (target - meterMom) * CGFloat(min(1, dt * (target > meterMom ? 4 : 6)))
            meterGhost = max(meterMom, meterGhost - CGFloat(dt) * 0.35)
            meterFill.path = CGPath(rect: CGRect(x: r.minX, y: r.minY, width: r.width * meterMom, height: r.height), transform: nil)
            for t in sim.F.tierSpeedMmps.dropFirst() {
                let f = max(0, min(1, (CGFloat(t) - lo) / (hi - lo)))
                tiers.addRect(CGRect(x: r.minX + r.width * f - 1, y: r.minY - 3, width: 3, height: r.height + 6))
            }
            meterCarry.path = meterGhost - meterMom > 0.02
                ? CGPath(rect: CGRect(x: r.minX + r.width * meterGhost - 2, y: r.minY - 7, width: 4, height: r.height + 14), transform: nil) : nil
        } else {
            meterFill.path = CGPath(rect: CGRect(x: r.minX, y: r.minY, width: r.width * min(1, CGFloat(st.v) / cap), height: r.height), transform: nil)
            for t in sim.F.tierSpeedMmps.dropFirst() {
                tiers.addRect(CGRect(x: r.minX + r.width * CGFloat(t) / cap - 1, y: r.minY - 3, width: 3, height: r.height + 6))
            }
            // The marker is the speed carried into the next trick.
            meterCarry.path = CGPath(rect: CGRect(x: r.minX + r.width * min(1, CGFloat(st.carry) / cap) - 2, y: r.minY - 7, width: 4, height: r.height + 14), transform: nil)
        }
        meterFill.fillColor = tierColor
        meterTiers.path = tiers
        meterCarry.fillColor = tierColor

        popAge += dt
        popLabel.alpha = CGFloat(max(0, 1 - popAge / popFade))
        // Pops sit high in the sky band, clear of the surfer; under the barrel's lip they go up beside the pot instead.
        // Landscape: the pot is top centre, so pops keep their place under the lip too.
        popLabel.position = CGPoint(x: size.width / 2, y: landscape ? size.height * 0.70 : cover > 0.3 ? size.height - safeArea.top - 160 : size.height * 0.74)

        let riding = flow.screen == .riding && takeoffHold == 0
        wipeLabel.isHidden = !riding
        for node in [scoreLabel, speedLabel, popLabel, meterBack, meterFill, meterTiers, meterCarry, potLabel, potStrike] as [SKNode] { node.isHidden = !riding }
        if !hudReveal.score { scoreLabel.isHidden = true }
        if !hudReveal.pops { popLabel.isHidden = true }
        if !hudReveal.momentumBar { for n in [speedLabel, meterBack, meterFill, meterTiers, meterCarry] as [SKNode] { n.isHidden = true } }
        // An arcade run has its own HUD: its score, clock, multiplier and goals replace the wave score, the speed bar,
        // the barrel's number and the judge's pops (the rules and the judge still run underneath, unchanged).
        if let a = arcade {
            for n in [scoreLabel, speedLabel, popLabel, meterBack, meterFill, meterTiers, meterCarry, potLabel, potStrike] as [SKNode] { n.isHidden = true }
            arcadeHUD.isHidden = flow.screen != .riding
            arcadeHUD.update(a.hud, dt: dt)
        } else {
            arcadeHUD.isHidden = true
        }
    }

    #if DEBUG
    private var lineupName: String {
        guard flow.screen == .lineup else { return "" }
        if let c = catchLineup {
            // The catch lineup (riding view): watching -> ready -> attempt (paddling) -> caught (hold to pop) -> riding.
            switch c.phase {
            case .watching: return c.ready ? "ready" : "watching"
            case .attempt: return c.live?.caught == true ? "caught" : "attempt"
            case .passing: return "passing"
            case .standing: return "standing"
            case .wiped: return "wiped"
            case .away: return "away"
            }
        }
        guard let l = lineup else { return "" }
        switch l.phase {
        case .seated: return "seated"
        case .turning: return "turning"
        case .paddling: return l.ready ? "ready" : "paddling"
        case .popping: return "popping"
        case .paddleOut: return "paddleOut"
        }
    }

    private var screenName: String {
        switch flow.screen {
        case .title: return "title"
        case .lineup: return "lineup"
        case .riding: return "riding"
        case .results: return "results"
        }
    }
    #endif

    // MARK: - The barrel (sprint A)

    /// The moment's clock, slow motion, the texture haptics and the tell, once per frame.
    private func updateBarrel(_ session: GameSession, dt: Double, time: TimeInterval) {
        let sim = session.sim, st = sim.st
        for beat in moment.advance(dt) where beat == .exitHit {
            barrelHaptics?.exit()
        }
        slow.advance(dt, settled: st.inTube != 0 && st.tubeT >= sim.tubePullTicks && st.tubeSide == 0)
        if st.inTube != 0 {
            let band = Double(max(1, sim.tubeBandHalf(st.tubeT)))
            barrelHaptics?.setEdge(st.tubeSide != 0 ? 1 : abs(Double(st.h - sim.tubeSweet)) / band, depth: tubeDepth)
        }
        // The tell: from leadMs before the foam reaches a hollow section until the rider is covered or it has passed.
        var k = 0.0
        if flow.screen == .riding, takeoffHold == 0, !session.finished, st.inTube == 0, moment.phase == .off, st.tubeSpent == 0,
           let ahead = sim.hollowAhead(), ahead.peelMmps > 0 {
            let secs = Double(ahead.distance) / Double(UNIT) * 1000 / Double(ahead.peelMmps)
            k = BarrelTell.intensity(secondsToThrow: secs, leadMs: content.presentation.barrel.tell.leadMs)
            // Only while the barrel could still be reached: not once the rider is far ahead of it.
            if Double(st.s - st.foam) / Double(UNIT) > Double(sections(sim) + content.surf.free.tube.pullInMm) / 1000 + 6 { k = 0 }
        }
        // A first-time tip the first time a barrel is close (the front end shows it once ever, hints on).
        if k > 0.3 && !barrelAheadSent { barrelAheadSent = true; onRideEvent?(.barrelAhead) }
        // Free movement (Jack 2026-12-12): no UI prompt; the wave's own shape is the cue.
        if PlaytestSwitches.freeMovement && RideView.enabled { k = 0 }
        tell.draw(intensity: k, time: time)
        let ticks = content.presentation.barrelHaptics.tellTicks.count
        if k == 0 { tellTicks = 0 }
        while tellTicks < ticks && k >= Double(tellTicks + 1) / Double(ticks) {
            barrelHaptics?.tellTick(tellTicks)
            tellTicks += 1
        }
    }

    /// The barrel ahead's length in mm (as thrown now, else the section's full barrel).
    private func sections(_ sim: FreeSim) -> Int {
        let now = sim.barrelLength * 1000 / UNIT
        if now > 0 { return now }
        guard let a = sim.hollowAhead() else { return 0 }
        return session?.content.wave.sections[a.index].barrelMm ?? 0
    }

    private func drawBarrel(_ session: GameSession, column: String, dt: Double, time: TimeInterval) {
        let sim = session.sim, st = sim.st, pose = session.pose
        let foamBall = Double(content.surf.free.tube.foamBallMm) / 1000
        let gap = pose.s - pose.foam, barrel = max(foamBall + 0.5, Double(sim.barrelLength) / Double(UNIT))
        var f = BarrelFrame()
        f.hQ10 = pose.h * 1024
        f.sweetHQ10 = Double(sim.tubeSweet)
        f.bandHalfHQ10 = Double(sim.tubeBandHalf(st.tubeT))
        f.depth = barrelDepth(session)
        f.foamGapM = gap - foamBall
        f.swing = moment.view
        f.exit = moment.exit
        f.lane = settings.practice || barrelsThisSession == 0
        f.updraft = Double(sim.barrelUpdraftHQ10PerS)
        f.side = settings.side
        // The barrel view shows only drawings made for its camera. A riding drawing still on its smooth way into the
        // barrel (the riding view shows that chain while the camera swings) is drawn as the barrel crouch's start.
        f.column = column.hasPrefix("tubecam_") ? column : "tubecam_enter"
        f.time = time
        f.dt = dt * slow.scale
        barrelView.draw(f)
    }

    /// How deep in the tube the rider is, 0 at the mouth to 1 at the foam ball (the rules' barrel and foam gap).
    private func barrelDepth(_ session: GameSession) -> Double {
        let sim = session.sim, pose = session.pose
        let foamBall = Double(content.surf.free.tube.foamBallMm) / 1000
        let gap = pose.s - pose.foam, barrel = max(foamBall + 0.5, Double(sim.barrelLength) / Double(UNIT))
        return min(1, max(0, (barrel - gap) / (barrel - foamBall)))
    }

    /// The riding view wears what the player equipped (water fit, hair, skin).
    private func dressRider() {
        let o = progress?.profile.economy?.outfit
        rideView.wear(slots: o?.slots ?? [:], hair: o?.hair, hairColour: o?.hairColour, skin: o?.skin)
        // The equipped board's graphic and colours, and the equipped riding style (body expression only, never physics).
        if let p = progress {
            rideView.board(p.profile.equippedBoard(p.profile.rideClass)?.board)
            rideView.ridingStyle(p.storeRules.map { p.profile.activeStyle($0) } ?? "fundamentals")
        }
    }

    /// The judge's moves as they land: the name, and what it added to the wave score.
    private func showJudged() {
        guard let j = judge, j.moves.count > judgedShown else { return }
        for m in j.moves[judgedShown...] where m.valueMilli > 0 || m.id == "kick_out" || m.id == "claim" {
            let name = m.id.replacingOccurrences(of: "_", with: " ").uppercased()
            // The score card lists what scored; a finish (kick out, claim) only pops its name.
            if m.valueMilli > 0 { landed.append(LandedTrick(name: name.lowercased(), pointsMilli: m.valueMilli)) }
            // D027: once the barrel is judged, the banking counter shows what it added, the same number as its popup.
            if m.family(in: j.data) == "tube" { judgedTubeMilli = m.addedMilli; tubePopped = true }
            if m.family(in: j.data) == "bottom_turn" { continue }   // setups count, but the screen stays quiet
            let added = Double(m.addedMilli) / 1000
            if m.id == "kick_out" { play(FeelBeat(kind: .kickOut, power: 0.5)) }
            // Shown to one decimal: a move that adds under 0.05 (a repeat the variety rule cut) says so instead of +0.0.
            popLabel.text = added >= 0.05 ? name + "  +" + String(format: "%.1f", added) : m.valueMilli > 0 ? name + "  REPEAT" : name
            popAge = 0
            // Ordinary moves pop small and quick; a big one is larger, gold and stays a little longer.
            let rank = added < 0.05 ? 0 : feel?.popRank(addedMilli: m.addedMilli) ?? 1
            let fades = feel?.tuning.pops.fadeMs ?? []
            popFade = (rank < fades.count ? fades[rank] : 1200) / 1000
            popLabel.fontSize = [16, 22, 28][rank]
            popLabel.fontColor = rank == 2 ? SKColor(red: 0.99, green: 0.82, blue: 0.40, alpha: 1)
                : added < 0.05 ? SKColor(white: 0.85, alpha: 1) : .white
            popLabel.removeAction(forKey: "pop")
            popLabel.setScale(rank == 2 ? 1.25 : 1.1)
            popLabel.run(.scale(to: 1, duration: rank == 2 ? 0.18 : 0.1), withKey: "pop")
            if rank == 2 { cueSink?.play(.sfx("score_pop", gain: 0.6)) }
        }
        judgedShown = j.moves.count
    }

    /// One feel beat on every channel at once: sound, haptic, camera punch and spray (the riding view's own).
    private func play(_ b: FeelBeat) {
        guard var f = feel else { return }
        let r = f.response(for: b)
        feel = f
        for snd in r.sounds { cueSink?.play(.sfx(snd.id, gain: snd.gain, rate: snd.rate)) }
        if let h = r.haptic { cueSink?.play(.haptic(h.id, intensity: h.intensity)) }
        if rideViewDraws {
            rideView.ride.droneBeat(b)
            if let c = r.camera { rideView.ride.punch(zoom: c.zoom, shake: c.shake, seconds: c.seconds) }
            if let sp = r.spray {
                let kind: RideScene.Burst = sp.kind == .fan ? .fan : sp.kind == .lip ? .lip : .landing
                rideView.ride.sprayBurst(kind, count: sp.count, power: sp.power)
            }
        } else if let c = r.camera {
            kick.hit(zoom: c.zoom, duration: c.seconds)
        }
    }

    private func show(_ e: FreeEvent) {
        // The front end's lessons read the same events (before airLanded changes below).
        switch e.type {
        case "trick_scored" where !airLanded: onRideEvent?(.maneuver(e.name, tier: e.tier))
        case "air_landed": onRideEvent?(.airLanded)
        case "tube_entered": onRideEvent?(.barrel)
        case "pump_on": onRideEvent?(.pumpOn)
        default: break
        }
        if var f = feel {
            let sim = session?.sim
            let beats = f.beats(for: e, speedMmps: sim?.st.v ?? 0, vCapMmps: sim?.F.vCapMmps ?? 1,
                                waveMm: session?.content.wave.heightMm ?? 0, momentum: Double(sim?.st.mom ?? 0) / 65536)
            feel = f
            for b in beats { play(b) }
        } else {
            for c in RideCues.cues(for: e, air: airLanded) { cueSink?.play(c) }
        }
        if let cue = Feedback.cue(for: e, air: airLanded, tuning: content.presentation) {
            if cueSink == nil { haptics?.play(cue) }
            // The older riding view's zoom; the approved view gets its punch from the feel beat above.
            if feel == nil || !rideViewDraws { kick.hit(zoom: cue.zoom, duration: Double(content.presentation.camera.durationMs) / 1000) }
        }
        let text: String?
        switch e.type {
        case "air_landed":
            airLanded = true
            text = nil
        case "trick_scored":
            // The name shows as the trick lands.
            airLanded = false
            if judge == nil {
                let points = e.pointsMilli ?? 0
                landed.append(LandedTrick(name: e.name, pointsMilli: points))
                text = e.name.uppercased() + "  +" + String(format: "%.1f", Double(points) / 1000)
            } else { text = nil }
        case "swipe_missed": text = "CLIMB FIRST"
        case "animation_too_big": text = "WAVE TOO SMALL"
        case "tube_entered":
            // The pull-in (sprint A): one heavy hit, slow motion, the camera swings behind.
            moment.entered()
            tubePopped = false
            slow.start()
            barrelHaptics?.pullIn()
            barrelHaptics?.startTexture()
            text = nil
        case "tube_pot":
            moment.potTick(e.values["potMilli"] ?? 0)
            text = nil
        case "tube_exited":
            moment.exited(points: e.pointsMilli ?? 0)
            slow.release()
            if (e.values["passive"] ?? 0) == 0 { barrelsThisSession += 1 }   // a barrel nobody rode is not a barrel
            text = nil
        case "tube_fall":
            moment.fell(reason: e.text, lost: e.values["lostMilli"] ?? 0)
            slow.release()
            barrelHaptics?.fall()
            barrelsThisSession += 1
            text = nil
        default: text = nil
        }
        if let text = text {
            popLabel.text = text
            popAge = 0
            popFade = 1.2; popLabel.fontSize = 22; popLabel.fontColor = .white; popLabel.setScale(1)
        }
    }
}

// MARK: - GameHost shim (WS02, 2026-12-08). WS01 owns this and replaces the behaviour behind it.

extension GameScene: GameHost {
    func start(_ config: SessionConfig) {
        var s = settings
        s.stance = Settings.Stance(rawValue: config.stance) ?? s.stance
        s.wave = Settings.Direction(rawValue: config.waveDirection) ?? s.wave
        // Takeoff (owner decision): Free Surf's default auto-paddles and the player holds to pop up; Career
        // contests paddle by hand (tap to commit, tap to paddle, hold to pop); Practice starts on the wave.
        // DEBUG `-skipTakeoff YES` starts every wave on its face, for UI tests that never touch the screen.
        let auto: Bool
        switch config.mode {
        case .arcade: auto = true
        default: auto = false
        }
        var lineupMode = config.mode != .practice
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "skipTakeoff") { lineupMode = false }
        #endif
        if auto != autoPaddle { autoPaddle = auto; catchLineup = nil }
        curatedWaveId = config.curatedWave
        // Newport Tour: a Career stop surfs its own condition and face band; Free Surf goes back to the open stream.
        let stopWaves: (condition: String?, band: [Int]?)? =
            (config.waveCondition != nil || config.waveMm != nil) ? (config.waveCondition, config.waveMm) : nil
        if stopWaves?.condition != sessionWaves?.condition || stopWaves?.band != sessionWaves?.band { sessionWaves = stopWaves }
        takeoffSkippable = config.takeoffSkippable
        rideAssistQ10 = config.assistQ10
        founder.mode = "\(config.mode)"
        hudReveal.momentumBar = config.momentumBar
        hudReveal.score = config.scoreHUD
        s.practice = !lineupMode
        settings = s
        settings.save()
        startArcade(config.arcade)
        progress?.setRideClass(config.boardClass)
        view?.isPaused = false
        lastTime = nil
        paidRide = nil
        flow.begin(lineup: lineupMode)
        if lineupMode { openLineup() } else { startRide() }
    }

    /// A ride is on screen and the thumb is steering it (a two-finger hold is then the hand drag, not a report).
    var isRiding: Bool { flow.screen == .riding && !(session?.finished ?? true) }

    /// A picture of the game layer (the ride without the menus over it), for the founder report's ride-end frame.
    func ridePicture() -> Data? {
        guard let v = view, let tex = v.texture(from: self) else { return nil }
        return UIImage(cgImage: tex.cgImage()).pngData()
    }

    func pause() {
        releaseAllTouches()
        view?.isPaused = true
    }

    func resume() {
        lastTime = nil
        view?.isPaused = false
    }

    func end() {
        releaseAllTouches()
        flow.park()
        lineup = nil
        catchLineup = nil       // the next session paddles out to a fresh lineup
        cutscenesThisSession = 0
        arcade = nil
        arcadeHUD.isHidden = true
        view?.isPaused = true
        onLandscape?(false)       // back to the portrait menus
    }

    private func reportRide(_ r: RideResult) {
        let outcome: RideSummary.Outcome
        switch r.outcome {
        case "completed": outcome = .kickedOut
        case "closeout": outcome = .closeout
        case "foam": outcome = .caughtInside
        default: outcome = .wipeout
        }
        let names = r.tricks.map(\.name)
        // In a Career heat the card shows the judges' score.
        let summary = RideSummary(scoreMilli: progress?.lastHeatWave?.finalMilli ?? r.judgedMilli ?? progress?.waveMilli(r.scoreMilli) ?? r.scoreMilli, outcome: outcome, tricks: names,
                                  barrel: names.contains { $0.lowercased().contains("tube") || $0.lowercased().contains("barrel") },
                                  barrelSeconds: 0, wipeoutReason: outcome == .wipeout ? r.outcome : nil,
                                  boardClass: progress?.profile.rideClass ?? "")
        var payout = progress?.lastAward.map {
            RidePayout(xp: $0.xp, coins: $0.coins, levelsGained: $0.levelsGained, newLevel: $0.newLevel,
                       perfectTen: progress?.lastPerfect ?? false)
        }
        // A Free Surf session (WS03): the wave's pay, the streak it left and its multiplier.
        if let p = progress, let w = p.lastWave {
            let S = p.rules.streak
            payout = RidePayout(xp: w.payout.xp, coins: w.payout.coins, levelsGained: w.payout.levelsGained,
                                newLevel: w.payout.newLevel, streak: w.stepAfter + 1,
                                multiplierPermille: S.sessionScorePermille[min(max(w.stepAfter, 0), S.sessionScorePermille.count - 1)], perfectTen: p.lastPerfect)
        }
        onRideFinished?(summary, payout)
    }
}

// MARK: - The arcade run (owner 2026-12-20; game/App/Arcade)

extension GameScene {
    /// A session config with an arcade setup starts a run, or carries the running one on to the next wave (same run id).
    fileprivate func startArcade(_ setup: ArcadeSetup?) {
        guard let setup = setup else { arcade = nil; return }
        if arcade?.setup.runId == setup.runId { return }
        arcade = ArcadeRide(setup: setup, config: arcadeConfig, hz: session?.sim.hz ?? 60)
        arcadeEvents = []
        arcadeTickSecond = -1
        arcadeWipesShown = 0
        arcadeOverSent = false
        arcadePunch = ArcadePunch()
        arcadeHUD.reset()
    }

    /// Where the rider is drawn, in scene points (pop-ups rise from just above the head).
    private var riderPoint: CGPoint {
        let f = renderer.riderFrame
        guard !renderer.isHidden, !renderer.riderSprite.isHidden, f.width > 0 else { return CGPoint(x: size.width / 2, y: size.height * 0.45) }
        return renderer.convert(CGPoint(x: f.midX, y: f.maxY), to: self)
    }

    /// The run's events this frame as the arcade feel: pop-ups, the flash, shake and zoom, and sounds. Presentation
    /// only; the run itself was fed in the rules ticks.
    fileprivate func presentArcade(_ dt: Double) {
        arcadePunch.advance(dt)
        guard let a = arcade else { arcadeEvents = []; return }
        let events = arcadeEvents
        arcadeEvents = []
        let at = riderPoint
        arcadeHUD.riderX = at.x
        for e in events {
            switch e {
            case .points(let pts, let m, let trick, _):
                let name = trick == ArcadeConfig.barrelTrick ? "BARREL" : trick.uppercased()
                let big = pts >= 150
                var text = name + " +" + ArcadeHUD.grouped(pts)
                if m > 1 { text += " x\(m)" }
                var color = UI.foam
                if m == 2 { color = UI.mint } else if m >= 3 { color = UI.gold }
                arcadeHUD.pop(text, at: at, color: color, scale: big ? 3 : 2.5)
                arcadePunch.hit(points: pts, big: big)
                // The combo sound climbs with the multiplier.
                cueSink?.play(.sfx("score_pop", gain: 0.55, rate: 1 + 0.12 * Double(m - 1)))
            case .multiplierUp(let m):
                arcadeHUD.shout("x\(m)!", color: UI.gold, scale: 8, hold: 0.35)
                arcadeHUD.flashWhite()
                arcadeHUD.kickBadge()
                arcadePunch.pulse(0.08)
                cueSink?.play(.sfx("streak_up", gain: 0.8, rate: 1 + 0.08 * Double(m - 2)))
                cueSink?.play(.haptic("streak_up"))
            case .comboDropped(let why, let moves):
                // Only a combo that had a multiplier is news; a wipeout already says so on screen.
                guard a.run.config.multiplier(forComboMoves: moves) > 1 else { break }
                arcadeHUD.shout("COMBO LOST", color: UI.coral, scale: 4, hold: 0.4)
                cueSink?.play(.sfx("streak_break", gain: 0.7))
                if why == .wipeout { cueSink?.play(.haptic("streak_break")) }
            case .goalDone(let id):
                let text = a.run.goals.first { $0.id == id }?.text ?? ""
                arcadeHUD.shout("GOAL!", sub: "★ " + text, color: UI.mint, scale: 6, hold: 0.9)
                cueSink?.play(.sfx("medal", gain: 0.9))
                cueSink?.play(.haptic("medal"))
            case .runOver:
                arcadeHUD.shout("TIME!", color: UI.gold, scale: 8, hold: 0.8)
                cueSink?.play(.sfx("kick_out", gain: 1))
            }
        }
        // A wipeout's cost shows by the rider.
        if a.run.wipeouts > arcadeWipesShown, a.run.config.wipeoutCostMs > 0 {
            arcadeHUD.pop("-\(a.run.config.wipeoutCostMs / 1000) SEC", at: at, color: UI.coral, scale: 3)
        }
        arcadeWipesShown = a.run.wipeouts
        // The last seconds tick.
        let left = a.hud.timeLeftMs
        let second = (left + 999) / 1000
        if !a.over, second <= 5, second >= 1, second != arcadeTickSecond { cueSink?.play(.sfx("xp_tick", gain: 0.7, rate: 1 + 0.05 * Double(5 - second))) }
        arcadeTickSecond = second
        if a.over && !arcadeOverSent {
            arcadeOverSent = true
            input.releaseAll()
            onArcadeOver?(a.run)
        }
    }

    #if DEBUG
    /// The run for the UI tests' state string.
    fileprivate var arcadeState: String {
        guard let a = arcade else { return "arcade=off" }
        let h = a.hud
        return "arcade=on;arun=\(a.setup.runId);ascore=\(h.score);amult=\(h.multiplier);aleft=\(h.timeLeftMs);amoves=\(a.run.movesLanded);agoals=\(a.run.completedGoals.count);aover=\(h.over ? 1 : 0);aboard=\(rideView.boardClass)"
    }
    #endif
}
