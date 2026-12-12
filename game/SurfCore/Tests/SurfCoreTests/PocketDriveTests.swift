// Pocket drive (Operation One More Wave 1.5, 1.6, 1.15): forward speed comes from the wave. A player who holds a line,
// rests the thumb or lifts it for a moment rides the wave out; a player who lets go entirely trims for a while and the
// ride then ends naturally (no timer). These tests pin that down and print the comparison tables for the PR:
// reference rules, wave life alone (PR 30), and wave life with the pocket drive (the game's default).
import XCTest
import Foundation
@testable import SurfCore

class PocketDriveTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var judgeData = try! JudgeData.load(Self.repo.appendingPathComponent("data/trick_scoring.json"))

    static let reference = FreeOptions(waveLife: false)
    static let lifeOnly = FreeOptions(waveLife: true, pocketDrive: false)
    /// The game's options; PocketDrivePacedTests reruns every check with wave pacing on.
    class var game: FreeOptions { FreeOptions() }

    struct Run { var moves: [String] = []; var bottomTicks: [Int] = []; let outcome: String; let seconds: Double; let judged: Int; let maxStepMmps: Int; let minGapMm: Int; var meanGapMm = 0; var clampShare = 0.0 }

    func ride(_ wave: Wave, board: String, options: FreeOptions, bot: RideBots.Bot, maxSeconds: Int = 90) throws -> Run {
        let ridden = try content.riding(boards[board]!, wave: wave)
        let sim = try FreeSim(content: ridden, wave: wave, options: options)
        let judge = RideJudge(data: judgeData, wave: wave, boardClass: board, tierSpeeds: ridden.free.tierSpeedMmps, assisted: sim.pocketDriveOn)
        var maxStep = 0, minGap = Int.max, gapSum = 0, gapN = 0, clamped = 0
        let ahead = ridden.free.limit.aheadMm
        for t in 0..<(maxSeconds * sim.hz) where sim.st.mode != .done {
            let v0 = sim.st.v, trimming = sim.st.mode == .ride && sim.st.inTube == 0
            judge.observe(sim.st, sim.step(bot(sim, t)))
            if trimming && sim.st.mode == .ride && t > sim.hz { maxStep = max(maxStep, abs(sim.st.v - v0)) }
            if sim.st.mode != .done && t > 2 * sim.hz {
                let g = unitsToMm(sim.st.s - sim.st.foam)
                minGap = min(minGap, g); gapSum += g; gapN += 1
                if g >= ahead - 50 { clamped += 1 }
            }
        }
        return Run(moves: judge.names, bottomTicks: judge.moves.filter { judgeData.moves[$0.id]?.family == "bottom_turn" }.map(\.tick), outcome: sim.outcome, seconds: Double(sim.st.tick) / Double(sim.hz), judged: judge.scoreMilli, maxStepMmps: maxStep,
                   minGapMm: minGap, meanGapMm: gapN > 0 ? gapSum / gapN : 0, clampShare: gapN > 0 ? Double(clamped) / Double(gapN) : 0)
    }

    func wave(_ path: String) throws -> Wave { try SurfContent.loadWave(Self.repo.appendingPathComponent(path)) }
    static let waves = WaveLifeTests.waves
    static let relaxed = ["thumb-still", "lazy-beginner", "beginner", "releaser"]

    /// Staying on the board is easy: holding a line, resting the thumb, or lifting it for a moment rides the wave out
    /// on every board. (1.5, 1.16: no board is frustrating because its forward drive is too weak.)
    func testRelaxedPlayersRideTheWaveOnEveryBoard() throws {
        for path in Self.waves {
            let w = try wave(path)
            for b in boards.classes.map(\.id) {
                for name in Self.relaxed {
                    let r = try ride(w, board: b, options: Self.game, bot: RideBots.named(name))
                    // Free movement's barrel is a balance (Jack 2026-12-11): a thumb that does not work against the lift can be
                    // thrown over in a long barrel. That is the one way a relaxed player goes down; build 7's rules never do.
                    XCTAssertTrue(["completed", "closeout", "fall_tube"].contains(r.outcome), "\(path) \(b) \(name): \(r.outcome) at \(r.seconds) s")
                    var b7 = Self.game; b7.freeMovement = false
                    let r7 = try ride(w, board: b, options: b7, bot: RideBots.named(name))
                    XCTAssertTrue(["completed", "closeout"].contains(r7.outcome), "build 7 \(path) \(b) \(name): \(r7.outcome) at \(r7.seconds) s")
                }
            }
        }
    }

    /// Carving without flicks is surfing: a rider who draws rail turns up and down the face is scored for them, well
    /// under what flicked maneuvers earn. A resting or pumping thumb draws none (assistance itself is not rewarded).
    func testDrawnCarvesScoreWithoutFlicks() throws {
        let brk = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        let drawn = Set(judgeData.rules.drawnCarve!.tiers)
        print("CARVE| wave | player | outcome | judged | drawn carves | moves")
        for ft in [6, 8, 11] {
            for seed in [11, 12, 70001] {
                let w = WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10)
                for name in ["hands-off", "thumb-still", "held-high", "held-low", "beginner", "rhythm-pumper", "pumper", "carver", "late-carver", "ripper"] {
                    // A thumb parked off-centre and never moved: the wave moves the board, the player turns nothing.
                    let held: RideBots.Bot? = name == "held-high" ? { _, _ in FreeInput(steer: -38, thumb: 1) } : name == "held-low" ? { _, _ in FreeInput(steer: 38, thumb: 1) } : nil
                    // Holds a line for five seconds, then carves: the trim before it does not cost the carves.
                    let late: RideBots.Bot? = name == "late-carver" ? { sim, t in t < 300 ? RideBots.named("beginner")(sim, t) : RideBots.named("carver")(sim, t) } : nil
                    let r = try ride(w, board: "shortboard", options: Self.game, bot: held ?? late ?? RideBots.named(name))
                    let n = r.moves.filter(drawn.contains).count
                    print("CARVE| \(ft) ft s\(seed) | \(name) | \(r.outcome) | \(r.judged) | \(n) | \(Dictionary(r.moves.map { ($0, 1) }, uniquingKeysWith: +).sorted { $0.key < $1.key }.map { "\($0.key)x\($0.value)" }.joined(separator: " "))")
                    for (a, b) in zip(r.bottomTicks, r.bottomTicks.dropFirst()) { XCTAssertGreaterThan(b - a, 45, "\(ft) ft seed \(seed) \(name): one bottom turn paid twice (\(a), \(b))") }
                    if name == "late-carver" { XCTAssertGreaterThanOrEqual(n, 1, "\(ft) ft seed \(seed): a carve after a long trim still scores") }
                    else if name == "carver" {
                        XCTAssertGreaterThanOrEqual(n, 2, "\(ft) ft seed \(seed): a carved wave has scored turns")
                        XCTAssertGreaterThan(r.judged, 1000, "\(ft) ft seed \(seed): carving scores")
                    } else if name != "pumper" && name != "ripper" {
                        XCTAssertEqual(n, 0, "\(ft) ft seed \(seed) \(name): no carve was drawn")
                    }
                }
            }
        }
    }

    /// Hands off: a limited trim, then the ride ends on its own (1.15). Never forever, never instantly.
    func testHandsOffTrimsThenTheRideEnds() throws {
        for path in Self.waves {
            let w = try wave(path)
            for b in boards.classes.map(\.id) {
                for name in ["hands-off", "lifted"] {
                    let r = try ride(w, board: b, options: Self.game, bot: RideBots.named(name))
                    XCTAssertNotEqual(r.outcome, "riding", "\(path) \(b) \(name)")
                    XCTAssertNotEqual(r.outcome, "completed", "\(path) \(b) \(name): hands off does not ride the wave out")
                    XCTAssertGreaterThanOrEqual(r.seconds, 6, "\(path) \(b) \(name): a real trim first")
                }
            }
        }
    }

    /// No leash: surfers who steer or pump sit in the pocket, not pinned on the forward limit (limit.aheadMm).
    func testTheDriveDoesNotPinSurfersAhead() throws {
        print("LEASH| wave | board | player | mean gap mm | share of ride on the forward limit")
        var worst = 0.0
        for path in Self.waves {
            let w = try wave(path)
            for b in boards.classes.map(\.id) {
                for name in ["thumb-still", "beginner", "carver", "pumper", "rhythm-pumper", "ripper"] {
                    let r = try ride(w, board: b, options: Self.game, bot: RideBots.named(name))
                    print("LEASH| \((path as NSString).lastPathComponent) | \(b) | \(name) | \(r.meanGapMm) | \(String(format: "%.2f", r.clampShare))")
                    worst = max(worst, r.clampShare)
                    // Pumping adds speed directly (Rhythm release and momentum), so a pumper can still reach the limit on
                    // some fast waves; it must not live there. Follow-up with the pumping thread: bank the surplus.
                    let cap = name.hasSuffix("pumper") ? 0.5 : 0.25
                    XCTAssertLessThan(r.clampShare, cap, "\(path) \(b) \(name): pinned on the forward limit")
                }
            }
        }
        print("LEASH| worst share on the forward limit \(String(format: "%.2f", worst))")
    }

    /// Players who surf are never run down by the white water because of the drive.
    func testSurfersAreNeverRunDown() throws {
        for path in Self.waves {
            let w = try wave(path)
            for b in boards.classes.map(\.id) {
                for name in ["carver", "pumper", "rhythm-pumper", "ripper"] {
                    let r = try ride(w, board: b, options: Self.game, bot: RideBots.named(name))
                    XCTAssertNotEqual(r.outcome, "foam", "\(path) \(b) \(name)")
                }
            }
        }
    }

    /// No snapping: while trimming, the drive never changes speed faster than its acceleration cap allows (plus the
    /// wave's own gravity and push, which were already there).
    func testTheDriveNeverSnaps() throws {
        let F = content.free, D = F.pocketDrive!
        let w = try wave(Self.waves[0])
        let drift = try ride(w, board: "shortboard", options: Self.reference, bot: RideBots.named("beginner")).maxStepMmps
        let r = try ride(w, board: "shortboard", options: Self.game, bot: RideBots.named("beginner"))
        XCTAssertLessThanOrEqual(r.maxStepMmps, drift + D.maxAccMmps2 / 60 + 1, "largest speed change per tick")
    }

    /// Barrel accessibility at Jack's sizes: a player who is only holding a line is never eaten by a barrel they did not
    /// choose. Under build 5's barrel rules they are not paid for it either. Under the assisted barrel (Jack's barrel
    /// overhaul, 2026-12-10: "easy to get a basic barrel") a thumb resting on the screen rides a short shallow barrel
    /// that is worth a little: never more than a basic score, and nothing with the thumb lifted.
    func testRelaxedPlayersAreNotEatenByBarrelsTheyDidNotChoose() throws {
        let brk = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        for ft in [5, 7, 9, 11] {
            for seed in [2001, 2002, 2003] {
                let w = WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10)
                for b in boards.classes.map(\.id) {
                    for name in Self.relaxed {
                        var old = Self.game; old.assistedBarrel = false; old.freeMovement = false
                        var b7 = Self.game; b7.freeMovement = false   // build 7's assisted barrel; free movement's barrel is a balance and can throw a resting thumb (BarrelBalanceTests)
                        for (rules, opt, most) in [("build5 barrel", old, 1000), ("assisted barrel", b7, 4000)] {
                            let r = try ride(w, board: b, options: opt, bot: RideBots.named(name))
                            XCTAssertNotEqual(r.outcome, "fall_tube", "\(rules) \(ft) ft seed \(seed) \(b) \(name)")
                            XCTAssertNotEqual(r.outcome, "foam", "\(rules) \(ft) ft seed \(seed) \(b) \(name)")
                            XCTAssertLessThan(r.judged, most, "\(rules) \(ft) ft seed \(seed) \(b) \(name): \(most == 1000 ? "no pay for a barrel nobody rode" : "a resting thumb's barrel is a basic score at most")")
                            if b == "shortboard" { print("RELAXED| \(rules) | \(ft) ft s\(seed) | \(name) | \(r.outcome) | judged \(r.judged)") }
                        }
                    }
                }
            }
        }
    }

    /// A rider who chooses the barrel and holds its sweet line rides it out and banks it, at every size.
    func testABarrelRiddenOnTheSweetLineComesOutClean() throws {
        let brk = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        for ft in [5, 7, 9, 11] {
            for seed in [2001, 2002] {   // both have a hollow section
                let w = WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10)
                let r = try ride(w, board: "shortboard", options: Self.game, bot: RideBots.named("barreler"))
                XCTAssertNotEqual(r.outcome, "fall_tube", "\(ft) ft seed \(seed)")
                XCTAssertGreaterThan(r.judged, 1000, "\(ft) ft seed \(seed): the barrel is scored")
            }
        }
    }

    /// The knobs other threads use: a stronger assist for the first wave, and the launch speed for the takeoff/Stoke.
    func testAssistAndLaunchKnobs() throws {
        let w = try wave(Self.waves[0])
        var strong = Self.game; strong.assistQ10 = 1536
        for b in boards.classes.map(\.id) {
            let normal = try ride(w, board: b, options: Self.game, bot: RideBots.named("hands-off"))
            let helped = try ride(w, board: b, options: strong, bot: RideBots.named("hands-off"))
            XCTAssertGreaterThanOrEqual(helped.seconds, normal.seconds, "\(b): more assist trims at least as long")
        }
        var fast = Self.game; fast.startMmps = content.free.startMmps + 1500
        let sim = try FreeSim(content: content, wave: w, options: fast)
        XCTAssertEqual(sim.st.v, content.free.startMmps + 1500)
        XCTAssertEqual(try FreeSim(content: content, wave: w, options: Self.game).st.v, content.free.startMmps)
    }

    /// The barrel screenshot bots (GameScene barrelBot, BarrelScreenshotUITests) on tube_lab under the game rules: one that
    /// never steers is spat out; one that rides above the band after the pull-in falls high (the "fall-high" shot).
    func testBarrelShotBots() throws {
        let w = try wave("data/waves/tube_lab.json")
        func bot(_ high: Bool) -> RideBots.Bot {
            { sim, _ in
                let st = sim.st, band = Double(sim.tubeBandHalf(st.tubeT))
                if !high { return FreeInput(steer: 0, thumb: 1) }
                // Assisted barrel: the roof only takes a rider pushing up hard (as GameScene's bot does).
                if sim.barrelAssist != nil && st.inTube != 0 && st.tubeT > sim.tubePullTicks { return FreeInput(steer: -127, thumb: 1) }
                let offset = st.inTube != 0 && st.tubeT > sim.tubePullTicks ? band * 1.6 : 0
                let err = Double(st.h - sim.tubeSweet) - offset
                return FreeInput(steer: Int(max(-127, min(127, (err * 0.9 + (st.inTube != 0 ? 25 : 0)).rounded()))), thumb: 1)
            }
        }
        // Build 7's assisted barrel (free movement off): a thumb that never steers is carried through. Under free
        // movement the barrel is a balance (BarrelBalanceTests): a resting thumb can be thrown over.
        var b7 = Self.game; b7.freeMovement = false
        XCTAssertNotEqual(try ride(w, board: "shortboard", options: b7, bot: bot(false)).outcome, "fall_tube")
        XCTAssertEqual(try ride(w, board: "shortboard", options: b7, bot: bot(true)).outcome, "fall_tube")
        XCTAssertEqual(try ride(w, board: "shortboard", options: Self.game, bot: bot(true)).outcome, "fall_tube")
        var old = Self.game; old.assistedBarrel = false                     // build 5's barrel: riding above the band falls
        XCTAssertNotEqual(try ride(w, board: "shortboard", options: old, bot: bot(false)).outcome, "fall_tube")
        XCTAssertEqual(try ride(w, board: "shortboard", options: old, bot: bot(true)).outcome, "fall_tube")
    }

    /// Stoke: more Speed launches faster off the takeoff; the lowest still gets the full base start. Only under the
    /// game's drive, so the reference rules keep data/free.json startMmps.
    func testStokeLaunchesFaster() throws {
        let w = try wave(Self.waves[0]), base = content.free.startMmps, per = content.free.pocketDrive!.launchMmpsPerSpeed!
        func v(_ speed: Int, _ o: FreeOptions) throws -> Int {
            var o = o; o.surfer = SurferStats(skill: 5, speed: speed, style: 5)
            return try FreeSim(content: content, wave: w, options: o).st.v
        }
        XCTAssertEqual(try v(1, Self.game), base, "low Stoke keeps the full start")
        XCTAssertEqual(try v(10, Self.game), base + 9 * per)
        XCTAssertLessThanOrEqual(9 * per * 100, base * 20, "top Stoke is a lift, not a different game (at most +20%)")
        XCTAssertEqual(try v(10, Self.reference), base, "reference rules unchanged")
        XCTAssertEqual(try v(10, Self.lifeOnly), base)
    }

    /// The rule-set stamp: the game rules version with every game option on, the reference version otherwise.
    func testRulesStamp() throws {
        let w = try wave(Self.waves[0]), F = content.free
        XCTAssertEqual(try FreeSim(content: content, wave: w, options: Self.game).rulesStamp, F.gameRulesVersion)
        XCTAssertEqual(try FreeSim(content: content, wave: w, options: FreeOptions(rhythmPump: false, waveLife: false)).rulesStamp,
                       F.rulesVersion + " -rhythm -life -drive")
        XCTAssertEqual(try FreeSim(content: content, wave: w, options: Self.lifeOnly).rulesStamp, F.rulesVersion + " -drive")
    }

    func cell(_ r: Run) -> String { String(format: "%@ %.1f %.2f", r.outcome, r.seconds, Double(r.judged) / 1000) }

    /// The comparison table for the PR: every bot on every wave and board under the three rule sets.
    func testPrintComparison() throws {
        print("DRV| wave | board | player | reference | wave life | pocket drive (outcome s judged) | drive min gap mm")
        for path in Self.waves {
            let w = try wave(path)
            let name = (path as NSString).lastPathComponent.replacingOccurrences(of: ".json", with: "")
            for b in boards.classes.map(\.id) {
                for (bn, bot) in RideBots.all {
                    let x = try ride(w, board: b, options: Self.reference, bot: bot)
                    let y = try ride(w, board: b, options: Self.lifeOnly, bot: bot)
                    let z = try ride(w, board: b, options: Self.game, bot: bot)
                    print(String(format: "DRV| %@ %.1fft | %@ | %@ | %@ | %@ | %@ | %d", name, Double(w.heightMm) / 304.8, b, bn, cell(x), cell(y), cell(z), z.minGapMm))
                }
            }
        }
    }

    /// The same at Jack's new sizes (4-6 / 6-8 / 8-10 / 10-12 ft) on generated Newport waves.
    func testPrintSizeSweep() throws {
        let brk = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        print("DRVSIZE| ft | board | player | seeds: reference -> pocket drive (outcome s)")
        for ft in [5, 7, 9, 11] {
            let mm = ft * 3048 / 10
            for b in boards.classes.map(\.id) {
                for (bn, bot) in RideBots.all where !bn.hasPrefix("naive") {
                    var cells: [String] = []
                    for seed in [2001, 2002, 2003] {
                        let w = WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: mm)
                        let x = try ride(w, board: b, options: Self.reference, bot: bot), z = try ride(w, board: b, options: Self.game, bot: bot)
                        cells.append(String(format: "%@ %.1f -> %@ %.1f", x.outcome, x.seconds, z.outcome, z.seconds))
                    }
                    print("DRVSIZE| \(ft) | \(b) | \(bn) | " + cells.joined(separator: " ; "))
                }
            }
        }
    }
}

/// The same pocket-drive guarantees with wave pacing on (Pacing.swift): relaxed players still ride every wave out,
/// nobody is run down, the drive never snaps, unchosen barrels are still refused. The stamp and the printed tables
/// belong to the base class.
final class PocketDrivePacedTests: PocketDriveTests {
    override class var game: FreeOptions { FreeOptions(pacing: true) }
    override func testRulesStamp() throws {
        let w = try wave(Self.waves[0])
        XCTAssertTrue(try FreeSim(content: content, wave: w, options: Self.game).rulesStamp.hasSuffix(" +pacing"))
    }
    override func testPrintComparison() throws {}
    override func testPrintSizeSweep() throws {}
}
