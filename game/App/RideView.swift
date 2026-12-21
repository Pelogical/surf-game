import SpriteKit
import SurfCore
import SurfRide
import SurfMeta

/// The approved look (pixel look v5: wave, rider rig built from the board's motion, barrel camera) drawn from the
/// rules each frame. SurfRide paints a 130 x 282 art-pixel buffer on the CPU; this shows it on the screen's pixel
/// grid with nearest filtering. It replaces the older riding view and barrel view while `enabled`.
final class RideView: SKNode {
    /// The approved look is the riding view. Launching with `-oldRidingView` (Xcode scheme argument) brings back the
    /// older WaveRenderer / BarrelRenderer pair, until the owner has played the new one on his phone.
    static var enabled = !ProcessInfo.processInfo.arguments.contains("-oldRidingView")

    let ride = RideScene()
    private var adapter = RideAdapter()
    private let sprite = SKSpriteNode(color: .black, size: CGSize(width: World.W, height: World.H))
    private var fallT = 0.0
    private var lastTick = -1
    private var lastSize = CGSize.zero

    /// The assisted top turn's slowdown (game seconds per real second); 1 when none (GameScene folds it into the
    /// session's time scale).
    var maneuverTimeScale: Double { adapter.maneuver.timeScale }
    /// The equipped board's class (data/board_classes.json id): sets how the board carries its rail (BoardFeel).
    var boardClass = "shortboard"

    /// Barrel anticipation (Jack 2026-12-12, free movement): the phase tracker, stepped once per rules tick from the
    /// session's observer, and the subtle time dilation it drives (folded into the session's time scale like the
    /// maneuver slowdown; the rules still run the same ticks on the same inputs).
    static let flowTuning: BarrelFlowTuning = Bundle.main.url(forResource: "barrel_flow", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? BarrelFlowTuning.load($0) } ?? BarrelFlowTuning()
    private(set) var barrelFlow: BarrelFlow? = nil
    private var flowSim: ObjectIdentifier? = nil
    private var dilation = BarrelDilation()
    var barrelTimeScale: Double { barrelFlow == nil ? 1 : dilation.scale }

    /// One rules tick has run (GameScene's advance observer). Starts a new tracker (and the wave's forming shape) for a
    /// new ride.
    func observeTick(_ sim: FreeSim, _ events: [FreeEvent]) {
        guard PlaytestSwitches.freeMovement else { barrelFlow = nil; flowSim = nil; ride.world.formingAt = nil; return }
        if flowSim != ObjectIdentifier(sim) || barrelFlow == nil {
            flowSim = ObjectIdentifier(sim)
            barrelFlow = BarrelFlow(tuning: Self.flowTuning)
            ride.world.formingAt = RideAdapter.formingAt(sim.barrelZones)
            dilation = BarrelDilation()
        }
        barrelFlow?.step(sim, events)
    }

    /// The side view (GameScene.sideView) draws the ride itself, so `draw` is not called: the barrel's time dilation
    /// steps here instead, once a frame, exactly as in `draw`. Presentation only: it sets how many rules ticks run per
    /// real second, never what a tick does.
    func stepBarrelTime(session: GameSession, dt: Double) {
        let sim = session.sim
        let fell = session.finished && ["fall_lip", "fall_tube", "foam", "closeout"].contains(sim.outcome)
        _ = dilation.step(fell || session.finished ? .normal : barrelFlow?.phase ?? .normal, realDt: dt, tuning: Self.flowTuning.dilation)
    }

