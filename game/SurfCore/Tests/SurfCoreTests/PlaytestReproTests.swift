// Jack's founder playtest (2026-12-10, TestFlight 0.1.0 build 5): reproduced through the phone's own input reader
// (ThumbGesture) before any physics change. Prints PLAYTEST| rows for the PR: what each gesture does on the shipping
// rules, the exact wipeout reason, and where the rules' crest boundary sits against the drawn lip.
import XCTest
import Foundation
@testable import SurfCore

final class PlaytestReproTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    static let waves = ["data/waves/newport_rep.json", "data/waves/generated/newport-s34.json", "data/waves/big_wave_test.json"]

    func sim(_ path: String, _ options: FreeOptions = FreeOptions()) throws -> FreeSim {
        try FreeSim(content: content, wave: SurfContent.loadWave(Self.repo.appendingPathComponent(path)), options: options)
    }

    /// Steering up the face (thumb left), then a right flick once the board is `at` (hQ10) up the face.
    func flickAt(_ path: String, _ at: Int, _ options: FreeOptions = FreeOptions()) throws -> PhoneThumb {
        let t = PhoneThumb(try sim(path, options))
        t.touch(ThumbPoint(200, 600))
        t.run(max: 90)                                                     // settle after the takeoff
        t.move(to: ThumbPoint(150, 600), ticks: 20)                        // drag left: head up the face
        t.play()
        // Climbing: wait for the height (giving up after 4 s), then flick right.
        if !t.run(max: 240, until: { t.hQ >= at && t.a > 30 && t.a < 482 }) { return t }
        t.move(to: ThumbPoint(300, 600), ticks: 4)
        t.play()
        t.run(max: 120)
        return t
    }

    func describe(_ t: PhoneThumb) -> String {
        let started = t.events.first { $0.type == "trick_started" }
        let fell = t.fell
        let fellH = fell.flatMap { f in t.log.last { $0.tick <= f.tick + 1 }?.hQ } ?? -1
        return "trick=\(started?.name ?? "-") startH=\(started?.values["hQ10"] ?? -1) outcome=\(t.sim.outcome) reason=\(fell?.text ?? "-") fellAtH=\(fellH)"
    }

    /// The crest wipeout Jack reported: a right flick near the top. The rules' fixed reach carries the turn over the lip.
    func testCrestWipeoutFromATopTurnNearTheLip() throws {
        for path in Self.waves {
            let s0 = try sim(path)
            let lipFall = s0.lipFall
            for at in [600, 700, 800, 900, 980] {
                let t = try flickAt(path, at)
                print("PLAYTEST|crest|\(path)|ft=\(s0.wave.heightMm * 10 / 3048)|flickAtH=\(at)|lipFallH=\(lipFall)|drawnLipH=1024|\(describe(t))")
            }
        }
    }

    /// A slow drag back right near the top (not a flick): the soft top edge should hold it on the wave.
    func testSlowReversalNearTheLip() throws {
        for path in Self.waves {
            let t = PhoneThumb(try sim(path))
            t.touch(ThumbPoint(200, 600)); t.run(max: 90)
            t.move(to: ThumbPoint(110, 600), ticks: 20); t.play()          // hard up the face
            t.run(max: 300, until: { t.hQ >= 950 })
            let h = t.hQ
            t.move(to: ThumbPoint(200, 600), ticks: 14); t.play()           // ease back right: 90 pt in 14 ticks is no flick
            t.run(max: 120)
            print("PLAYTEST|reverse|\(path)|reversedAtH=\(h)|\(describe(t))")
        }
    }

    /// Hands off from the start (the phone sends steer 0, thumb 0), and holding the thumb pulled back (down).
    func testHandsOffAndHoldingBack() throws {
        for path in Self.waves {
            for (name, dy, opt) in [("lifted", -1.0, FreeOptions()), ("thumb-still", 0.0, FreeOptions()), ("hold-back-build5", 90.0, FreeOptions(stall: false, ridingZone: false, freeMovement: false)), ("hold-back", 90.0, FreeOptions())] {
                let t = PhoneThumb(try sim(path, opt))
                if dy >= 0 {
                    t.touch(ThumbPoint(200, 500)); t.move(to: ThumbPoint(200, 500 + dy), ticks: 12)
                }
                var trace: [String] = []
                for sec in 0..<60 where !t.done {
                    t.play(); t.run(max: 60)
                    if sec % 3 == 0 { trace.append("\(sec)s:\(t.gapMm / 100)") }
                }
                print("PLAYTEST|\(name)|\(path)|outcome=\(t.sim.outcome)|seconds=\(t.sim.st.tick / 60)|minGap=\(t.log.dropFirst(120).map(\.gapMm).min() ?? 0)|gap_dm=\(trace.joined(separator: " "))")
            }
        }
    }
}

