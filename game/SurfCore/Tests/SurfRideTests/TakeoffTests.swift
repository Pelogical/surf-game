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
}
