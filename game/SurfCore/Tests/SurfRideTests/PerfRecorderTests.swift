import XCTest
@testable import SurfRide

final class PerfRecorderTests: XCTestCase {
    func testQuantilesNeverUnderReport() {
        var h = PerfRecorder.Histogram()
        for _ in 0..<98 { h.add(16.6) }
        h.add(40); h.add(80)
        XCTAssertEqual(h.n, 100)
        XCTAssertEqual(h.quantile(0.5), 16.75, accuracy: 1e-9)   // upper edge of the 16.5-16.75 bin
        XCTAssertGreaterThanOrEqual(h.quantile(0.99), 40)
        XCTAssertEqual(h.quantile(1.0), 80)                      // overflow bin reports the exact max
        XCTAssertEqual(h.shareOver(25), 0.02, accuracy: 1e-9)
        XCTAssertEqual(h.mean, (98 * 16.6 + 120) / 100, accuracy: 1e-9)
    }

    func testHitchesCarryPhaseAndLastMark() {
        var r = PerfRecorder()
        for _ in 0..<60 { r.frame(intervalMs: 16.7, workMs: 3, phase: "menus") }
        r.mark("ride_start")
        r.render(ms: 9)
        r.frame(intervalMs: 50, workMs: 30, phase: "riding")
        XCTAssertEqual(r.hitches.count, 1)
        let h = r.hitches[0]
        XCTAssertEqual(h.phase, "riding"); XCTAssertEqual(h.lastMark, "ride_start")
        XCTAssertEqual(h.renderMs, 9); XCTAssertEqual(h.sinceMarkS, 0.05, accuracy: 1e-9)
        XCTAssertEqual(r.phases["riding"]?.render.n, 1)
        XCTAssertEqual(r.phases["menus"]?.render.n, 0)
    }

    func testPausesAreNotHitchesAndHitchListIsCapped() {
        var r = PerfRecorder()
        r.frame(intervalMs: 5000, workMs: 1, phase: "riding")    // came back from the background
        XCTAssertTrue(r.hitches.isEmpty)
        XCTAssertEqual(r.marks.last?.name, "resume")
        for _ in 0..<(PerfRecorder.maxHitches + 10) { r.frame(intervalMs: 100, workMs: 1, phase: "riding") }
        XCTAssertEqual(r.hitches.count, PerfRecorder.maxHitches)
        XCTAssertEqual(r.droppedHitches, 10)
    }

    func testSpansMemoryTrendAndReport() {
        var r = PerfRecorder()
        r.mark("launch")
        for i in 0..<(60 * 300) {                               // five minutes at 60 Hz
            r.frame(intervalMs: 1000.0 / 60, workMs: 2, phase: i < 120 ? "menus" : "riding")
            if i == 90 { r.mark("title") }
            if i % 600 == 0 { r.memory(mb: 100 + Double(i) / 600) }  // +1 MB every 10 s = +60 MB per 10 min
        }
        r.thermal(state: 0); r.thermal(state: 0); r.thermal(state: 1)
        XCTAssertEqual(r.span(from: "launch", to: "title")!, 91.0 / 60, accuracy: 1e-6)
        XCTAssertEqual(r.memoryGrowthPer10Min()!, 60, accuracy: 0.5)
        XCTAssertEqual(r.thermal.count, 2)
        let text = r.report(device: "test")
        XCTAssertTrue(text.contains("riding"))
        r.mark("ride_request"); r.frame(intervalMs: 500, workMs: 1, phase: "takeoff"); r.mark("control")
        XCTAssertEqual(r.span(from: "ride_request", to: "control")!, 0.5, accuracy: 1e-9)
        XCTAssertTrue(r.report(device: "test").contains("player control"))
        XCTAssertTrue(text.contains("MB per 10 min"))
        let j = r.json(device: "test")
        XCTAssertNotNil(try? JSONSerialization.data(withJSONObject: j))
    }
}
