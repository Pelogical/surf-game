// Gameplay laboratory (Jack's 12-10 brief, section 5): ten simulated player profiles (plus a thumb-still reference) ride the shipping rules through
// the phone's own thumb reader (ThumbGesture), across every board class, both stances, left and right waves, three
// wave sizes and the composer's section personalities. Players only see what the screen shows: their height on the
// face, their heading, their speed, the white water behind them, a hollow section coming, and whether they are
// covered. They never write FreeInput: they move, hold, flick, lift and cancel a thumb in screen points.
//
// Seeds: TUNING seeds may be used when tuning physics; HELD-OUT seeds must never be (they are reported separately so a
// tuning pass that only fits the tuning seeds shows up as a gap between the two tables).
//
// Always runs: a smoke matrix with hard invariants (rides end, determinism, sane numbers). With LAB=1 the full
// matrix runs and prints a JSON line per ride between GAMEPLAY-LAB-BEGIN/END plus a summary; with LAB_OUT=dir every
// flagged ride (suspected false wipeout, invariant break) is written there as a thumb tape that replays exactly.
import XCTest
import Foundation
@testable import SurfCore

final class GameplayLab: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var judgeData = try! JudgeData.load(Self.repo.appendingPathComponent("data/trick_scoring.json"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
    lazy var newport = try! WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!

    static let tuningSeeds = [11, 12, 13]
    static let heldOutSeeds = [70_001, 70_002, 70_003]   // never tune against these
    static let sizesFt = [6, 8, 11]   // Jack 12-10: standard 6-8 ft, big 8-12 ft; no small beginner waves
    static let shapes = ["newport", "mixed", "carver", "air_show", "barrel_first", "double_barrel", "short_closer"]

    // MARK: the thumb

    /// A thumb on a 390 x 844 pt screen. The player sets where it wants the thumb; the thumb travels there at a human
    /// speed. Flicks, lifts, a second finger and a system cancel are explicit. A right wave mirrors x (GameScene.ridePoint).
    struct Thumb {
        static let home = ThumbPoint(195, 620)
        var g: ThumbGesture
        let mirror: Bool
        var down = false, pos = Thumb.home, target = Thumb.home
        var maxPtPerTick = 9.0
        var script: [ThumbPoint?] = []   // queued exact positions (flicks); nil = lift
        var tape: [TapeTick] = []        // one per tick: replays exactly
        var twoFingers = false, second = false
        var events: [[Double]] = []      // this tick's pointer events in order: [1] cancel, [2] lift, [3, x, y] land, [4]/[5] second finger down/up

        init(_ tuning: FreeData.Input, mirror: Bool) { g = ThumbGesture(tuning: tuning); self.mirror = mirror }

        /// The thumb on the glass (a right wave is drawn mirrored), then GameScene.ridePoint's mirror back into ride
        /// space, which is what ThumbGesture reads in the app.
        func screen(_ p: ThumbPoint) -> ThumbPoint {
            let glass = mirror ? ThumbPoint(390 - p.x, p.y) : p
            return mirror ? ThumbPoint(390 - glass.x, glass.y) : glass
        }
        mutating func press(at p: ThumbPoint = Thumb.home) { if !down { pos = p; target = p; g.pointerDown(1, at: screen(p)); down = true; events.append([3, p.x, p.y]) } }
        mutating func lift() { if down { g.pointerUp(1); down = false; events.append([2]) } }
        mutating func cancel() { if down { g.pointerCancel(1); down = false; events.append([1]) } }
        /// Aim the thumb `dx` points across (negative = up the face) and `dy` down (a pull back is the brake).
        mutating func aim(_ dx: Double, _ dy: Double = 0) { target = ThumbPoint(Thumb.home.x + dx, Thumb.home.y + dy) }
        /// A flick: up (an air or a snap), right (down the line) or left (a cutback), over `ticks` ticks, then lift.
        mutating func flick(_ dir: Int, ticks: Int = 4, dist: Double = 160) {
            let (fx, fy): (Double, Double) = dir == 1 ? (0, -dist) : dir == 2 ? (dist, 0) : (-dist, 0)
            let from = pos
            for i in 1...ticks { script.append(ThumbPoint(from.x + fx * Double(i) / Double(ticks), from.y + fy * Double(i) / Double(ticks))) }
            script.append(nil)
        }
        var busy: Bool { !script.isEmpty }

        mutating func sample() -> FreeInput {
            if !script.isEmpty {
                let q = script.removeFirst()
                if let q = q { if !down { press(at: q) } else { pos = q; g.pointerMove(1, to: screen(q)) } } else { lift() }
            } else if down {
                let dx = target.x - pos.x, dy = target.y - pos.y, d = (dx * dx + dy * dy).squareRoot()
                if d > 0 {
                    let k = min(1, maxPtPerTick / d)
                    pos = ThumbPoint(max(0, min(390, pos.x + dx * k)), max(0, min(844, pos.y + dy * k)))
                    g.pointerMove(1, to: screen(pos))
                }
            }
            if twoFingers && down && !second { g.pointerDown(2, at: screen(ThumbPoint(80, 300))); second = true; events.append([4]) }
            if !twoFingers && second { g.pointerUp(2); second = false; events.append([5]) }
            tape.append(TapeTick(x: pos.x, y: pos.y, down: down, fingers: g.fingers, events: events)); events = []
            return g.sample()
        }
    }

    // MARK: what the player sees

    struct View {
        let t: Int
        let h: Int          // height on the face, 0 bottom ... 1000 lip (Q10-ish, hF/64)
        let climbing: Bool  // heading up the face
        let speedMmps: Int
        let gapMm: Int      // white water behind
        let hollowSoon: Bool
        let covered: Bool
        let sweet: Int      // the tube line (the hollow's shape on screen)
        let riding: Bool    // not mid-maneuver
    }

    func view(_ sim: FreeSim) -> View {
        View(t: sim.st.tick, h: idiv(sim.st.hF, 64), climbing: normAng(sim.st.ang) > 0, speedMmps: sim.st.v,
             gapMm: unitsToMm(sim.st.s - sim.st.foam), hollowSoon: sim.hollowAhead().map { $0.distance < mmToUnits(30_000) } ?? false,
             covered: sim.st.inTube != 0, sweet: sim.tubeSweet, riding: sim.st.mode == .ride)
    }

    // MARK: the players

    struct Profile {
        let name: String
        let boards: [String]?   // nil = every class
        let reactTicks: Int     // how often the player looks and decides
        let act: (View, inout Thumb, inout LabRand) -> Void
    }

    /// Holds a line around `mid` with proportional corrections (what a calm player does).
    static func hold(_ v: View, _ th: inout Thumb, mid: Int, gain: Double, cap: Double, brakeFar: Bool = false) {
        let err = Double(v.h - mid) * gain
        th.aim(max(-cap, min(cap, err)), brakeFar && v.gapMm > 9000 ? 50 : 0)
    }

    static let profiles: [Profile] = [
        Profile(name: "thumb-still", boards: nil, reactTicks: 1000) { _, th, _ in
            // The thumb rests where it landed all ride: the neutral-input reference.
            th.press()
        },
        Profile(name: "first-time", boards: ["shortboard", "fish", "longboard"], reactTicks: 40) { v, th, r in
            // Hesitant: mostly a still thumb, small slow drags toward the middle, sometimes lets go and lands again.
            th.maxPtPerTick = 3
            if !th.down { if r.unit() < 0.5 { th.press() }; return }
            if r.unit() < 0.08 { th.lift(); return }
            hold(v, &th, mid: 550, gain: 0.08, cap: 25)
        },
        Profile(name: "casual", boards: nil, reactTicks: 25) { v, th, r in
            th.press(); th.maxPtPerTick = 5
            hold(v, &th, mid: 580, gain: 0.12, cap: 40, brakeFar: r.unit() < 0.3)
        },
        Profile(name: "intermediate", boards: nil, reactTicks: 10) { v, th, r in
            // Carves bottom to top, brakes back to the pocket when it is far ahead, pumps a little on flat stretches.
            th.press(); th.maxPtPerTick = 8
            if v.gapMm > 10_000 { th.aim(0, 60); return }
            if v.climbing { th.aim(v.h > 720 ? 60 : -60) } else { th.aim(v.h < 300 ? -60 : 60) }
        },
        Profile(name: "ripper", boards: ["shortboard", "fish"], reactTicks: 4) { v, th, r in
            // Hard bottom turns, a snap off the top (flick up) or a cutback (flick left) when far from the pocket.
            th.press(); th.maxPtPerTick = 14
            if th.busy || !v.riding { return }
            if v.climbing && v.h > 760 { th.flick(v.gapMm > 8000 ? 4 : (r.unit() < 0.7 ? 1 : 2)); return }
            if v.climbing { th.aim(-110) } else { th.aim(v.h < 260 ? -110 : 100) }
        },
        Profile(name: "barrel-specialist", boards: ["shortboard", "fish", "gun"], reactTicks: 6) { v, th, r in
            th.press(); th.maxPtPerTick = 8
            if v.hollowSoon || v.covered {
                let err = Double(v.h - v.sweet) * 0.9
                th.aim(max(-60, min(60, err)), v.covered ? 0 : 70)   // stall for the barrel, then hold the line inside
            } else { hold(v, &th, mid: 600, gain: 0.15, cap: 60) }
        },
        Profile(name: "longboarder", boards: ["longboard", "midlength"], reactTicks: 30) { v, th, r in
            // Long trims high on the face, small rhythmic pumps, a gentle stall now and then.
            th.press(); th.maxPtPerTick = 4
            let pump = (v.t / 18) % 2 == 0 ? 16.0 : -16.0
            th.aim(max(-40, min(40, Double(v.h - 640) * 0.1)) + pump, v.gapMm > 9000 ? 40 : 0)
        },
        Profile(name: "trick-spammer", boards: nil, reactTicks: 5) { v, th, r in
            // Flicks in every direction as often as the thumb allows, whatever the wave is doing.
            th.press()
            if th.busy { return }
            if r.unit() < 0.35 { th.flick([1, 2, 4][Int(r.next() % 3)], ticks: 3); th.script.append(Thumb.home) }
            else { th.aim(r.unit() < 0.5 ? -90 : 90) }
        },
        Profile(name: "completionist", boards: nil, reactTicks: 6) { v, th, r in
            // Works through the whole move list in turn: bottom turn, top turn, cutback, floater line, pump, stall, barrel.
            th.press(); th.maxPtPerTick = 10
            if th.busy || !v.riding { return }
            if v.hollowSoon || v.covered { th.aim(max(-60, min(60, Double(v.h - v.sweet) * 0.9)), v.covered ? 0 : 70); return }
            switch (v.t / 240) % 6 {
            case 0: th.aim(v.climbing ? (v.h > 720 ? 70 : -70) : (v.h < 300 ? -70 : 70))
            case 1: if v.climbing && v.h > 740 { th.flick(1) } else { th.aim(v.climbing ? -90 : (v.h < 280 ? -90 : 80)) }
            case 2: if v.gapMm > 7000 && v.h > 600 { th.flick(4) } else { th.aim(-50) }
            case 3: th.aim(v.h < 850 ? -80 : 0)                          // up the face toward the lip line (floater)
            case 4: th.aim(((v.t / 18) % 2 == 0 ? 16 : -16) + Double(v.h - 600) * 0.1)   // pump
            default: th.aim(0, 80)                                       // stall
            }
        },
        Profile(name: "economy-grinder", boards: nil, reactTicks: 8) { v, th, r in
            // Gets the one move that makes the ride count, then does as little as possible.
            th.press(); th.maxPtPerTick = 10
            if th.busy || !v.riding { return }
            if v.t < 60 * 8 { if v.climbing && v.h > 740 { th.flick(1) } else { th.aim(v.climbing ? -90 : (v.h < 280 ? -90 : 80)) } }
            else { th.aim(0) }
        },
        Profile(name: "destructive", boards: nil, reactTicks: 2) { v, th, r in
            // Random everything: wild drags off screen, two fingers, system cancels, taps, flick bursts, full brake.
            th.maxPtPerTick = 40
            switch r.next() % 12 {
            case 0: th.cancel()
            case 1: th.lift()
            case 2: th.press(at: ThumbPoint(r.unit() * 390, r.unit() * 844))
            case 3: th.twoFingers.toggle()
            case 4: if !th.busy { th.flick(Int([1, 2, 4][Int(r.next() % 3)]), ticks: 1 + Int(r.next() % 6), dist: 60 + r.unit() * 400) }
            case 5: th.aim(0, 300)
            default: th.press(); th.aim(r.unit() * 800 - 400, r.unit() * 400 - 200)
            }
        },
    ]

    // MARK: one ride

    struct Ride: Codable {
        var rules = "", profile = "", board = "", stance = "", direction = "", sizeFt = 0, shape = "", seed = 0, heldOut = false
        var outcome = "", seconds = 0.0, judgedMilli = 0, rawMilli = 0, tricks = 0, pumps = 0, tubeTicks = 0, brakeTicks = 0
        var falls: [String] = [], fallContext: [String] = [], meanSpeedMmps = 0, maxSpeedMmps = 0, minGapMm = 0, checksum: UInt32 = 0
        var flags: [String] = []
        /// Goal families of the judged moves that scored (turn, air, barrel, floater), as PlayerProgress.report counts them.
        var families: [String: Int]? = nil
    }

    func wave(shape: String, ft: Int, seed: Int) -> Wave {
        let mm = ft * 3048 / 10 / 100 * 100
        if shape == "newport" { return WaveGen.generate(breakId: "newport", gen: newport.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: mm) }
        return WaveDesign.compose(design, seed: seed, heightMm: mm, tier: "set", condition: "clean_overhead", personality: shape)
    }

    func ride(_ p: Profile, board: String, goofy: Bool, right: Bool, ft: Int, shape: String, seed: Int, heldOut: Bool) throws -> (Ride, Thumb) {
        try ride(p, board: board, goofy: goofy, right: right, wave: wave(shape: shape, ft: ft, seed: seed), ft: ft, shape: shape, seed: seed, heldOut: heldOut)
    }

    /// PlayerProgress.goalFamily for a judge move id (the app's mapping; App code is not importable here).
    func goalFamily(_ id: String) -> String? {
        switch judgeData.moves[id]?.family {
        case "top_turn", "cutback", "carve": return "turn"
        case "air": return "air"
        case "tube": return "barrel"
        case "floater": return "floater"
        case .some: return nil
        case .none: return id.contains("air") ? "air" : (id.contains("tube") || id.contains("barrel")) ? "barrel" : id.contains("floater") ? "floater" : "turn"
        }
    }

    func ride(_ p: Profile, board: String, goofy: Bool, right: Bool, wave w: Wave, ft: Int, shape: String, seed: Int, heldOut: Bool) throws -> (Ride, Thumb) {
        let ridden = try content.riding(boards[board]!, wave: w)
        let sim = try FreeSim(content: ridden, wave: w, options: FreeOptions())
        // Regular on a left (and goofy on a right) is backside.
        let backside = goofy == right
        let judge = RideJudge(data: judgeData, wave: w, boardClass: board, backside: backside, tierSpeeds: ridden.free.tierSpeedMmps, assisted: sim.pocketDriveOn)
        var th = Thumb(ridden.free.input, mirror: right)
        
        var rng = LabRand(UInt64(abs(seed)) &* 6364136223846793005 &+ p.name.utf8.reduce(UInt64(ft)) { $0 &* 31 &+ UInt64($1) })
        th.press()
        var r = Ride(profile: p.name, board: board, stance: goofy ? "goofy" : "regular", direction: right ? "right" : "left", sizeFt: ft,
                     shape: shape, seed: seed, heldOut: heldOut)
        var vSum = 0, vN = 0, minGap = Int.max, lastActive = -1000
        var recent: [FreeInput] = []
        let maxTicks = 120 * sim.hz
        while sim.st.mode != .done && sim.st.tick < maxTicks {
            let v = view(sim)
            if v.t % p.reactTicks == 0 { p.act(v, &th, &rng) }
            let inp = th.sample()
            recent.append(inp); if recent.count > sim.hz { recent.removeFirst() }
            if inp.swipe != 0 || inp.brake > 0 || abs(inp.steer ?? 0) > 60 { lastActive = sim.st.tick }
            if inp.brake > 0 { r.brakeTicks += 1 }
            let ev = sim.step(inp)
            judge.observe(sim.st, ev)
            for e in ev where e.type == "fell" {
                r.falls.append(e.text)
                // What the thumb did in the second before: mean steer, brake ticks, flicks, and where the rider was.
                let steer = recent.map { $0.steer ?? 0 }.reduce(0, +) / max(1, recent.count)
                r.fallContext.append("t=\(sim.st.tick) h=\(idiv(sim.st.hF, 64)) ang=\(normAng(sim.st.ang)) v=\(sim.st.v) steer=\(steer) brake=\(recent.filter { $0.brake > 0 }.count) flicks=\(recent.filter { $0.swipe != 0 }.count) covered=\(sim.st.inTube != 0)")
                // A fall with no flick in the last second, by a player who is not thrashing, is a suspected false wipeout.
                if !["trick-spammer", "destructive"].contains(p.name) && !recent.contains(where: { $0.swipe != 0 }) { r.flags.append("no-flick-fall: \(e.text)") }
                // A fall with no risky input in the last second, by a calm profile, is a suspected false wipeout.
                if ["first-time", "casual", "longboarder"].contains(p.name) && sim.st.tick - lastActive > sim.hz { r.flags.append("calm-fall: \(e.text)") }
            }
            if sim.st.mode != .done {
                vSum += sim.st.v; vN += 1; r.maxSpeedMmps = max(r.maxSpeedMmps, sim.st.v)
                if sim.st.tick > 2 * sim.hz { minGap = min(minGap, unitsToMm(sim.st.s - sim.st.foam)) }
                if sim.st.inTube != 0 { r.tubeTicks += 1 }
            }
            if sim.st.v < 0 || sim.st.v > 40_000 { r.flags.append("speed out of range: \(sim.st.v) at \(sim.st.tick)") }
        }
        if sim.st.mode != .done { r.flags.append("did not end in \(maxTicks / sim.hz) s") }
        r.rules = sim.rulesStamp; r.outcome = sim.outcome; r.seconds = Double(sim.st.tick) / Double(sim.hz); r.judgedMilli = judge.scoreMilli
        var fam: [String: Int] = [:]
        for m in judge.moves where m.valueMilli > 0 { if let f = goalFamily(m.id) { fam[f, default: 0] += 1 } }
        r.families = fam
        r.rawMilli = sim.st.score; r.tricks = sim.st.nTricks; r.pumps = sim.st.nPumps
        r.meanSpeedMmps = vN > 0 ? vSum / vN : 0; r.minGapMm = minGap == Int.max ? 0 : minGap; r.checksum = sim.checksum()
        return (r, th)
    }

    /// The tape of a flagged ride, with everything needed to ride it again.
    struct Tape: Codable { let ride: Ride; let rulesVersion: String; let thumb: [TapeTick] }
    /// The thumb at the end of a tick, after that tick's pointer events.
    struct TapeTick: Codable { let x: Double, y: Double, down: Bool, fingers: Int, events: [[Double]] }

    func save(_ r: Ride, _ th: Thumb, name: String) throws {
        guard let d = ProcessInfo.processInfo.environment["LAB_OUT"].map({ URL(fileURLWithPath: $0) }) else { return }
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        try e.encode(Tape(ride: r, rulesVersion: r.rules, thumb: th.tape)).write(to: d.appendingPathComponent(name))
    }

    /// Rides a tape again from its thumb points alone (no profile): the same pointer events the lab's thumb sent.
    func replay(_ t: Tape) throws -> (checksum: UInt32, outcome: String, rules: String) {
        let r = t.ride, w = wave(shape: r.shape, ft: r.sizeFt, seed: r.seed)
        let ridden = try content.riding(boards[r.board]!, wave: w)
        let sim = try FreeSim(content: ridden, wave: w, options: FreeOptions())
        var g = ThumbGesture(tuning: ridden.free.input)
        for row in t.thumb where sim.st.mode != .done {
            for e in row.events {
                switch Int(e[0]) {
                case 1: g.pointerCancel(1)
                case 2: g.pointerUp(1)
                case 3: g.pointerDown(1, at: ThumbPoint(e[1], e[2]))
                case 4: g.pointerDown(2, at: ThumbPoint(80, 300))
                default: g.pointerUp(2)
                }
            }
            if row.down { g.pointerMove(1, to: ThumbPoint(row.x, row.y)) }
            sim.step(g.sample())
        }
        return (sim.checksum(), sim.outcome, sim.rulesStamp)
    }

    /// A tape is the whole input: every profile's ride, replayed from its thumb tape alone, is the same ride.
    func testEveryProfileTapeReplays() throws {
        for p in Self.profiles { for seed in [11, 70_001] {
            let b = p.boards?.last ?? "fish"
            let (r, th) = try ride(p, board: b, goofy: false, right: true, ft: 11, shape: "double_barrel", seed: seed, heldOut: false)
            let again = try replay(Tape(ride: r, rulesVersion: r.rules, thumb: th.tape))
            XCTAssertEqual(again.checksum, r.checksum, "\(p.name) seed \(seed): the tape does not replay the ride")
            XCTAssertEqual(again.outcome, r.outcome, p.name)
        } }
    }

    /// Every tape kept in tests/fixtures/lab rides again to the same ride while the rules version is the one it was
    /// recorded on. A tape from older rules is replayed and reported, not failed: the rules are meant to change.
    func testKeptTapesReplay() throws {
        let dir = Self.repo.appendingPathComponent("tests/fixtures/lab")
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "json" } ?? []
        for f in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let t = try JSONDecoder().decode(Tape.self, from: Data(contentsOf: f))
            let (sum, outcome, stamp) = try replay(t)
            if t.rulesVersion == stamp {
                XCTAssertEqual(sum, t.ride.checksum, "\(f.lastPathComponent): the tape no longer rides the same ride")
            }
            print("GAMEPLAY-LAB-TAPE \(f.lastPathComponent) recorded=\(t.ride.outcome) now=\(outcome) rules=\(t.rulesVersion)\(t.rulesVersion == stamp ? "" : " (older rules: \(stamp) now)")")
        }
    }

    func run(seeds: [Int], heldOut: Bool, profiles: [Profile], boardsLimit: [String]? = nil, sizes: [Int] = sizesFt, shapes: [String] = shapes,
             stances: [(Bool, Bool)] = [(false, false), (true, true), (true, false), (false, true)]) throws -> [Ride] {
        var out: [Ride] = []
        for p in profiles {
            for b in (p.boards ?? boards.classes.map(\.id)) where boardsLimit?.contains(b) ?? true {
                for ft in sizes { for shape in shapes { for seed in seeds {
                    // One stance/direction pair per ride, rotating, so every combination is covered across the matrix.
                    let k = abs(seed &+ ft &+ shape.count &+ b.count) % stances.count
                    let (goofy, right) = stances[k]
                    let (r, th) = try ride(p, board: b, goofy: goofy, right: right, ft: ft, shape: shape, seed: seed, heldOut: heldOut)
                    out.append(r)
                    if !r.flags.isEmpty { try save(r, th, name: "\(p.name)-\(b)-\(ft)ft-\(shape)-s\(seed)-\(r.direction).json") }
                } } }
            }
        }
        return out
    }

    // MARK: tests

    /// Always: a small matrix (one seed, mid size, two shapes) with the hard invariants.
    func testSmokeEveryProfileRidesAndEnds() throws {
        let rides = try run(seeds: [Self.tuningSeeds[0]], heldOut: false, profiles: Self.profiles, sizes: [8], shapes: ["newport", "barrel_first"])
        XCTAssertGreaterThan(rides.count, 50)
        for r in rides {
            XCTAssertFalse(r.flags.contains { $0.hasPrefix("did not end") || $0.hasPrefix("speed") }, "\(r.profile) \(r.board) \(r.shape): \(r.flags)")
            XCTAssertGreaterThan(r.seconds, 1, "\(r.profile) \(r.board): ride ended at once")
        }
    }

    /// The same player on the same wave rides the same ride (the thumb reader and the rules are deterministic).
    func testARideRepeatsExactly() throws {
        for p in Self.profiles {
            let b = p.boards?.first ?? "shortboard"
            let a = try ride(p, board: b, goofy: true, right: true, ft: 8, shape: "mixed", seed: 12, heldOut: false).0
            let c = try ride(p, board: b, goofy: true, right: true, ft: 8, shape: "mixed", seed: 12, heldOut: false).0
            XCTAssertEqual(a.checksum, c.checksum, p.name)
        }
    }

    /// Left and right waves are mirror images: the same player rides the same ride; direction and stance only change
    /// the judge (backside). Guards against a direction leaking into the rules or the thumb reader.
    func testALeftAndARightRideTheSame() throws {
        for p in Self.profiles {
            let b = p.boards?.first ?? "shortboard"
            let l = try ride(p, board: b, goofy: false, right: false, ft: 8, shape: "carver", seed: 13, heldOut: false).0
            let r = try ride(p, board: b, goofy: true, right: true, ft: 8, shape: "carver", seed: 13, heldOut: false).0
            XCTAssertEqual(l.checksum, r.checksum, "\(p.name): mirrored thumb, different ride")
        }
    }

    /// LAB=1: one flick early in the ride, then a still thumb. The matrix showed one or two flicks in the first second
    /// ending a third of the trick spammer's rides in under 2 s; this isolates when and which flick does it.
    func testEarlyFlickReport() throws {
        guard ProcessInfo.processInfo.environment["LAB"] == "1" else { throw XCTSkip("LAB=1 runs the lab reports") }
        for dir in [1, 2, 4] { for at in [15, 30, 60, 120, 240] {
            var ended = 0, n = 0, secs: [Double] = [], why: [String: Int] = [:]
            for b in boards.classes.map(\.id) { for ft in Self.sizesFt { for shape in Self.shapes { for seed in Self.tuningSeeds {
                let p = Profile(name: "flick\(dir)@\(at)", boards: nil, reactTicks: 1) { v, th, _ in
                    th.press(); if v.t == at { th.flick(dir); th.script.append(Thumb.home) }
                }
                let (r, th) = try ride(p, board: b, goofy: false, right: false, ft: ft, shape: shape, seed: seed, heldOut: false)
                if dir == 2 && at == 120 && r.seconds < 3 { try save(r, th, name: "early-cutback-\(b)-\(ft)ft-\(shape)-s\(seed).json") }
                n += 1; if r.seconds < Double(at) / 60 + 3 { ended += 1; secs.append(r.seconds); why["\(r.outcome) \(r.falls.first ?? "") \(r.fallContext.first ?? "") \(b) \(ft)ft".replacingOccurrences(of: #"t=\d+ "#, with: "", options: .regularExpression).replacingOccurrences(of: #"v=\d+ "#, with: "", options: .regularExpression), default: 0] += 1 }
            } } } }
            print("GAMEPLAY-LAB-EARLYFLICK dir=\(dir == 1 ? "up" : dir == 2 ? "right" : "left") at=\(at)t ended-within-3s=\(ended)/\(n) \(secs.prefix(5).map { String(format: "%.2f", $0) })")
            for (k, c) in why.sorted(by: { $0.value > $1.value }).prefix(4) { print("   \(c)x \(k)") }
        } }
    }

    /// LAB=1: the full matrix, tuning and held-out seeds, printed for the QA report.
    func testFullMatrixReport() throws {
        guard ProcessInfo.processInfo.environment["LAB"] == "1" else { throw XCTSkip("LAB=1 runs the full matrix") }
        let rides = try run(seeds: Self.tuningSeeds, heldOut: false, profiles: Self.profiles)
            + run(seeds: Self.heldOutSeeds, heldOut: true, profiles: Self.profiles)
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        print("GAMEPLAY-LAB-BEGIN rules=\(rides.first?.rules ?? "") rides=\(rides.count)")
        for r in rides { print(String(decoding: try e.encode(r), as: UTF8.self)) }
        print("GAMEPLAY-LAB-END")
        for held in [false, true] {
            for p in Self.profiles {
                let rs = rides.filter { $0.profile == p.name && $0.heldOut == held }
                guard !rs.isEmpty else { continue }
                let n = Double(rs.count)
                let fin = Double(rs.filter { ["completed", "closeout"].contains($0.outcome) }.count) / n
                let falls = Double(rs.filter { !$0.falls.isEmpty }.count) / n
                let judged = rs.map(\.judgedMilli).reduce(0, +) / rs.count
                let flagged = rs.filter { !$0.flags.isEmpty }.count
                print("GAMEPLAY-LAB-SUMMARY \(held ? "held-out" : "tuning ") \(p.name.padding(toLength: 18, withPad: " ", startingAt: 0)) rides=\(rs.count) finish=\(Int(fin * 100))% fell=\(Int(falls * 100))% judged=\(Double(judged) / 1000) flagged=\(flagged)")
            }
        }
    }
}

/// The lab's own random numbers (SplitMix64), so profiles never share state with the rules' generators.
struct LabRand {
    var s: UInt64
    init(_ seed: UInt64) { s = seed }
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
