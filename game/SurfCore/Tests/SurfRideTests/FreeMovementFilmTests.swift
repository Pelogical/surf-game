// Free movement films (Jack 2026-12-11, core gameplay redesign + Lower Trestles): native rides (FreeSim -> RideAdapter ->
// RideScene, the app's renderer) driven through ThumbGesture like a phone, on composed waves with the open-face look.
// PLAYTEST_FILM=/dir PLAYTEST_FILM_ONLY=a,b swift test --filter FreeMovementFilmTests writes <dir>/<scenario>/00000.png...
// + state.jsonl for tools/playtest-film/compose.py. Scenario names say config (build7 = free movement off and the old
// look) and wave.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class FreeMovementFilmTests: XCTestCase {
    typealias Player = PlaytestFilmTests.Player
    static let repo = SnapshotTests.repo

    struct Scenario {
        let name: String
        /// "proto:A" (wave_design openFace prototypes), "design:<personality>:<ft>:<seed>", "newport-<ft>" (WaveGen).
        let wave: String
        var goofy = false, right = false
        var options = FreeOptions()
        var seconds = 20.0
        /// The open-face look (free movement's renderer); false = the approved look of build 7.
        var open = true
        let script: (Player) -> Void
    }

    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
    lazy var feelTuning = try! FeelTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/feel.json")))
    lazy var flowTuning = try! BarrelFlowTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/barrel_flow.json")))
    lazy var camTuning = try! ManeuverCamTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/maneuver_camera.json")))

    func wave(_ name: String) throws -> Wave {
        let p = name.split(separator: ":").map(String.init)
        if p[0] == "proto" { return design.prototype(p[1], seed: p.count > 2 ? Int(p[2]) : nil)! }
        if p[0] == "trestles" { return design.trestles(seed: Int(p[2])!, right: p[1] == "right", heightMm: p.count > 3 ? Int(p[3])! * 3048 / 10 / 100 * 100 : nil)! }
        if p[0] == "design" {
            return WaveDesign.compose(design, seed: Int(p[3])!, heightMm: Int(p[2])! * 3048 / 10, tier: "set", condition: "clean_overhead",
                                      personality: p[1], closing: "close_soft")
        }
        if name.hasPrefix("newport-") {
            let ft = Int(name.dropFirst(8))!
            let b = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
            return WaveGen.generate(breakId: "newport", gen: b.generator, sectionTypes: content.sectionTypes, seed: 4242, heightMm: ft * 3048 / 10 / 100 * 100)
        }
        return try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/\(name).json"))
    }

    struct CamCheck { var violations = 0, corrected = 0, maxStep = 0.0, maxStepF = 0, minClear = 9.0, entered = 0, missed = "" }
    @discardableResult
    func film(_ sc0: Scenario, into root: URL?) throws -> CamCheck {
        var check = CamCheck(), lastCam: V3? = nil
        let w = try wave(sc0.wave)
        let sim = try FreeSim(content: content, wave: w, options: sc0.options)
        let pl = Player(sim, right: sc0.right)
        sc0.script(pl)
        let sc = RideScene()
        try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")))
        sc.stance = sc0.goofy ? .goofy : .regular
        sc.waveDir = sc0.right ? .right : .left
        sc.maneuverTuning = camTuning
        sc.pocketFraming = true
        if w.design != nil { sc.world.shape = WaveShape(wave: w, design: design); sc.world.readableCrest = true }
        if sc0.open, let o = design.openFace { sc.world.openFace = WaveLookK(o.look) }
        if w.breakId == "lower_trestles" { sc.world.scenery = .trestles }
        sc.barrelCamOnRulesOnly = sc0.open
        if sc0.open { sc.world.formingAt = RideAdapter.formingAt(sim.barrelZones) }
        var flow = BarrelFlow(tuning: flowTuning)
        sc.chaseScale = sc0.open ? 0.72 : 1
        // Board mechanics A/B and the development overlay (Jack 2026-12-12): MECH=off films build 8's board; MECH_DEBUG=1
        // draws slope, board axes, rail engagement, feet, centre of mass and spray origins.
        let env = ProcessInfo.processInfo.environment
        sc.boardMechanics = env["MECH"] != "off"
        sc.mechDebug = env["MECH_DEBUG"] == "1"
        if let b = env["MECH_BOARD"] { sc.boardFeel = BoardFeel.named(b) }
        var ad = RideAdapter()
        ad.maneuver.tuning = camTuning
        ad.maneuver.enabled = true
        var feel = FeelDirector(tuning: feelTuning)
        feel.airIds = Set(content.free.air.names)
        let dir = (root ?? URL(fileURLWithPath: "/tmp")).appendingPathComponent(sc0.name)
        if root != nil {
            try? FileManager.default.removeItem(at: dir)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var dilation = BarrelDilation()
        var lines: [String] = []
        let fps = 30.0, tickDt = 1.0 / 60
        var acc = 0.0, fallT = 0.0
        for f in 0..<Int(sc0.seconds * fps) {
            // the app's time scale: the maneuver slowdown and (free movement) the barrel's subtle dilation
            let barrelScale = sc0.open ? dilation.step(sim.st.mode == .done ? .normal : flow.phase, realDt: 1 / fps, tuning: flowTuning.dilation) : 1
            let scale = min(ad.maneuver.timeScale, barrelScale)
            acc += (1 / fps) * scale
            var ev: [FreeEvent] = []
            while acc >= tickDt {
                acc -= tickDt
                if sim.st.mode != .done { let n = pl.events.count; pl.tick(); let e = Array(pl.events[n...]); ev += e; flow.step(sim, e) } else { fallT += tickDt }
            }
            for e in ev {
                for b in feel.beats(for: e, speedMmps: sim.st.v, vCapMmps: sim.F.vCapMmps, waveMm: w.heightMm, momentum: Double(sim.st.mom) / 65536) {
                    let r = feel.response(for: b)
                    if let c = r.camera { sc.punch(zoom: c.zoom, shake: c.shake, seconds: c.seconds) }
                    if let s = r.spray { sc.sprayBurst(s.kind == .fan ? .fan : s.kind == .lip ? .lip : .landing, count: s.count, power: s.power) }
                }
            }
            let st = sim.st
            let fell = st.mode == .done && sim.outcome != "completed"
            ad.barrelFromFoam = sc0.open
            let span: (Int, Int)? = sc0.open ? (sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 1500) : nil)
                : sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) }
            ad.apply(st, waveHeightMm: w.heightMm, inBarrel: st.inTube != 0, barrelAhead: sim.hollowAhead() != nil, fell: fell, fallT: fallT,
                     barrelSpanMm: span, tube: sim.tubeView, flow: sc0.open ? flow : nil, to: sc, dt: 1 / fps)
            sc.rs.pullingIn = sim.barrelPullingIn
            sc.frame(dt: 1 / fps, body: ad.body)
            // camera clearance and smoothness (the hard requirement: never in the water; no teleport)
            if sc.camDebug.violation { check.violations += 1 }
            if sc.camDebug.corrected { check.corrected += 1 }
            check.minClear = min(check.minClear, sc.camDebug.clearance)
            if let l = lastCam { let d = len(sc.camDebug.actual - l); if d > check.maxStep { check.maxStep = d; check.maxStepF = f } }
            lastCam = sc.camDebug.actual
            if ev.contains(where: { $0.type == "tube_entered" }) { check.entered += 1 }
            if !flow.missReason.isEmpty { check.missed = flow.missReason }
            guard root != nil else { if st.mode == .done && fallT > 1.6 { break }; continue }
            let buf = sc.world.buf, W = World.W, H = World.H
            var rgba = [UInt8](repeating: 255, count: W * H * 4)
            for i in 0..<(W * H) { rgba[i * 4] = buf[i * 4]; rgba[i * 4 + 1] = buf[i * 4 + 1]; rgba[i * 4 + 2] = buf[i * 4 + 2] }
            try PNG.encode(rgba: rgba, w: W, h: H).write(to: dir.appendingPathComponent(String(format: "%05d.png", f)))
            let names = ev.filter { ["trick_started", "turn_setup", "trick_scored", "fell", "tube_entered", "tube_exited", "wave_finished", "air_started", "pump_on"].contains($0.type) }
                .map { "\($0.type):\($0.name)" }
            let inp = pl.lastInput
            let phase = st.setupT > 0 ? "setup" : st.mode == .move ? (st.trT <= st.trSwing ? "swing" : "recover") : st.mode == .air ? "air" : st.mode == .done ? "done" : st.inTube != 0 ? "tube" : "ride"
            let json: [String: Any] = [
                "f": f, "tick": st.tick, "touch": pl.down ? 1 : 0, "tx": pl.screen.x, "ty": pl.screen.y, "steer": inp.steer ?? 0, "brake": inp.brake,
                "hQ": idiv(st.hF, 64), "gap": unitsToMm(st.s - st.foam), "v": st.v, "mom": idiv(st.mom, 64), "phase": phase, "power": st.trPower, "slow": scale,
                "camW": ad.maneuver.weight, "rx": sc.riderPx.x, "ry": sc.riderPx.y, "rS": sc.riderScale, "s": sc.rs.s, "phi": sc.rs.phi, "om": sc.rs.omega, "rv": sc.rs.v, "comp": sc.rs.comp, "spz": sc.lastPose.sp.z, "Pz": sc.lastPose.P.z, "camY": sc.world.cam.y, "camP": sc.world.cam.pitch, "bank": sc.mech.bank, "engage": sc.mech.engage, "lean": sc.mech.lean, "steep": sc.mech.steep, "fpitch": sc.mech.facePitch, "loadG": sc.mech.loadG,
                "outcome": sim.outcome, "flow": flow.phase.name, "throwEta": flow.throwEtaTicks ?? -1, "entryEta": flow.entryEtaTicks ?? -1, "miss": flow.missReason, "cover": unitsToMm(sim.barrelLength), "camClear": sc.camDebug.clearance, "camFix": sc.camDebug.corrected ? 1 : 0, "camViol": sc.camDebug.violation ? 1 : 0, "camAp": sc.camDebug.approach, "camTube": sc.rs.tube,
                "cam": [sc.camDebug.actual.x, sc.camDebug.actual.y, sc.camDebug.actual.z], "camT": [sc.camDebug.target.x, sc.camDebug.target.y, sc.camDebug.target.z], "rider": [sc.rs.p.x, sc.rs.p.y, sc.rs.p.z], "ev": names, "brakeW": st.brakeW,
                "section": w.sections[min(st.fSec, w.sections.count - 1)].design ?? w.sections[min(st.fSec, w.sections.count - 1)].type,
            ]
            lines.append(String(data: try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]), encoding: .utf8)!)
            if st.mode == .done && fallT > 1.6 { break }
        }
        if root != nil { try lines.joined(separator: "\n").write(to: dir.appendingPathComponent("state.jsonl"), atomically: true, encoding: .utf8) }
        let summary = pl.events.filter { ["trick_started", "fell", "wave_finished", "tube_entered", "tube_exited"].contains($0.type) }
            .map { "\($0.type)@\($0.tick):\($0.name)\($0.text.isEmpty ? "" : "/" + $0.text)" }
        print("FILM|\(sc0.name)|wave=\(w.heightMm)mm \(w.design?.personality ?? "-")|outcome=\(sim.outcome)|ticks=\(sim.st.tick)|\(summary.joined(separator: " "))")
        print("CAM|\(sc0.name)|violations \(check.violations)|corrected \(check.corrected)|min clearance \(String(format: "%.2f", check.minClear))|max step \(String(format: "%.2f", check.maxStep))@\(check.maxStepF)|entered \(check.entered)|missed \(check.missed)")
        return check
    }

    // MARK: scripts (ride space: dx < 0 heads up the face)

    static let cx = 195.0, cy = 600.0
    static func neutral(_ p: Player) { p.then { $0.to(cx, cy, 1); $0.hold(60 * 60) } }
    static func backForth(_ p: Player) {
        p.then { pl in pl.to(cx, cy, 1); pl.hold(40)
            for _ in 0..<40 { pl.to(cx - 75, cy, 12); pl.hold(12); pl.to(cx + 75, cy, 12); pl.hold(12) } }
    }
    static func sLine(_ p: Player) {
        p.then { pl in pl.to(cx, cy, 1); pl.hold(40)
            for _ in 0..<20 { pl.to(cx - 55, cy, 30); pl.hold(26); pl.to(cx + 55, cy, 30); pl.hold(26) } }
    }
    static func traverse(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        for _ in 0..<12 {
            p.then { $0.to(cx + 90, cy, 12) }
            p.waitUntil { idiv($0.st.hF, 64) < 180 || $0.st.mode == .done }
            p.then { $0.to(cx - 90, cy, 12) }
            p.waitUntil { idiv($0.st.hF, 64) > 800 || $0.st.mode == .done }
        }
    }
    /// Bottom turn into a top turn (flick toward the shoulder at `at`).
    static func topTurn(_ p: Player, at: Int = 700, push: Double = 80, flick: Double = 160) {
        p.waitUntil { $0.st.mode == .ride }
        p.then { $0.to(cx + 60, cy, 10) }
        p.waitUntil { idiv($0.st.hF, 64) < 220 || $0.st.tick > 60 * 40 }
        p.then { $0.to(cx - push, cy, 12) }
        p.waitUntil { idiv($0.st.hF, 64) >= at && normAng($0.st.ang) > 30 }
        p.then { $0.to(cx - push + flick, cy, 4) }
        p.waitUntil { $0.st.mode == .ride && $0.st.setupT == 0 }
        p.then { $0.hold(6); $0.liftNow(); $0.hold(4); $0.to(cx, cy, 1); $0.to(cx + 12, cy, 8) }
    }
    static func pump(_ p: Player, strokes: Int) {
        p.then { pl in for _ in 0..<strokes { pl.to(cx - 32, cy, 18); pl.to(cx + 32, cy, 18) }; pl.to(cx, cy, 9) }
    }
    /// Pump ahead, then a roundhouse cutback (left flick) back toward the pocket.
    static func pumpCutback(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(40) }
        pump(p, strokes: 8)
        p.then { $0.to(cx - 50, cy, 12) }
        p.waitUntil { idiv($0.st.hF, 64) >= 600 }
        p.then { $0.to(cx - 50 - 150, cy, 4) }
        p.waitUntil { $0.st.mode == .ride }
        p.then { $0.hold(4); $0.to(cx, cy, 10); $0.hold(60) }
    }
    static func combo(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(50) }
        topTurn(p, at: 680); p.then { $0.hold(30) }
        topTurn(p, at: 720, push: 85); p.then { $0.hold(30) }
        pump(p, strokes: 4)
        topTurn(p, at: 700); p.then { $0.hold(30) }
        topTurn(p, at: 700, push: 85); p.then { $0.hold(120) }
    }
    /// Rides to the barrel, then holds the board against the lift (thumb moves against where the board is drifting).
    static func balance(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        p.then { $0.follow = (60 * 60, { pl in
            let off = Double(idiv(pl.sim.st.hF, 64) - pl.sim.tubeSweet)
            let x = pl.sim.st.inTube != 0 ? cx + max(-60, min(60, off * 0.6)) : cx
            return ThumbPoint(pl.p.x + max(-9, min(9, x - pl.p.x)), cy)
        }) }
    }
    /// Barrel anticipation scripts (2026-12-12). "Reading": a barrel section is coming (white water about to reach it, or
    /// throwing): hold back (thumb down) to let it catch up, then balance inside. "Outrun": keeps driving down the line.
    /// "High": rides high on the wall as it comes (the wrong line).
    static func barrelNear(_ sim: FreeSim) -> Bool {
        sim.barrelLength > 0 || sim.hollowAhead().map { unitsToMm($0.distance) < 14000 } == true
    }
    static func reading(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        p.then { $0.follow = (60 * 60, { pl in
            let off = Double(idiv(pl.sim.st.hF, 64) - pl.sim.tubeSweet)
            let inT = pl.sim.st.inTube != 0
            let x = inT ? cx + max(-60, min(60, off * 0.6)) : cx
            let y = !inT && barrelNear(pl.sim) ? cy + 90 : cy
            return ThumbPoint(pl.p.x + max(-9, min(9, x - pl.p.x)), pl.p.y + max(-9, min(9, y - pl.p.y)))
        }) }
    }
    static func outrun(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        p.then { $0.follow = (60 * 60, { pl in
            let x = barrelNear(pl.sim) && pl.sim.st.inTube == 0 ? (pl.sim.st.tick / 40 % 2 == 0 ? cx - 30 : cx + 30) : cx
            return ThumbPoint(pl.p.x + max(-9, min(9, x - pl.p.x)), cy)
        }) }
    }
    static func highLine(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        p.then { $0.follow = (60 * 60, { pl in
            let x = barrelNear(pl.sim) ? cx - 70 : cx
            return ThumbPoint(pl.p.x + max(-9, min(9, x - pl.p.x)), cy)
        }) }
    }
    /// Thumb resting the whole way: pulled in, then lifted up the wall and thrown over.
    static func rest(_ p: Player) { p.then { $0.to(cx, cy, 1); $0.hold(60 * 60) } }
    static func stall(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(120); $0.to(cx, cy + 90, 14); $0.hold(60 * 3); $0.to(cx, cy, 10); $0.hold(60 * 6) }
    }

    func scenarios() -> [Scenario] {
        let old = FreeOptions(freeMovement: false)
        var all: [Scenario] = []
        // Before / after with the same thumb on the same wave.
        for (tag, o, open) in [("build7", old, false), ("free", FreeOptions(), true)] {
            all += [
                Scenario(name: "ba_backforth_\(tag)", wave: "proto:A", options: o, seconds: 14, open: open, script: Self.backForth),
                Scenario(name: "ba_traverse_\(tag)", wave: "proto:A", options: o, seconds: 14, open: open, script: Self.traverse),
                Scenario(name: "ba_neutral_\(tag)", wave: "proto:A", options: o, seconds: 12, open: open, script: Self.neutral),
            ]
        }
        // Traversal rate experiments.
        for (tag, q) in [("x1_25", 1280), ("x1_5", 1536), ("x2", 2048), ("x2_5", 2560)] {
            all.append(Scenario(name: "rate_\(tag)", wave: "proto:A", options: FreeOptions(faceTravelQ10: q), seconds: 12, script: Self.backForth))
        }
        // The three prototypes with the same combo script.
        for id in ["A", "B", "C"] {
            all.append(Scenario(name: "proto_\(id)_combo", wave: "proto:\(id)", seconds: 30, script: Self.combo))
            all.append(Scenario(name: "proto_\(id)_sline", wave: "proto:\(id)", seconds: 25, script: Self.sLine))
        }
        // Lower Trestles: rights (long walls) and lefts (vertical takeoff, roundhouse section), regular and goofy.
        for (seed, right, goofy) in [(101, true, false), (202, true, true), (303, false, false), (404, false, true)] {
            all.append(Scenario(name: "lowers_\(right ? "right" : "left")_\(seed)_\(goofy ? "goofy" : "regular")_combo", wave: "trestles:\(right ? "right" : "left"):\(seed)",
                                goofy: goofy, right: right, seconds: 30, script: Self.combo))
        }
        all += [
            Scenario(name: "barrel_balance_right", wave: "design:lowers_right_hollow:10:16", right: true, seconds: 40, script: Self.balance),
            Scenario(name: "barrel_rest_thrown_right", wave: "design:lowers_right_hollow:10:16", right: true, seconds: 40, script: Self.rest),
            Scenario(name: "barrel_balance_left", wave: "design:lowers_left_hollow:9:15", seconds: 40, script: Self.balance),
            // Barrel anticipation (2026-12-12): made, missed and both stances / directions.
            Scenario(name: "bar_read_fs_right", wave: "design:lowers_right_hollow:10:16", right: true, seconds: 40, script: Self.reading),
            Scenario(name: "bar_read_bs_left", wave: "design:lowers_left_hollow:9:15", seconds: 40, script: Self.reading),
            Scenario(name: "bar_read_bs_right_goofy", wave: "design:lowers_right_hollow:10:13", goofy: true, right: true, seconds: 40, script: Self.reading),
            Scenario(name: "bar_read_fs_left_goofy", wave: "design:lowers_left_hollow:9:12", goofy: true, seconds: 40, script: Self.reading),
            Scenario(name: "bar_outrun_right", wave: "design:lowers_right_hollow:10:16", right: true, seconds: 30, script: Self.outrun),
            Scenario(name: "bar_highline_right", wave: "design:lowers_right_hollow:10:16", right: true, seconds: 30, script: Self.highLine),
            Scenario(name: "bar_read_right_12ft", wave: "design:lowers_right_hollow:12:14", right: true, seconds: 40, script: Self.reading),
            Scenario(name: "bar_read_left_8ft", wave: "design:lowers_left_hollow:8:11", seconds: 40, script: Self.reading),
            Scenario(name: "acc_pump_cutback", wave: "proto:A", seconds: 14, script: Self.pumpCutback),
            Scenario(name: "acc_stall", wave: "proto:A", seconds: 14, script: Self.stall),
            Scenario(name: "acc_right_goofy_combo", wave: "proto:A", goofy: true, right: true, seconds: 25, script: Self.combo),
        ]
        return all
    }

    /// Barrel anticipation (Jack 2026-12-12, hard requirement): on every barrel scenario (made, outrun, wrong line, both
    /// directions and stances, 8-12 ft) the camera, its near-plane samples and the path between frames stay out of the
    /// water every frame, and it never jumps (a cut or teleport would move it several world units in one frame).
    func testBarrelCameraClearance() throws {
        var outran = false, made = 0
        for s in scenarios() where s.name.hasPrefix("bar_") || s.name.hasPrefix("barrel_balance") {
            let c = try film(s, into: nil)
            XCTAssertEqual(c.violations, 0, "\(s.name): camera inside the wave on \(c.violations) frames")
            XCTAssertLessThan(c.maxStep, 2.5, "\(s.name): camera jumped \(c.maxStep) wu at frame \(c.maxStepF)")
            if s.name.hasPrefix("bar_read") { made += c.entered > 0 ? 1 : 0 }
            if s.name == "bar_outrun_right" { outran = c.entered == 0 }
        }
        XCTAssertGreaterThanOrEqual(made, 5, "reading the wave gets the rider into most barrels")
        XCTAssertTrue(outran, "driving on down the line outruns the barrel")
    }

    func testFilms() throws {
        guard let d = ProcessInfo.processInfo.environment["PLAYTEST_FILM"], !d.isEmpty else { throw XCTSkip("PLAYTEST_FILM not set") }
        let root = URL(fileURLWithPath: d)
        let only = ProcessInfo.processInfo.environment["PLAYTEST_FILM_ONLY"] ?? ""
        for s in scenarios() where only.isEmpty || only.split(separator: ",").contains(where: { s.name.contains($0) }) {
            try film(s, into: root)
        }
    }
}
