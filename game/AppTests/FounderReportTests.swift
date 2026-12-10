// Founder feedback reports (game/App/Playtest): the app's recorder, fed the way GameScene feeds it, must export a zip
// whose report replays the same ride from the bundled rules alone; and the feature is off when told to be.
import XCTest
import UIKit
import SurfCore
@testable import SurfExe

final class FounderReportTests: XCTestCase {
    func testARecordedRideExportsAndReplaysExactly() throws {
        let content = try GameContent(bundle: .main).riding(practice: "newport_rep.json")
        let session = try GameSession(content: content)
        let reporter = FounderReporter(enabled: true)
        reporter.takePicture = { UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { _ in } }
        reporter.mode = "practice"
        reporter.rideStarted(session: session, settings: Settings(), boardClass: "shortboard", boardDesign: nil, waveSource: "practice:newport_rep.json")
        var t = 0
        while !session.finished && t < 20_000 {
            _ = session.advance(1.0 / 60, input: {
                defer { t += 1 }
                return FreeInput(steer: Int(80 * sin(Double(t) / 20)), swipe: t % 300 == 150 ? 1 : 0, thumb: 1)
            }, observe: { sample, events in reporter.observe(sample, events, sim: session.sim) })
            reporter.camera(.init(x: 1, y: 5.6, z: 2, yaw: 0.38, pitch: 0.31, focal: 160, inHollow: false, barrel: "off", barrelView: 0, slow: 1, zoom: 1))
        }
        XCTAssertTrue(session.finished)
        reporter.rideEnded(sim: session.sim, wipeout: nil)
        let cur = try XCTUnwrap(reporter.current())
        XCTAssertTrue(cur.report.end.finished)
        XCTAssertEqual(cur.report.inputs.count, session.sim.st.tick)

        let zip = try XCTUnwrap(FounderReportSheet.save(cur.report, note: "unit test", screen: nil, ridePicture: Data([1, 2, 3])))
        XCTAssertEqual(zip.pathExtension, "zip")
        XCTAssertTrue(FileManager.default.fileExists(atPath: zip.path))
        let folder = try XCTUnwrap(FounderReportSheet.folder).appendingPathComponent(cur.report.id)
        let back = try PlaytestReport.load(folder.appendingPathComponent("report.json"))
        XCTAssertEqual(back.note, "unit test")
        XCTAssertEqual(back.pictures, ["ride-end.png"])
        let replay = try back.replay(content: content.surf, dataDir: try XCTUnwrap(Bundle.main.resourceURL))
        XCTAssertTrue(replay.sameData)
        XCTAssertEqual(replay.unapplied, [])
        XCTAssertTrue(replay.matches, replay.firstDifference ?? "")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: zip)
    }

    func testAMidRideReportDescribesTheRideSoFar() throws {
        let content = try GameContent(bundle: .main).riding(practice: "newport_rep.json")
        let session = try GameSession(content: content)
        let reporter = FounderReporter(enabled: true)
        reporter.rideStarted(session: session, settings: Settings(), boardClass: "fish", boardDesign: nil, waveSource: "test")
        for _ in 0..<120 {
            _ = session.advance(1.0 / 60, input: { FreeInput() }, observe: { s, e in reporter.observe(s, e, sim: session.sim) })
        }
        let cur = try XCTUnwrap(reporter.current())
        XCTAssertFalse(cur.report.end.finished)
        XCTAssertEqual(cur.report.end.ticks, session.sim.st.tick)
        XCTAssertEqual(cur.report.ride.boardClass, "fish")
    }

    func testOffRecordsNothing() throws {
        let content = try GameContent(bundle: .main)
        let session = try GameSession(content: content)
        let reporter = FounderReporter(enabled: false)
        reporter.rideStarted(session: session, settings: Settings(), boardClass: "shortboard", boardDesign: nil, waveSource: "test")
        _ = session.advance(0.1, input: { FreeInput() }, observe: { s, e in reporter.observe(s, e, sim: session.sim) })
        XCTAssertNil(reporter.current())
    }
}
