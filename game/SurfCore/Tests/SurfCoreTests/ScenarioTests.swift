// QA scenario report (brief "Operation One More Wave" 5.1/5.2): every scripted input style on several Newport waves,
// every board class and three surfer builds, measured headless. The table goes to the log between
// "SCENARIO-REPORT-BEGIN" and "SCENARIO-REPORT-END" (one JSON object per line) so the polish thread can diff it
// before and after a rules change. Only the sanity checks below can fail: the numbers are measurements, not gates.
import XCTest
import Foundation
@testable import SurfCore

final class ScenarioTests: XCTestCase {
    static let repo = FixtureTests.repo

    func testScriptsAreDeterministicAndIntegerOnly() {
        for k in ScenarioKind.allCases {
            let s = ScenarioScript(k, seed: 7)
            for t in [0, 1, 59, 600, 4321] {
                let a = s.input(at: t), b = s.input(at: t)
                XCTAssertEqual(a.steer, b.steer, k.rawValue)
                XCTAssertEqual(a.swipe, b.swipe, k.rawValue)
                if let st = a.steer { XCTAssertTrue((-100...100).contains(st), "\(k.rawValue) steer \(st)") }
            }
        }
        XCTAssertEqual(ScenarioScript.wave(0, period: 48, amp: 80), 0)
        XCTAssertEqual(ScenarioScript.wave(12, period: 48, amp: 80), 80)
        XCTAssertEqual(ScenarioScript.wave(36, period: 48, amp: 80), -80)
    }

    func testScenarioReport() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let boards = try BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
        let waves = ["newport_rep.json", "generated/newport-s34.json", "generated/newport-s1001.json",
                     "generated/newport-s1002.json", "tube_lab.json"]
        let builds: [(String, SurferStats?)] = [("default", nil), ("new", SurferStats(skill: 1, speed: 1, style: 1)),
                                                ("maxed", SurferStats(skill: 10, speed: 10, style: 10))]
        var rows: [ScenarioMetrics] = []
        for w in waves {
            let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/" + w))
            for b in boards.classes {
                let ridden = try content.riding(b, wave: wave)
                for (bn, stats) in builds {
                    // The full matrix on the shortboard; other boards only with the default build (keeps the run short).
                    if b.id != "shortboard" && bn != "default" { continue }
                    for k in ScenarioKind.allCases {
                        let sim = try FreeSim(content: ridden, wave: wave, options: FreeOptions(surfer: stats))
                        rows.append(ScenarioMetrics.ride(sim, script: ScenarioScript(k), scenario: k.rawValue, wave: w,
                                                         board: b.id, build: bn))
                    }
                }
            }
        }
        // Sanity: every ride ends or reaches the cap, and the report is not empty.
        XCTAssertGreaterThan(rows.count, 100)
        for r in rows { XCTAssertGreaterThan(r.ticks, 0, "\(r.scenario) \(r.wave) \(r.board)") }

        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        print("SCENARIO-REPORT-BEGIN rules=\(content.free.rulesVersion) rows=\(rows.count)")
        for r in rows { print(String(data: try enc.encode(r), encoding: .utf8)!) }
        print("SCENARIO-REPORT-END")

        // A readable summary per scenario on the shortboard, default build, across the waves.
        print("SCENARIO-SUMMARY scenario | rides | mean s | outcomes | mean v mm/s | v gain 2s | pocket mean mm | tricks | score")
        for k in ScenarioKind.allCases {
            let r = rows.filter { $0.scenario == k.rawValue && $0.board == "shortboard" && $0.build == "default" }
            guard !r.isEmpty else { continue }
            let n = Double(r.count)
            let secs = Double(r.map(\.ticks).reduce(0, +)) / n / 60
            var outs: [String: Int] = [:]
            r.forEach { outs[$0.outcome, default: 0] += 1 }
            let o = outs.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
            func f1(_ x: Double) -> String { String(Double(Int((x * 10).rounded())) / 10) }
            print("SCENARIO-SUMMARY \(k.rawValue) | \(r.count) | \(f1(secs)) | \(o) | \(r.map(\.vMeanMmps).reduce(0, +) / r.count) | "
                  + "\(r.map(\.vGain2sMmps).reduce(0, +) / r.count) | \(r.map(\.pocketMeanMm).reduce(0, +) / r.count) | "
                  + "\(f1(Double(r.map(\.tricks).reduce(0, +)) / n)) | \(f1(Double(r.map(\.scoreMilli).reduce(0, +)) / n / 1000))")
        }
    }
}