extension PlaytestReproTests {
    /// A sweep of the crest gesture: how hard the thumb pushes up (drag pt), when the right flick comes (hQ10, or
    /// ticks into a floater), how fast. Prints every fall with its exact reason and where the rules had the board.
    func testCrestSweep() throws {
        let manual = try crestSweep(FreeOptions(assistedTurns: false), "manual")
        let assisted = try crestSweep(FreeOptions(), "assisted")
        print("PLAYTEST|crestsweep|manual falls=\(manual.falls)/\(manual.runs)|assisted falls=\(assisted.falls)/\(assisted.runs)")
        XCTAssertGreaterThan(manual.falls, 0, "build 5's manual turns reproduce the crest wipeout")
        XCTAssertEqual(assisted.falls, 0, "an assisted top turn near the lip never throws the board over the back")
    }

    func crestSweep(_ options: FreeOptions, _ label: String) throws -> (falls: Int, runs: Int) {
        var falls = 0, n = 0
        for path in Self.waves {
            for push in [30.0, 50, 70, 95, 120] {
                for at in [500, 650, 750, 850, 950, 1000, 1030] {
                    for flickTicks in [3, 6] {
                        let t = PhoneThumb(try sim(path, options))
                        t.touch(ThumbPoint(200, 600)); t.run(max: 90)
                        t.move(to: ThumbPoint(200 - push, 600), ticks: 16); t.play()
                        let got = t.run(max: 300, until: { t.hQ >= at })
                        if !got || t.done { continue }
                        let h = t.hQ, ang = t.a, mode = t.sim.st.mode, fl = t.sim.st.floatT
                        t.move(to: ThumbPoint(200 - push + 150, 600), ticks: flickTicks); t.play()
                        t.run(max: 150)
                        n += 1
                        if let f = t.fell {
                            falls += 1
                            let row = t.log.last { $0.tick <= f.tick } ?? t.log.last!
                            let peak = t.log.map(\.hQ).max() ?? 0
                            print("PLAYTEST|crestfall-\(label)|\(path)|push=\(Int(push))|flickAtH=\(h)|ang=\(ang)|mode=\(mode)|floatT=\(fl)|flickTicks=\(flickTicks)|\(describe(t))|peakH=\(peak)|lastH=\(row.hQ)|lastAng=\(row.ang)")
                        }
                    }
                }
            }
        }
        return (falls, n)
    }
}

/// The fixes, pinned (all through the phone's thumb reader).
extension PlaytestReproTests {
    func testPullingTheThumbDownIsTheBrakeAndNothingElseIs() {
        var g = ThumbGesture(tuning: content.free.input)
        g.pointerDown(1, at: ThumbPoint(200, 500))
        XCTAssertEqual(g.sample().brake, 0)
        g.pointerMove(1, to: ThumbPoint(200, 515)); XCTAssertEqual(g.sample().brake, 0, "a little drift down is inside the dead zone")
        g.pointerMove(1, to: ThumbPoint(200, 560)); let half = g.sample().brake
        g.pointerMove(1, to: ThumbPoint(200, 600)); let full = g.sample().brake
        XCTAssertGreaterThan(half, 20); XCTAssertGreaterThan(full, half); XCTAssertEqual(full, 127)
        g.pointerMove(1, to: ThumbPoint(200, 440)); XCTAssertEqual(g.sample().brake, 0, "pushing up never brakes")
        g.pointerUp(1); XCTAssertEqual(g.sample().brake, 0)
    }

