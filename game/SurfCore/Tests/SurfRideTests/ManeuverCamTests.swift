// The assisted top turn's camera weight and slowdown (ManeuverCam): only in the committed swing, scaled by power.
import XCTest
import SurfCore
@testable import SurfRide

final class ManeuverCamTests: XCTestCase {
    func turn(_ power: Int, trT: Int) -> FreeState {
        var st = FreeState()
        st.mode = .move; st.trKind = 2; st.trAssist = 1; st.trSwing = 24; st.trDur = 34; st.trT = trT; st.trPower = power
        return st
    }

    func testSlowdownIsOnlyInTheMiddleOfTheSwingAndScalesWithPower() {
        var weak = ManeuverCam(), strong = ManeuverCam()
        weak.update(turn(200, trT: 12), dt: 1.0 / 60); strong.update(turn(950, trT: 12), dt: 1.0 / 60)
        XCTAssertLessThan(weak.timeScale, 1); XCTAssertLessThan(strong.timeScale, weak.timeScale)
        XCTAssertGreaterThan(weak.timeScale, 0.7, "a weak turn is barely slowed")
        XCTAssertLessThan(strong.timeScale, 0.55)
        for t in [1, 2, 23, 24, 28, 34] {
            var m = ManeuverCam(); m.update(turn(950, trT: t), dt: 1.0 / 60)
            XCTAssertGreaterThan(m.timeScale, 0.84, "tick \(t): no slowdown entering the swing or in the recovery")
        }
        var setup = FreeState(); setup.setupT = 5
        var m = ManeuverCam(); m.update(setup, dt: 1.0 / 60)
        XCTAssertEqual(m.timeScale, 1, "the setup plays at full speed")
        XCTAssertGreaterThan(m.weight, 0, "the camera starts to come round in the setup")
    }

    func testCameraWeightScalesWithPowerAndEasesBack() {
        var weak = ManeuverCam(), strong = ManeuverCam()
        for t in 1...24 { weak.update(turn(150, trT: t), dt: 1.0 / 60); strong.update(turn(1000, trT: t), dt: 1.0 / 60) }
        XCTAssertGreaterThan(strong.weight, weak.weight * 1.8)
        XCTAssertLessThan(weak.weight, 0.45)
        for _ in 0..<240 { strong.update(FreeState(), dt: 1.0 / 60) }
        XCTAssertEqual(strong.weight, 0, "back to the chase camera after the turn")
    }

    func testOffAndManualTurnsAreUntouched() {
        var off = ManeuverCam(); off.enabled = false
        off.update(turn(1000, trT: 12), dt: 1.0 / 60)
        XCTAssertEqual(off.weight, 0); XCTAssertEqual(off.timeScale, 1)
        var manual = turn(1000, trT: 12); manual.trAssist = 0
        var m = ManeuverCam(); m.update(manual, dt: 1.0 / 60)
        XCTAssertEqual(m.weight, 0); XCTAssertEqual(m.timeScale, 1)
    }
}
