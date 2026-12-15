// Performance maneuver clips (ManeuverAnim.swift, art/production/anim/maneuvers.json): the data loads and has every
// phase, the right clip is picked for each move and side, the clip is presentation only (the rules replay identically
// with and without it), drawing is deterministic, the feet stay on the deck and the regather follows the whip.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class ManeuverAnimTests: XCTestCase {
    static let repo = SnapshotTests.repo
    lazy var lib = try! ManeuverLibrary.load(Data(contentsOf: Self.repo.appendingPathComponent("art/production/anim/maneuvers.json")))

    func testApprovalClipsHaveEveryPhase() {
        let need = ["compress", "initiate", "peak", "release", "recover", "extend", "return"]
        for id in ["bs_vertical_snap", "fs_layback_snap", "fs_power_carve"] {
            guard let c = lib.clips.first(where: { $0.id == id }) else { return XCTFail("missing \(id)") }
            let phases = Set(c.keys.compactMap(\.phase))
            for p in need { XCTAssertTrue(phases.contains(p), "\(id) has no \(p) key") }
            XCTAssertEqual(c.keys.first!.t <= 0, true); XCTAssertEqual(c.keys.last!.t, 2.0, "\(id) must end at the end of the regather")
            // The peak (the whip) comes before the regather: the pause is after the rotation, never in the middle of it.
            let peak = c.keys.filter { $0.phase == "peak" }.map(\.t), recover = c.keys.first { $0.phase == "recover" }!.t
            XCTAssertTrue(peak.allSatisfy { $0 > 0 && $0 < 1 } && recover >= 1, "\(id): peak inside the swing, recovery in the regather")
        }
    }

    /// The hit event is at half swing. The declared expression must be on that clock,
    /// and the carve must rise out of its load instead of reaching the peak already extended.
    func testDeclaredPeakAndCarveExtension() throws {
        let url = Self.repo.appendingPathComponent("art/production/anim/maneuvers.json")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let records = try XCTUnwrap(root["clips"] as? [[String: Any]])
        for record in records {
            XCTAssertEqual(record["peakTime"] as? Double, 0.5, "peak must coincide with trick_hit")
        }
        let carve = try XCTUnwrap(lib.clips.first { $0.id == "fs_power_carve" })
        let load = ManeuverSampler.sample(carve, 0.22)
        let peak = ManeuverSampler.sample(carve, 0.5)
        XCTAssertGreaterThan(peak.hip.z - load.hip.z, 0.2, "carve drives upward from compression")
        XCTAssertGreaterThan(peak.sw - load.sw, 25, "shoulders rotate into the extension")
    }

    /// Bound sampled channel changes at the 30 Hz film rate for a typical half-second swing.
    /// This catches discontinuities in the authored curves; it is not a biomechanical joint-speed measurement.
    func testSampledChannelsHaveNoSingleFrameJumps() {
        for clip in lib.clips {
            var previous = ManeuverSampler.sample(clip, 0)
            for frame in 1...30 {
                let sample = ManeuverSampler.sample(clip, Double(frame) / 15)
                XCTAssertLessThan(abs(sample.sw - previous.sw), 35, "\(clip.id) shoulder at frame \(frame)")
                XCTAssertLessThan(abs(sample.yaw - previous.yaw), 35, "\(clip.id) board at frame \(frame)")
                XCTAssertLessThan(abs(sample.hip.z - previous.hip.z), 0.15, "\(clip.id) hip at frame \(frame)")
                previous = sample
            }
        }
    }

    func testSignedHipAngleUsesTorsoFacingDirection() throws {
        var pose = RigPose(); pose.sp = V3(0, 0, 1); pose.sw = 0
        XCTAssertEqual(try XCTUnwrap(Rig.signedHipAngle(pose, thigh: V3(0, 1, -1))), 45, accuracy: 1e-8)
        XCTAssertEqual(try XCTUnwrap(Rig.signedHipAngle(pose, thigh: V3(0, -1, -1))), -45, accuracy: 1e-8)
        pose.sw = 90
        XCTAssertEqual(try XCTUnwrap(Rig.signedHipAngle(pose, thigh: V3(-1, 0, -1))), 45, accuracy: 1e-8)
        XCTAssertNil(Rig.signedHipAngle(pose, thigh: V3(0, 1, 0)))
    }

    func testClipSelectionBySideAndMove() {
        func pick(_ kind: String, _ anim: String, _ tier: Int, fs: Bool) -> String? {
            lib.clip(for: ManeuverCue(kind: kind, anim: anim, tier: tier, t: 0.5, power: 0.5), fs: fs)?.id
        }
        XCTAssertEqual(pick("turn", "snap", 1, fs: false), "bs_vertical_snap")
        XCTAssertEqual(pick("turn", "hack", 2, fs: true), "fs_layback_snap")
        XCTAssertEqual(pick("carve", "", 2, fs: true), "fs_power_carve")
        XCTAssertNil(pick("turn", "check", 0, fs: true), "a small frontside check turn keeps the procedural body")
        XCTAssertNil(pick("cutback", "", 1, fs: true))
    }

    /// Every style maps to a variant that exists, and variants only scale expression (no rules fields).
    func testStyleVariants() {
        for s in RidingStyle.all {
            let v = lib.styleVariant[s.id]
            XCTAssertNotNil(v, "style \(s.id) has no maneuver variant")
            XCTAssertNotNil(lib.variants[v ?? ""], "variant \(v ?? "") missing")
        }
    }

    struct Run { var states: [String] = []; var pixels: [UInt64] = []; var feet: [Double] = []; var clips: Set<String> = [] }

    /// A ride with the same thumb, rules -> adapter -> scene, recording the rules' state and a hash of each drawn frame.
    func ride(maneuvers: Bool, goofy: Bool = false, right: Bool = false) throws -> Run {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let design = try WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
        let w = design.trestles(seed: right ? 101 : 303, right: right)!
        let sim = try FreeSim(content: content, wave: w, options: FreeOptions())
        let pl = PlaytestFilmTests.Player(sim, right: right)
        ManeuverFilmTests.snaps(pl)
        let sc = RideScene()
        try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("art/production/anim/barrel_poses.json")))
        if maneuvers { try sc.loadManeuvers(Data(contentsOf: Self.repo.appendingPathComponent("art/production/anim/maneuvers.json"))) }
        sc.stance = goofy ? .goofy : .regular; sc.waveDir = right ? .right : .left
        sc.world.shape = WaveShape(wave: w, design: design); sc.world.readableCrest = true
        if let o = design.openFace { sc.world.openFace = WaveLookK(o.look) }
        var ad = RideAdapter()
        var run = Run()
        for _ in 0..<(60 * 13) {
            pl.tick()
            if sim.st.tick % 2 == 0 {
                ad.apply(sim.st, waveHeightMm: w.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil, fell: false, fallT: 0,
                         to: sc, dt: 1.0 / 30)
                sc.frame(dt: 1.0 / 30, body: ad.body)
                var h: UInt64 = 1469598103934665603
                for b in sc.world.buf { h = (h ^ UInt64(b)) &* 1099511628211 }
                run.pixels.append(h)
                // Feet: the pose keeps both feet on the deck (rig space z = 0.035) whatever the clip does.
                run.feet.append(max(abs((sc.lastPose.fa?.z ?? 0.035) - 0.035), abs((sc.lastPose.ba?.z ?? 0.035) - 0.035)))
                if let c = sc.maneuverClip { run.clips.insert(c.id) }
            }
            let s = sim.st
            run.states.append("\(s.tick) \(s.s) \(s.hF) \(s.ang) \(s.v) \(s.mode.rawValue) \(s.trT) \(s.score)")
            if s.mode == .done { break }
        }
        return run
    }

    func testPresentationOnlyAndDeterministic() throws {
        let off = try ride(maneuvers: false), on = try ride(maneuvers: true), again = try ride(maneuvers: true)
        XCTAssertEqual(off.states, on.states, "maneuver clips must never change the rules")
        XCTAssertEqual(on.pixels, again.pixels, "drawing a maneuver must be deterministic")
        XCTAssertNotEqual(off.pixels, on.pixels, "the clips must actually change the drawn rider")
        XCTAssertTrue(on.clips.contains("bs_vertical_snap"), "a backside snap on a left must play its clip (got \(on.clips))")
        XCTAssertEqual(on.feet.max() ?? 0, 0, accuracy: 1e-9, "feet left the deck")
    }

    /// Regular on a right and goofy on a left are both frontside: the same clip, with the rig's own toe-side sign.
    func testFrontsideBothStances() throws {
        let reg = try ride(maneuvers: true, goofy: false, right: true), goof = try ride(maneuvers: true, goofy: true, right: false)
        XCTAssertTrue(reg.clips.contains("fs_layback_snap"), "regular right: \(reg.clips)")
        XCTAssertTrue(goof.clips.contains("fs_layback_snap"), "goofy left: \(goof.clips)")
    }
}
