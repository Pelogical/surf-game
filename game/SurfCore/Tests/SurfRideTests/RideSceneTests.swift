import XCTest
@testable import SurfRide

final class RideSceneTests: XCTestCase {
    func makeScene(stance: Stance = .regular, dir: WaveDirection = .right) -> RideScene {
        let sc = RideScene()
        sc.world.setSize(6)
        sc.stance = stance; sc.waveDir = dir
        sc.world.Xb = 0
        sc.rs.X = 3; sc.rs.s = 0.4; sc.rs.psi = 4; sc.rs.phi = 4; sc.rs.v = sc.world.PEEL
        sc.placeOnFace()
        return sc
    }

    func run(_ sc: RideScene, frames: Int, body: BodyCommand = BodyCommand()) {
        let dt = 1.0 / 60
        for _ in 0..<frames {
            sc.world.Xb += sc.world.PEEL * dt
            sc.rs.X += sc.rs.v * cos(sc.rs.psi * Double.pi / 180) * dt
            sc.placeOnFace()
            sc.frame(dt: dt, body: body)
        }
    }

    func testFrameDrawsWaveAndRider() {
        let sc = makeScene()
        run(sc, frames: 30)
        let buf = sc.world.buf
        var opaque = 0
        var i = 3
        while i < buf.count { if buf[i] == 255 { opaque += 1 }; i += 4 }
        XCTAssertEqual(opaque, World.W * World.H, "every pixel is painted")
        XCTAssertGreaterThan(sc.riderScale, 8)
        XCTAssertTrue(sc.riderPx.x > 0 && sc.riderPx.x < Double(World.W) && sc.riderPx.y > 0 && sc.riderPx.y < Double(World.H),
                      "rider is on screen at \(sc.riderPx)")
        // Head height above the deck (along the deck normal). With the board mechanics on the body stands along the force
        // line and leans into the wave past the board on a steep face, so the head sits a little lower over the deck.
        XCTAssertGreaterThan(sc.rs.headH, sc.boardMechanics ? 1.75 : 2.0)
    }

    func testDeterministic() {
        let a = makeScene(), b = makeScene()
        run(a, frames: 40); run(b, frames: 40)
        XCTAssertEqual(a.world.buf, b.world.buf)
    }

    func testAllFourStanceConfigurationsRender() {
        for st in [Stance.regular, .goofy] { for d in [WaveDirection.right, .left] {
            let sc = makeScene(stance: st, dir: d)
            run(sc, frames: 10)
            XCTAssertGreaterThan(sc.riderScale, 8, "\(st) \(d)")
        } }
    }

    func testBodyHeightShrinksWithCompression() {
        let sc = makeScene()
        XCTAssertGreaterThan(sc.bodyH(0.35), sc.bodyH(0.75))
        XCTAssertGreaterThan(sc.bodyH(0.75), sc.bodyH(1))
    }

    func testCoveredUnderTheLipAndOpenOnTheShoulder() {
        let sc = makeScene()
        sc.world.Xb = 0
        // a section well down the line has not pitched: open face
        let ahead = sc.tubeSpace(20, sc.faceFrame(20, 0.4).p)
        XCTAssertFalse(ahead.covered)
        // somewhere under the pitching lip there is a covered spot with a class
        var found: TubeState.Space? = nil
        for i in 1...30 { for j in 0...10 {
            let X = -Double(i) * 0.05 * sc.world.LP, s = Double(j) / 10
            let t = sc.classify(sc.tubeSpace(X, sc.faceFrame(X, s).p))
            if t.covered { found = t }
        } }
        XCTAssertNotNil(found, "covered under a pitching lip")
        if let f = found { print("sample barrel: \(f.cls.name) clearance \(f.clearance)") }
    }

    /// The renderer runs on the CPU every frame; keep it well inside a 60 Hz budget on CI hardware (a debug build on a
    /// Linux runner is far slower than a release build on a phone).
    func testDrawCost() {
        let sc = makeScene()
        run(sc, frames: 5)
        let t0 = Date()
        run(sc, frames: 30)
        let per = Date().timeIntervalSince(t0) / 30
        print("SurfRide frame cost (debug build): \(String(format: "%.2f", per * 1000)) ms")
        XCTAssertLessThan(per, 0.25)
    }

    /// Where the frame time goes, stage by stage (printed for tuning; not a pass/fail budget).
    func testDrawCostBreakdown() {
        let sc = makeScene()
        run(sc, frames: 10)
        let B = sc.boardFrame(), pose = sc.lastPose
        func ms(_ n: Int = 40, _ f: () -> Void) -> Double { let t0 = Date(); for _ in 0..<n { f() }; return Date().timeIntervalSince(t0) / Double(n) * 1000 }
        let sky = ms { sc.world.drawSky() }, wave = ms { sc.world.drawWave() }
        let rider = ms { sc.drawRider(B, pose) }, parts = ms { sc.drawParts() }, full = ms { sc.render(B, pose) }
        print(String(format: "SurfRide stages ms: sky %.2f wave %.2f rider %.2f parts %.2f render %.2f", sky, wave, rider, parts, full))
    }
}
