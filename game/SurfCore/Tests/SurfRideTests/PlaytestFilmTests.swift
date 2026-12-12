// Founder playtest films (2026-12-10): native Swift rides (FreeSim through RideAdapter into RideScene, the app's own
// renderer) driven through ThumbGesture with touch points like a phone (view points, y down, one sample per 60 Hz
// tick; a right wave mirrors the touch as GameScene.ridePoint does). Frames go to PLAYTEST_FILM/<scenario>/ with a
// state line per frame (state.jsonl) for tools/playtest-film/compose.py. Game time follows the maneuver slowdown
// exactly as GameSession does (an accumulator, fewer ticks per real second, one thumb sample per tick).
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class PlaytestFilmTests: XCTestCase {
    static let repo = SnapshotTests.repo
    static let screenW = 390.0

    /// A scripted player: each tick it may move, press or lift the thumb (screen points), seeing only the ride.
    final class Player {
        let sim: FreeSim
        var g: ThumbGesture
        let right: Bool
        var down = false, p = ThumbPoint(195, 600)
        var queue: [ThumbPoint?] = []
        var wait: ((FreeSim) -> Bool)? = nil
        var steps: [(Player) -> Void] = []
        var events: [FreeEvent] = []
        var lastInput = FreeInput()
        /// Closed-loop thumb for `n` ticks (what a player watching the ride does), after the queue is played.
        var follow: (n: Int, f: (Player) -> ThumbPoint)? = nil
        init(_ sim: FreeSim, right: Bool) { self.sim = sim; self.right = right; g = ThumbGesture(tuning: sim.F.input) }

        var hQ: Int { idiv(sim.st.hF, 64) }
        var a: Int { normAng(sim.st.ang) }
        /// Script points are in ride space (what GameScene.ridePoint hands ThumbGesture): x < centre heads up the face.
        func ride(_ q: ThumbPoint) -> ThumbPoint { q }
        /// Where the thumb is on the screen (a right is mirrored: up the face is toward the right edge).
        var screen: ThumbPoint { right ? ThumbPoint(PlaytestFilmTests.screenW - p.x, p.y) : p }
        /// Moves in "wave terms": dx < 0 heads up the face (left on a left, right on a right).
        func to(_ x: Double, _ y: Double, _ ticks: Int) {
            let from = queue.last.flatMap { $0 } ?? p
            for i in 1...max(1, ticks) {
                let u = Double(i) / Double(max(1, ticks))
                queue.append(ThumbPoint(from.x + (x - from.x) * u, from.y + (y - from.y) * u))
            }
        }
        func hold(_ ticks: Int) {
            let last: ThumbPoint? = queue.isEmpty ? (down ? p : nil) : queue.last!
            for _ in 0..<ticks { queue.append(last) }
        }
        func liftNow() { queue.append(nil) }
        /// Adds a script step: runs once when the previous queue is played and `until` (if any) holds.
        func then(_ f: @escaping (Player) -> Void) { steps.append(f) }
        func waitUntil(_ c: @escaping (FreeSim) -> Bool) { steps.append { $0.wait = c } }

        func tick() {
            if queue.isEmpty, let fl = follow, fl.n > 0 { queue.append(fl.f(self)); follow = fl.n > 1 ? (fl.n - 1, fl.f) : nil }
            while queue.isEmpty && wait == nil && follow == nil && !steps.isEmpty { steps.removeFirst()(self) }
            if queue.isEmpty, let w = wait { if w(sim) { wait = nil; while queue.isEmpty && wait == nil && !steps.isEmpty { steps.removeFirst()(self) } } }
            if !queue.isEmpty {
                let q = queue.removeFirst()
                if let q = q {
                    if !down { p = q; g.pointerDown(1, at: ride(q)); down = true } else { p = q; g.pointerMove(1, to: ride(q)) }
                } else if down { g.pointerUp(1); down = false }
            }
            lastInput = g.sample()
            events += sim.step(lastInput)
        }
    }

    struct Scenario {
        let name: String, wave: String, goofy: Bool, right: Bool, options: FreeOptions, seconds: Double, cam: Bool
        var pocket = true
        let script: (Player) -> Void
    }

    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var feelTuning = try! FeelTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/feel.json")))
    lazy var camTuning = try! ManeuverCamTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/maneuver_camera.json")))

    /// The 6 ft Newport ride the app's lineup makes (WaveGen, the newport break), and the barrel test wave.
    func wave(_ name: String) throws -> Wave {
        if name.hasPrefix("newport-") {
            // "newport-8" is seed 4242; "newport-8@10" picks the seed (barrel scenarios use seeds whose waves barrel).
            let parts = name.dropFirst(8).split(separator: "@")
            let ft = Int(parts[0])!, seed = parts.count > 1 ? Int(parts[1])! : 4242
            let b = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
            return WaveGen.generate(breakId: "newport", gen: b.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10 / 100 * 100)
        }
        return try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/\(name).json"))
    }

    @discardableResult
    func film(_ sc0: Scenario, into root: URL?) throws -> [[String: Any]] {
        let w = try wave(sc0.wave)
        let sim = try FreeSim(content: content, wave: w, options: sc0.options)
        let pl = Player(sim, right: sc0.right)
        sc0.script(pl)
        let sc = RideScene()
        try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")))
        sc.stance = sc0.goofy ? .goofy : .regular
        sc.waveDir = sc0.right ? .right : .left
        sc.maneuverTuning = camTuning
        sc.pocketFraming = sc0.pocket && sc0.cam
        var ad = RideAdapter()
        ad.maneuver.tuning = camTuning
        ad.maneuver.enabled = sc0.cam
        var feel = FeelDirector(tuning: feelTuning)
        feel.airIds = Set(content.free.air.names)
        let dir = root?.appendingPathComponent(sc0.name)
        if let dir {
            try? FileManager.default.removeItem(at: dir)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var lines: [String] = [], rows: [[String: Any]] = []
        let fps = 30.0, tickDt = 1.0 / 60
        var acc = 0.0, fallT = 0.0
        let frames = Int(sc0.seconds * fps)
        for f in 0..<frames {
            let scale = sc0.cam ? ad.maneuver.timeScale : 1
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
                    if let s = r.spray { sc.sprayBurst(s.kind == .fan ? .fan : s.kind == .lip ? .lip : .landing, count: s.count, power: s.power) }
                }
            }
            let st = sim.st
            let fell = st.mode == .done && sim.outcome != "completed"
            let span: (Int, Int)? = sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) }
            ad.apply(st, waveHeightMm: w.heightMm, inBarrel: st.inTube != 0, barrelAhead: sim.hollowAhead() != nil, fell: fell, fallT: fallT,
                     barrelSpanMm: span, tube: sim.tubeView, to: sc, dt: 1 / fps)
            sc.frame(dt: 1 / fps, body: ad.body)
            if let dir { try writeFrame(sc, dir.appendingPathComponent(String(format: "%05d.png", f))) }
            let names = ev.filter { ["trick_started", "turn_setup", "trick_scored", "fell", "tube_entered", "tube_exited", "wave_finished", "air_started"].contains($0.type) }
                .map { "\($0.type):\($0.name)\($0.values["powerQ10"].map { " p\($0)" } ?? "")" }
            let inp = pl.lastInput
            let phase = st.setupT > 0 ? "setup" : st.mode == .move ? (st.trT <= st.trSwing ? "swing" : "recover") : st.mode == .air ? "air" : st.mode == .done ? "done" : st.inTube != 0 ? "tube" : "ride"
            let json: [String: Any] = [
                "f": f, "tick": st.tick, "touch": pl.down ? 1 : 0, "tx": pl.screen.x, "ty": pl.screen.y, "steer": inp.steer ?? 0, "brake": inp.brake,
                "hQ": idiv(st.hF, 64), "gap": unitsToMm(st.s - st.foam), "v": st.v, "mom": idiv(st.mom, 64), "phase": phase, "power": st.trPower, "slow": scale,
                "camW": ad.maneuver.weight, "outcome": sim.outcome, "ev": names, "brakeW": st.brakeW,
                "camB": sc.rs.tube, "camIn": sc.inHollow(sc.camS.p, 0) ? 1 : 0, "camF": sc.camS.F, "camBack": sc.camS.candBack ?? -1,
                "camHead": len(sc.camS.p - V3(sc.rs.p.x, sc.rs.p.y + 0.9, sc.rs.p.z)), "riderPx": sc.riderScale,
                "lipAbove": sc.underside(sc.rs.p.x, sc.rs.p.z).map { $0 - sc.rs.p.y } ?? -1, "covered": sc.ts.now.covered ? 1 : 0,
                "inTube": st.inTube != 0 ? 1 : 0, "bPhase": "\(sc.barrelPhase)", "comp": sc.rs.comp, "tDepth": sc.rs.tubeDepth, "tExit": sc.rs.tubeExit, "tClose": sc.rs.tubeClosing, "camWater": sc.camS.p.y - sc.waterTop(sc.camS.p.x, sc.camS.p.z),
            ]
            rows.append(json)
            lines.append(String(data: try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]), encoding: .utf8)!)
            if st.mode == .done && fallT > 1.6 { break }
        }
        if let dir { try lines.joined(separator: "\n").write(to: dir.appendingPathComponent("state.jsonl"), atomically: true, encoding: .utf8) }
        let summary = pl.events.filter { ["trick_started", "turn_setup", "fell", "wave_finished", "tube_entered", "tube_exited"].contains($0.type) }
            .map { "\($0.type)@\($0.tick):\($0.name)\($0.text.isEmpty ? "" : "/" + $0.text)\($0.values["powerQ10"].map { " p=\($0)" } ?? "")" }
        print("FILM|\(sc0.name)|outcome=\(sim.outcome)|ticks=\(sim.st.tick)|\(summary.joined(separator: " "))")
        return rows
    }

    func writeFrame(_ sc: RideScene, _ url: URL) throws {
        let w = World.W, h = World.H, buf = sc.world.buf
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<(w * h) { rgba[i * 4] = buf[i * 4]; rgba[i * 4 + 1] = buf[i * 4 + 1]; rgba[i * 4 + 2] = buf[i * 4 + 2] }
        try PNG.encode(rgba: rgba, w: w, h: h).write(to: url)
    }

    // MARK: the scripts (screen points; y down; dx < 0 heads up the face)

    static let cx = 195.0, cy = 600.0
    /// Down the face to the bottom, then up the face (thumb toward the wall), then a right flick at `at` (hQ10).
    static func topTurn(_ p: Player, at: Int, push: Double = 70, flick: Double = 150) {
        p.waitUntil { $0.st.mode == .ride }
        p.then { $0.to(cx + 55, cy, 10) }                                          // drop to the bottom
        p.waitUntil { idiv($0.st.hF, 64) < 260 || $0.st.tick > 60 * 20 }
        p.then { $0.to(cx - push, cy, 12) }                                        // bottom turn: up the face
        p.waitUntil { idiv($0.st.hF, 64) >= at && normAng($0.st.ang) > 30 }
        p.then { $0.to(cx - push + flick, cy, 4) }                                 // flick toward the shoulder
        p.waitUntil { $0.st.mode == .ride && $0.st.setupT == 0 }
        p.then { $0.hold(6); $0.liftNow(); $0.hold(4) }                           // the thumb comes off and lands again
        p.then { $0.to(cx, cy, 1); $0.to(cx + 12, cy, 8) }                        // steering again: easing down the face
    }

    static func scenarios(assisted: Bool) -> [Scenario] {
        let game = FreeOptions(assistedTurns: assisted)
        let tag = assisted ? "assisted" : "manual"
        return [
            Scenario(name: "turn_left_two_thirds_\(tag)", wave: "newport-6", goofy: false, right: false, options: game, seconds: 9, cam: assisted) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(80) }
                topTurn(p, at: 680)
                p.then { $0.hold(150) }
            },
            Scenario(name: "turn_right_two_thirds_\(tag)", wave: "newport-6", goofy: false, right: true, options: game, seconds: 9, cam: assisted) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(80) }
                topTurn(p, at: 680)
                p.then { $0.hold(150) }
            },
            Scenario(name: "turn_near_lip_\(tag)", wave: "newport-6", goofy: true, right: false, options: game, seconds: 9, cam: assisted) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(80) }
                topTurn(p, at: 860, push: 95)
                p.then { $0.hold(150) }
            },
        ]
    }

    /// Rides the barrel's line: small thumb corrections toward the tube's sweet spot, a pull back as the hollow comes.
    static func barrelLine(_ p: Player) {
        let cx = Self.cx, cy = Self.cy
        p.then { $0.to(cx, cy, 1); $0.hold(30) }
        func line(_ q: Player, _ brake: Double) -> ThumbPoint {
            let err = Double(idiv(q.sim.st.hF, 64) - q.sim.tubeSweet)
            return ThumbPoint(cx + max(-60, min(60, err * 0.9)), cy + brake)
        }
        p.then { pl in pl.follow = (60 * 30, { q in
            let near = q.sim.hollowAhead().map { $0.distance < mmToUnits(11000) } ?? false
            return line(q, q.sim.st.inTube == 0 && near && q.sim.barrelLength < mmToUnits(500) ? 80 : 0)
        }) }
    }

    /// Barrel camera (Jack, build 5: "the barrel cam still needs work"): while the rules have the surfer in the tube the
    /// shot must show the lip thrown over the rider, keep the rider readable (not a speck, not filling the screen) and
    /// keep the lens out of the water, in both stances.
    func testBarrelCameraKeepsLipOverRider() throws {
        for (wv, secs) in [("tube_lab", 10.0), ("generated/newport-s34", 28.0), ("newport-8@10", 30.0), ("newport-10@10", 30.0), ("newport-12@10", 30.0)] {
            for goofy in [true, false] {
                let name = "\(wv) \(goofy ? "bs" : "fs")"
                let rows = try film(Scenario(name: name, wave: wv, goofy: goofy, right: false, options: FreeOptions(freeMovement: false), seconds: secs, cam: true) { Self.barrelLine($0) }, into: nil)   // the Newport barrel camera with build 7 rules; free movement films its own barrels (FreeMovementFilmTests barrel_*)
                func n(_ r: [String: Any], _ k: String) -> Double { (r[k] as? Double) ?? Double(r[k] as? Int ?? 0) }
                // Every frame the rules count as tube must show the lip over the rider (review: count them all, not just
                // the settled shot); the rider-size check is for the settled shot only (camB > 0.9).
                let inTube = rows.filter { n($0, "inTube") == 1 }
                let tube = inTube.filter { n($0, "camB") > 0.9 }
                XCTAssertGreaterThan(tube.count, 10, "\(name): the line rider should get barrelled")
                let covered = inTube.filter { n($0, "covered") == 1 }.count
                XCTAssertGreaterThanOrEqual(Double(covered), Double(inTube.count) * 0.9, "\(name): lip over the rider \(covered)/\(inTube.count) tube frames")
                for r in tube {
                    let px = n(r, "riderPx")
                    XCTAssert((30...80).contains(px), "\(name) f\(r["f"]!): rider \(px) px in the barrel shot")
                }
                // Below the outer water surface is fine only inside the open hollow (the air under a thrown lip).
                for r in rows where n(r, "camIn") == 0 { XCTAssertGreaterThan(n(r, "camWater"), 0, "\(name) f\(r["f"]!): camera under the water") }
            }
        }
    }

    func testFilms() throws {
        guard let d = ProcessInfo.processInfo.environment["PLAYTEST_FILM"], !d.isEmpty else { throw XCTSkip("PLAYTEST_FILM not set") }
        let root = URL(fileURLWithPath: d)
        let only = ProcessInfo.processInfo.environment["PLAYTEST_FILM_ONLY"] ?? ""
        let cx = Self.cx, cy = Self.cy
        var all = Self.scenarios(assisted: true) + Self.scenarios(assisted: false)
        all += [
            Scenario(name: "1_hands_off", wave: "newport-6", goofy: false, right: false, options: FreeOptions(), seconds: 30, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(30); $0.liftNow() }             // the takeoff hand-off, then let go
            },
            Scenario(name: "0_thumb_resting_build5", wave: "newport-6", goofy: false, right: false, options: FreeOptions(ridingZone: false), seconds: 8, cam: false) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(60 * 10) }
            },
            Scenario(name: "0_thumb_resting", wave: "newport-6", goofy: false, right: false, options: FreeOptions(), seconds: 8, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(60 * 10) }
            },
            Scenario(name: "2_hold_back_build5", wave: "newport-6", goofy: false, right: false, options: FreeOptions(stall: false, ridingZone: false), seconds: 14, cam: false) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(90); $0.to(cx, cy + 90, 14); $0.hold(60 * 9); $0.to(cx, cy, 10); $0.hold(120) }
            },
            Scenario(name: "2_hold_back", wave: "newport-6", goofy: false, right: false, options: FreeOptions(), seconds: 14, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(90); $0.to(cx, cy + 90, 14); $0.hold(60 * 9); $0.to(cx, cy, 10); $0.hold(120) }
            },
            Scenario(name: "3_stall_into_barrel", wave: "tube_lab", goofy: true, right: false, options: FreeOptions(), seconds: 16, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(30) }
                // Ride the barrel's line (small thumb corrections toward it), pull the thumb down as the hollow section
                // comes so the pocket catches up, and keep the line inside.
                func line(_ q: Player, _ brake: Double) -> ThumbPoint {
                    let err = Double(idiv(q.sim.st.hF, 64) - q.sim.tubeSweet)
                    return ThumbPoint(cx + max(-60, min(60, err * 0.9)), cy + brake)
                }
                p.then { pl in pl.follow = (60 * 20, { q in
                    let near = q.sim.hollowAhead().map { $0.distance < mmToUnits(11000) } ?? false
                    return line(q, q.sim.st.inTube == 0 && near && q.sim.barrelLength < mmToUnits(500) ? 80 : 0)
                }) }
            },
            Scenario(name: "6_weak_turn", wave: "newport-6", goofy: false, right: false, options: FreeOptions(), seconds: 7, cam: true) { p in
                // Little speed, a shallow climb and an early flick: a check turn.
                p.then { $0.to(cx, cy, 1); $0.hold(80) }
                p.waitUntil { $0.st.mode == .ride }
                p.then { $0.to(cx - 35, cy, 12) }
                p.waitUntil { idiv($0.st.hF, 64) >= 560 && normAng($0.st.ang) > 30 }
                p.then { $0.to(cx - 35 + 140, cy, 6) }
                p.waitUntil { $0.st.mode == .ride && $0.st.setupT == 0 }
                p.then { $0.to(cx, cy, 10); $0.hold(120) }
            },
            Scenario(name: "6_powerful_turn", wave: "newport-6", goofy: false, right: false, options: FreeOptions(), seconds: 9, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(80) }
                // Deep bottom turn for speed, a vertical climb and the flick: the turn hits the lip.
                Self.topTurn(p, at: 700, push: 85, flick: 170)
                p.then { $0.hold(150) }
            },
            Scenario(name: "9_consecutive", wave: "newport-6", goofy: false, right: false, options: FreeOptions(), seconds: 16, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(80) }
                Self.topTurn(p, at: 680)
                p.then { $0.hold(30) }
                Self.topTurn(p, at: 700, push: 80)
                p.then { $0.hold(30) }
                Self.topTurn(p, at: 680, push: 70)
                p.then { $0.hold(150) }
            },
        ]
        // Pocket and wave relationship (2026-12-10): the riding zone against build 5's spacing.
        let build5 = FreeOptions(ridingZone: false)
        func pump(_ p: Player, strokes: Int) {
            p.then { pl in for _ in 0..<strokes { pl.to(cx - 32, cy, 18); pl.to(cx + 32, cy, 18) }; pl.to(cx, cy, 9) }
        }
        for (tag, o, cam) in [("", FreeOptions(), true), ("_build5", build5, false)] {
            all += [
                Scenario(name: "z_pumping\(tag)", wave: "newport-6", goofy: false, right: false, options: o, seconds: 16, cam: cam) { p in
                    p.then { $0.to(cx, cy, 1); $0.hold(60) }
                    pump(p, strokes: 22)
                    p.then { $0.hold(120) }
                },
                Scenario(name: "z_pump_then_turn\(tag)", wave: "newport-6", goofy: false, right: false, options: o, seconds: 13, cam: cam) { p in
                    p.then { $0.to(cx, cy, 1); $0.hold(60) }
                    pump(p, strokes: 8)
                    Self.topTurn(p, at: 680)
                    p.then { $0.hold(180) }
                },
                Scenario(name: "z_return\(tag)", wave: "newport-6", goofy: false, right: false, options: o, seconds: 14, cam: cam) { p in
                    // Run out onto the shoulder (drop and drive), then relax: the pocket comes back to the board.
                    p.then { $0.to(cx, cy, 1); $0.hold(120) }
                    p.then { $0.to(cx + 60, cy, 10); $0.hold(50); $0.to(cx - 45, cy, 14); $0.hold(40); $0.to(cx + 60, cy, 14); $0.hold(50); $0.to(cx - 30, cy, 14); $0.hold(30); $0.to(cx, cy, 12); $0.hold(60 * 8) }
                },
            ]
        }
        // Barrel camera (game feel, 2026-12-10): the same "ride the barrel's line" player on the test barrel both ways and
        // on generated Newport waves from 6 to 12 ft, for before/after framing.
        let barrel = Self.barrelLine
        for (wv, secs) in [("tube_lab", 16.0), ("generated/newport-s34", 30.0), ("newport-8@10", 30.0), ("newport-10@10", 30.0), ("newport-12@10", 30.0)] {
            for goofy in [true, false] {
                let tag = wv.replacingOccurrences(of: "generated/", with: "").replacingOccurrences(of: "@", with: "s")
                all.append(Scenario(name: "b_\(tag)_\(goofy ? "bs" : "fs")", wave: wv, goofy: goofy, right: false, options: FreeOptions(), seconds: secs, cam: true) { p in barrel(p) })
            }
        }
        for ft in [4, 12] {
            all.append(Scenario(name: "z_size_\(ft)ft", wave: "newport-\(ft)", goofy: false, right: false, options: FreeOptions(), seconds: 15, cam: true) { p in
                p.then { $0.to(cx, cy, 1); $0.hold(240) }
                Self.topTurn(p, at: 680)
                p.then { $0.hold(60); $0.to(cx, cy + 90, 14); $0.hold(240); $0.to(cx, cy, 10); $0.hold(180) }
            })
        }
        // PLAYTEST_SHOTS=behind,ahead,shoulder,mouth films each chosen scenario once per barrel shot (NAME~shot).
        let shots = (ProcessInfo.processInfo.environment["PLAYTEST_SHOTS"] ?? "").split(separator: ",").compactMap { RideScene.BarrelShot(rawValue: String($0)) }
        defer { RideScene.barrelShot = .hybrid }
        for s in all where only.isEmpty || only.split(separator: ",").contains(where: { s.name.contains($0) }) {
            if shots.isEmpty { try film(s, into: root); continue }
            for shot in shots {
                RideScene.barrelShot = shot
                try film(Scenario(name: "\(s.name)~\(shot.rawValue)", wave: s.wave, goofy: s.goofy, right: s.right, options: s.options, seconds: s.seconds, cam: s.cam, pocket: s.pocket, script: s.script), into: root)
            }
        }
    }
}