    override init() {
        super.init()
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(sprite)
        // The assisted top turn's camera move and slowdown (data/maneuver_camera.json); the A/B switch turns both off.
        if let t = Bundle.main.url(forResource: "maneuver_camera", withExtension: "json").flatMap({ try? Data(contentsOf: $0) })
            .flatMap({ try? ManeuverCamTuning.load($0) }) {
            adapter.maneuver.tuning = t; ride.maneuverTuning = t
        }
        // Frontside / backside barrel stances (art/production/anim/barrel_poses.json, bundled as the anim folder). Without the file the v5 tube
        // pose is used.
        if let url = Bundle.main.url(forResource: "barrel_poses", withExtension: "json", subdirectory: "anim")
            ?? Bundle.main.url(forResource: "barrel_poses", withExtension: "json"), let data = try? Data(contentsOf: url) {
            try? ride.loadBarrelPoses(data)
        }
        // The maneuver camera (SurfRide/DroneCamera.swift, data/drone_camera.json). On unless the file turns it off or
        // the "droneCamera" default is false (launch with `-droneCamera NO` to compare against the plain chase camera).
        if let url = Bundle.main.url(forResource: "drone_camera", withExtension: "json"), let d = try? Data(contentsOf: url),
           let t = try? DroneTuning.load(d) { ride.droneCam = DroneCamera(tuning: t) }
        ride.droneOn = RideView.droneDefault && ride.droneCam.tuning.enabled
    }

    /// Whether the maneuver camera is on: the "droneCamera" default (launch argument or the Graphics Lab), on if unset.
    static var droneDefault: Bool { UserDefaults.standard.object(forKey: "droneCamera") as? Bool ?? true }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Scale the art grid to cover the screen (portrait phones are close to 130 x 282), centred.
    func layout(size: CGSize) {
        guard size != lastSize else { return }
        lastSize = size
        let k = max(size.width / CGFloat(World.W), size.height / CGFloat(World.H))
        sprite.size = CGSize(width: CGFloat(World.W) * k, height: CGFloat(World.H) * k)
        sprite.position = CGPoint(x: size.width / 2, y: size.height / 2)
    }

    /// Wave design (data/wave_design.json): section looks and the condition's palette for composed waves. WaveGen waves
    /// (no design fields) keep the approved wave exactly.
    static let waveDesign: WaveDesignConfig? = Bundle.main.url(forResource: "wave_design", withExtension: "json").flatMap { try? WaveDesignConfig.load($0) }
    private var shapedWave: [Int] = []
    /// Gives the world the wave's section looks (once per wave record).
    func shape(for wave: Wave) {
        let key = [wave.lengthMm, wave.heightMm, wave.seed ?? 0, wave.sections.count]
        guard key != shapedWave else { return }
        shapedWave = key
        // Free movement's open face (a flatter wall, a crumbling lip; hollow sections still pitch). Off = build 7's look.
        let open = PlaytestSwitches.freeMovement ? Self.waveDesign?.openFace.map { WaveLookK($0.look) } : nil
        if ride.world.openFace != open { ride.world.openFace = open }
        ride.world.scenery = wave.breakId == "lower_trestles" ? .trestles : .newport
        ride.barrelCamOnRulesOnly = PlaytestSwitches.freeMovement
        ride.chaseScale = PlaytestSwitches.freeMovement ? 0.72 : 1
        guard let D = Self.waveDesign, wave.design != nil else { ride.world.shape = nil; ride.world.readableCrest = false; ride.world.palette = .day; return }
        ride.world.shape = WaveShape(wave: wave, design: D)
        ride.world.readableCrest = true   // composed waves only (behind the wave-design flag) until the owner approves the look
        ride.world.palette = wave.design.flatMap { D.conditions[$0.condition]?.palette } == "gold" ? .gold : .day
    }

    /// A new ride: the rider's smoothing, spray and camera start over.
    func restart() { ride.resetRider(); adapter.reset(); fallT = 0; lastTick = -1 }

    /// The catch camera keys (data/wave_catching.json), for the takeoff.
    private lazy var cams: WaveCatchConfig.Cameras? = Bundle.main.url(forResource: "wave_catching", withExtension: "json")
        .flatMap { try? WaveCatchConfig.load($0) }?.camera
    /// The last frame drawn was the takeoff: the next ride continues its shot.
    private var fromTakeoff = false
    private var takeoff = TakeoffInput()
    private var lastPower = 0.0

