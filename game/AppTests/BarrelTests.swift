import XCTest
import QuartzCore
import SurfCore
@testable import SurfExe

/// Sprint A, the barrel in the app: slow motion leaves replays alone, the moment's clock, the haptic texture, the barrel
/// view's geometry and pixels, and what it costs to draw against the riding view.
final class BarrelTests: XCTestCase {
    private func content() throws -> GameContent { try GameContent(bundle: .main) }

    /// Runs a recorded ride through GameSession frame by frame, with slow motion on the pull-in or not, and returns
    /// every tick's checksum. The rules see one input per tick either way.
    private func replay(_ ride: RecordedRides.Ride, slowMotion: Bool, frame: Double) throws -> (sums: [UInt32], realSeconds: Double) {
        let c = try content()
        let session = try GameSession(content: c.riding(wave: ride.wave), options: ride.options)
        XCTAssertNil(ride.options.turnLoadout, "recorded barrel rides use the default options")
        var slow = SlowMotion(tuning: c.presentation.slowMotion)
        var sums: [UInt32] = [], t = 0.0
        while !session.finished && session.sim.st.tick < ride.inputs.count && t < 600 {
            slow.advance(frame, settled: session.sim.st.inTube != 0 && session.sim.st.tubeT >= session.sim.tubePullTicks && session.sim.st.tubeSide == 0)
            session.timeScale = slowMotion ? slow.scale : 1
            let ev = session.advance(frame, input: { ride.inputs[session.sim.st.tick] }, observe: { _, _ in sums.append(session.sim.checksum()) })
            if ev.contains(where: { $0.type == "tube_entered" }) { slow.start() }
            if ev.contains(where: { $0.type == "tube_exited" || $0.type == "tube_fall" }) { slow.release() }
            t += frame
        }
        return (sums, t)
    }

    func testReplaysAreTheSameWithSlowMotionOnAndOff() throws {
        let rides = try RecordedRides.all().filter { $0.name.hasPrefix("barrel_") }
        XCTAssertGreaterThanOrEqual(rides.count, 5)
        for ride in rides {
            let off = try replay(ride, slowMotion: false, frame: 1 / 60.0)
            let on = try replay(ride, slowMotion: true, frame: 1 / 60.0)
            let on120 = try replay(ride, slowMotion: true, frame: 1 / 120.0)
            XCTAssertEqual(on.sums, off.sums, ride.name)
            XCTAssertEqual(on120.sums, off.sums, "\(ride.name) at 120 Hz")
            XCTAssertGreaterThan(on.realSeconds, off.realSeconds + 0.5, "\(ride.name): slow motion took longer in real time")
            print("SLOW MOTION \(ride.name): \(off.sums.count) ticks, \(String(format: "%.2f", off.realSeconds)) s real without, \(String(format: "%.2f", on.realSeconds)) s with")
        }
    }

    func testSlowMotionEasesInHoldsAtMostItsLimitAndEasesOut() throws {
        let tuning = try content().presentation.slowMotion
        var s = SlowMotion(tuning: tuning)
        XCTAssertEqual(s.scale, 1)
        s.start()
        var t = 0.0, lowest = 1.0, fullAgain: Double?
        while t < 5 {
            s.advance(1 / 60.0, settled: false)
            t += 1 / 60.0
            lowest = min(lowest, s.scale)
            if fullAgain == nil && t > 0.1 && s.scale == 1 { fullAgain = t }
        }
        XCTAssertEqual(lowest, tuning.scale, accuracy: 1e-9)
        let most = Double(tuning.easeInMs + tuning.maxHoldMs + tuning.easeOutMs) / 1000
        XCTAssertNotNil(fullAgain)
        XCTAssertEqual(fullAgain!, most, accuracy: 0.05, "never held past maxHoldMs")
        // Settled in the band: eases out straight after the ease in.
        var b = SlowMotion(tuning: tuning)
        b.start()
        t = 0
        while b.active { b.advance(1 / 60.0, settled: true); t += 1 / 60.0 }
        XCTAssertEqual(t, Double(tuning.easeInMs + tuning.easeOutMs) / 1000, accuracy: 0.07, "eases in, then straight out")
    }

