// Performance maneuver films (Jack 2026-12-12, "Performance Surfing Animation Production Sprint"): the four approval
// moves ridden in the real game (FreeSim -> RideAdapter -> RideScene, free movement at Lower Trestles) through
// ThumbGesture like a phone, regular and goofy, frontside and backside, from the gameplay camera.
// MANEUVER_FILM=/dir MANEUVER_FILM_ONLY=a,b MANEUVER_ANIMS=0|1 swift test --filter ManeuverFilmTests
// writes <dir>/<scenario>/00000.png... + state.jsonl (rider position and size per frame for the crops) for
// tools/maneuver-anim/sheets.py. MANEUVER_ANIMS=0 renders the same rides without the maneuver clips (before).
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class ManeuverFilmTests: XCTestCase {
    typealias Player = PlaytestFilmTests.Player
    static let repo = SnapshotTests.repo
    static let cx = 195.0, cy = 600.0

    struct Scenario {
        let name: String
        let wave: String
        var goofy = false, right = false
        var seconds = 14.0
        let script: (Player) -> Void
    }

    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
    lazy var feelTuning = try! FeelTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/feel.json")))
    lazy var camTuning = try! ManeuverCamTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/maneuver_camera.json")))

    func wave(_ name: String) -> Wave {
        let p = name.split(separator: ":").map(String.init)
        if p[0] == "trestles" { return design.trestles(seed: Int(p[2])!, right: p[1] == "right", heightMm: p.count > 3 ? Int(p[3])! * 3048 / 10 / 100 * 100 : nil)! }
        return WaveDesign.compose(design, seed: Int(p[3])!, heightMm: Int(p[2])! * 3048 / 10, tier: "set", condition: "clean_overhead",
                                  personality: p[1], closing: "close_soft")
    }

    func film(_ s: Scenario, into root: URL, anims: Bool, probeOverride: Bool = false, onFrame: ((Int, RideScene) -> Void)? = nil) throws {
        let w = wave(s.wave)
        let contextual = s.name.hasPrefix("low_power_")
        let sim = try FreeSim(content: content, wave: w, options: FreeOptions(contextManeuvers: contextual, sustainedTurn: contextual))
        let pl = Player(sim, right: s.right)
        s.script(pl)
        let sc = RideScene()
        let animRoot = ProcessInfo.processInfo.environment["MANEUVER_DATA_ROOT"].map { URL(fileURLWithPath: $0) } ?? Self.repo.appendingPathComponent("art/production/anim")
        try sc.loadBarrelPoses(Data(contentsOf: animRoot.appendingPathComponent("barrel_poses.json")))
        if anims { try sc.loadManeuvers(Data(contentsOf: animRoot.appendingPathComponent("maneuvers.json"))) }
        sc.stance = s.goofy ? .goofy : .regular
        sc.waveDir = s.right ? .right : .left
        sc.maneuverTuning = camTuning
        sc.pocketFraming = true
        if w.design != nil { sc.world.shape = WaveShape(wave: w, design: design); sc.world.readableCrest = true }
        if let o = design.openFace { sc.world.openFace = WaveLookK(o.look) }
        if w.breakId == "lower_trestles" { sc.world.scenery = .trestles }
        sc.barrelCamOnRulesOnly = true
        sc.chaseScale = 0.72
        var ad = RideAdapter()
        ad.maneuver.tuning = camTuning
        ad.maneuver.enabled = true
        var feel = FeelDirector(tuning: feelTuning)
        feel.airIds = Set(content.free.air.names)
        let dir = root.appendingPathComponent(s.name)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let closeups = ProcessInfo.processInfo.environment["MANEUVER_CLOSEUPS"] == "1"
        let probe = probeOverride || ProcessInfo.processInfo.environment["MANEUVER_PROBE"] == "1"
        let cu = dir.appendingPathComponent("cu")
        if closeups { try FileManager.default.createDirectory(at: cu, withIntermediateDirectories: true) }
        var lines: [String] = []
        let fps = 30.0, tickDt = 1.0 / 60
        var acc = 0.0, fallT = 0.0
        for f in 0..<Int(s.seconds * fps) {
            let scale = ad.maneuver.timeScale
            acc += (1 / fps) * scale
            var ev: [FreeEvent] = []
            while acc >= tickDt {
                acc -= tickDt
                if sim.st.mode != .done { let n = pl.events.count; pl.tick(); ev += pl.events[n...] } else { fallT += tickDt }
            }
            for e in ev {
                for b in feel.beats(for: e, speedMmps: sim.st.v, vCapMmps: sim.F.vCapMmps, waveMm: w.heightMm, momentum: Double(sim.st.mom) / 65536) {
                    let r = feel.response(for: b)
                    if let c = r.camera { sc.punch(zoom: c.zoom, shake: c.shake, seconds: c.seconds) }
                    if let sp = r.spray { sc.sprayBurst(sp.kind == .fan ? .fan : sp.kind == .lip ? .lip : .landing, count: sp.count, power: sp.power) }
                }
            }
            let st = sim.st
            let fell = st.mode == .done && sim.outcome != "completed"
            ad.barrelFromFoam = true
            let span: (Int, Int)? = sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 1500) : nil
            ad.apply(st, waveHeightMm: w.heightMm, inBarrel: st.inTube != 0, barrelAhead: sim.hollowAhead() != nil, fell: fell, fallT: fallT,
                     barrelSpanMm: span, tube: sim.tubeView, to: sc, dt: 1 / fps)
            sc.rs.pullingIn = sim.barrelPullingIn
            sc.frame(dt: 1 / fps, body: ad.body, draw: !probe)
            onFrame?(f, sc)
            let buf = sc.world.buf, W = World.W, H = World.H
            var rgba = [UInt8](repeating: 255, count: W * H * 4)
            for i in 0..<(W * H) { rgba[i * 4] = buf[i * 4]; rgba[i * 4 + 1] = buf[i * 4 + 1]; rgba[i * 4 + 2] = buf[i * 4 + 2] }
            if !probe { try PNG.encode(rgba: rgba, w: W, h: H).write(to: dir.appendingPathComponent(String(format: "%05d.png", f))) }
            if closeups, let cv = sc.riderCloseup(S: 56) {
                var px = [UInt8](repeating: 0, count: cv.w * cv.h * 4)
                for y in 0..<cv.h { for x in 0..<cv.w {
                    let i = y * cv.w + x, part = cv.part[i]
                    let xo = s.right ? x : cv.w - 1 - x, o = (y * cv.w + xo) * 4
                    if part == .none || part == .shadow { px[o] = 26; px[o + 1] = 74; px[o + 2] = 112; px[o + 3] = 255; continue }
                    let c = Rig.color(part, Int(cv.tone[i]), cv.look)
                    px[o] = UInt8(c.x); px[o + 1] = UInt8(c.y); px[o + 2] = UInt8(c.z); px[o + 3] = 255
                } }
                try PNG.encode(rgba: px, w: cv.w, h: cv.h).write(to: cu.appendingPathComponent(String(format: "%05d.png", f)))
            }
            let names = ev.filter { ["trick_started", "turn_setup", "trick_scored", "fell", "tube_entered", "tube_exited", "air_started"].contains($0.type) }
                .map { "\($0.type):\($0.name)" }
            let m = ad.body.maneuver
            let phase = st.setupT > 0 ? "setup" : st.mode == .move ? (st.trT <= st.trSwing ? "swing" : "recover") : st.mode == .air ? "air" : st.mode == .done ? "done" : st.inTube != 0 ? "tube" : "ride"
            let rx = s.right ? sc.riderPx.x : Double(W) - 1 - sc.riderPx.x
            let json: [String: Any] = [
                "f": f, "tick": st.tick, "touch": pl.down ? 1 : 0, "tx": pl.screen.x, "ty": pl.screen.y, "steer": pl.lastInput.steer ?? 0, "brake": pl.lastInput.brake,
                "hQ": idiv(st.hF, 64), "gap": unitsToMm(st.s - st.foam), "v": st.v, "mom": idiv(st.mom, 64), "phase": phase, "power": st.trPower, "slow": scale,
                "camW": ad.maneuver.weight, "outcome": sim.outcome, "ev": names, "brakeW": st.brakeW,
                "rx": rx, "ry": sc.riderPx.y, "rS": sc.riderScale, "clip": sc.maneuverClip?.id ?? "", "ct": m?.t ?? -9, "cw": sc.maneuverClip?.weight ?? 0,
                "trName": st.mode == .move ? st.trName : "", "trAnim": st.trAnim, "tier": st.trTier, "fs": sc.isFS,
            ]
            lines.append(String(data: try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]), encoding: .utf8)!)
            if st.mode == .done && fallT > 1.6 { break }
        }
        try lines.joined(separator: "\n").write(to: dir.appendingPathComponent("state.jsonl"), atomically: true, encoding: .utf8)
        let summary = pl.events.filter { ["trick_started", "fell", "wave_finished", "tube_entered", "tube_exited"].contains($0.type) }
            .map { "\($0.type)@\($0.tick):\($0.name)" }
        print("MFILM|\(s.name)|anims=\(anims)|outcome=\(sim.outcome)|ticks=\(sim.st.tick)|\(summary.joined(separator: " "))")
    }

    // MARK: scripts (ride space: dx < 0 heads up the face)

    static func pump(_ p: Player, strokes: Int) {
        p.then { pl in for _ in 0..<strokes { pl.to(cx - 32, cy, 18); pl.to(cx + 32, cy, 18) }; pl.to(cx, cy, 9) }
    }
    /// Pump for speed, bottom turn, then a right flick near the lip: the speed tier picks check / snap / layback hack.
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
    static func snaps(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(40) }
        pump(p, strokes: 6)
        for _ in 0..<4 { topTurn(p, at: 720, push: 85); p.then { $0.hold(24) }; pump(p, strokes: 3) }
    }
    /// Carves: build speed, mid-face, then a left flick (the counter-clockwise carve).
    static func carves(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(40) }
        pump(p, strokes: 10)
        for _ in 0..<4 {
            p.then { $0.to(cx + 60, cy, 10) }
            p.waitUntil { idiv($0.st.hF, 64) < 300 || $0.st.tick > 60 * 40 }
            p.then { $0.to(cx - 40, cy, 12) }
            p.waitUntil { idiv($0.st.hF, 64) >= 380 }
            p.then { $0.to(cx - 40 - 160, cy, 4) }
            p.waitUntil { $0.st.mode == .ride }
            p.then { $0.hold(2); $0.to(cx + 50, cy, 26); $0.hold(30); $0.to(cx, cy, 20) }
            pump(p, strokes: 6)
        }
    }
    /// Rides to the barrel and holds the line against the lift.
    static func balance(_ p: Player) {
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        p.then { $0.follow = (60 * 60, { pl in
            let off = Double(idiv(pl.sim.st.hF, 64) - pl.sim.tubeSweet)
            let x = pl.sim.st.inTube != 0 ? cx + max(-60, min(60, off * 0.6)) : cx
            return ThumbPoint(pl.p.x + max(-9, min(9, x - pl.p.x)), cy)
        }) }
    }

    func scenarios() -> [Scenario] {
        var all: [Scenario] = []
        for (goofy, right) in [(false, true), (false, false), (true, true), (true, false)] {
            let fs = goofy != right
            let tag = "\(goofy ? "goofy" : "regular")_\(right ? "right" : "left")_\(fs ? "FS" : "BS")"
            let seed = right ? (goofy ? 202 : 101) : (goofy ? 404 : 303)
            all.append(Scenario(name: "snaps_\(tag)", wave: "trestles:\(right ? "right" : "left"):\(seed)", goofy: goofy, right: right, seconds: 24, script: Self.snaps))
            all.append(Scenario(name: "carves_\(tag)", wave: "trestles:\(right ? "right" : "left"):\(seed)", goofy: goofy, right: right, seconds: 24, script: Self.carves))
            all.append(Scenario(name: "barrel_\(tag)", wave: right ? "design:lowers_right_hollow:10:16" : "design:lowers_left_hollow:9:15",
                                goofy: goofy, right: right, seconds: 30, script: Self.balance))
        }
        all.append(Scenario(name: "low_power_regular_right_FS", wave: "trestles:right:101", right: true, seconds: 18) { p in
            p.then { $0.to(Self.cx, Self.cy, 1); $0.hold(40) }
            Self.pump(p, strokes: 6)
            p.then { $0.to(Self.cx + 60, Self.cy, 10) }
            p.waitUntil { idiv($0.st.hF, 64) < 300 }
            p.then { $0.to(Self.cx - 100, Self.cy, 4); $0.hold(6); $0.to(Self.cx - 160, Self.cy, 12); $0.hold(18); $0.liftNow() }
        })
        return all
    }

    /// Check the actual recorded poses, including the tube stance. Shorts must stay inside
    /// the projected torso/thigh hull with a small allowance for garment thickness.
    func testWaistSilhouetteAtReviewFrames() throws {
        let wanted = Set(["snaps_regular_right_FS", "snaps_goofy_right_BS", "low_power_regular_right_FS", "barrel_goofy_right_BS"])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var seen: [String: Set<Int>] = [:]
        for scenario in scenarios() {
            guard wanted.contains(scenario.name) else { continue }
            try film(scenario, into: root, anims: true, probeOverride: true) { frame, sc in
                guard let canvas = sc.riderCloseup(S: 56) else { return }
                seen[scenario.name, default: []].insert(frame)
                if let base = ProcessInfo.processInfo.environment["WAIST_CROPS"] {
                    let dir = URL(fileURLWithPath: base).appendingPathComponent(scenario.name)
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    var rgba = [UInt8](repeating: 255, count: canvas.w * canvas.h * 4)
                    for i in 0..<(canvas.w * canvas.h) {
                        let part = canvas.part[i]
                        let c = part == .none || part == .shadow ? V3(26,74,112) : Rig.color(part, Int(canvas.tone[i]), canvas.look)
                        rgba[i*4] = UInt8(c.x); rgba[i*4+1] = UInt8(c.y); rgba[i*4+2] = UInt8(c.z)
                    }
                    try? PNG.encode(rgba: rgba, w: canvas.w, h: canvas.h).write(to: dir.appendingPathComponent(String(format: "%05d.png", frame)))
                }
                self.checkWaistHull(sc, canvas, scenario.name, frame)
            }
        }
        for name in wanted { XCTAssertGreaterThan(seen[name]?.count ?? 0, 0, "missing review frames: \(name)") }
    }

    private func checkWaistHull(_ sc: RideScene, _ canvas: Rig.Canvas, _ name: String, _ frame: Int) {
    let pose: RigPose = sc.lastPose
    let j = Rig.skeleton(pose)
    let f = Rig.frame(pose)
    let b = sc.lastBoard
    let cam = sc.world.cam
    let sign: Double = sc.rigGoofy ? -1 : 1
    func point(_ q: V3) -> V2 {
        let v = f.X * q.x + f.Y * (sign * q.y) + f.Z * q.z
        let w = b.H * v.y + b.Y * v.x + b.Z * v.z
        return V2(Double(canvas.ox) + dot(w, cam.r) * 56, Double(canvas.oy) - dot(w, cam.u) * 56)
    }
    func cross2(_ a: V2, _ b: V2, _ c: V2) -> Double { (b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x) }
    let joints: [V3] = [j.P, j.N, j.hF, j.hB, j.kF, j.kB]
    let projected: [V2] = joints.map { point($0) }
    let points: [V2] = projected.sorted { a, b in if a.x == b.x { return a.y < b.y }; return a.x < b.x }
    var lower: [V2] = [], upper: [V2] = []
    for p in points { while lower.count > 1 && cross2(lower[lower.count-2], lower[lower.count-1], p) <= 0 { lower.removeLast() }; lower.append(p) }
    for p in points.reversed() { while upper.count > 1 && cross2(upper[upper.count-2], upper[upper.count-1], p) <= 0 { upper.removeLast() }; upper.append(p) }
    let hull = Array(lower.dropLast()) + Array(upper.dropLast())
    func distance(_ p: V2, _ a: V2, _ b: V2) -> Double {
        let d = b-a, t = max(0, min(1, dot2(p-a,d) / max(1e-9,dot2(d,d))))
        return len2(p-(a+d*t))
    }
    for y in 0..<canvas.h { for x in 0..<canvas.w where canvas.part[y*canvas.w+x] == .shorts {
        let p = V2(Double(x)+0.5, Double(y)+0.5)
        let edges: [(V2, V2)] = hull.indices.map { (hull[$0], hull[($0+1)%hull.count]) }
        let inside = edges.allSatisfy { cross2($0.0, $0.1, p) >= -0.001 }
        let distances: [Double] = edges.map { distance(p, $0.0, $0.1) }
        let near = (distances.min() ?? 999) <= 4.6
        XCTAssertTrue(inside || near, "shorts outside body hull: \(name) f\(frame), distance \(distances.min() ?? 999)")
    } }
    for distance in stride(from: 0.0, through: 0.06, by: 0.01) {
        let p = point(j.P + j.sd * distance), x = Int(p.x.rounded()), y = Int(p.y.rounded())
        if x >= 0 && x < canvas.w && y >= 0 && y < canvas.h {
            XCTAssertNotEqual(canvas.part[y*canvas.w+x], .none, "waist gap: \(name) f\(frame)")
        } else { XCTFail("waist outside render") }
    }
    }

    /// Compare the actual chase render with the same pose with rear limbs omitted.
    /// No pixel belonging to the visible torso may be painted by a rear limb.
    func testRearLimbsRemainBehindTorso() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let names = Set(["snaps_regular_right_FS", "snaps_goofy_right_BS", "low_power_regular_right_FS", "barrel_goofy_right_BS"])
        for scenario in scenarios() where names.contains(scenario.name) {
            try film(scenario, into: root, anims: true, probeOverride: true) { frame, sc in
                let b = sc.lastBoard, cam = sc.world.cam
                let view: (V3) -> V3 = { q in
                    let w = b.H * q.y + b.Y * q.x + b.Z * q.z
                    return V3(dot(w,cam.r), -dot(w,cam.u), dot(w,cam.f))
                }
                let c = cam.f * -1, toCam = V3(dot(c,b.Y), dot(c,b.H), dot(c,b.Z))
                var options = Rig.Options(goofy: sc.rigGoofy, view: view, toCam: toCam)
                let withRear = Rig.sprite(sc.lastPose, look: sc.look, S: 56, opt: options)
                options.omitRearLimbs = true
                let withoutRear = Rig.sprite(sc.lastPose, look: sc.look, S: 56, opt: options)
                for i in withRear.grp.indices where withoutRear.grp[i] == .torso {
                    XCTAssertFalse(withRear.grp[i] == .legB || withRear.grp[i] == .armB,
                                   "rear limb overlaps torso in \(scenario.name) frame \(frame)")
                }
            }
        }
    }

    /// Calibrated against the recorded approved snap (minimum -119.0963°),
    /// with five degrees of margin. This is a presentation regression bound.
    func testRecordedHipExtension() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let names = Set(["snaps_regular_right_FS", "snaps_goofy_right_BS", "low_power_regular_right_FS", "barrel_goofy_right_BS"])
        let data = try Data(contentsOf: Self.repo.appendingPathComponent("art/production/anim/barrel_poses.json"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let exemptions = try XCTUnwrap(json["hipAngleCheckExemptions"] as? [[String: String]])
        let frameExemptions = try XCTUnwrap(json["hipAngleFrameExemptions"] as? [[String: Any]])
        for scenario in scenarios() where names.contains(scenario.name) {
            try film(scenario, into: root, anims: true, probeOverride: true) { frame, sc in
                let j = Rig.skeleton(sc.lastPose)
                for (label, thigh) in [("front", j.kF-j.hF), ("rear", j.kB-j.hB)] {
                    guard let angle = Rig.signedHipAngle(sc.lastPose, thigh: thigh) else {
                        XCTFail("undefined hip angle \(scenario.name) f\(frame) \(label)"); continue
                    }
                    let normalized = ((angle + 180).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) - 180
                    let exempt = exemptions.contains { $0["side"] == (sc.isFS ? "FS" : "BS") && $0["phase"] == sc.barrelPhase.rawValue && !($0["reason"] ?? "").isEmpty }
                    let exact = frameExemptions.contains { entry in
                        (entry["scenario"] as? String) == scenario.name && (entry["frame"] as? Int) == frame &&
                        (entry["limb"] as? String) == label && !((entry["reason"] as? String) ?? "").isEmpty
                    }
                    if !exempt && !exact { XCTAssertGreaterThanOrEqual(normalized, -124.1, "hip extension \(scenario.name) f\(frame) \(label)") }
                }
            }
        }
    }

    /// D044: in the layback's compression and initiation the front thigh must not stand up beside the laid-back torso.
    /// Measured where the defect shows, on screen from the gameplay camera: the front knee's offset from the torso line
    /// (hips to neck), perpendicular to it, in body heights. Before the fix every compression frame measured 0.20-0.24
    /// (the knee pointed toward the toes, which this camera shows as straight up); after it the first blend-in frame
    /// measures about 0.13 and the rest 0.10 or less. Normal riding also sits near 0.2, which is fine while the rider is
    /// upright. The crouch must stay as deep as before: front knee well bent and the
    /// hips no higher off the deck than the approved compression (0.13 body heights at most before the fix).
    /// Regular rights and goofy lefts are the frontside rides that play this clip.
    func testLaybackFrontThighStaysUnderTorso() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["snaps_regular_right_FS", "snaps_goofy_left_FS"] {
            let scenario = try XCTUnwrap(scenarios().first { $0.name == name })
            var seen = 0, maxOff = 0.0, maxKnee = 0.0, maxHip = 0.0
            try film(scenario, into: root, anims: true, probeOverride: true) { frame, sc in
                guard sc.maneuverClip?.id == "fs_layback_snap", (0.0...0.25).contains(sc.maneuvers.lastT) else { return }
                let pose = sc.lastPose, j = Rig.skeleton(pose), f = Rig.frame(pose), b = sc.lastBoard, cam = sc.world.cam
                let sign: Double = sc.rigGoofy ? -1 : 1
                func screen(_ q: V3) -> V2 {
                    let v = f.X * q.x + f.Y * (sign * q.y) + f.Z * q.z
                    let w = b.H * v.y + b.Y * v.x + b.Z * v.z
                    return V2(dot(w, cam.r), dot(w, cam.u))
                }
                let torso = screen(j.N) - screen(j.P), thigh = screen(j.kF) - screen(j.hF)
                let off = abs(torso.x * thigh.y - torso.y * thigh.x) / max(1e-9, len2(torso))
                func angle(_ a: V3, _ c: V3) -> Double { acos(max(-1, min(1, dot(norm(a), norm(c))))) * 180 / .pi }
                let knee = angle(j.hF - j.kF, j.aF - j.kF)
                print(String(format: "D044|%@|frame=%d|t=%.3f|kneeOffTorso=%.3f|frontKnee=%.2f|hipZ=%.3f", name, frame, sc.maneuvers.lastT, off, knee, j.P.z))
                seen += 1; maxOff = max(maxOff, off); maxKnee = max(maxKnee, knee); maxHip = max(maxHip, j.P.z)
            }
            XCTAssertGreaterThan(seen, 0, "the layback never played in its compression: \(name)")
            XCTAssertLessThanOrEqual(maxOff, 0.14, "front thigh stands up beside the torso (D044): \(name)")
            XCTAssertLessThanOrEqual(maxKnee, 95, "the crouch must stay deep: \(name)")
            XCTAssertLessThanOrEqual(maxHip, 0.135, "the hips must stay as low as the approved compression: \(name)")
        }
    }

    /// Collect solved joint angles for every frame of the four deterministic review rides.
    /// These are rig-space vector angles, not anatomical flexion/extension measurements.
    func testJointAngleReport() throws {
        guard let path = ProcessInfo.processInfo.environment["JOINT_REPORT"] else { throw XCTSkip("JOINT_REPORT not set") }
        let names = Set(["snaps_goofy_right_BS", "snaps_regular_right_FS", "low_power_regular_right_FS", "barrel_goofy_right_BS"])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var lines = ["scenario,frame,clip,clip_time,front_hip_spine,rear_hip_spine,front_knee,rear_knee,front_hip_signed,rear_hip_signed,phase"]
        for scenario in scenarios() where names.contains(scenario.name) {
            try film(scenario, into: root, anims: true, probeOverride: true) { frame, sc in
                let j = Rig.skeleton(sc.lastPose)
                func angle(_ a: V3, _ b: V3) -> Double { acos(max(-1, min(1, dot(norm(a), norm(b))))) * 180 / .pi }
                lines.append(String(format: "%@,%d,%@,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%@", scenario.name, frame, sc.maneuverClip?.id ?? "", sc.maneuvers.lastT,
                    angle(j.sd, j.kF-j.hF), angle(j.sd, j.kB-j.hB),
                    angle(j.hF-j.kF, j.aF-j.kF), angle(j.hB-j.kB, j.aB-j.kB),
                    Rig.signedHipAngle(sc.lastPose, thigh: j.kF-j.hF) ?? .nan, Rig.signedHipAngle(sc.lastPose, thigh: j.kB-j.hB) ?? .nan, sc.barrelPhase.rawValue))
            }
        }
        try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    func testWaistDebugCapture() throws {
        guard let path = ProcessInfo.processInfo.environment["WAIST_DEBUG"] else { throw XCTSkip("WAIST_DEBUG not set") }
        let root = URL(fileURLWithPath: path), scenario = try XCTUnwrap(scenarios().first { $0.name == "snaps_regular_right_FS" })
        try film(scenario, into: root, anims: true, probeOverride: true) { frame, sc in
            guard [323, 327].contains(frame), let cv = sc.riderCloseup(S: 120) else { return }
            let colors: [[UInt8]] = [[26,74,112], [50,205,90], [255,220,35], [40,190,245], [250,65,195], [255,140,30], [165,90,245], [230,230,230], [160,160,160]]
            var rgba = [UInt8](repeating: 255, count: cv.w * cv.h * 4)
            for i in 0..<(cv.w * cv.h) {
                let c = colors[Int(cv.debug[i].rawValue)]
                rgba[i*4] = c[0]; rgba[i*4+1] = c[1]; rgba[i*4+2] = c[2]
            }
            try! PNG.encode(rgba: rgba, w: cv.w, h: cv.h).write(to: root.appendingPathComponent("debug-\(frame).png"))
            let j = Rig.skeleton(sc.lastPose)
            func angle(_ a: V3, _ b: V3) -> Double { acos(max(-1, min(1, dot(norm(a), norm(b))))) * 180 / .pi }
            let rear = j.kB - j.hB, front = j.kF - j.hF
            print(String(format: "WAIST|frame=%d|rearHipSpine=%.2f|frontHipSpine=%.2f|rearKnee=%.2f|frontKnee=%.2f|rearHipYaw=%.2f|shoulderYaw=%.2f", frame, angle(j.sd,rear), angle(j.sd,front), angle(j.hB-j.kB,j.aB-j.kB), angle(j.hF-j.kF,j.aF-j.kF), sc.lastPose.hy, sc.lastPose.sw))
            let b = sc.lastBoard, cam = sc.world.cam, f = Rig.frame(sc.lastPose), sg: Double = sc.rigGoofy ? -1 : 1
            func depth(_ p: V3) -> Double { let v = f.X * p.x + f.Y * (sg * p.y) + f.Z * p.z; return dot(b.H * v.y + b.Y * v.x + b.Z * v.z, cam.f) }
            print(String(format: "WAIST_DEPTH|frame=%d|rearThigh=%.4f|torso=%.4f", frame, (depth(j.hB)+depth(j.kB))/2, (depth(j.P+j.sd*0.035)+depth(j.N-j.sd*0.05))/2))
        }
    }

    func testFilms() throws {
        guard let d = ProcessInfo.processInfo.environment["MANEUVER_FILM"], !d.isEmpty else { throw XCTSkip("MANEUVER_FILM not set") }
        let root = URL(fileURLWithPath: d)
        let only = ProcessInfo.processInfo.environment["MANEUVER_FILM_ONLY"] ?? ""
        let anims = ProcessInfo.processInfo.environment["MANEUVER_ANIMS"] != "0"
        for s in scenarios() where only.isEmpty || only.split(separator: ",").contains(where: { s.name.contains($0) }) {
            try film(s, into: root, anims: anims)
        }
    }
}
