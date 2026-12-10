import XCTest
import SurfCore
@testable import SurfRide

/// Seated, turn, paddle (live catch rules), pop-up and hand-off into the ride, all in the approved look.
final class TakeoffTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    func testLiveCatchMatchesTheOneShotRules() throws {
        let cfg = try WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))
        var rng = CatchRng(seed: 7)
        for i in 0..<12 {
            let w = generateCatchWave(cfg, kind: .beach, swellFt: 4, rng: &rng, set: i % 5 == 4)
            let tl = CatchTimeline.steady(cfg, arriveMs: 1400, tapHz: 3 + Double(i % 4), popDelayMs: 100 + 60 * (i % 5))
            let one = attemptCatch(cfg, wave: w, timeline: tl)
            // the game feeds taps as they happen and the hold when the thumb goes down
            var lc = LiveCatch(cfg, wave: w, arriveMs: 1400)
            var out: CatchOutcome? = nil, ti = 0
            for _ in 0..<1200 where out == nil {
                let now = Int((Double(lc.tick + 1) * 1000 / 60 + 0.5).rounded(.down))
                while ti < tl.taps.count && tl.taps[ti] <= now { lc.tap(at: tl.taps[ti]); ti += 1 }
                if let c = lc.caughtMs, lc.holdMs == nil, now >= c + (tl.popDelayMs ?? 250) { lc.hold(at: c + (tl.popDelayMs ?? 250)) }
                out = lc.step()
            }
            XCTAssertEqual(out?.result, one.result, "wave \(i)")
            XCTAssertEqual(out?.catchMs, one.catchMs, "wave \(i)")
        }
    }

    func testTakeoffHandsOffToTheRideWithoutACut() throws {
        let cfg = try WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))
        let sc = RideScene()
        sc.world.setSize(4.6)
        sc.world.Xb = 0
        sc.rs.X = 0.6 * sc.world.LP
        var t = TakeoffInput()
        let dt = 1.0 / 30
        var lastCam: V3? = nil, maxJump = 0.0, frames = 0
        func cam() -> V3 { V3(sc.world.cam.x, sc.world.cam.y, sc.world.cam.z) }
        func check() {
            frames += 1
            XCTAssertTrue(sc.riderPx.x > 0 && sc.riderPx.x < Double(World.W) && sc.riderPx.y > 0 && sc.riderPx.y < Double(World.H),
                          "rider on screen in \(t.phase) at \(sc.riderPx)")
            if let l = lastCam { maxJump = max(maxJump, len(cam() - l)) }
            lastCam = cam()
        }
        t.arriveIn = 3.5
        for _ in 0..<20 { t.phaseT += dt; t.arriveIn -= dt; sc.takeoffFrame(dt: dt, t, cams: cfg.camera); check() }
        t.phase = .turning; t.phaseT = 0
        for _ in 0..<15 { t.phaseT += dt; t.arriveIn -= dt; sc.takeoffFrame(dt: dt, t, cams: cfg.camera); check() }
        t.phase = .paddling; t.phaseT = 0
        for i in 0..<40 {
            t.phaseT += dt; t.arriveIn -= dt
            if i % 9 == 0 { t.strokes += 1; t.sinceStroke = 0 } else { t.sinceStroke = (t.sinceStroke ?? 0) + dt }
            t.speed = min(1, Double(i) / 40)
            sc.takeoffFrame(dt: dt, t, cams: cfg.camera); check()
        }
        t.phase = .popping; t.phaseT = 0
        for _ in 0..<26 { t.phaseT += dt; t.arriveIn -= dt; sc.takeoffFrame(dt: dt, t, cams: cfg.camera); check() }
        // the ride takes over from where the pop-up left the board
        for _ in 0..<20 {
            sc.world.Xb += sc.world.PEEL * dt; sc.rs.X += sc.world.PEEL * dt
            sc.placeOnFace(); sc.frame(dt: dt, body: BodyCommand()); check()
        }
        print("takeoff: \(frames) frames, largest camera step \(String(format: "%.2f", maxJump)) wu")
        XCTAssertLessThan(maxJump, 1.6, "no cut between the takeoff cameras and the riding camera")
    }

    /// The takeoff cutscene (owner 2026-12-09) on a generated Newport wave, handed off to the real rules the way RideView
    /// does it (continueRider + shiftX + RideAdapter). `each` sees every drawn frame: (scene, seconds, in cutscene).
    static func cutsceneThenRide(ft: Double, goofy: Bool, right: Bool = false, seed: Int = 3, rideSeconds: Double = 2.5,
                                 each: (RideScene, Double, Bool) -> Void) throws {
        let cfg = try WaveCatchConfig.load(repo.appendingPathComponent("data/wave_catching.json"))
        let content = try SurfContent(dataDir: repo.appendingPathComponent("data"))
        let b = try WaveGen.loadBreaks(repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        let wave = WaveGen.generate(breakId: "newport", gen: b.generator, sectionTypes: content.sectionTypes, seed: seed,
                                    heightMm: Int((ft * 304.8 / 100).rounded()) * 100)
        let sim = try FreeSim(content: content, wave: wave)
        let sc = RideScene()
        sc.stance = goofy ? .goofy : .regular
        sc.waveDir = right ? .right : .left
        var c = TakeoffCutscene(cfg: cfg.cutscene!, cams: cfg.camera, rideGapMm: wave.startSurferMm - wave.startFoamMm)
        c.rideS = min(1, max(0, 1 - Double(sim.st.hF) / 65536))
        c.ridePhi = Double(normAng(sim.st.ang)) * 360 / 1024
        sc.world.setSize(Double(wave.heightMm) / 304.8)
        sc.rs.X = 40
        let dt = 1.0 / 30
        var t = 0.0
        while t < c.total { sc.cutsceneFrame(dt: dt, at: t, c); each(sc, t, true); t += dt }
        // the hand-off, as RideView.draw does it
        let oldX = sc.rs.X
        sc.continueRider()
        sc.shiftX(Double(sim.st.s) / (Double(UNIT) * RideAdapter.M_PER_WU) - oldX)
        var ad = RideAdapter()
        var r = 0.0
        while r < rideSeconds {
            for _ in 0..<2 where sim.st.mode != .done { _ = sim.step(FreeInput()) }
            ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                     fell: false, fallT: 0, to: sc, dt: dt)
            sc.frame(dt: dt, body: ad.body)
            each(sc, c.total + r, false)
            r += dt
        }
    }

    func testCutsceneHandsOffToTheRulesWithoutACut() throws {
        for (ft, goofy) in [(4.5, false), (7.0, true), (11.0, false)] {
            var last: V3? = nil, lastX: Double? = nil, maxJump = 0.0, maxBoardJump = 0.0, frames = 0
            try Self.cutsceneThenRide(ft: ft, goofy: goofy) { sc, t, _ in
                frames += 1
                XCTAssertTrue(sc.riderPx.x > 0 && sc.riderPx.x < Double(World.W) && sc.riderPx.y > 0 && sc.riderPx.y < Double(World.H),
                              "\(ft) ft: rider on screen at \(String(format: "%.2f", t)) s (\(sc.riderPx))")
                // The camera relative to the surfer (the hand-off moves the world along X, as RideView does): no cut.
                let cam = V3(sc.world.cam.x, sc.world.cam.y, sc.world.cam.z) - sc.rs.p
                if let l = last { maxJump = max(maxJump, len(cam - l)) }
                // and the board does not pop on screen
                let px = sc.riderPx.x
                if let lx = lastX { maxBoardJump = max(maxBoardJump, abs(px - lx)) }
                last = cam; lastX = px
            }
            print("cutscene \(ft) ft: \(frames) frames, largest camera step \(String(format: "%.2f", maxJump)) wu, board step \(String(format: "%.1f", maxBoardJump)) px")
            XCTAssertLessThan(maxJump, 1.6, "\(ft) ft: no cut from the beach camera into the riding camera")
            XCTAssertLessThan(maxBoardJump, 12, "\(ft) ft: the board does not jump across the screen (art pixels per frame)")
        }
    }

    /// The drop reads as a drop: the surfer compresses at the bottom, the board goes on its rail through the bottom
    /// turn and comes back flat for the hand-off, and the body carries on into the ride without a pose snap.
    func testCutsceneDropCompressesRailsAndHandsOffThePose() throws {
        for (ft, goofy, right) in [(5.0, false, false), (9.0, true, true)] {
            var maxRoll = 0.0, maxComp = 0.0, handRoll = 0.0, poseStep = 0.0, last: RigPose? = nil, wasCut = true
            try Self.cutsceneThenRide(ft: ft, goofy: goofy, right: right, rideSeconds: 0.5) { sc, t, cut in
                if cut { maxRoll = max(maxRoll, abs(sc.rs.roll)); maxComp = max(maxComp, sc.rs.comp); handRoll = sc.rs.roll }
                let p = sc.lastPose
                if let l = last, wasCut != cut || !cut {
                    // the step from the last cutscene frame into the ride, and the first ride frames
                    poseStep = max(poseStep, len(p.P - l.P), len(p.hf - l.hf), len(p.hb - l.hb))
                }
                last = p; wasCut = cut
            }
            print("cutscene drop \(ft) ft: roll \(String(format: "%.1f", maxRoll)) deg, comp \(String(format: "%.2f", maxComp)), pose step at hand-off \(String(format: "%.3f", poseStep))")
            XCTAssertGreaterThan(maxRoll, 15, "\(ft) ft: the board goes on its rail through the bottom turn")
            XCTAssertLessThan(abs(handRoll), 3, "\(ft) ft: flat again for the hand-off (the rules start at roll 0)")
            XCTAssertGreaterThan(maxComp, 0.5, "\(ft) ft: the surfer compresses at the bottom of the drop")
            XCTAssertLessThan(poseStep, 0.12, "\(ft) ft: no pose snap into the ride (rig units per frame)")
        }
    }

    func testCutsceneLastsTwoToThreeSeconds() throws {
        let cfg = try WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))
        let c = TakeoffCutscene(cfg: cfg.cutscene!, cams: cfg.camera, rideGapMm: 10000)
        XCTAssertGreaterThanOrEqual(c.total, 2.0); XCTAssertLessThanOrEqual(c.total, 3.2)
        XCTAssertLessThan(c.skipAfter, c.total)
        XCTAssertEqual(c.input(at: 0.1).phase, .paddling)
        XCTAssertEqual(c.input(at: c.popAt + 0.01).phase, .popping)
    }
}
