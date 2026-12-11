// Contact frames of the approved look, written as PNGs when RIDE_SNAPSHOTS names a folder (CI uploads it), so the
// look can be checked without a Mac: the takeoff, recorded rides through the real rules, and barrels both ways.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

enum PNG {
    static var crcTable: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }
    static func crc(_ d: [UInt8]) -> UInt32 { var c: UInt32 = 0xFFFF_FFFF; for b in d { c = crcTable[Int((c ^ UInt32(b)) & 255)] ^ (c >> 8) }; return c ^ 0xFFFF_FFFF }
    static func be(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8((v >> 16) & 255), UInt8((v >> 8) & 255), UInt8(v & 255)] }
    static func chunk(_ type: String, _ data: [UInt8]) -> [UInt8] {
        let t = Array(type.utf8)
        return be(UInt32(data.count)) + t + data + be(crc(t + data))
    }
    static func zlibStored(_ raw: [UInt8]) -> [UInt8] {
        var z: [UInt8] = [0x78, 0x01]
        var i = 0
        while i < raw.count {
            let n = min(65535, raw.count - i), last: UInt8 = i + n >= raw.count ? 1 : 0
            z += [last, UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8((~n >> 8) & 255)]
            z += raw[i..<(i + n)]
            i += n
        }
        var a: UInt32 = 1, b: UInt32 = 0
        for v in raw { a = (a + UInt32(v)) % 65521; b = (b + a) % 65521 }
        return z + be((b << 16) | a)
    }
    /// 8-bit indexed colour.
    static func encodeIndexed(_ idx: [UInt8], palette: [UInt8], w: Int, h: Int) -> Data {
        var raw: [UInt8] = []
        raw.reserveCapacity((w + 1) * h)
        for y in 0..<h { raw.append(0); raw += idx[(y * w)..<((y + 1) * w)] }
        let ihdr = be(UInt32(w)) + be(UInt32(h)) + [8, 3, 0, 0, 0]
        return Data([137, 80, 78, 71, 13, 10, 26, 10] + chunk("IHDR", ihdr) + chunk("PLTE", palette) + chunk("IDAT", zlibStored(raw)) + chunk("IEND", []))
    }
    /// RGBA, stored (uncompressed) deflate: fine for a few hundred small frames.
    static func encode(rgba: [UInt8], w: Int, h: Int) -> Data {
        var raw: [UInt8] = []
        raw.reserveCapacity((w * 4 + 1) * h)
        for y in 0..<h { raw.append(0); raw += rgba[(y * w * 4)..<((y + 1) * w * 4)] }
        var z: [UInt8] = [0x78, 0x01]
        var i = 0
        while i < raw.count {
            let n = min(65535, raw.count - i), last: UInt8 = i + n >= raw.count ? 1 : 0
            z += [last, UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8((~n >> 8) & 255)]
            z += raw[i..<(i + n)]
            i += n
        }
        var a: UInt32 = 1, b: UInt32 = 0
        for v in raw { a = (a + UInt32(v)) % 65521; b = (b + a) % 65521 }
        z += be((b << 16) | a)
        let ihdr = be(UInt32(w)) + be(UInt32(h)) + [8, 6, 0, 0, 0]
        return Data([137, 80, 78, 71, 13, 10, 26, 10] + chunk("IHDR", ihdr) + chunk("IDAT", z) + chunk("IEND", []))
    }
}

