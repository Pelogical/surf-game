// QA (gameplay lab, PR 66): films the lab's intermediate carver, a closed-loop phone-thumb player, on the waves where
// it falls while covered, through the app's own renderer, for before/after camera clips on identical inputs.
// LAB_FILM=dir. The ride (wave, board) is the lab's; the camera is whatever this branch draws.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

extension PlaytestFilmTests {
    /// The lab's intermediate profile: every 10 ticks it decides where the thumb goes (carve bottom to top, pull back
    /// to brake when far ahead of the white water); the thumb travels there at 8 pt a tick. Ride-space points.
    static func intermediate(_ p: Player) {
        let home = ThumbPoint(195, 620)
        var pos = home, target = home
        p.then { $0.to(home.x, home.y, 1) }
        p.then { pl in pl.follow = (60 * 120, { q in
            let st = q.sim.st, h = idiv(st.hF, 64), gap = unitsToMm(st.s - st.foam), climbing = normAng(st.ang) > 0
            if st.tick % 10 == 0 {
                if gap > 10_000 { target = ThumbPoint(home.x, home.y + 60) }
                else if climbing { target = ThumbPoint(home.x + (h > 720 ? 60 : -60), home.y) }
                else { target = ThumbPoint(home.x + (h < 300 ? -60 : 60), home.y) }
            }
            let dx = target.x - pos.x, dy = target.y - pos.y, d = (dx * dx + dy * dy).squareRoot()
            if d > 0 { let k = min(1, 8 / d); pos = ThumbPoint(pos.x + dx * k, pos.y + dy * k) }
            return pos
        }) }
    }

    func labWave(_ shape: String, ft: Int, seed: Int) throws -> Wave {
        let mm = ft * 3048 / 10 / 100 * 100
        if shape == "newport" {
            let b = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
            return WaveGen.generate(breakId: "newport", gen: b.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: mm)
        }
        let D = try WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
        return WaveDesign.compose(D, seed: seed, heightMm: mm, tier: "set", condition: "clean_overhead", personality: shape)
    }

    /// Barrel acceptance pilot (Jack's barrel overhaul, section 6): what a player does around a barrel, in ride-space
    /// thumb points, reading only the screen (height, the hollow coming, covered, the tube line). Steps:
    /// line = steer toward the tube line; stall = pull back as a hollow section comes; deep = pull back once inside;
    /// drive = aim a little down the face once inside (toward the exit); fullBrake = pull all the way back inside and hold; turn = after the exit, bottom turn then a top
    /// turn flick; neutral = thumb resting still all ride.
    struct Pilot { var line = true, stall = false, deep = false, drive = false, turn = false, neutral = false, fullBrake = false }

    static func barrelPilot(_ p: Player, _ c: Pilot) {
        let cx = 195.0, cy = 600.0
        var pos = ThumbPoint(cx, cy), tubeT = 0, exited = -1, turnStep = 0
        p.then { $0.to(cx, cy, 1) }
        if c.neutral { p.then { $0.hold(60 * 120) }; return }
        p.then { pl in pl.follow = (60 * 120, { q in
            let st = q.sim.st, h = idiv(st.hF, 64), inTube = st.inTube != 0
            if inTube { tubeT += 1 } else if tubeT > 0 && exited < 0 { exited = st.tick }
            var target = ThumbPoint(cx + max(-60, min(60, Double(h - 600) * 0.15)), cy)          // hold mid-face
            let near = q.sim.hollowAhead().map { $0.distance < mmToUnits(c.stall ? 11_000 : 30_000) } ?? false
            if (near || inTube) && c.line {
                target = ThumbPoint(cx + max(-60, min(60, Double(h - q.sim.tubeSweet) * 0.9)), cy)
                if c.stall && !inTube && near { target.y = cy + 80 }
                if inTube && c.deep && tubeT < 75 { target.y = cy + 57 }                       // about half a pull: deeper
                if inTube && c.fullBrake { target.y = cy + 100 }                                 // full pull, held: too deep
                if inTube && c.drive && tubeT > 45 { target.x += 25 }
            }
            if c.turn && exited >= 0 && !inTube {
                let since = st.tick - exited
                if turnStep == 0 { target = ThumbPoint(cx + 55, cy); if h < 260 || since > 120 { turnStep = 1 } }
                else if turnStep == 1 { target = ThumbPoint(cx - 70, cy); if h > 680 && normAng(st.ang) > 30 { turnStep = 2 } }
                else if turnStep < 6 { turnStep += 1; pos = ThumbPoint(pos.x + 40, cy); return pos }     // the flick: 160 pt in 4 ticks
                else { target = ThumbPoint(cx + 12, cy) }
            }
            let dx = target.x - pos.x, dy = target.y - pos.y, d = (dx * dx + dy * dy).squareRoot()
            if d > 0 { let k = min(1, 8 / d); pos = ThumbPoint(pos.x + dx * k, pos.y + dy * k) }
            return pos
        }) }
    }