    /// The lineup in the approved look: seated, turning, paddling and the pop-up, drawn on the wave the ride uses.
    /// Returns false when it cannot (no camera data), so the old lineup view is drawn instead.
    func drawLineup(_ l: Lineup, goofy: Bool, right: Bool, waveHeightMm: Int, dt: Double, size: CGSize) -> Bool {
        guard let cams = cams else { return false }
        layout(size: size)
        if !fromTakeoff { ride.resetRider(); ride.rs.X = 40; lastPower = 0; takeoff = TakeoffInput() }
        fromTakeoff = true
        ride.stance = goofy ? .goofy : .regular
        ride.waveDir = right ? .right : .left
        ride.world.setSize(Double(waveHeightMm) / 304.8)
        ride.world.hollowAt = nil
        ride.world.Xb = ride.rs.X - 0.6 * ride.world.LP
        let k = l.target ?? l.next
        let phase: TakeoffPhase
        switch l.phase {
        case .seated, .paddleOut: phase = .seated
        case .turning: phase = .turning
        case .paddling: phase = .paddling
        case .popping: phase = .popping
        }
        if phase != takeoff.phase { takeoff.phase = phase; takeoff.phaseT = 0 }
        takeoff.phaseT = l.inPhase
        takeoff.arriveIn = l.arrival(k) - l.clock
        if l.power > lastPower + 0.5 { takeoff.strokes += 1; takeoff.sinceStroke = 0 } else { takeoff.sinceStroke = takeoff.sinceStroke.map { $0 + dt } }
        lastPower = l.power
        takeoff.speed = l.needed > 0 ? min(1, l.power / Double(l.needed)) : 0
        ride.takeoffFrame(dt: dt, takeoff, cams: cams)
        show()
        return true
    }

    /// The lineup on the catch rules (SurfCore CatchLineup): the wave being read or paddled for is drawn from its own
    /// record (size, and a hollower lip for a hollow wave). Returns false without the camera data.
    func drawCatch(_ l: CatchLineup, strokes: Int, sinceStroke: Double?, goofy: Bool, right: Bool, dt: Double, size: CGSize) -> Bool {
        guard let cams = cams else { return false }
        layout(size: size)
        if !fromTakeoff { ride.resetRider(); ride.rs.X = 40; lastPower = 0; takeoff = TakeoffInput() }
        fromTakeoff = true
        ride.stance = goofy ? .goofy : .regular
        ride.waveDir = right ? .right : .left
        let w = l.target ?? l.candidate ?? l.stream.waves.last
        ride.world.setSize(w?.wave.ft ?? 4)
        // A hollow wave throws its lip from the takeoff (the same record the ride uses).
        if let h = w?.wave.hollow, h > 1.05 { let k = min(1, (h - 1.05) / 0.35); ride.world.hollowAt = { _ in k } } else { ride.world.hollowAt = nil }
        ride.world.Xb = ride.rs.X - 0.6 * ride.world.LP
        let phase: TakeoffPhase
        switch l.phase {
        case .watching, .passing, .wiped, .away: phase = .seated
        case .attempt: phase = l.sinceCommitMs < l.cfg.paddle.turnToShoreMs ? .turning : .paddling
        case .standing: phase = .popping
        }
        if phase != takeoff.phase { takeoff.phase = phase; takeoff.phaseT = 0 } else { takeoff.phaseT += dt }
        takeoff.arriveIn = Double((w?.arriveMs ?? l.ms + 4000) - l.ms) / 1000
        takeoff.strokes = strokes
        takeoff.sinceStroke = sinceStroke
        takeoff.speed = min(1, l.live?.v ?? 0)
        ride.takeoffFrame(dt: dt, takeoff, cams: cams)
        show()
        return true
    }

    /// The takeoff cutscene's timing and shot (data/wave_catching.json `cutscene`, `camera`); nil without them.
    static let cutsceneData: (WaveCatchConfig.Cutscene, WaveCatchConfig.Cameras)? = {
        guard let cfg = Bundle.main.url(forResource: "wave_catching", withExtension: "json").flatMap({ try? WaveCatchConfig.load($0) }),
              let c = cfg.cutscene else { return nil }
        return (c, cfg.camera)
    }()
    private var cutscene: TakeoffCutscene?