final class SnapshotTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()
    var dir: URL?

    override func setUp() {
        if let d = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS"], !d.isEmpty {
            dir = URL(fileURLWithPath: d)
            try? FileManager.default.createDirectory(at: dir!, withIntermediateDirectories: true)
        }
    }

    /// Writes the scene at 1x as an indexed PNG, and prints it base64 in the log between markers (CI artifacts may
    /// not be reachable; the log is), for tools/ride-snapshots/pull.py to rebuild.
    func snap(_ sc: RideScene, _ name: String) {
        guard let dir else { return }
        // A manual run can ask for only some frames (swift-core input `snapshots`): printing every frame takes minutes.
        if let only = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS_ONLY"], !only.isEmpty, !name.contains(only) { return }
        let w = World.W, h = World.H
        let buf = sc.world.buf
        var pal: [UInt32: UInt8] = [:], plte: [UInt8] = [], idx = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let c = UInt32(buf[i * 4]) << 16 | UInt32(buf[i * 4 + 1]) << 8 | UInt32(buf[i * 4 + 2])
            if let k = pal[c] { idx[i] = k; continue }
            if pal.count == 256 { idx[i] = 0; continue }
            let k = UInt8(pal.count); pal[c] = k; idx[i] = k
            plte += [UInt8(c >> 16), UInt8((c >> 8) & 255), UInt8(c & 255)]
        }
        let png = PNG.encodeIndexed(idx, palette: plte, w: w, h: h)
        try? png.write(to: dir.appendingPathComponent(name + ".png"))
        print("SNAPSHOT-BEGIN \(name)\n\(png.base64EncodedString())\nSNAPSHOT-END")
    }

    func testTakeoffFrames() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let cfg = try WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))
        for (ft, hollow) in [(4.0, 0.0), (5.6, 1.0)] {
            let sc = RideScene()
            sc.world.setSize(ft); sc.world.Xb = 0; sc.rs.X = 0.6 * sc.world.LP
            if hollow > 0 { sc.world.hollowAt = { _ in hollow } }
            var t = TakeoffInput()
            let dt = 1.0 / 30
            t.arriveIn = 3.5
            let tag = "takeoff_\(Int(ft * 10))ft"
            for i in 0..<20 { t.phaseT += dt; t.arriveIn -= dt; sc.takeoffFrame(dt: dt, t, cams: cfg.camera); if i == 19 { snap(sc, "\(tag)_1_seated") } }
            t.phase = .turning; t.phaseT = 0
            for i in 0..<14 { t.phaseT += dt; t.arriveIn -= dt; sc.takeoffFrame(dt: dt, t, cams: cfg.camera); if i == 7 { snap(sc, "\(tag)_2_turning") } }
            t.phase = .paddling; t.phaseT = 0
            for i in 0..<40 {
                t.phaseT += dt; t.arriveIn -= dt
                if i % 9 == 0 { t.strokes += 1; t.sinceStroke = 0 } else { t.sinceStroke = (t.sinceStroke ?? 0) + dt }
                t.speed = min(1, Double(i) / 40)
                sc.takeoffFrame(dt: dt, t, cams: cfg.camera)
                if i == 20 || i == 39 { snap(sc, "\(tag)_3_paddle_\(i)") }
            }
            t.phase = .popping; t.phaseT = 0
            for i in 0..<14 { t.phaseT += dt; sc.takeoffFrame(dt: dt, t, cams: cfg.camera); if i == 4 || i == 13 { snap(sc, "\(tag)_4_pop_\(i)") } }
        }
    }

    /// The wipeout (review fix, rc 3d3befb): over the top (high on the face) and lower down, every 0.1 s.
    func testWipeoutFrames() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        for s0 in [0.2, 0.6] {
            let sc = ReviewFixTests.wipeScene(s: s0)
            var t = 0.0, k = 0
            while t < 1.25 {
                t += 1.0 / 60; k += 1
                sc.rs.wipe = t; sc.placeOnFace(); sc.frame(dt: 1.0 / 60, body: BodyCommand())
                if k % 6 == 0 { snap(sc, String(format: "wipe_s%02d_%03d", Int(s0 * 10), k)) }
            }
        }
    }

    func testOutfits() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let fits: [(String, [[String: String]])] = [
            ("base", []),
            ("hibiscus_rash_cap", [["shorts": "mid", "shortsCol": "navy", "pat": "hibiscus", "accCol": "coral", "acc2Col": "gold"], ["top": "rash", "topCol": "sky", "topPat": "waves", "accCol": "white"], ["head": "cap", "hatCol": "red"]]),
            ("fullsuit_flames_hood", [["suit": "full", "suitCol": "black", "panelCol": "red", "suitPat": "flames", "accCol": "orange", "acc2Col": "gold"], ["head": "hood", "hatCol": "black"]]),
            ("spring_prism", [["suit": "spring", "suitCol": "violet", "panelCol": "cyan", "suitPat": "prism", "accCol": "cyan", "acc2Col": "magenta"]]),
        ]
        for (name, looks) in fits {
            let sc = RideScene()
            sc.world.setSize(4.6); sc.world.Xb = 0
            sc.rs.X = 3; sc.rs.s = 0.45; sc.rs.psi = 4; sc.rs.phi = 4; sc.rs.v = sc.world.PEEL
            sc.look = RigLook.wearing(looks, hair: "long", hairCol: "hairBlond", skin: "skinOlive")
            sc.placeOnFace()
            for _ in 0..<30 { sc.frame(dt: 1.0 / 60, body: BodyCommand()) }
            snap(sc, "outfit_\(name)")
        }
    }

    /// Rhythm pumping at full frame rate (30 fps here), for checking the pump cycle at normal speed: one second of trim,
    /// small steady pumps, then a bottom turn and a flicked top turn. Frontside on a right, then backside (shorter).
    /// tools/ride-snapshots/pull.py rebuilds them; ffmpeg -framerate 30 -i pump_fs_%04d.png makes the clip.
    func testPumpSequenceFrames() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        for (tag, goofy, ticks, rhythm) in [("fs", false, 60 + 300 + 60, true), ("bs", true, 60 + 240, true), ("fs_before", false, 60 + 300 + 60, false)] {
            let sim = try FreeSim(content: content, wave: wave, options: FreeOptions(rhythmPump: rhythm))
            let sc = RideScene()
            sc.stance = goofy ? .goofy : .regular
            var ad = RideAdapter()
            var n = 0, flicked = false
            for t in 0..<ticks where sim.st.mode != .done {
                var inp = FreeInput(steer: 0, thumb: 1)
                if t >= 60 && t < 360 { inp.steer = Int((16 * sin(Double.pi * Double(t - 60) / 18)).rounded()) }
                if t >= 360 { inp.steer = t < 385 ? 90 : -70 }
                if t >= 385 && !flicked && sim.st.h >= 560 && normAng(sim.st.ang) >= 40 { inp.swipe = 2; flicked = true }
                _ = sim.step(inp)
                if t % 2 == 1 {
                    ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: false, barrelAhead: false, fell: false, fallT: 0, to: sc, dt: 2.0 / 60)
                    sc.frame(dt: 2.0 / 60, body: ad.body)
                    if t >= 50 { n += 1; snap(sc, String(format: "pump_%@_%04d", tag, n)) }
                }
            }
            print(String(format: "pump sequence %@: %d frames, pumps %d, end v %d mom %.0f%%", tag, n, sim.st.nPumps, sim.st.v, Double(sim.st.mom) / 655.36))
        }
    }

    func testRecordedRideFrames() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        for (name, goofy, every) in [("owner_b_ride3", false, 40), ("barrel_clean", true, 30), ("thumb_airs", false, 50), ("barrel_fall_high", false, 20)] {
            let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
            let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
            let sim = try FreeSim(content: content, wave: wave, options: FreeOptions(waveLife: false))   // fixture inputs from the reference rules
            let sc = RideScene()
            try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")))
            sc.stance = goofy ? .goofy : .regular
            var ad = RideAdapter()
            var fallT = 0.0
            for (t, rec) in (fx["inputs"] as! [[Any]]).enumerated() {
                let inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                    drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
                if sim.st.mode != .done { _ = sim.step(inp) } else { fallT += 1.0 / 60 }
                if t % 2 == 1 {
                    let fell = sim.st.mode == .done && sim.outcome != "completed"
                    ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                             fell: fell, fallT: fallT, barrelSpanMm: sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) },
                             to: sc, dt: 2.0 / 60)
                    sc.frame(dt: 2.0 / 60, body: ad.body)
                    if (t / 2) % every == 0 || (sim.st.inTube != 0 && (t / 2) % 8 == 0) || (fell && (t / 2) % 4 == 0) {
                        snap(sc, String(format: "ride_%@_%@_%04d", name, goofy ? "goofy" : "regular", t) + (sim.st.inTube != 0 ? "_tube" : fell ? "_wipe" : ""))
                    }
                }
                if fallT > 1.5 { break }
            }
        }
    }

    /// Wave design (workstream 02): composed waves ridden by a carving bot through the real rules, drawn twice from the
    /// same state: with the section looks (WaveShape) and without (the approved wave as it was). Names *_design / *_plain.
    func testWaveDesignFrames() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let D = try WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
        for id in ["showcase_airs", "first_wave", "showcase_barrels", "compare_standard"] {
            let wave = WaveDesign.curated(D, id)!
            let sim = try FreeSim(content: content, wave: wave)
            let scenes = [RideScene(), RideScene(), RideScene()]   // design, plain, design + readable crest
            for sc in scenes { try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json"))) }
            scenes[0].world.shape = WaveShape(wave: wave, design: D)
            scenes[2].world.shape = WaveShape(wave: wave, design: D); scenes[2].world.readableCrest = true
            XCTAssertNotNil(scenes[0].world.shape, id)
            var ads = [RideAdapter(), RideAdapter(), RideAdapter()]
            for t in 0..<(60 * 60) where sim.st.mode != .done {
                let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 750
                _ = sim.step(FreeInput(steer: down ? 70 : -70, thumb: 1))
                guard t % 2 == 1 else { continue }
                let span: (Int, Int)? = sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) }
                for k in 0..<3 {
                    ads[k].apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                                 fell: false, fallT: 0, barrelSpanMm: span, to: scenes[k], dt: 2.0 / 60)
                    scenes[k].frame(dt: 2.0 / 60, body: ads[k].body)
                }
                if (t / 2) % 75 == 0 {
                    let fmm = unitsToMm(sim.st.foam)
                    let sec = wave.sections.last { $0.startMm <= fmm }?.design ?? "-"
                    let tag = String(format: "wd_%@_%04d_%@", id, t, sec)
                    snap(scenes[0], tag + "_design"); snap(scenes[1], tag + "_plain"); snap(scenes[2], tag + "_crest")
                }
            }
        }
    }

    /// The takeoff cutscene into the first seconds of the ride, frontside and backside, on standard and set waves.
    func testCutsceneFrames() throws {
        guard dir != nil else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        for (ft, goofy) in [(5.0, false), (7.0, false), (7.0, true), (10.0, false), (11.5, true)] {
            var n = 0
            let tag = String(format: "cutscene_%02dft_%@", Int(ft), goofy ? "bs" : "fs")
            try TakeoffTests.cutsceneThenRide(ft: ft, goofy: goofy, rideSeconds: 1.6) { sc, t, inCut in
                if n % 4 == 0 { snap(sc, String(format: "%@_%03d_%@", tag, n, inCut ? "cut" : "ride")) }
                n += 1
            }
        }
    }
}