    /// Holding back lets the pocket catch up and parks the board just ahead of the white water; letting go drives it
    /// back out. Build 5 (stall off) ignores the same thumb.
    func testHoldingBackLetsThePocketCatchUpThenReleases() throws {
        for path in Self.waves {
            let old = PhoneThumb(try sim(path, FreeOptions(stall: false, ridingZone: false, freeMovement: false))), t = PhoneThumb(try sim(path))
            for p in [old, t] { p.touch(ThumbPoint(200, 500)); p.run(max: 90); p.move(to: ThumbPoint(200, 590), ticks: 12); p.hold(60 * 8); p.play() }
            XCTAssertGreaterThan(old.gapMm, 7000, "\(path): build 5 ignores the pull back")
            let neutral = PhoneThumb(try sim(path)); neutral.touch(ThumbPoint(200, 500)); neutral.run(max: 90 + 12 + 60 * 8)
            let braked = t.gapMm
            XCTAssertLessThan(braked, neutral.gapMm - 1000, "\(path): the pocket caught up")
            XCTAssertLessThan(braked, 3600, "\(path): parked in the pocket")
            XCTAssertGreaterThan(t.log.map(\.gapMm).min()!, 1200, "\(path): braking never feeds the board to the foam")
            XCTAssertFalse(t.done)
            t.move(to: ThumbPoint(200, 500), ticks: 10); t.hold(60 * 5); t.play()
            XCTAssertGreaterThan(t.gapMm, braked + 800, "\(path): released, the drive carries the board back out")
            print("PLAYTEST|holdback|\(path)|build5=\(old.gapMm)|neutral=\(neutral.gapMm)|braked=\(braked)|min=\(t.log.map(\.gapMm).min()!)|released=\(t.gapMm)")
        }
    }

    /// Off (the A/B switch), the rules are build 5's: same stamp minus the options, and the manual turn starts at once.
    func testTheSwitchesGiveBuildFiveBack() throws {
        let off = try sim(Self.waves[0], FreeOptions(assistedTurns: false, stall: false, ridingZone: false)), on = try sim(Self.waves[0])
        XCTAssertEqual(on.rulesStamp, content.free.gameRulesVersion)
        XCTAssertEqual(off.rulesStamp, content.free.gameRulesVersion! + " -assist -stall -zone")
        let t = try flickAt(Self.waves[0], 680, FreeOptions(assistedTurns: false))
        XCTAssertNil(t.events.first { $0.type == "turn_setup" })
    }

    // MARK: independent review of PR 61 (2026-12-10)

    /// Review finding 1: an up flick and the thumb's return to where it rested is not a pull down.
    func testAnUpFlickAndTheReturnToRestNeverBrakes() {
        var g = ThumbGesture(tuning: content.free.input)
        g.pointerDown(1, at: ThumbPoint(200, 600)); for _ in 0..<30 { _ = g.sample() }
        var swipe = 0, maxBrake = 0
        for i in 1...4 { g.pointerMove(1, to: ThumbPoint(200, 600 - 150 * Double(i) / 4)); let s = g.sample(); swipe |= s.swipe; maxBrake = max(maxBrake, s.brake) }
        for _ in 0..<6 { maxBrake = max(maxBrake, g.sample().brake) }
        for i in 1...10 { g.pointerMove(1, to: ThumbPoint(200, 450 + 150 * Double(i) / 10)); maxBrake = max(maxBrake, g.sample().brake) }
        for _ in 0..<60 { maxBrake = max(maxBrake, g.sample().brake) }
        XCTAssertEqual(swipe, 1, "the up flick was read")
        XCTAssertEqual(maxBrake, 0, "back at rest after an air flick the board is not stalled")
        g.pointerMove(1, to: ThumbPoint(200, 700)); XCTAssertGreaterThan(g.sample().brake, 100, "a real pull down still brakes")
    }

