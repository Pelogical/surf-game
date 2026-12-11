import XCTest
import SurfCore
@testable import SurfRide

/// The maneuver camera ("surf drone"): moves are framed by the rules' own clock, strength follows power, the barrel
/// camera always wins, it never clips into the water or loses the rider, and it always comes back to the chase camera.
/// Recorded rides (tests/fixtures/free) give real turns, airs and a barrel. DRONE| lines are the numbers for the PR.
final class DroneCameraTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    // MARK: the layer on its own

    func cue(_ k: DroneCue.Kind, t: Int, swing: Int = 40, dur: Int = 52, tier: Int = 1) -> DroneCue {
        var c = DroneCue(); c.kind = k; c.t = t; c.swing = swing; c.dur = dur; c.tier = tier; return c
    }

    /// Plays one move of `ticks` (60 Hz) and then `after` seconds of plain riding; returns the peak offset and the
    /// offset left at the end.
    func playMove(_ d: inout DroneCamera, _ k: DroneCue.Kind, power: Double?, swing: Int = 40, regather: Int = 12, after: Double = 2.5,
                  barrel: Double = 0, phases: inout [DroneCamera.Phase]) -> (peak: Double, end: Double) {
        let dt = 1.0 / 60
        var peak = 0.0
        if let p = power { d.note(power: p, air: k == .air) }
        for t in 0...(swing + regather) {
            var c = cue(k, t: t, swing: swing, dur: swing + regather)
            if k == .air { c = DroneCue(); c.kind = .air; c.airH = 1.8 * sin(Double.pi * Double(t) / Double(swing + regather)); c.airSpin = Double(t) * 4 }
            let o = d.step(c, barrel: barrel, barrelSoon: false, safe: true, dt: dt)
            peak = max(peak, o.magnitude); if phases.last != d.phase { phases.append(d.phase) }
        }
        var left = after
        while left > 0 {
            let o = d.step(DroneCue(), barrel: barrel, barrelSoon: false, safe: true, dt: dt)
            peak = max(peak, o.magnitude); if phases.last != d.phase { phases.append(d.phase) }
            left -= dt
        }
        return (peak, d.offset.magnitude)
    }

    func testPhasesFollowTheMoveAndComeBack() {
        var d = DroneCamera(), ph: [DroneCamera.Phase] = []
        let r = playMove(&d, .top, power: 0.9, after: 3.5, phases: &ph)
        XCTAssertEqual(Array(ph.prefix(4)), [.anticipation, .execution, .hold, .returning], "phases \(ph)")
        XCTAssertGreaterThan(r.peak, 5, "a powerful top turn moves the camera")
        XCTAssertLessThan(r.end, 0.05, "and it comes back to the chase camera")
        XCTAssertEqual(d.phase, .idle)
    }

    func testWeakMovesAreSubtlePowerfulOnesDramatic() {
        var a = DroneCamera(), b = DroneCamera(), ph: [DroneCamera.Phase] = []
        let weak = playMove(&a, .top, power: 0.15, phases: &ph).peak, strong = playMove(&b, .top, power: 0.95, phases: &ph).peak
        print(String(format: "DRONE| top turn peak offset: weak (power 0.15) %.2f, powerful (0.95) %.2f", weak, strong))
        XCTAssertLessThan(weak, strong * 0.2)
        XCTAssertGreaterThan(weak, 0, "weak moves still get a touch")
    }

    func testTopTurnGoesLowCloserAndShoreward() {
        var d = DroneCamera()
        d.note(power: 1, air: false)
        for t in 0...40 { _ = d.step(cue(.top, t: t), barrel: 0, barrelSoon: false, safe: true, dt: 1.0 / 60) }
        let o = d.offset
        XCTAssertLessThan(o.dist, 0, "closer"); XCTAssertLessThan(o.height, 0, "lower"); XCTAssertGreaterThan(o.shore, 0, "toward the beach")
        XCTAssertGreaterThan(o.aimY, 0, "looking up at the lip")
    }

    func testBarrelAlwaysWins() {
        var d = DroneCamera(), ph: [DroneCamera.Phase] = []
        _ = playMove(&d, .bottom, power: 1, after: 0, phases: &ph)
        let before = d.offset.magnitude
        for _ in 0..<30 { _ = d.step(cue(.bottom, t: 60, swing: 40, dur: 52), barrel: 0, barrelSoon: true, safe: true, dt: 1.0 / 60) }
        print(String(format: "DRONE| barrel forecast: offset %.2f -> %.2f in 0.5 s", before, d.offset.magnitude))
        XCTAssertLessThan(d.offset.magnitude, before * 0.2, "a barrel coming clears the drone out of the way")
        var e = DroneCamera()
        let inTube = playMove(&e, .top, power: 1, barrel: 1, phases: &ph).peak
        XCTAssertLessThan(inTube, 0.01, "nothing moves inside the barrel")
    }

    func testConsecutiveMovesBlendWithoutSnapping() {
        var d = DroneCamera()
        d.note(power: 0.9, air: false)
        let dt = 1.0 / 60
        var last = DroneOffset(), maxJump = 0.0
        // bottom turn straight into a top turn, the way a rider links them
        for t in 0...52 { let o = d.step(cue(.bottom, t: t), barrel: 0, barrelSoon: false, safe: true, dt: dt); maxJump = max(maxJump, abs(o.magnitude - last.magnitude)); last = o }
        d.note(power: 0.9, air: false)
        for t in 0...52 { let o = d.step(cue(.top, t: t), barrel: 0, barrelSoon: false, safe: true, dt: dt); maxJump = max(maxJump, abs(o.magnitude - last.magnitude)); last = o }
        print(String(format: "DRONE| bottom -> top linked: largest change in one frame %.3f (offset units)", maxJump))
        XCTAssertLessThan(maxJump, 0.6, "no snap between linked moves")
    }

    func testAirScalesWithHeight() {
        var a = DroneCamera(), b = DroneCamera(), ph: [DroneCamera.Phase] = []
        let dt = 1.0 / 60
        for (h, d) in [(0.4, 0), (2.2, 1)] {
            var cam = d == 0 ? a : b
            cam.note(power: 0.7, air: true)
            for t in 0...50 { var c = DroneCue(); c.kind = .air; c.airH = h * sin(Double.pi * Double(t) / 50); _ = cam.step(c, barrel: 0, barrelSoon: false, safe: true, dt: dt) }
            if d == 0 { a = cam } else { b = cam }
        }
        _ = ph
        XCTAssertGreaterThan(b.offset.magnitude, a.offset.magnitude, "a bigger air gets a bigger treatment")
        XCTAssertGreaterThan(b.offset.dist, a.offset.dist, "and the camera keeps more room for the landing")
    }

    // MARK: on recorded rides

    struct Frame { var cam: Camera; var tube: Double; var kind: DroneCue.Kind; var phase: DroneCamera.Phase; var off: Double; var inFrame: Bool; var clear: Double; var air: Bool; var wipe: Bool }

    func ride(_ name: String, drone: Bool, tuning: DroneTuning = .standard) throws -> [Frame] {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
        let sim = try FreeSim(content: content, wave: wave, options: FreeOptions(waveLife: false))
        let sc = RideScene()
        sc.droneOn = drone; sc.droneCam = DroneCamera(tuning: tuning)
        var ad = RideAdapter()
        var out: [Frame] = [], fallT = 0.0
        let dt = 1.0 / 60
        for rec in fx["inputs"] as! [[Any]] {
            let inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
            if sim.st.mode != .done {
                let ev = sim.step(inp)
                for e in ev where e.type == "trick_started" || e.type == "air_started" {
                    let p = min(1, 0.35 * Double(max(0, e.tier)) / 3 + 0.35 * Double(sim.st.v) / Double(sim.F.vCapMmps) + 0.15)
                    sc.droneBeat(FeelBeat(kind: e.type == "air_started" ? .airLaunch : .railEngage, power: p, tier: e.tier))
                }
            } else { fallT += dt }
            let fell = sim.st.mode == .done && sim.outcome != "completed"
            ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                     fell: fell, fallT: fallT, barrelSpanMm: sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) },
                     to: sc, dt: dt)
            sc.world.newFrame()
            sc.updateTube(dt: dt)
            sc.camera(dt)
            let S2 = sc.world.section(sc.world.cam.x), z = sc.world.cam.z
            let ground = z >= S2.fw ? 0 : z <= S2.FT.x ? -1e9 : S2.FT.y * pow(1 - (z - S2.FT.x) / (S2.fw - S2.FT.x), 2)
            out.append(Frame(cam: sc.world.cam, tube: sc.rs.tube, kind: sc.rs.drone.kind, phase: sc.droneCam.phase, off: sc.droneOffset.magnitude,
                             inFrame: sc.riderInFrame(0.95), clear: sc.world.cam.y - ground, air: sc.rs.air, wipe: sc.rs.wipe > 0))
            if fallT > 1.5 { break }
        }
        return out
    }

    func viewDir(_ c: Camera) -> V3 { V3(cos(c.pitch) * cos(c.yaw), -sin(c.pitch), -cos(c.pitch) * sin(c.yaw)) }

    func testRecordedRides() throws {
        for name in ["owner_b_ride3", "thumb_airs", "barrel_clean"] {
            let off = try ride(name, drone: false), on = try ride(name, drone: true)
            XCTAssertEqual(off.count, on.count)
            var moved = 0, maxOff = 0.0, outOfFrame = 0, outOfFrameOff = 0, underWater = 0, tubeDiff = 0.0
            var maxStepOn = 0.0, maxStepOff = 0.0, maxTurnOn = 0.0, maxTurnOff = 0.0
            var kinds: [DroneCue.Kind: Int] = [:], minClear = 99.0
            for i in 0..<on.count {
                let a = on[i], b = off[i]
                if a.off > 0.3 { moved += 1 }
                maxOff = max(maxOff, a.off)
                if a.kind != .none { kinds[a.kind, default: 0] += 1 }
                if !a.wipe { if !a.inFrame { outOfFrame += 1 }; if !b.inFrame { outOfFrameOff += 1 } }
                if a.tube < 0.3 && !a.wipe { if a.clear > -1e8 { minClear = min(minClear, a.clear) }; if a.clear < 0 { underWater += 1 } }
                if a.tube > 0.9 { tubeDiff = max(tubeDiff, hypot(hypot(a.cam.x - b.cam.x, a.cam.y - b.cam.y), a.cam.z - b.cam.z)) }
                if i > 0 && !a.wipe {
                    let p = on[i - 1]
                    maxStepOn = max(maxStepOn, hypot(hypot(a.cam.x - p.cam.x, a.cam.y - p.cam.y), a.cam.z - p.cam.z))
                    let q = off[i - 1]
                    maxStepOff = max(maxStepOff, hypot(hypot(b.cam.x - q.cam.x, b.cam.y - q.cam.y), b.cam.z - q.cam.z))
                    let d1 = viewDir(a.cam), d0 = viewDir(p.cam), e1 = viewDir(b.cam), e0 = viewDir(q.cam)
                    maxTurnOn = max(maxTurnOn, acos(min(1, d1.x * d0.x + d1.y * d0.y + d1.z * d0.z)) * 180 / Double.pi * 60)
                    maxTurnOff = max(maxTurnOff, acos(min(1, e1.x * e0.x + e1.y * e0.y + e1.z * e0.z)) * 180 / Double.pi * 60)
                }
            }
            let ks = kinds.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
            print(String(format: "DRONE| %@: %d frames, drone framing %d (%.0f%%), peak offset %.2f, moves [%@]", name, on.count, moved,
                         100 * Double(moved) / Double(max(1, on.count)), maxOff, ks))
            print(String(format: "DRONE| %@: rider out of frame (95%% box) on %d / off %d, under water %d, min clearance %.2f wu, in-tube cam diff %.3f wu",
                         name, outOfFrame, outOfFrameOff, underWater, minClear, tubeDiff))
            print(String(format: "DRONE| %@: largest camera step per frame on %.3f / off %.3f wu, fastest view turn on %.0f / off %.0f deg/s",
                         name, maxStepOn, maxStepOff, maxTurnOn, maxTurnOff))
            XCTAssertEqual(underWater, 0, "\(name): camera never below the water")
            XCTAssertLessThanOrEqual(outOfFrame, outOfFrameOff + 2, "\(name): the drone never loses the rider more than the chase camera")
            XCTAssertLessThan(tubeDiff, 0.05, "\(name): the barrel camera is the barrel camera")
            XCTAssertLessThan(maxStepOn, max(maxStepOff * 1.5, maxStepOff + 0.08), "\(name): no jumps")
            if name != "barrel_clean" { XCTAssertGreaterThan(moved, 0, "\(name): the moves are filmed") }
        }
    }

    /// With every shape zeroed the drone adds nothing: the layer only ever adds its offset to the chase camera.
    func testZeroShapesLeaveTheChaseCamera() throws {
        var t = DroneTuning.standard
        let z = DroneTuning.Shape(dist: 0, height: 0, shore: 0, aimY: 0, aimAhead: 0, focal: 1)
        t.top = z; t.bottom = z; t.carve = z; t.cutback = z; t.air = z; t.airScale.distPerHeight = 0
        let off = try ride("owner_b_ride3", drone: false), on = try ride("owner_b_ride3", drone: true, tuning: t)
        var worst = 0.0
        var first = -1
        for (i, (a, b)) in zip(on, off).enumerated() {
            let d = abs(a.cam.x - b.cam.x) + abs(a.cam.y - b.cam.y) + abs(a.cam.z - b.cam.z) + abs(a.cam.F - b.cam.F)
            if d > 1e-9 && first < 0 {
                first = i
                print(String(format: "DRONEZERO| first diff at frame %d: dx %.4f dy %.4f dz %.4f dF %.4f off %.6f phase %@ kind %@ tube %.3f",
                             i, a.cam.x - b.cam.x, a.cam.y - b.cam.y, a.cam.z - b.cam.z, a.cam.F - b.cam.F, a.off, "\(a.phase)", "\(a.kind)", a.tube))
            }
            worst = max(worst, d)
        }
        XCTAssertEqual(on.count, off.count)
        XCTAssertLessThan(worst, 1e-9)
    }

    /// Side-by-side material for the PR: the same recorded ride drawn with the chase camera (off) and with the drone (on),
    /// every second tick (30 fps). Manual swift-core run with input snapshots=drone_, then tools/ride-snapshots/pull.py.
    func testDroneFrames() throws {
        guard let d = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS"], !d.isEmpty else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        let only = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS_ONLY"] ?? ""
        if !only.hasPrefix("drone") { throw XCTSkip("ask for snapshots=drone_ to film these") }
        for (name, goofy, from, to) in [("owner_b_ride3", false, 0, 500), ("thumb_airs", false, 0, 720), ("barrel_clean", true, 300, 1000)] {
            for drone in [false, true] {
                let tag = "drone_\(name)_\(drone ? "on" : "off")"
                if only.count > 6 && !tag.hasPrefix(only) { continue }
                let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
                let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
                let sim = try FreeSim(content: content, wave: wave, options: FreeOptions(waveLife: false))
                let sc = RideScene()
                try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")))
                sc.stance = goofy ? .goofy : .regular
                sc.droneOn = drone
                var ad = RideAdapter(), fallT = 0.0, n = 0
                for (t, rec) in (fx["inputs"] as! [[Any]]).enumerated() {
                    if t >= to { break }
                    let inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                        drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
                    if sim.st.mode != .done {
                        for e in sim.step(inp) where e.type == "trick_started" || e.type == "air_started" {
                            let p = min(1, 0.35 * Double(max(0, e.tier)) / 3 + 0.35 * Double(sim.st.v) / Double(sim.F.vCapMmps) + 0.15)
                            sc.droneBeat(FeelBeat(kind: e.type == "air_started" ? .airLaunch : .railEngage, power: p, tier: e.tier))
                        }
                    } else { fallT += 1.0 / 60 }
                    if t % 2 == 1 {
                        let fell = sim.st.mode == .done && sim.outcome != "completed"
                        ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                                 fell: fell, fallT: fallT, barrelSpanMm: sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) },
                                 to: sc, dt: 2.0 / 60)
                        sc.frame(dt: 2.0 / 60, body: ad.body)
                        if t >= from && t % 4 == 1 { n += 1; snapPNG(sc, String(format: "%@_%04d", tag, n)) }  // 15 fps
                    }
                    if fallT > 1.5 { break }
                }
            }
        }
    }

    func snapPNG(_ sc: RideScene, _ name: String) {
        let w = World.W, h = World.H, buf = sc.world.buf
        var pal: [UInt32: UInt8] = [:], plte: [UInt8] = [], idx = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let c = UInt32(buf[i * 4]) << 16 | UInt32(buf[i * 4 + 1]) << 8 | UInt32(buf[i * 4 + 2])
            if let k = pal[c] { idx[i] = k; continue }
            if pal.count == 256 { idx[i] = 0; continue }
            let k = UInt8(pal.count); pal[c] = k; idx[i] = k
            plte += [UInt8(c >> 16), UInt8((c >> 8) & 255), UInt8(c & 255)]
        }
        print("SNAPSHOT-BEGIN \(name)\n\(PNG.encodeIndexed(idx, palette: plte, w: w, h: h).base64EncodedString())\nSNAPSHOT-END")
    }
}
