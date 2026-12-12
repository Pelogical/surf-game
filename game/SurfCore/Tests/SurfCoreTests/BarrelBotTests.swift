import XCTest
@testable import SurfCore

/// The barrel screenshot bots reach the state each shot freezes on, on the tube_lab wave the UI test rides
/// (BarrelScreenshotUITests). The app-side freeze also needs the barrel view fully up; this checks the rules side.
final class BarrelBotTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))

    struct Seen { var covered = 0, deepTicks = 0, maxDepthQ10 = 0, high = 0, low = 0, exited = 0, fall = "", outcome = "", seconds = 0.0 }

    func ride(bot: String, shot: String, assisted: Bool) throws -> Seen {
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/tube_lab.json"))
        var opt = FreeOptions(); opt.assistedBarrel = assisted
        let sim = try FreeSim(content: content, wave: wave, options: opt)
        var s = Seen()
        for _ in 0..<(60 * 90) where sim.st.mode != .done {
            let ev = sim.step(BarrelBots.input(kind: bot, shot: shot, sim: sim))
            if sim.st.inTube != 0 {
                s.covered += 1
                let d = sim.tubeView.depthQ10
                s.maxDepthQ10 = max(s.maxDepthQ10, d)
                // The app's depth for the "deep" shot (GameScene.barrelDepth): 0 at the barrel's mouth, 1 at the foam ball.
                let foamBall = Double(content.free.tube.foamBallMm) / 1000, gap = Double(unitsToMm(sim.st.s - sim.st.foam)) / 1000
                let barrel = max(foamBall + 0.5, Double(unitsToMm(sim.barrelLength)) / 1000)
                if sim.st.tubeT > sim.tubePullTicks + 30 && (barrel - gap) / (barrel - foamBall) > 0.55 { s.deepTicks += 1 }
                if sim.st.tubeSide > 0 { s.high += 1 }
                if sim.st.tubeSide < 0 { s.low += 1 }
            }
            for e in ev { if e.type == "tube_fall" { s.fall = e.text ?? "?" }; if e.type == "tube_exited" { s.exited += 1 } }
        }
        s.outcome = sim.outcome; s.seconds = Double(sim.st.tick) / 60
        return s
    }

    func testEveryShotIsReachable() throws {
        print("BOT| rules | bot | shot | outcome | s | covered | max depth | deep ticks | high | low | exits | fall")
        var seen: [String: Seen] = [:]
        for assisted in [true, false] {
            for (bot, shot) in [("hold", "shallow"), ("hold", "deep"), ("hold", "exit"), ("edgeHigh", "edgeHigh"), ("edgeLow", "edgeLow"), ("high", "fallHigh"), ("low", "fallLow"), ("foam", "fallFoam")] {
                let s = try ride(bot: bot, shot: shot, assisted: assisted)
                seen["\(assisted ? "assist" : "old")/\(shot)"] = s
                print("BOT| \(assisted ? "assist" : "old") | \(bot) | \(shot) | \(s.outcome) | \(s.seconds) | \(s.covered) | \(s.maxDepthQ10) | \(s.deepTicks) | \(s.high) | \(s.low) | \(s.exited) | \(s.fall)")
            }
        }
        // What each shot's freeze needs from the rules, under the rules the UI test rides it with.
        func need(_ key: String, _ ok: (Seen) -> Bool, _ what: String) { XCTAssertTrue(ok(seen[key]!), "\(key): \(what) (\(seen[key]!))") }
        need("assist/shallow", { $0.covered > 60 && $0.exited == 1 }, "a covered stretch that comes out")
        need("assist/deep", { $0.deepTicks > 60 && $0.fall == "" }, "the braking hold bot sits deep and survives")
        need("assist/exit", { $0.exited == 1 && $0.fall == "" }, "the barrel is ridden out")
        need("assist/edgeHigh", { $0.high >= 8 && $0.covered - $0.high > 90 }, "pushed against the roof")
        need("assist/edgeLow", { $0.low > 0 }, "on the low side")
        need("assist/fallHigh", { $0.fall == "high" }, "a roof fall")
        need("assist/fallFoam", { $0.fall == "foam" }, "the foam ball takes a full brake")
        need("old/fallLow", { $0.fall == "low" }, "the low fall under the build 5 rules (the UI test passes -assistedBarrel NO)")
        XCTAssertEqual(seen["assist/fallLow"]!.fall, "", "the assisted barrel has no low fall")
    }
}