    func testTheMomentSwingsInBanksOnTheExitAndHoldsTheWipeoutForTheFall() throws {
        let look = try content().presentation.barrel
        var m = BarrelMoment(look: look)
        m.entered()
        var t = 0.0
        while t < Double(look.swing.inMs) / 1000 + 0.05 { _ = m.advance(1 / 60.0); t += 1 / 60.0 }
        XCTAssertEqual(m.view, 1, accuracy: 1e-9)
        m.potTick(12_000)
        for _ in 0..<60 { _ = m.advance(1 / 60.0) }
        XCTAssertEqual(m.potShown, 12_000, accuracy: 1, "the pot counts up on screen")
        XCTAssertEqual(m.potText?.state, "counting")
        m.exited(points: 40_000)
        var hitAt: Double?
        t = 0
        while m.phase != .off && t < 5 {
            if m.advance(1 / 60.0).contains(.exitHit) { hitAt = t }
            t += 1 / 60.0
        }
        XCTAssertEqual(hitAt ?? -1, Double(look.exit.sprayMs + look.exit.pauseMs) / 1000, accuracy: 0.04, "spray past, a short pause, then the hit")
        XCTAssertEqual(m.view, 0, accuracy: 1e-9, "the camera swings back")
        XCTAssertEqual(m.unbanked, 0)
        // A fall: the pot is shown lost and the white-water wipeout waits for the barrel's fall drawing.
        var f = BarrelMoment(look: look)
        f.entered()
        f.potTick(9_000)
        f.fell(reason: "low", lost: 9_000)
        XCTAssertEqual(f.potText?.state, "lost")
        XCTAssertEqual(f.potText?.value ?? 0, 9_000)
        XCTAssertFalse(f.fallOver)
        t = 0
        while !f.fallOver { _ = f.advance(1 / 60.0); t += 1 / 60.0 }
        XCTAssertEqual(t, Double(look.pot.fallMs) / 1000, accuracy: 0.02)
    }

    func testTheTextureSharpensTowardTheBandEdges() throws {
        let t = try content().presentation.barrelHaptics.texture
        let mid = BarrelHaptics.textureLevel(t, edge: 0), near = BarrelHaptics.textureLevel(t, edge: 0.7), edge = BarrelHaptics.textureLevel(t, edge: 1)
        XCTAssertEqual(mid.intensity, t.intensity); XCTAssertEqual(mid.sharpness, t.sharpness)
        XCTAssertEqual(edge.intensity, t.edgeIntensity); XCTAssertEqual(edge.sharpness, t.edgeSharpness)
        XCTAssertTrue(mid.intensity < near.intensity && near.intensity < edge.intensity)
        XCTAssertTrue(mid.sharpness < near.sharpness && near.sharpness < edge.sharpness)
        // The exit is the strongest hit in the game.
        let h = try content().presentation.barrelHaptics
        XCTAssertEqual(h.exit.map(\.intensity).max(), 1)
        XCTAssertGreaterThanOrEqual(h.exit.count, 2)
    }

    func testTheSweetSpotIsThirtyFiveDegreesRoundAndHigherOnBiggerWaves() throws {
        let c = try content(), b = c.presentation.barrel, tube = c.surf.free.tube
        XCTAssertEqual(b.profileDeg(hQ10: Double(tube.sweetHQ10)), Double(b.sweetDeg.deg), accuracy: 0.5)
        XCTAssertEqual(b.profileDeg(hQ10: Double(tube.sweetMaxHQ10)), Double(b.sweetDeg.maxDeg), accuracy: 0.5)
    }