    /// Owner 2026-12-09: every wave starts with a takeoff cutscene on the ride's own wave. Set up from the session the
    /// rules will run (its wave record, where it starts the board and its heading) and the caught wave's catch record.
    func beginCutscene(session: GameSession, hollow: Double?) -> TakeoffCutscene? {
        guard let data = Self.cutsceneData else { return nil }
        let (cfg, cams) = data
        let wave = session.content.wave, st = session.sim.st
        var c = TakeoffCutscene(cfg: cfg, cams: cams, rideGapMm: wave.startSurferMm - wave.startFoamMm)
        c.rideS = min(1, max(0, 1 - Double(st.hF) / 65536))
        c.ridePhi = Double(normAng(st.ang)) * 360 / 1024
        ride.resetRider()
        ride.world.setSize(Double(wave.heightMm) / 304.8)
        shape(for: wave)
        // A hollow wave throws its lip from the takeoff. A composed ride decides it from its own first section (the
        // ride the rules play), the catch record's hollow only scaling how hard it throws; older records use the catch.
        var k: Double? = nil
        if let h = hollow, h > 1.05 { k = min(1, (h - 1.05) / 0.35) }
        if wave.design != nil, let first = wave.firstSection {
            let throwsLip = first.barrel || first.design == "hollow"
            k = throwsLip ? max(0.6, k ?? 0) : nil
        }
        if let k = k { ride.world.hollowAt = { _ in k } } else { ride.world.hollowAt = nil }
        ride.rs.X = 40
        cutscene = c
        return c
    }

    /// One cutscene frame, `t` seconds in. The ride that follows continues its camera.
    func drawCutscene(at t: Double, goofy: Bool, right: Bool, dt: Double, size: CGSize) {
        guard let c = cutscene else { return }
        layout(size: size)
        fromTakeoff = true
        ride.stance = goofy ? .goofy : .regular
        ride.waveDir = right ? .right : .left
        ride.cutsceneFrame(dt: dt, at: t, c)
        show()
    }

