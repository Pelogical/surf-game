// Wave-dependent pacing (Pacing.swift, data/free.json `pacing`). Small waves start relaxed and stay forgiving, bigger
// and more intense sections ask for faster reactions, the drive still never snaps, relaxed players still ride the wave
// out and a hands-off rider still ends naturally. PACE| lines are the measured profiles for the PR:
//   now      = the game today (pocket drive, WaveGen peel 6.0-7.0 m/s at every size)
//   peel     = the proposed composer peel by size (data/free.json pacing.peelRefByWaveMm), section times kept
//   paced    = that peel plus FreeOptions.pacing (drive and board acceleration follow section intensity)
import XCTest
import Foundation
@testable import SurfCore

final class PacingTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var brk = try! WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!

    // Pacing is tuned for the pocket drive (build 7 rules). Under free movement (PR 75) it only scales face gravity and
    // is parked until Jack has played that build, so these guarantees are pinned with free movement off.
    static let game = FreeOptions(freeMovement: false)
    static let paced = FreeOptions(freeMovement: false, pacing: true)
    static let sizesFt = [4, 6, 8, 10, 12]
    static let seeds = [2001, 2002, 2003]

    struct Run {
        var outcome = "", seconds = 0.0, peel = 0.0, speed = 0.0, gap = 0.0, react = 0.0, maxStep = 0, falls = 0
        var paceMin = 1024, paceMax = 0
    }

    /// The same wave peeling at the proposed composer speed for its size: section times kept (the composer designs
    /// sections in seconds of peel), so lengths scale with the peel.
    func repeel(_ w: Wave) -> Wave {
        let ref = keysAt(content.free.pacing!.peelRefByWaveMm, w.heightMm)
        let mean = w.sections.filter { $0.type != "closeout" }.map(\.peelMmps).reduce(0, +) / max(1, w.sections.filter { $0.type != "closeout" }.count)
        let k = Double(ref) / Double(max(1, mean))
        func s(_ v: Int) -> Int { Int((Double(v) * k).rounded()) }
        var secs: [WaveSection] = []
        for x in w.sections {
            secs.append(WaveSection(type: x.type, startMm: s(x.startMm), lengthMm: s(x.lengthMm), peelMmps: s(x.peelMmps), pace: x.pace,
                                    barrelMm: x.barrelMm, sweetMm: x.sweetMm.map(s)))
        }
        return Wave(breakId: w.breakId, heightMm: w.heightMm, lengthMm: s(w.lengthMm), startSurferMm: w.startSurferMm, startFoamMm: w.startFoamMm,
                    sections: secs, seed: w.seed)
    }

    func gen(_ ft: Int, _ seed: Int) -> Wave {
        WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10)
    }

    func ride(_ w: Wave, board: String, options: FreeOptions, bot: RideBots.Bot, maxSeconds: Int = 90, trace: ((FreeSim) -> Void)? = nil) throws -> Run {
        let sim = try FreeSim(content: try content.riding(boards[board]!, wave: w), wave: w, options: options)
        var r = Run(), n = 0
        for t in 0..<(maxSeconds * sim.hz) where sim.st.mode != .done {
            let v0 = sim.st.v, trimming = sim.st.mode == .ride && sim.st.inTube == 0
            let ev = sim.step(bot(sim, t))
            if ev.contains(where: { $0.type == "tube_fall" }) { r.falls += 1 }
            if trimming && sim.st.mode == .ride && t > sim.hz { r.maxStep = max(r.maxStep, abs(sim.st.v - v0)) }
            if sim.st.mode != .done && t > 2 * sim.hz {
                n += 1
                let gap = Double(unitsToMm(sim.st.s - sim.st.foam)) / 1000, peel = Double(sim.st.peelMmps) / 1000
                r.peel += peel; r.speed += Double(sim.st.v) / 1000; r.gap += gap; r.react += gap / max(0.5, peel)
                r.paceMin = min(r.paceMin, sim.st.paceI); r.paceMax = max(r.paceMax, sim.st.paceI)
            }
            if t % sim.hz == 0 { trace?(sim) }
        }
        let d = Double(max(1, n))
        r.peel /= d; r.speed /= d; r.gap /= d; r.react /= d
        r.outcome = sim.outcome; r.seconds = Double(sim.st.tick) / Double(sim.hz)
        return r
    }

    func avg(_ rs: [Run]) -> Run {
        var a = Run(); let d = Double(rs.count)
        for r in rs { a.peel += r.peel / d; a.speed += r.speed / d; a.gap += r.gap / d; a.react += r.react / d; a.seconds += r.seconds / d
            a.maxStep = max(a.maxStep, r.maxStep); a.falls += r.falls; a.paceMin = min(a.paceMin, r.paceMin); a.paceMax = max(a.paceMax, r.paceMax) }
        a.outcome = rs.map { String($0.outcome.prefix(4)) }.joined(separator: ",")
        return a
    }

    func cell(_ r: Run) -> String {
        String(format: "peel %.1f v %.1f gap %.1f m react %.2f s ride %.0f s step %d [%@]", r.peel, r.speed, r.gap, r.react, r.seconds, r.maxStep, r.outcome)
    }

    // MARK: the profile tables

    func testPrintPacingProfiles() throws {
        print("PACE| ft | board | player | now | peel | paced (means over seeds \(Self.seeds); peel/v m/s, gap to the white water, react = gap / peel)")
        for ft in Self.sizesFt {
            for b in ["shortboard", "fish", "midlength", "longboard", "gun"] {
                for bn in ["thumb-still", "beginner", "carver", "rhythm-pumper", "ripper"] {
                    var now: [Run] = [], pe: [Run] = [], pa: [Run] = []
                    for seed in Self.seeds {
                        let w = gen(ft, seed), w2 = repeel(w)
                        now.append(try ride(w, board: b, options: Self.game, bot: RideBots.named(bn)))
                        pe.append(try ride(w2, board: b, options: Self.game, bot: RideBots.named(bn)))
                        pa.append(try ride(w2, board: b, options: Self.paced, bot: RideBots.named(bn)))
                    }
                    let x = avg(pa)
                    print("PACE| \(ft) | \(b) | \(bn) | \(cell(avg(now))) | \(cell(avg(pe))) | \(cell(x)) intensity \(x.paceMin)-\(x.paceMax)")
                }
            }
        }
    }

    /// Pacing inside one wave: the breaking section, its intensity and what the drive does, second by second.
    func testPrintPacingWithinAWave() throws {
        for ft in [4, 8, 12] {
            let w = repeel(gen(ft, 2002))
            var line: [String] = []
            _ = try ride(w, board: "shortboard", options: Self.paced, bot: RideBots.named("beginner")) { sim in
                let sec = w.sections[sim.st.fSec]
                line.append(String(format: "%@:%d/%.1f/%.1f", String(sec.type.prefix(4)), sim.st.paceI, Double(sim.st.peelMmps) / 1000, Double(sim.st.v) / 1000))
            }
            print("PACEWAVE| \(ft) ft seed 2002 (section:intensity/peel/board m/s each second) " + line.joined(separator: " "))
        }
    }

    // MARK: what must still hold with pacing on

    func testSectionIntensityFollowsTheWaveNotHeightAlone() throws {
        let P = content.free.pacing!
        func I(_ mm: Int, _ type: String, peel: Int? = nil) -> Int {
            let t = content.sectionTypes.first { $0.id == type }!
            return Pacing.intensity(P, waveMm: mm, powerQ10: t.powerQ10 ?? 1024, lipQ10: t.lipQ10 ?? 1024, peelMmps: peel ?? keysAt(P.peelRefByWaveMm, mm))
        }
        XCTAssertLessThan(I(1200, "open_wall"), I(3700, "open_wall"), "bigger is more intense")
        XCTAssertLessThan(I(2400, "crumble"), I(2400, "hollow"), "at one size a hollow section is more intense than a crumbling one")
        XCTAssertGreaterThan(I(2400, "hollow"), I(3000, "crumble"), "section type can outweigh a foot of height")
        XCTAssertLessThan(I(2400, "open_wall"), I(2400, "open_wall", peel: 8000), "a faster peel for the size is more intense")
        for mm in [1200, 2400, 3700] { print("PACE| intensity \(mm) mm: " + content.sectionTypes.map { "\($0.id) \(I(mm, $0.id))" }.joined(separator: ", ")) }
    }

    func testSmallWavesRelaxedBigWavesIntense() throws {
        var react: [Int: Double] = [:], speed: [Int: Double] = [:]
        for ft in Self.sizesFt {
            var rs: [Run] = []
            for seed in Self.seeds { rs.append(try ride(repeel(gen(ft, seed)), board: "shortboard", options: Self.paced, bot: RideBots.named("beginner"))) }
            let a = avg(rs); react[ft] = a.react; speed[ft] = a.speed
        }
        XCTAssertLessThan(speed[4]!, speed[8]!); XCTAssertLessThan(speed[8]!, speed[12]!)
        XCTAssertGreaterThan(react[4]!, react[12]!, "more time to read the wave on small waves")
    }

    func testRelaxedPlayersStillRideItOutAndHandsOffStillEnds() throws {
        for ft in Self.sizesFt {
            for b in boards.classes.map(\.id) {
                for seed in Self.seeds {
                    let w = repeel(gen(ft, seed))
                    for name in ["thumb-still", "lazy-beginner", "beginner", "releaser"] {
                        let r = try ride(w, board: b, options: Self.paced, bot: RideBots.named(name))
                        XCTAssertTrue(["completed", "closeout"].contains(r.outcome), "\(ft) ft \(b) \(name) seed \(seed): \(r.outcome) at \(r.seconds) s")
                    }
                    let h = try ride(w, board: b, options: Self.paced, bot: RideBots.named("hands-off"))
                    XCTAssertNotEqual(h.outcome, "completed", "\(ft) ft \(b) seed \(seed): hands off does not ride it out")
                    XCTAssertGreaterThanOrEqual(h.seconds, 6, "\(ft) ft \(b) seed \(seed): a real trim first")
                }
            }
        }
    }

    /// Section seams ease the drive: the largest one-tick speed change while trimming is no bigger with pacing than
    /// on the same wave without it (big waves already have steps from the barrel's pace; those are not pacing's).
    func testTheDriveNeverSnapsAcrossSections() throws {
        for ft in Self.sizesFt {
            for seed in Self.seeds {
                let w = repeel(gen(ft, seed))
                for bn in ["thumb-still", "beginner", "lazy-beginner", "releaser"] {   // trimmers: a carver's steps are its own bottom-turn charge
                    let a = try ride(w, board: "shortboard", options: Self.game, bot: RideBots.named(bn))
                    let b = try ride(w, board: "shortboard", options: Self.paced, bot: RideBots.named(bn))
                    XCTAssertLessThanOrEqual(b.maxStep, a.maxStep + 40, "\(ft) ft seed \(seed) \(bn): paced \(b.maxStep) vs \(a.maxStep) mm/s per tick")
                }
            }
        }
    }

    func testBarrelerNotWorseWithPacing() throws {
        var off = 0, on = 0
        for path in WaveLifeTests.waves {
            let w = try SurfContent.loadWave(Self.repo.appendingPathComponent(path))
            for b in boards.classes.map(\.id) {
                off += try ride(w, board: b, options: Self.game, bot: RideBots.named("barreler")).falls
                on += try ride(w, board: b, options: Self.paced, bot: RideBots.named("barreler")).falls
            }
        }
        print("PACE| barreler tube falls on the WaveLife waves x 5 boards: drive \(off), paced \(on)")
        XCTAssertLessThanOrEqual(on, off)
    }

    func testOffIsUnchanged() throws {
        let w = gen(8, 2001)
        let a = try FreeSim(content: content, wave: w, options: Self.game), b = try FreeSim(content: content, wave: w, options: FreeOptions(freeMovement: false, pacing: false))
        for t in 0..<1800 where a.st.mode != .done {
            let inp = RideBots.named("carver")(a, t)
            _ = a.step(inp); _ = b.step(inp)
            XCTAssertEqual(a.st.v, b.st.v); XCTAssertEqual(a.st.s, b.st.s)
        }
        XCTAssertEqual(a.st.paceI, 0)
        XCTAssertEqual(try FreeSim(content: content, wave: w, options: FreeOptions(pacing: true)).rulesStamp, content.free.gameRulesVersion! + " +pacing")
        XCTAssertEqual(try FreeSim(content: content, wave: w, options: Self.paced).rulesStamp, content.free.gameRulesVersion! + " -free +pacing")
    }
}
