// Wave life (Jack 2026-12-09): no inactivity timer and no forced wipeout. A surfer who stops surfing trims for a while,
// then sags into the trough, loses speed and is run down by the white water or reaches the end of the wave; a surfer
// who keeps surfing is not punished. These tests pin that down and print the tuning tables for the PR.
import XCTest
import Foundation
@testable import SurfCore

final class WaveLifeTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var judgeData = try! JudgeData.load(Self.repo.appendingPathComponent("data/trick_scoring.json"))

    typealias Bot = (FreeSim, Int) -> FreeInput
    /// Players, from none to keen. Steer is the thumb's offset: negative aims up the face, positive down.
    static let bots: [(String, Bot)] = [
        ("hands-off", { _, _ in FreeInput() }),
        ("thumb-still", { _, _ in FreeInput(steer: 0, thumb: 1) }),
        // A beginner who only notices every 3 s that they are low and nudges up for half a second.
        ("lazy-beginner", { sim, t in
            let nudge = t % 180 < 30 && sim.st.h < 520
            return FreeInput(steer: nudge ? -60 : 0, thumb: 1)
        }),
        // A beginner holding a line: aims back toward the middle of the face, reacting four times a second.
        ("beginner", { sim, t in
            let e = sim.st.h - 600
            return FreeInput(steer: max(-70, min(70, e / 4)), thumb: 1)
        }),
        // Carves between the bottom and the top of the face, turning on height like a player watching the wave.
        ("carver", { sim, _ in
            let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 750
            return FreeInput(steer: down ? 70 : -70, thumb: 1)
        }),
        // Pumps: a quick swing around a held line in the middle of the face.
        ("pumper", { sim, t in FreeInput(steer: max(-90, min(90, (sim.st.h - 600) / 4 + Int(45 * sin(Double(t) / 20)))), thumb: 1) }),
        // Carves and hits a top turn whenever it arrives high on the face, at most every 1.5 s: tricks for the score.
        ("ripper", { sim, t in
            let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 700
            let hit = !down && sim.st.h > 600 && sim.st.ang > 100 && t % 90 < 3
            return FreeInput(steer: down ? 70 : -100, swipe: hit ? 2 : 0, thumb: 1)
        }),
        // Blind swings that ignore the wave and keep dropping into the flats: the reference rules carried these along.
        ("naive-swing", { _, t in FreeInput(steer: (t / 60) % 2 == 0 ? 70 : -70, thumb: 1) }),
        ("naive-sine", { _, t in FreeInput(steer: Int(100 * sin(Double(t) / 25)), thumb: 1) }),
    ]

    struct Run { let outcome: String; let seconds: Double; let raw: Int; let judged: Int; let behindAt: Double? }

    func ride(_ wave: Wave, board: String, life: Bool, bot: Bot, maxSeconds: Int = 90) throws -> Run {
        let b = boards[board]!
        let ridden = try content.riding(b, wave: wave)
        let sim = try FreeSim(content: ridden, wave: wave, options: FreeOptions(waveLife: life))
        let judge = RideJudge(data: judgeData, wave: wave, boardClass: board, tierSpeeds: ridden.free.tierSpeedMmps)
        var behind: Double? = nil
        for t in 0..<(maxSeconds * sim.hz) where sim.st.mode != .done {
            judge.observe(sim.st, sim.step(bot(sim, t)))
            // "Behind the pocket": closer to the white water than the grace, the moment the foam starts to win.
            if behind == nil && sim.st.mode != .done && sim.st.s - sim.st.foam < mmToUnits(2500) && t > 2 * sim.hz { behind = Double(t) / Double(sim.hz) }
        }
        return Run(outcome: sim.outcome, seconds: Double(sim.st.tick) / Double(sim.hz), raw: sim.st.score, judged: judge.scoreMilli, behindAt: behind)
    }

    func wave(_ path: String) throws -> Wave { try SurfContent.loadWave(Self.repo.appendingPathComponent(path)) }
    static let waves = ["data/waves/newport_rep.json", "data/waves/generated/newport-s1001.json", "data/waves/generated/newport-s1002.json",
                        "data/waves/generated/newport-s1003.json", "data/waves/generated/newport-s34.json", "data/waves/big_wave_test.json"]

    /// The defect: hands off, the reference rules ride the face to the end of the wave. With wave life the same
    /// surfer is out of the pocket well before that, on every board, without a timer.
    func testAHandsOffSurferDoesNotRideForever() throws {
        for path in Self.waves {
            let w = try wave(path)
            for b in boards.classes.map(\.id) {
                let before = try ride(w, board: b, life: false, bot: Self.bots[0].1)
                let after = try ride(w, board: b, life: true, bot: Self.bots[0].1)
                XCTAssertEqual(after.outcome == "riding", false, "\(path) \(b): the ride ends")
                XCTAssertLessThan(after.seconds, before.seconds, "\(path) \(b): hands off ends sooner than before")
                XCTAssertGreaterThanOrEqual(after.seconds, 3, "\(path) \(b): a short natural trim first")
            }
        }
    }

    /// Accessibility: a beginner who just keeps a line on the face, and a keen surfer, still ride the wave out.
    func testSurfersWhoSurfStillRideTheWave() throws {
        for path in Self.waves {
            let w = try wave(path)
            for b in boards.classes.map(\.id) {
                for name in ["lazy-beginner", "beginner", "carver", "pumper", "ripper"] {
                    let bot = Self.bots.first { $0.0 == name }!.1
                    let before = try ride(w, board: b, life: false, bot: bot), after = try ride(w, board: b, life: true, bot: bot)
                    // Wave life never runs down a surfer who is surfing. (Lip and barrel falls are the tricks' own risk.)
                    if ["completed", "closeout"].contains(before.outcome) {
                        XCTAssertNotEqual(after.outcome, "foam", "\(path) \(b) \(name): \(before.outcome) -> \(after.outcome)")
                    }
                }
            }
        }
    }

    /// The barrel: waiting in the slot for a throwing section is a surfing decision, not idling. The recorded clean
    /// barrels still come out clean.
    func testTheBarrelStillWorks() throws {
        let index = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/index.json"))) as! [String: Any]
        XCTAssertTrue((index["cases"] as! [String]).contains("barrel_clean"))
        for name in ["barrel_clean", "tube_low_line"] {
            let r = try replay(name, life: true)
            XCTAssertTrue(["completed", "closeout"].contains(r.outcome), "\(name): \(r.outcome)")
        }
    }

    func replay(_ name: String, life: Bool) throws -> (outcome: String, seconds: Double, judged: Int) {
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
        let w = try wave(fx["wave"] as! String)
        var o = FreeOptions(waveLife: life)
        let opts = fx["opts"] as? [String: Any] ?? [:]
        if let s = opts["surfer"] as? [String: Any] { o.surfer = SurferStats(skill: int(s["skill"]), speed: int(s["speed"]), style: int(s["style"])) }
        if let l = opts["loadout"] as? [String: Any] { o.turnLoadout = l["turn"] as? [String] }
        let sim = try FreeSim(content: content, wave: w, options: o)
        let judge = RideJudge(data: judgeData, wave: w, tierSpeeds: content.free.tierSpeedMmps)
        let inputs = fx["inputs"] as! [[Any]]
        // After the recording ends the player lets go, so every ride finishes (the reference rides stop where the tape does).
        for t in 0..<(90 * sim.hz) where sim.st.mode != .done {
            var inp = FreeInput()
            if t < inputs.count {
                let rec = inputs[t]
                inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
            }
            judge.observe(sim.st, sim.step(inp))
        }
        return (sim.outcome, Double(sim.st.tick) / Double(sim.hz), judge.scoreMilli)
    }

    /// The tuning table for the PR: every bot on every wave and board, reference rules vs wave life.
    func testPrintTuningTable() throws {
        print("WL| wave | board | player | before: outcome s judged raw | after: outcome s judged raw | behind pocket at")
        for path in Self.waves {
            let w = try wave(path)
            let name = (path as NSString).lastPathComponent.replacingOccurrences(of: ".json", with: "")
            for b in boards.classes.map(\.id) {
                for (bn, bot) in Self.bots {
                    let x = try ride(w, board: b, life: false, bot: bot), y = try ride(w, board: b, life: true, bot: bot)
                    print(String(format: "WL| %@ %.1fft | %@ | %@ | %@ %.1f %.2f %d | %@ %.1f %.2f %d | %@", name, Double(w.heightMm) / 304.8, b, bn,
                                 x.outcome, x.seconds, Double(x.judged) / 1000, x.raw, y.outcome, y.seconds, Double(y.judged) / 1000, y.raw,
                                 y.behindAt.map { String(format: "%.1f", $0) } ?? "-"))
                }
            }
        }
    }

    /// The recorded rides (tests/fixtures/free), replayed under wave life: outcome, length and judged score.
    /// Open-loop tapes: a player would react to a wave that behaves differently, a tape cannot.
    func testPrintRecordedRides() throws {
        let index = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/index.json"))) as! [String: Any]
        for name in index["cases"] as! [String] {
            let a = try replay(name, life: false), b = try replay(name, life: true)
            print(String(format: "WLREC| %@ | %@ %.1f %.2f | %@ %.1f %.2f", name, a.outcome, a.seconds, Double(a.judged) / 1000, b.outcome, b.seconds, Double(b.judged) / 1000))
        }
    }

    /// Jack 2026-12-09: Newport waves go up to 4-6 / 6-8 / 8-10 / 10-12 ft faces. The same bots on generated Newport
    /// waves at those sizes, so wave life can be tuned for them before the new size range lands.
    func testPrintSizeSweep() throws {
        let brk = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        print("WLSIZE| ft | board | player | seeds: outcome s (reference -> wave life)")
        for ft in [5, 7, 9, 11] {
            let mm = ft * 3048 / 10
            for b in boards.classes.map(\.id) {
                for (bn, bot) in Self.bots where !bn.hasPrefix("naive") {
                    var cells: [String] = []
                    for seed in [2001, 2002, 2003] {
                        let w = WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: mm)
                        let x = try ride(w, board: b, life: false, bot: bot), y = try ride(w, board: b, life: true, bot: bot)
                        cells.append(String(format: "%@ %.1f -> %@ %.1f", x.outcome, x.seconds, y.outcome, y.seconds))
                    }
                    print("WLSIZE| \(ft) | \(b) | \(bn) | " + cells.joined(separator: " ; "))
                }
            }
        }
    }
}