    /// Each wearable's look fields (data/collection.json), for the code rig.
    static let wearableLooks: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "collection", withExtension: "json"), let data = try? Data(contentsOf: url),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let items = d["cosmetics"] as? [[String: Any]] else { return [:] }
        var out: [String: [String: String]] = [:]
        for it in items { if let id = it["id"] as? String, let look = it["look"] as? [String: Any] { out[id] = look.compactMapValues { $0 as? String } } }
        return out
    }()

    /// Dresses the rider in the equipped water fit (slot -> item id) and the free appearance.
    func wear(slots: [String: String], hair: String?, hairColour: String?, skin: String?) {
        let looks = ["water_bottom", "water_top", "water_full", "head"].compactMap { slots[$0] }.compactMap { Self.wearableLooks[$0] }
        ride.look = RigLook.wearing(looks, hair: hair, hairCol: hairColour, skin: skin)
    }

    /// The board's look on the wave: its graphic and its colour scheme's accents (data/collection.json design; the six
    /// schemes of art/boards/index.json mapped to the rig's colour ramps). Solid boards stay plain. Nil: the default.
    func board(_ d: BoardDesign?) {
        guard let d = d else { return }
        var l = ride.look
        let (accent, second) = Self.schemeRamps[((d.scheme % Self.schemeRamps.count) + Self.schemeRamps.count) % Self.schemeRamps.count]
        l.gfx = Self.rigGraphic[d.graphic] ?? "stripe"
        l.gfxCol = accent
        l.gfx2Col = second
        ride.look = l
    }

    /// Menu board graphic -> the rig's three deck graphics ("none" draws a plain deck).
    static let rigGraphic: [String: String] = [
        "solid": "none", "stripes": "stripe", "rails": "stripe", "panel": "stripe", "nose_dip": "dip", "tail_dip": "dip",
        "slash": "slash", "split": "slash", "checker": "dip", "sunburst": "slash",
    ]
    /// Schemes classic, clear, coral, ink, mint, sunset: (graphic colour, second colour) as rig ramp keys.
    static let schemeRamps: [(String, String)] = [("sky", "navy"), ("sky", "white"), ("coral", "sand"), ("navy", "gold"),
                                                  ("teal", "olive"), ("orange", "magenta")]

    /// The equipped riding style (SurfRide Styles; owner 2026-12-08: body expression only).
    func ridingStyle(_ id: String) {
        let s = RidingStyle.named(id)
        if ride.style != s { ride.style = s }
    }

    private func show() {
        if let gpu = GPURideHost.active { gpu.draw(ride); sprite.isHidden = true; return }
        sprite.isHidden = false
        let tex = SKTexture(data: Data(ride.world.buf), size: CGSize(width: World.W, height: World.H), flipped: true)
        tex.filteringMode = .nearest
        sprite.texture = tex
    }

    /// Where the rules throw a barrel, mm ahead of the white water: the covered stretch now, or the next barrel section.
    private func barrelSpan(_ sim: FreeSim) -> (Int, Int)? {
        let now = sim.barrelLength
        if PlaytestSwitches.freeMovement {
            // The barrel grows out of the white water and catches the rider up; nothing throws ahead of them.
            adapter.barrelFromFoam = true
            return now > 0 ? (0, unitsToMm(now) + 1500) : nil
        }
        adapter.barrelFromFoam = false
        if now > 0 { return (0, unitsToMm(now) + 3000) }
        guard let a = sim.hollowAhead() else { return nil }
        let start = unitsToMm(a.distance)
        return (start, start + 30000)
    }

    func draw(session: GameSession, dt: Double, goofy: Bool, right: Bool, size: CGSize) {
        layout(size: size)
        let sim = session.sim, st = sim.st
        if fromTakeoff {
            // the ride continues the takeoff's shot: same camera, moved to where the rules start the board
            let oldX = ride.rs.X
            ride.continueRider(); adapter.reset(); fallT = 0
            ride.shiftX(Double(st.s) / (Double(UNIT) * RideAdapter.M_PER_WU) - oldX)
            fromTakeoff = false
        } else if st.tick < lastTick { restart() }
        lastTick = st.tick
        adapter.maneuver.enabled = PlaytestSwitches.maneuverCam
        ride.pocketFraming = PlaytestSwitches.pocketFraming
        ride.boardMechanics = PlaytestSwitches.boardMechanics
        ride.mechDebug = PlaytestSwitches.mechOverlay
        ride.boardFeel = BoardFeel.named(boardClass)
        RideScene.barrelShot = PlaytestSwitches.mouthBarrelCam ? .hybrid : .inside
        shape(for: session.content.wave)
        ride.stance = goofy ? .goofy : .regular
        ride.waveDir = right ? .right : .left
        let fell = session.finished && ["fall_lip", "fall_tube", "foam", "closeout"].contains(sim.outcome)
        fallT = fell ? fallT + dt : 0
        adapter.apply(st, waveHeightMm: session.content.wave.heightMm, inBarrel: st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                      fell: fell, fallT: fallT, barrelSpanMm: barrelSpan(sim), tube: sim.tubeView,
                      flow: PlaytestSwitches.freeMovement ? barrelFlow : nil, to: ride, dt: dt)
        _ = dilation.step(fell || session.finished ? .normal : barrelFlow?.phase ?? .normal, realDt: dt, tuning: Self.flowTuning.dilation)
        ride.rs.pullingIn = sim.barrelPullingIn
        if ride.ts.lipContact && fell && fallT == dt { ride.wipeoutBurst() }
        // The experimental Metal view (Graphics Lab) draws the same frame itself; the CPU then only updates the scene.
        ride.frame(dt: dt, body: adapter.body, draw: GPURideHost.active == nil)
        show()
    }
}
