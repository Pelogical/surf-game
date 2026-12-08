import XCTest
import SurfCore
@testable import SurfRide

/// The approved look driven by the real rules: a scripted thumb carves a Newport wave and every frame is drawn.
final class RideAdapterTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    func testRulesDriveTheLook() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        let sim = try FreeSim(content: content, wave: wave)
        let sc = RideScene()
        var ad = RideAdapter()
        var frames = 0, phiMin = 0.0, phiMax = 0.0, sMin = 1.0, sMax = 0.0
        for t in 0..<600 where sim.st.mode != .done {
            // carve: steer up and down the face on a two-second rhythm
            let up = (t / 60) % 2 == 0
            _ = sim.step(FreeInput(steer: up ? 70 : -70, thumb: 1))
            if t % 2 == 1 {
                ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                         fell: false, fallT: 0, barrelSpanMm: sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : nil, to: sc, dt: 2.0 / 60)
                sc.frame(dt: 2.0 / 60, body: ad.body)
                frames += 1
                phiMin = min(phiMin, sc.rs.phi); phiMax = max(phiMax, sc.rs.phi)
                sMin = min(sMin, sc.rs.s); sMax = max(sMax, sc.rs.s)
                XCTAssertTrue(sc.rs.X.isFinite && sc.rs.p.y.isFinite)
            }
        }
        print("adapter: \(frames) frames, phi \(Int(phiMin))..\(Int(phiMax)), s \(String(format: "%.2f", sMin))..\(String(format: "%.2f", sMax)), rider px \(sc.riderPx), scale \(sc.riderScale)")
        XCTAssertGreaterThan(frames, 100)
        XCTAssertLessThan(phiMin, -10, "the board pointed down the face")
        XCTAssertGreaterThan(phiMax, 10, "the board pointed up the face")
        XCTAssertGreaterThan(sMax - sMin, 0.2, "the surfer used the face")
        XCTAssertGreaterThan(sc.riderScale, 8)
    }
}