    func testThumbTowardTheWallIsHigherAcrossTheWholeSwing() throws {
        let c = try content()
        let r = BarrelRenderer(presentation: c.presentation)
        r.resize(CGSize(width: 390, height: 844))
        XCTAssertEqual(r.canvasSize.w, 195); XCTAssertEqual(r.canvasSize.h, 422)
        for swing in stride(from: 0.0, through: 1.0, by: 0.25) {
            var last: BarrelRenderer.Geometry?
            for h in stride(from: 100.0, through: 700, by: 50) {
                var f = BarrelFrame(); f.hQ10 = h; f.swing = swing
                let g = r.geometry(f)
                if let l = last {
                    // Higher on the face: further round toward the wall (screen left on a left), never jumping.
                    let ang = atan2(-(g.riderX - g.axisX), g.riderY - g.axisY), was = atan2(-(l.riderX - l.axisX), l.riderY - l.axisY)
                    XCTAssertGreaterThan(ang, was, "swing \(swing) h \(h)")
                    XCTAssertLessThan(hypot(g.riderX - l.riderX, g.riderY - l.riderY), 40, "continuous")
                }
                last = g
            }
        }
    }

    func testTheRiderIsDrawnPixelForPixelOnTheBarrelCanvas() throws {
        let c = try content(), s = try RiderTimeline.sprites()
        let r = BarrelRenderer(presentation: c.presentation)
        r.resize(CGSize(width: 390, height: 844))
        r.setRider(s)
        for column in ["tubecam_hold", "tubecam_high", "tubecam_low", "tubecam_exit", "tubecam_fall_foam"] {
            var f = BarrelFrame(); f.column = column; f.side = "BS"; f.hQ10 = 400
            r.draw(f)
            let px = s.pixels(side: "BS", column: column)!
            let ox = r.riderAt.x - s.manifest.pivot[0], oy = r.riderAt.y - s.manifest.pivot[1]
            var checked = 0
            for y in 0..<s.cellH { for x in 0..<s.cellW where px[y * s.cellW + x] != 0 {
                let cx = ox + x, cy = oy + y
                guard cx >= 0, cy >= 0, cx < r.canvasSize.w, cy < r.canvasSize.h else { continue }
                XCTAssertEqual(r.pixel(cx, cy), px[y * s.cellW + x]); checked += 1
            } }
            XCTAssertGreaterThan(checked, 200, column)
        }
    }

    /// The barrel view against the riding view, per drawn frame, on this machine. Not a phone measurement.
    func testDrawCostOfTheBarrelViewAgainstTheRidingView() throws {
        let c = try content(), s = try RiderTimeline.sprites()
        let session = try GameSession(content: c)
        for _ in 0..<120 { _ = session.advance(1 / 60.0, input: { FreeInput(steer: 0, thumb: 1) }) }
        let wave = WaveRenderer(presentation: c.presentation), barrel = BarrelRenderer(presentation: c.presentation)
        wave.resize(CGSize(width: 390, height: 844)); barrel.resize(CGSize(width: 390, height: 844))
        wave.setRider(s, bodyHeightM: c.presentation.rider.bodyHeightM); barrel.setRider(s)
        let n = 60
        func time(_ body: (Int) -> Void) -> Double {
            for k in 0..<5 { body(k) }
            let t0 = CACurrentMediaTime()
            for k in 0..<n { body(k) }
            return (CACurrentMediaTime() - t0) / Double(n) * 1000
        }
        let riding = time { k in wave.draw(session: session, dt: 1 / 60.0, time: Double(k) / 60) }
        let tube = time { k in var f = BarrelFrame(); f.time = Double(k) / 60; f.dt = 1 / 60.0; f.depth = 0.6; f.lane = true; f.foamGapM = 1; barrel.draw(f) }
        #if DEBUG
        let build = "Debug"
        #else
        let build = "Release"
        #endif
        print("DRAW COST (\(build) build, simulator): riding view \(String(format: "%.2f", riding)) ms, barrel view \(String(format: "%.2f", tube)) ms per frame")
        XCTAssertGreaterThan(tube, 0)
    }
}
