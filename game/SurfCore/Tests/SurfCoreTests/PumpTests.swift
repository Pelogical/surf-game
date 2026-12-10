// Rhythm pumping and the momentum reserve (Rhythm.swift; owner brief 2026-12-09). Every scenario in the brief is a
// deterministic scripted thumb on a fixed wave: the same inputs always give the same ride.
import XCTest
import Foundation
@testable import SurfCore

/// A scripted thumb: what the steering does on each tick.
struct Thumb {
    /// Back and forth around `center`: amplitude `amp` (of 127), `halfTicks` per half stroke, as a rounded sine.
    static func pump(_ t: Int, amp: Int, halfTicks: Double, center: Int = 0) -> Int {
        center + Int((Double(amp) * sin(Double.pi * Double(t) / halfTicks)).rounded())
    }
}

final class PumpTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var newport = try! SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))

    /// What happened on a scripted ride.
    struct Run {
        var events: [FreeEvent] = []
        var v: [Int] = [], mom: [Int] = [], ang: [Int] = [], w: [Int] = [], phase: [Int] = [], on: [Int] = []
        func first(_ type: String) -> FreeEvent? { events.first { $0.type == type } }
        func count(_ type: String) -> Int { events.filter { $0.type == type }.count }
        func paid(_ from: Int = 0, _ to: Int = .max) -> Int {
            events.filter { $0.type == "pump_stroke" && $0.tick >= from && $0.tick < to }.reduce(0) { $0 + ($1.values["gainMmps"] ?? 0) }
        }
    }

    /// Pumping and the reserve on their own: wave life (PR 30, the core lead's sag and trough rules) off. The
    /// combination is checked in testWaveLifeDoesNotPunishARelaxedThumb.
    static let isolated = FreeOptions(waveLife: false)

    func ride(_ content: SurfContent? = nil, wave: Wave? = nil, options: FreeOptions = PumpTests.isolated, ticks: Int,
              _ script: (Int, FreeSim) -> FreeInput) throws -> (FreeSim, Run) {
        let sim = try FreeSim(content: content ?? self.content, wave: wave ?? newport, options: options)
        var r = Run()
        for t in 0..<ticks where sim.st.mode != .done {
            r.events += sim.step(script(t, sim))
            r.v.append(sim.st.v); r.mom.append(sim.st.mom); r.ang.append(sim.st.ang); r.w.append(sim.st.pW)
            r.phase.append(sim.st.pPhase); r.on.append(sim.st.pOn)
        }
        return (sim, r)
    }

    /// Settle onto the face for a second, then the script from tick 60.
    static let lead = 60
    func settle(_ t: Int) -> FreeInput? { t < Self.lead ? FreeInput(steer: 0, thumb: 1) : nil }

    /// Small, deliberate pumping: about a sixth of the thumb's range each way, 0.6 s a cycle.
    func pumping(amp: Int = 16, half: Double = 18, center: Int = 0) -> (Int, FreeSim) -> FreeInput {
        { t, _ in self.settle(t) ?? FreeInput(steer: Thumb.pump(t - Self.lead, amp: amp, halfTicks: half, center: center), thumb: 1) }
    }

    func describe(_ name: String, _ r: Run) {
        let on = r.first("pump_on").map { String(format: "%.2f s", Double($0.tick - Self.lead) / 60) } ?? "never"
        print(String(format: "pump %-28@ on %@  strokes %3d  paid %5d mm/s  v %5d..%5d  mom %4.1f%%..%4.1f%%  end v %5d mom %4.1f%%",
                     name as NSString, on as NSString, r.count("pump_stroke"), r.paid(), r.v.min() ?? 0, r.v.max() ?? 0,
                     Double(r.mom.min() ?? 0) / 655.36, Double(r.mom.max() ?? 0) / 655.36, r.v.last ?? 0, Double(r.mom.last ?? 0) / 655.36)
              + "  " + r.events.filter { ["momentum_lost", "pump_off", "trick_started", "trick_scored"].contains($0.type) }
                .map { "\($0.type)(\($0.text.isEmpty ? $0.name : $0.text))@\($0.tick)" }.joined(separator: " "))
    }

    // MARK: 1. Ordinary steering

    func testOrdinarySteeringDoesNotTriggerPumping() throws {
        // Slow S-turns (2.4 s a cycle, big), a single correction, a held line with a step change, and lifting between moves.
        let cases: [(String, (Int, FreeSim) -> FreeInput)] = [
            ("slow S-turns", { t, _ in self.settle(t) ?? FreeInput(steer: Thumb.pump(t - Self.lead, amp: 70, halfTicks: 72), thumb: 1) }),
            ("one correction", { t, _ in self.settle(t) ?? FreeInput(steer: (t - Self.lead) % 400 < 30 ? -40 : 0, thumb: 1) }),
            ("held lines", { t, _ in self.settle(t) ?? FreeInput(steer: [20, -30, 10, -10, 35][((t - Self.lead) / 70) % 5], thumb: 1) }),
            ("medium carves", { t, _ in self.settle(t) ?? FreeInput(steer: Thumb.pump(t - Self.lead, amp: 60, halfTicks: 58), thumb: 1) }),
            ("tap and lift", { t, _ in let k = (t - Self.lead) % 40; return self.settle(t) ?? FreeInput(steer: k < 12 ? (k < 6 ? 20 : -20) : 0, thumb: k < 12 ? 1 : 0) }),
        ]
        for (name, script) in cases {
            let (_, r) = try ride(ticks: 600, script)
            describe(name, r)
            XCTAssertNil(r.first("pump_on"), "\(name): ordinary steering read as pumping")
            XCTAssertLessThanOrEqual(r.w.max() ?? 0, content.free.rhythm!.warmupWeightQ10, "\(name): the pump animation never takes over")
        }
    }

    // MARK: 2. Two rhythmic cycles

    func testTwoRhythmicCyclesStartPumpingWithoutDelayingTheBoard() throws {
        let (_, r) = try ride(ticks: 300, pumping())
        let (_, off) = try ride(options: FreeOptions(rhythmPump: false, waveLife: false), ticks: 300, pumping())
        describe("two cycles", r)
        let on = try XCTUnwrap(r.first("pump_on"), "pumping was recognised")
        let after = Double(on.tick - Self.lead) / 60
        // Two whole cycles at 0.6 s are 1.2 s; the fourth extreme is seen a little after it happens.
        XCTAssertGreaterThan(after, 0.9, "it waits for intent: two cycles")
        XCTAssertLessThan(after, 1.6, "it does not wait much longer than two cycles")
        // The same in the shipping rules (wave life and the pocket drive on).
        let (_, game) = try ride(options: FreeOptions(), ticks: 300, pumping())
        describe("two cycles, game rules", game)
        let gameOn = try XCTUnwrap(game.first("pump_on"), "pumping is recognised with the pocket drive on too")
        XCTAssertLessThan(abs(gameOn.tick - on.tick), 12, "at the same moment")
        XCTAssertGreaterThan(game.paid(), 0, "and it pays")
        // The board answers the thumb from the first tick exactly as it does with the detector off.
        let firstMove = (Self.lead..<(Self.lead + 10)).first { r.ang[$0] != r.ang[Self.lead - 1] }
        XCTAssertNotNil(firstMove)
        XCTAssertLessThanOrEqual(firstMove! - Self.lead, 2, "steering responds at once")
        for t in Self.lead..<on.tick { XCTAssertLessThanOrEqual(abs(r.ang[t] - off.ang[t]), 2, "tick \(t): the detector never steers") }
        // The warm-up strokes pay only a little: the chain is about intent, not reward.
        XCTAssertLessThan(r.paid(0, on.tick), r.paid(on.tick, on.tick + 72) , "pumping pays more once it is on")
    }

    // MARK: 3. Sustained pumping

    func testSustainedPumpingBuildsSpeedAndMomentumGradually() throws {
        // 8 s of pumping with small human variations: the cadence drifts +-15 % and the size +-30 %.
        var lcg: UInt64 = 7
        func rnd() -> Double { lcg = lcg &* 6364136223846793005 &+ 1442695040888963407; return Double(lcg >> 33) / Double(1 << 31) }
        var ph = 0.0, amp = 16.0, half = 18.0
        let (sim, r) = try ride(ticks: Self.lead + 480) { t, _ in
            if let s = self.settle(t) { return s }
            let before = Int(ph)
            ph += 1 / half
            if Int(ph) != before { half = 18 * (0.85 + 0.3 * rnd()); amp = 16 * (0.7 + 0.6 * rnd()) }   // a new half stroke
            return FreeInput(steer: Int((amp * sin(Double.pi * ph)).rounded()), thumb: 1)
        }
        describe("sustained", r)
        let on = try XCTUnwrap(r.first("pump_on"))
        XCTAssertEqual(r.count("pump_off"), 0, "pumping holds through small variations")
        XCTAssertNotEqual(sim.st.pOn, 0)
        XCTAssertGreaterThan(r.count("pump_stroke"), 20)
        // Gradual: no single tick of pumped speed bigger than a small step.
        let release = content.free.rhythm!.releaseQ10
        let biggest = r.events.filter { $0.type == "pump_stroke" }.map { $0.values["gainMmps"]! }.max() ?? 0
        XCTAssertLessThan(biggest * release / 1024 + 1, 80, "a stroke goes into the board over several ticks")
        // Momentum built, slowly: up over the run, and no tick moves it by more than half a percent.
        XCTAssertGreaterThan(r.mom.last!, r.mom[on.tick] + 6000, "momentum built while pumping")
        let steps = zip(r.mom.dropFirst(), r.mom).map { abs($0 - $1) }
        XCTAssertLessThan(steps.max()!, 400, "momentum never jumps")
        // The animation has taken over and its phase runs on without restarting at each direction change.
        XCTAssertEqual(r.w.last, 1024)
        var backwards = 0
        for t in (on.tick + 30)..<(r.phase.count - 1) {
            let d = (r.phase[t + 1] - r.phase[t]) & 65535
            if d > 32768 { backwards += 1 }
        }
        XCTAssertLessThan(backwards, 6, "the pump cycle runs forward, it is not restarted on each stroke")
    }

    // MARK: 4. Irregular or frantic input

    func testFranticAndIrregularInputIsNotRewarded() throws {
        let (_, calm) = try ride(ticks: Self.lead + 360, pumping())
        let (_, frantic) = try ride(ticks: Self.lead + 360, pumping(amp: 18, half: 5))
        var lcg: UInt64 = 99
        var next = Self.lead, sign = 1
        let (_, irregular) = try ride(ticks: Self.lead + 360) { t, _ in
            if let s = self.settle(t) { return s }
            if t >= next {
                lcg = lcg &* 6364136223846793005 &+ 1442695040888963407
                next = t + 4 + Int((lcg >> 33) % 60); sign = -sign          // anywhere from 0.07 s to 1 s between changes
            }
            return FreeInput(steer: 18 * sign, thumb: 1)
        }
        describe("calm", calm); describe("frantic", frantic); describe("irregular", irregular)
        XCTAssertNil(frantic.first("pump_on"), "spamming is not pumping")
        // The edge of spam (WS06 review): a 3 Hz wiggle (half strokes of 8-10 ticks) and tiny sweeps (8-10 of thumb
        // travel, ±4-5) are neither recognised nor paid.
        for half in [8.0, 9.0, 10.0] {
            let (_, w) = try ride(ticks: Self.lead + 360, pumping(amp: 18, half: half))
            describe(String(format: "wiggle half %.0f", half), w)
            XCTAssertNil(w.first("pump_on"), "half \(half): a fast wiggle is not a pump")
            XCTAssertEqual(w.paid(), 0, "half \(half): and pays nothing")
        }
        for amp in [4, 5] {
            let (_, w) = try ride(ticks: Self.lead + 360, pumping(amp: amp, half: 18))
            describe("tiny sweep ±\(amp)", w)
            XCTAssertNil(w.first("pump_on"), "±\(amp): too small to be a pump")
            XCTAssertEqual(w.paid(), 0, "±\(amp): and pays nothing")
        }
        XCTAssertGreaterThan(frantic.count("pump_frantic"), 10)
        XCTAssertEqual(frantic.paid(), 0, "frantic strokes pay nothing")
        XCTAssertLessThan(frantic.mom.last!, calm.mom.last!, "and they cost momentum")
        let mean = { (r: [Int]) in r.reduce(0, +) / max(1, r.count) }
        XCTAssertLessThan(mean(frantic.v), mean(calm.v), "and thrashing is slower than pumping")
        XCTAssertLessThan(irregular.paid() * 3, calm.paid(), "an irregular rhythm pays far less than a steady one")
    }

    // MARK: 5 and 6. Pumping into maneuvers

    func testPumpingIntoABottomTurnHandsOverSmoothly() throws {
        // Pump for 4 s, then a deliberate bottom turn: steer down the face, then hard up.
        let start = Self.lead + 240
        let (_, r) = try ride(ticks: start + 120) { t, s in
            if t < start { return self.pumping()(t, s) }
            return FreeInput(steer: t < start + 25 ? 70 : -90, thumb: 1)
        }
        describe("into bottom turn", r)
        XCTAssertNotNil(r.first("pump_on"))
        let off = try XCTUnwrap(r.events.first { $0.type == "pump_off" && $0.tick >= start }, "pumping ends when the rhythm stops")
        XCTAssertLessThan(off.tick - start, 50, "within a stroke or two of the turn")
        // The body hands over without a cut: the weight fades, never snaps.
        let wSteps = zip(r.w.dropFirst(), r.w).map { abs($0 - $1) }
        XCTAssertLessThanOrEqual(wSteps.max()!, content.free.rhythm!.fadeInPerTick)
        XCTAssertEqual(r.w.last, 0)
        // The energy carries: the reserve is held through the turn.
        XCTAssertGreaterThan(r.mom.last!, r.mom[start] * 9 / 10)
    }

    func testPumpingIntoATopTurnIsImmediateAndPowerful() throws {
        // Pump 5 s, then climb and flick right (a top turn). Compare with the same climb and flick after trimming.
        func run(pump: Bool) throws -> (Run, FreeEvent) {
            let climb = Self.lead + 300
            var flickAt = -1
            let (_, r) = try ride(ticks: climb + 90) { t, s in
                if t < climb { return pump ? self.pumping()(t, s) : FreeInput(steer: 0, thumb: 1) }
                if flickAt < 0 && s.st.h >= 560 && normAng(s.st.ang) >= 40 { flickAt = t; return FreeInput(steer: -60, swipe: 2, thumb: 1) }
                return FreeInput(steer: -60, thumb: 1)
            }
            let ts = try XCTUnwrap(r.first("trick_started"))
            XCTAssertEqual(ts.tick, flickAt, "the maneuver starts on the flick's tick, pumping or not")
            return (r, ts)
        }
        let (pumped, tp) = try run(pump: true), (trimmed, tt) = try run(pump: false)
        describe("into top turn (pumped)", pumped); describe("into top turn (trimmed)", trimmed)
        XCTAssertNotNil(pumped.events.first { $0.type == "pump_off" }, "pumping hands over to the turn")
        XCTAssertGreaterThan(tp.tier, tt.tier, "the speed and momentum built carry into a bigger turn")
    }

    // MARK: 7. Retention

    func testMomentumIsRetainedAfterPumpingStops() throws {
        let stop = Self.lead + 360
        let (sim, r) = try ride(ticks: stop + 180) { t, s in t < stop ? self.pumping()(t, s) : FreeInput(steer: 0, thumb: 1) }
        describe("retention", r)
        let peak = r.mom[stop]
        XCTAssertGreaterThan(peak, r.mom[Self.lead] + 6000, "pumping built momentum")
        XCTAssertGreaterThan(r.mom.last!, peak * 85 / 100, "three seconds of trimming keeps most of it")
        // The board itself is back near the wave's pace (the wave eases a surfer who has run out ahead), but the energy is
        // still there for the next maneuver: the power it would be judged on stays above the trim tier.
        XCTAssertGreaterThanOrEqual(sim.tier, 1, "the stored momentum still powers the next turn")
    }

    /// With the pocket drive on, a pumper far out ahead of the pocket banks the stroke's speed in the reserve instead of
    /// outrunning the wave (forward-drive thread 2026-12-10: pumpers were pinned on the 11 m limit and braked).
    func testPumpingFarAheadOfThePocketBanksMomentum() throws {
        let beyond = try XCTUnwrap(content.free.momentum?.bankBeyondMm)
        let pump = pumping()
        // The same tick twice, once with pumped speed waiting to be released: the difference is the release.
        func release(gapMm: Int) throws -> (dv: Int, dPend: Int, past: Bool) {
            let sims = try (0..<2).map { _ in try FreeSim(content: content, wave: newport) }   // shipping rules
            for sim in sims { for t in 0..<200 { _ = sim.step(pump(t, sim)) } }
            XCTAssertNotEqual(sims[0].st.pOn, 0, "pumping")
            XCTAssertGreaterThan(sims[0].driveLead, 0)
            for sim in sims { sim.st.s = sim.st.foam + mmToUnits(gapMm); sim.st.pDrive = 0 }
            sims[1].st.pDrive = 4000
            let past = sims[1].pastPocket
            for sim in sims { _ = sim.step(pump(200, sim)) }
            return (sims[1].st.v - sims[0].st.v, sims[1].st.momPend - sims[0].st.momPend, past)
        }
        let lead = try FreeSim(content: content, wave: newport).driveLead
        let near = try release(gapMm: lead), far = try release(gapMm: lead + beyond + 1500)
        print("pump release at the lead: dv \(near.dv) mm/s dPend \(near.dPend); \(beyond + 1500) mm past it: dv \(far.dv) dPend \(far.dPend)")
        XCTAssertFalse(near.past); XCTAssertTrue(far.past)
        XCTAssertGreaterThan(near.dv, 0, "in the pocket a stroke's speed goes into the board")
        XCTAssertEqual(far.dv, 0, "far ahead it does not push the board further out")
        XCTAssertGreaterThan(far.dPend, 8 * near.dv / 2, "it banks in the reserve instead")
    }

    func testWaveLifeDoesNotPunishARelaxedThumb() throws {
        // Both systems on, as in the game: pump, then let go of the steering (thumb resting, then lifted). Wave life may
        // let the line sag and the wave end the ride, but a relaxed thumb is not a mistake: the reserve only bleeds.
        let stop = Self.lead + 360
        let (_, r) = try ride(options: FreeOptions(), ticks: stop + 180) { t, s in
            t < stop ? self.pumping()(t, s) : FreeInput(steer: 0, thumb: t < stop + 90 ? 1 : 0)
        }
        describe("wave life, relaxed after pumping", r)
        let peak = r.mom[stop], end = r.mom[min(r.mom.count - 1, stop + 179)]
        XCTAssertGreaterThan(end, peak * 70 / 100, "a relaxed thumb keeps most of the reserve")
    }

    // MARK: 8. Board classes

    func testBoardClassesPumpDifferently() throws {
        // What one good stroke is worth on each board in the same spot at the same speed, at a quick and a slow cadence,
        // and the whole ride for the record.
        var paid: [String: Int] = [:], slowVsFast: [String: (Int, Int)] = [:]
        for b in boards.classes {
            let c = try content.riding(b, wave: newport)
            let (_, r) = try ride(c, ticks: Self.lead + 360, pumping())
            describe("board \(b.id)", r)
            XCTAssertNotNil(r.first("pump_on"), "\(b.id) can pump")
            let sim = try FreeSim(content: c, wave: newport)
            sim.st.pOn = 1; sim.st.v = 6500; sim.st.s = sim.st.foam + mmToUnits(4000); sim.st.hF = 520 * 64
            let R = c.free.rhythm!
            let quick = sim.strokeValue(R, half: 14, rail: 60).mmps, slow = sim.strokeValue(R, half: 40, rail: 60).mmps
            print("pump board \(b.id): stroke at 0.23 s \(quick) mm/s, at 0.67 s \(slow) mm/s")
            paid[b.id] = quick; slowVsFast[b.id] = (slow, quick)
        }
        XCTAssertGreaterThan(paid["fish"]!, paid["shortboard"]!, "a fish generates the most speed from pumps")
        XCTAssertGreaterThan(paid["shortboard"]!, paid["midlength"]!)
        XCTAssertGreaterThan(paid["midlength"]!, paid["longboard"]!)
        // A longboard prefers a long, slow stroke more than a fish does.
        let lb = Double(slowVsFast["longboard"]!.0) / Double(max(1, slowVsFast["longboard"]!.1))
        let fish = Double(slowVsFast["fish"]!.0) / Double(max(1, slowVsFast["fish"]!.1))
        XCTAssertGreaterThan(lb, fish)
    }

    // MARK: 9. Weak and powerful sections

    func testPumpingPaysInThePocketAndLittleInWeakSections() throws {
        let sim = try FreeSim(content: content, wave: newport)
        let R = content.free.rhythm!
        sim.st.pOn = 1; sim.st.v = 6500
        func value(gapMm: Int, h: Int) -> Int {
            sim.st.s = sim.st.foam + mmToUnits(gapMm); sim.st.hF = h * 64
            return sim.strokeValue(R, half: 18, rail: 60).mmps
        }
        let pocket = value(gapMm: 4000, h: 520)
        XCTAssertGreaterThan(pocket, 300)
        XCTAssertLessThan(value(gapMm: 15000, h: 520) * 2, pocket, "far out on the shoulder is weak")
        XCTAssertLessThan(value(gapMm: 4000, h: 60) * 2, pocket, "the bottom of the wave is weak")
        XCTAssertEqual(value(gapMm: 4000, h: -10), 0, "nothing on the flats")
        XCTAssertLessThan(value(gapMm: 4000, h: 960), pocket, "jammed under the lip is worse than mid-face")
        // Faster already: diminishing returns.
        sim.st.v = 11000
        XCTAssertLessThan(value(gapMm: 4000, h: 520) * 2, pocket)
        sim.st.v = 6500
        // Section power: a crumbly section pays less than a bowl.
        let crumble = try FreeSim(content: content, wave: wave(type: "crumble")), bowl = try FreeSim(content: content, wave: wave(type: "bowl"))
        for s in [crumble, bowl] { s.st.pOn = 1; s.st.v = 6500; s.st.s = s.st.foam + mmToUnits(4000); s.st.hF = 520 * 64 }
        XCTAssertLessThan(crumble.strokeValue(R, half: 18, rail: 60).mmps * 5, bowl.strokeValue(R, half: 18, rail: 60).mmps * 4)
        // Wave size: a small wave has less push to pump against.
        let small = try FreeSim(content: content, wave: wave(type: "ramp", heightMm: 700)), big = try FreeSim(content: content, wave: wave(type: "ramp", heightMm: 1800))
        for s in [small, big] { s.st.pOn = 1; s.st.v = 6500; s.st.s = s.st.foam + mmToUnits(4000); s.st.hF = 520 * 64 }
        XCTAssertLessThan(small.strokeValue(R, half: 18, rail: 60).mmps, big.strokeValue(R, half: 18, rail: 60).mmps)
        // 4-12 ft Newport (2026-12-09 revision): a 12 ft face pays a little more than a 6 ft one, never a runaway.
        let six = try FreeSim(content: content, wave: wave(type: "ramp", heightMm: 1800)), twelve = try FreeSim(content: content, wave: wave(type: "ramp", heightMm: 3700))
        for s in [six, twelve] { s.st.pOn = 1; s.st.v = 6500; s.st.s = s.st.foam + mmToUnits(4000); s.st.hF = 520 * 64 }
        let p6 = six.strokeValue(R, half: 18, rail: 60).mmps, p12 = twelve.strokeValue(R, half: 18, rail: 60).mmps
        XCTAssertGreaterThanOrEqual(p12, p6); XCTAssertLessThan(p12 * 4, p6 * 5)
        for (gap, h) in [(4000, 520), (15000, 520), (4000, 60), (4000, 960)] { print("pump value gap \(gap) mm h \(h): \(value(gapMm: gap, h: h)) mm/s") }
    }

    func wave(type: String, heightMm: Int = 1400) -> Wave {
        Wave(breakId: "newport", heightMm: heightMm, lengthMm: 200_000, startSurferMm: 10_000, startFoamMm: 0,
             sections: [WaveSection(type: type, startMm: 0, lengthMm: 200_000, peelMmps: 6500, pace: [[0, 1024], [1024, 1024]], barrelMm: nil, sweetMm: nil)], seed: nil)
    }

    // MARK: 10. Mistakes

    func testPoorExecutionLosesMomentum() throws {
        // Build momentum, then: stall high on the face; ride onto the flats; let the white water catch up.
        let built = Self.lead + 300
        let mistakes: [(String, String, (Int, FreeSim) -> FreeInput)] = [
            ("stall", "stall", { t, s in FreeInput(steer: 0, drag: t < built + 50 ? 1 : 0, thumb: 1) }),
            ("flats", "flats", { t, s in FreeInput(steer: 127, thumb: 1) }),
            ("foam", "foam", { t, s in FreeInput(steer: -30, drag: 1, thumb: 1) }),
        ]
        for (name, reason, script) in mistakes {
            let (_, r) = try ride(ticks: built + 240) { t, s in t < built ? self.pumping()(t, s) : script(t, s) }
            describe("mistake \(name)", r)
            let lost = r.events.first { $0.type == "momentum_lost" && $0.text == reason && $0.tick >= built }
            XCTAssertNotNil(lost, "\(name): a substantial mistake costs momentum")
            if let e = lost { XCTAssertGreaterThan(e.values["lost"]!, 5000, "\(name): meaningfully") }
        }
    }

    // MARK: The bar does not twitch

    func testMomentumIsStableThroughOrdinarySurfing() throws {
        // Up-and-down carving changes the board's speed a lot, tick to tick; the reserve barely moves.
        let (_, r) = try ride(ticks: Self.lead + 360) { t, _ in self.settle(t) ?? FreeInput(steer: Thumb.pump(t - Self.lead, amp: 70, halfTicks: 60), thumb: 1) }
        describe("carving", r)
        let v = r.v[Self.lead...], m = r.mom[Self.lead...]
        XCTAssertGreaterThan(v.max()! - v.min()!, 1500, "the board's speed swings with the carving")
        XCTAssertLessThan(m.max()! - m.min()!, 10 * 655, "momentum drifts at most a few percent (it rises slowly with the speed carved)")
        // It never reverses direction tick to tick with each movement of the thumb.
        var flips = 0, lastSign = 0
        for (a, b) in zip(m.dropFirst(), m) where a != b {
            let sgn = a > b ? 1 : -1
            if lastSign != 0 && sgn != lastSign { flips += 1 }
            lastSign = sgn
        }
        XCTAssertLessThan(flips, 30, "no rapid oscillation")
    }

    // MARK: The loop: bottom turn, drive out of a turn, picking the rhythm back up

    func testMomentumStrengthensTheBottomTurnAndTheDriveOut() throws {
        let sim = try FreeSim(content: content, wave: newport)
        sim.st.s = sim.st.foam + mmToUnits(sim.driveLead)           // in the pocket (the shipping rules bank far ahead of it)
        sim.st.mom = 0
        let charge0 = sim.momentumCharge(75), drive0 = sim.momentumDrive(1200), keep0 = sim.momentumKeep(800)
        sim.st.mom = MOM_MAX
        XCTAssertGreaterThan(sim.momentumCharge(75), charge0, "a bottom turn pulls more drive with momentum behind it")
        XCTAssertGreaterThan(sim.momentumDrive(1200), drive0, "and the drive out of a turn is stronger")
        XCTAssertGreaterThan(sim.momentumKeep(800), keep0, "and a turn keeps more of its speed")
        XCTAssertLessThanOrEqual(sim.momentumKeep(800), 1024)
        // Far out ahead of the pocket the reserve adds no speed to a turn (it would only run the board onto the limit).
        sim.st.s = sim.st.foam + mmToUnits(sim.driveLead + content.free.momentum!.bankBeyondMm! + 1000)
        XCTAssertEqual(sim.momentumCharge(75), 75); XCTAssertEqual(sim.momentumDrive(1200), 1200)
    }

    func testPumpingResumesQuicklyAfterATurn() throws {
        // Pump, a turn (a big sweep), then the same small pumps again: the rhythm comes back in fewer strokes.
        let turn = Self.lead + 200, back = turn + 40
        let (_, r) = try ride(ticks: back + 200) { t, s in
            if t < turn { return self.pumping()(t, s) }
            if t < back { return FreeInput(steer: t < turn + 20 ? 80 : -80, thumb: 1) }
            return FreeInput(steer: Thumb.pump(t - back, amp: 16, halfTicks: 18), thumb: 1)
        }
        describe("resume", r)
        let first = try XCTUnwrap(r.first("pump_on")), again = try XCTUnwrap(r.events.first { $0.type == "pump_on" && $0.tick > back })
        XCTAssertNotNil(r.events.first { $0.type == "pump_off" && $0.tick >= turn && $0.tick < back + 10 })
        XCTAssertLessThan(again.tick - back, first.tick - Self.lead, "picked back up faster than the first time")
    }

    // MARK: Off is the old rules

    func testRhythmOffIsTheRecordedRules() throws {
        let off = try FreeSim(content: content, wave: newport, options: FreeOptions(rhythmPump: false))
        XCTAssertFalse(off.rhythmOn)
        XCTAssertTrue(try FreeSim(content: content, wave: newport).rhythmOn)
    }
}