    /// Review finding 2: the arc a wrist draws while steering, and slow drift, are not the brake.
    func testSteeringArcsAndSlowDriftNeverBrake() {
        for arc in [35.0, 50.0] {
            var g = ThumbGesture(tuning: content.free.input)
            g.pointerDown(1, at: ThumbPoint(200, 600)); _ = g.sample()
            var maxBrake = 0
            for i in 1...20 { g.pointerMove(1, to: ThumbPoint(200 + 90 * Double(i) / 20, 600 + arc * Double(i) / 20)); maxBrake = max(maxBrake, g.sample().brake) }
            for _ in 0..<30 { maxBrake = max(maxBrake, g.sample().brake) }
            XCTAssertEqual(maxBrake, 0, "a 90 pt steer with a \(arc) pt arc")
        }
        var g = ThumbGesture(tuning: content.free.input)
        g.pointerDown(1, at: ThumbPoint(200, 600)); _ = g.sample()
        var maxBrake = 0
        for i in 1...600 { g.pointerMove(1, to: ThumbPoint(200, 600 + 40 * Double(i) / 600)); maxBrake = max(maxBrake, g.sample().brake) }
        XCTAssertEqual(maxBrake, 0, "40 pt of drift over 10 s")
        for i in 1...12 { g.pointerMove(1, to: ThumbPoint(200, 640 + 90 * Double(i) / 12)) ; _ = g.sample() }
        XCTAssertGreaterThan(g.sample().brake, 90, "after drifting, a deliberate pull still brakes")
        // Review follow-up: a slow deliberate pull (30 pt/s) is not swallowed as drift.
        var slow = ThumbGesture(tuning: content.free.input)
        slow.pointerDown(1, at: ThumbPoint(200, 600)); _ = slow.sample()
        for i in 1...180 { slow.pointerMove(1, to: ThumbPoint(200, 600 + 90 * Double(i) / 180)); _ = slow.sample() }
        XCTAssertGreaterThan(slow.sample().brake, 60, "90 pt pulled over 3 s brakes")
    }

    /// Second review, finding 1: a sideways flick drawn with a downward wrist arc, then a still thumb, is not a brake
    /// (the flick resets the steering neutral, which used to take the arc allowance with it). A brake held before
    /// the flick is still held after it.
    func testAFlickWithAnArcThenAStillThumbNeverBrakes() {
        for dx in [150.0, -150.0] {
            var g = ThumbGesture(tuning: content.free.input)
            g.pointerDown(1, at: ThumbPoint(200, 600)); _ = g.sample()
            var maxBrake = 0, flicked = false
            for i in 1...4 { g.pointerMove(1, to: ThumbPoint(200 + dx * Double(i) / 4, 600 + 50 * Double(i) / 4)); let o = g.sample(); maxBrake = max(maxBrake, o.brake); flicked = flicked || o.swipe != 0 }
            for _ in 0..<60 { let o = g.sample(); maxBrake = max(maxBrake, o.brake); flicked = flicked || o.swipe != 0 }
            XCTAssertTrue(flicked, "the swipe is a flick")
            XCTAssertEqual(maxBrake, 0, "flick \(dx) with a 50 pt arc, then still")
            for i in 1...12 { g.pointerMove(1, to: ThumbPoint(200 + dx, 650 + 90 * Double(i) / 12)); _ = g.sample() }
            XCTAssertGreaterThan(g.sample().brake, 90, "a pull down after the flick still brakes")
        }
        // Re-review of 7060a9a: a brake pulled straight after a level flick (cutback, then stall) is not swallowed.
        for (wait, pull, ticks) in [(0, 80.0, 8), (4, 80.0, 8), (4, 100.0, 15), (10, 100.0, 15)] {
            var q = ThumbGesture(tuning: content.free.input)
            q.pointerDown(1, at: ThumbPoint(200, 600)); _ = q.sample()
            for i in 1...4 { q.pointerMove(1, to: ThumbPoint(200 + 150 * Double(i) / 4, 600)); _ = q.sample() }
            for _ in 0..<wait { _ = q.sample() }
            for i in 1...ticks { q.pointerMove(1, to: ThumbPoint(350, 600 + pull * Double(i) / Double(ticks))); _ = q.sample() }
            var least = 127
            for _ in 0..<60 { least = min(least, q.sample().brake) }
            XCTAssertGreaterThan(least, pull >= 100 ? 90 : 55, "\(pull) pt pulled \(wait) ticks after a flick, held 1 s")
        }
        var g = ThumbGesture(tuning: content.free.input)
        g.pointerDown(1, at: ThumbPoint(200, 500)); _ = g.sample()
        for i in 1...12 { g.pointerMove(1, to: ThumbPoint(200, 500 + 100 * Double(i) / 12)); _ = g.sample() }
        let before = g.sample().brake
        for i in 1...4 { g.pointerMove(1, to: ThumbPoint(200 + 150 * Double(i) / 4, 600)); _ = g.sample() }
        for _ in 0..<30 { _ = g.sample() }
        XCTAssertGreaterThan(before, 120)
        XCTAssertGreaterThan(g.sample().brake, 90, "a brake held through a level flick is still held (less the steering allowance)")
    }

