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

    func film(_ s: Scenario, into root: URL, anims: Bool) throws {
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
        let probe = ProcessInfo.processInfo.environment["MANEUVER_PROBE"] == "1"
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