    /// LAB_FILM=dir LAB_SET=barrel: the barrel acceptance rides. Same seeds and scripts on every build, so any two
    /// builds compare on identical inputs. Waves: composer fast_hollow and double_barrel (barrels after the takeoff; barrel_first's barrel comes in the first 4.5 s and is never scored) at 7-8 ft and 11 ft.
    func testBarrelAcceptanceFilms() throws {
        guard let d = ProcessInfo.processInfo.environment["LAB_FILM"], !d.isEmpty,
              ProcessInfo.processInfo.environment["LAB_SET"] == "barrel" else { throw XCTSkip("LAB_FILM and LAB_SET=barrel") }
        // LAB_SHOT_HOOK: on a branch with RideScene.barrelShot, tools/playtest-film/lab_shot.sh patches in LAB_SHOT=case.
        let only = ProcessInfo.processInfo.environment["LAB_ONLY"] ?? ""
        let boards = try BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
        // name, shape, ft, seed, goofy, right, pilot
        let set: [(String, String, Int, Int, Bool, Bool, Pilot)] = [
            ("01_neutral_trim_fs_left_7ft", "fast_hollow", 7, 21, true, false, Pilot(line: false, neutral: true)),
            ("02_stall_in_fs_left_7ft", "fast_hollow", 7, 21, true, false, Pilot(stall: true)),
            ("03_shallow_bs_left_7ft", "fast_hollow", 7, 22, false, false, Pilot()),
            ("04_deep_bs_left_7ft", "fast_hollow", 7, 22, false, false, Pilot(stall: true, deep: true)),
            ("05_drive_to_exit_fs_right_7ft", "fast_hollow", 7, 23, false, true, Pilot(stall: true, drive: true)),
            ("06_exit_into_turn_bs_right_7ft", "fast_hollow", 7, 23, true, true, Pilot(stall: true, drive: true, turn: true)),
            ("07_neutral_trim_bs_right_11ft", "fast_hollow", 11, 24, true, true, Pilot(line: false, neutral: true)),
            ("08_stall_in_fs_right_11ft", "fast_hollow", 11, 24, false, true, Pilot(stall: true)),
            ("09_deep_fs_left_11ft", "fast_hollow", 11, 25, true, false, Pilot(stall: true, deep: true)),
            ("10_two_barrels_bs_left_8ft", "double_barrel", 8, 26, false, false, Pilot(stall: true)),
            ("11_two_barrels_fs_right_11ft", "double_barrel", 11, 27, false, true, Pilot(stall: true, drive: true)),
            ("12_wipeout_too_deep_fs_left_8ft", "barrel_first", 8, 70_001, true, false, Pilot(stall: true, fullBrake: true)),
        ]
        for (name, shape, ft, seed, goofy, right, pilot) in set where only.isEmpty || name.contains(only) {
            let w = try labWave(shape, ft: ft, seed: seed)
            let sim = try FreeSim(content: try content.riding(boards["shortboard"]!, wave: w), wave: w, options: FreeOptions())
            try filmLab(Scenario(name: name, wave: shape, goofy: goofy, right: right, options: FreeOptions(), seconds: 60, cam: true) { Self.barrelPilot($0, pilot) },
                        wave: w, sim: sim, into: URL(fileURLWithPath: d))
        }
    }

    func testLabFilms() throws {
        guard let d = ProcessInfo.processInfo.environment["LAB_FILM"], !d.isEmpty else { throw XCTSkip("LAB_FILM not set") }
        let boards = try BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
        // LAB_SHOT_HOOK
        let cases: [(String, Int, Int, Bool, Bool)] = [   // shape, ft, seed, goofy, right
            ("newport", 8, 11, false, false), ("mixed", 11, 11, true, true), ("double_barrel", 8, 12, false, false), ("double_barrel", 11, 70_001, true, true),
        ]
        for (shape, ft, seed, goofy, right) in cases {
            let w = try labWave(shape, ft: ft, seed: seed)
            let sim = try FreeSim(content: try content.riding(boards["shortboard"]!, wave: w), wave: w, options: FreeOptions())
            let name = "intermediate-\(shape)-\(ft)ft-s\(seed)-\(right ? "right" : "left")"
            try filmLab(Scenario(name: name, wave: shape, goofy: goofy, right: right, options: FreeOptions(), seconds: 40, cam: true) { Self.intermediate($0) },
                        wave: w, sim: sim, into: URL(fileURLWithPath: d))
        }
    }

    @discardableResult
    func filmLab(_ sc0: Scenario, wave w: Wave, sim: FreeSim, into root: URL?) throws -> [[String: Any]] {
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
                     barrelSpanMm: span, to: sc, dt: 1 / fps)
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
                "camB": sc.rs.tube, "camIn": sc.rs.camInHollow ? 1 : 0, "camF": sc.camS.F, "camBack": sc.camS.candBack ?? -1,
                "camHead": len(sc.camS.p - V3(sc.rs.p.x, sc.rs.p.y + 0.9, sc.rs.p.z)), "riderPx": sc.riderScale,
                "lipAbove": sc.underside(sc.rs.p.x, sc.rs.p.z).map { $0 - sc.rs.p.y } ?? -1, "covered": sc.ts.now.covered ? 1 : 0,
                "inTube": st.inTube != 0 ? 1 : 0, "riderHidden": { () -> Int in   // approximate: line of sight from the camera to head and hip through the rules' hollow
                    let P = sc.rs.p, head = V3(P.x, P.y + sc.rs.headH * 0.85, P.z), hip = V3(P.x, P.y + sc.rs.headH * 0.45, P.z)
                    return sc.clearLine(sc.camS.p, head, 0.02) || sc.clearLine(sc.camS.p, hip, 0.02) ? 0 : 1 }(), "camWater": sc.camS.p.y - sc.waterTop(sc.camS.p.x, sc.camS.p.z),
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
}