    /// Second review, finding 2: the climb a flick remembers does not outlive the turn it started, so a second right
    /// flick after an assisted top turn reads the heading the board has now.
    func testTheRememberedClimbEndsWithTheTurn() throws {
        let t = PhoneThumb(try sim("data/waves/newport_rep.json"))
        t.touch(ThumbPoint(200, 600)); t.run(max: 40)
        t.move(to: ThumbPoint(140, 600), ticks: 10)
        var turns = 0, checked = 0
        for _ in 0..<(60 * 20) where !t.done {
            if t.sim.st.mode == .ride && t.sim.st.setupT == 0 && t.queued.isEmpty && t.hQ > 600 && t.a >= 30 && t.a <= 482 {
                t.move(to: ThumbPoint(t.p.x + 150, 600), ticks: 4); t.hold(50); t.move(to: ThumbPoint(140, 600), ticks: 10); turns += 1
            }
            t.tick()
            if t.sim.st.mode == .move { checked += 1; XCTAssertEqual(t.sim.st.upT, 0, "tick \(t.sim.st.tick)") }
        }
        XCTAssertGreaterThan(turns, 0); XCTAssertGreaterThan(checked, 0)
    }

    /// Review finding 3: the brake held from the takeoff, no steering, never ends the ride: under the lip the stall
    /// lets go and the wave carries the board out, and a section that speeds up does not run it down.
    func testHoldingTheBrakeAllRideNeverFalls() throws {
        // (rules, pull in points): build 5's barrel with the brake fully held; the assisted barrel with a part brake.
        // Barrel overhaul (Jack 2026-12-10: "meaningful risk when excessively deep"): under the assisted barrel a FULL
        // brake held for seconds inside is too deep, and may end in the foam ball, but never sooner than 2 s covered
        // and never for any other reason.
        for (name, opt, pull) in [("build5-barrel full", FreeOptions(assistedBarrel: false, freeMovement: false), 100.0), ("assist part", FreeOptions(freeMovement: false), 62.0), ("assist full", FreeOptions(freeMovement: false), 100.0)] {   // build 7 rules; under free movement the barrel is a balance (BarrelBalanceTests)
            for path in Self.waves + ["data/waves/tube_lab.json"] {
                let t = PhoneThumb(try sim(path, opt))
                t.touch(ThumbPoint(200, 500)); t.run(max: 30)
                t.move(to: ThumbPoint(200, 500 + pull), ticks: 12); t.play()
                t.run()
                let minGap = t.log.dropFirst(120).map(\.gapMm).min() ?? 0
                let fall = t.events.first { $0.type == "tube_fall" }
                print("PLAYTEST|brake-all-ride|\(name)|\(path)|outcome=\(t.sim.outcome)|fell=\(t.fell?.text ?? "-")|minGap=\(minGap)|tube=\(t.events.filter { $0.type == "tube_entered" }.count)|coveredTicks=\(t.sim.st.tubeT)")
                if name == "assist full", t.fell != nil {
                    XCTAssertEqual(fall?.text, "foam", "\(path): \(t.fell?.text ?? "")")
                    XCTAssertGreaterThanOrEqual(t.sim.st.tubeT, 120, "\(path): too deep takes time")
                } else {
                    XCTAssertNil(t.fell, "\(name) \(path): \(t.fell?.text ?? "")")
                    XCTAssertGreaterThan(minGap, 300, "\(name) \(path): the white water never reaches a braking board")
                }
            }
        }
    }
}
