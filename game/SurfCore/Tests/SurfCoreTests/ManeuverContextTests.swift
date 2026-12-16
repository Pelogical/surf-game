// Contextual maneuvers and the one control-experiment cycle (Jack 2026-12-14).
// Flags default off inside FreeOptions so fixture replays stay on the previous mapping.
import XCTest
import Foundation
@testable import SurfCore

final class ManeuverContextTests: XCTestCase {
    func testPickIsDeterministicAndSplitByHeight() {
        let low = ManeuverContext.pick(hQ: 200, climbing: false, swipe: 4)
        XCTAssertEqual(low?.category, .bottomTurn)
        XCTAssertEqual(low?.name, "bottom turn")
        XCTAssertEqual(low?.lowFace, true)
        let lip = ManeuverContext.pick(hQ: 820, climbing: true, swipe: 2)
        XCTAssertEqual(lip?.category, .lipAttack)
        XCTAssertEqual(lip?.code, 2)
        XCTAssertEqual(lip?.name, "")
        let cut = ManeuverContext.pick(hQ: 520, climbing: false, swipe: 2)
        XCTAssertEqual(cut?.category, .cutback)
        let upper = ManeuverContext.pick(hQ: 560, climbing: true, swipe: 4)
        XCTAssertEqual(upper?.category, .upperCarve)
        XCTAssertEqual(upper?.name, "upper carve")
        XCTAssertNil(ManeuverContext.pick(hQ: 200, climbing: true, swipe: 1), "an air is not chosen here")
        XCTAssertEqual(ManeuverContext.pick(hQ: 200, climbing: false, swipe: 4), low)
    }

    func testAirAndBarrelExperimentsStayQuietForSmallCorrections() {
        XCTAssertEqual(ManeuverContext.airSpin(steer: 8), 0)
        XCTAssertEqual(ManeuverContext.airSpin(steer: nil), 0)
        XCTAssertNotEqual(ManeuverContext.airSpin(steer: 40), 0)
        XCTAssertEqual(ManeuverContext.barrelBrake(200, steer: 10), 200)
        XCTAssertGreaterThan(ManeuverContext.barrelBrake(0, steer: -50), 0)
        XCTAssertLessThan(ManeuverContext.barrelBrake(200, steer: 50), 200)
    }

    func testHeldLowCarveBecomesPowerCarveBelowTheLipAndDoesNotPump() throws {
        let sim = try make()
        prime(sim)
        sim.st.hF = 180 * 64
        sim.st.ang = 0
        sim.st.mode = .ride
        sim.st.inTube = 0
        let startPumps = sim.st.pCount
        let ev = sim.step(FreeInput(steer: 50, swipe: 4, thumb: 1))
        XCTAssertTrue(ev.contains { $0.type == "trick_started" && $0.name == "bottom turn" })
        for _ in 0..<24 {
            _ = sim.step(FreeInput(steer: 50, thumb: 1))
        }
        XCTAssertEqual(sim.st.trName, "power carve")
        XCTAssertGreaterThan(sim.st.trExtra, 0)
        XCTAssertLessThanOrEqual(idiv(sim.st.trPeak, 64), ManeuverContext.carveCapHQ + 2)
        XCTAssertGreaterThan(idiv(sim.st.trPeak, 64), 180)
        XCTAssertLessThanOrEqual(sim.st.pCount - startPumps, 1, "holding one rail is not a pump")
    }

    func testQuickReleaseStaysABottomTurn() throws {
        let sim = try make()
        prime(sim)
        sim.st.hF = 180 * 64
        sim.st.ang = 0
        sim.st.mode = .ride
        _ = sim.step(FreeInput(steer: 50, swipe: 4, thumb: 1))
        for _ in 0..<12 { _ = sim.step(FreeInput(thumb: 0)) }
        XCTAssertNotEqual(sim.st.trName, "power carve")
        XCTAssertEqual(sim.st.trExtra, 0)
    }

    func testContextOffKeepsTheOldCarve() throws {
        let sim = try FreeSim(content: try content(), wave: try wave(), options: FreeOptions())
        prime(sim)
        sim.st.hF = 180 * 64
        sim.st.ang = 0
        sim.st.mode = .ride
        _ = sim.step(FreeInput(steer: 50, swipe: 4, thumb: 1))
        XCTAssertEqual(sim.st.trKind, 4)
        XCTAssertNotEqual(sim.st.trName, "bottom turn")
        XCTAssertEqual(sim.rulesStamp, try content().free.gameRulesVersion)
    }

    func testFlaggedRideIsDeterministic() throws {
        func run() throws -> UInt32 {
            let sim = try make()
            prime(sim)
            sim.st.hF = 200 * 64
            sim.st.ang = 40
            sim.st.mode = .ride
            _ = sim.step(FreeInput(steer: -40, swipe: 4, thumb: 1))
            for _ in 0..<20 { _ = sim.step(FreeInput(steer: -40, thumb: 1)) }
            return sim.checksum()
        }
        XCTAssertEqual(try run(), try run())
    }

    // MARK: helpers

    func content() throws -> SurfContent {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return try SurfContent(dataDir: url.appendingPathComponent("data"))
    }

    func wave() throws -> Wave {
        let c = try content()
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let b = try WaveGen.loadBreaks(url.appendingPathComponent("data/breaks.json")).first { $0.id == "lower_trestles" }!
        return WaveGen.generate(breakId: "lower_trestles", gen: b.generator, sectionTypes: c.sectionTypes, seed: 11, heightMm: 2400)
    }

    func make() throws -> FreeSim {
        try FreeSim(content: try content(), wave: try wave(), options: FreeOptions(contextManeuvers: true, sustainedTurn: true))
    }

    func prime(_ sim: FreeSim) {
        for _ in 0..<8 { _ = sim.step(FreeInput(steer: 0, thumb: 1)) }
    }
}
