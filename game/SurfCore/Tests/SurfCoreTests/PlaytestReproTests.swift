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
            for (name, dy, opt) in [("lifted", -1.0, FreeOptions()), ("thumb-still", 0.0, FreeOptions()), ("hold-back-build5", 90.0, FreeOptions(stall: false)), ("hold-back", 90.0, FreeOptions())] {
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
            let old = PhoneThumb(try sim(path, FreeOptions(stall: false))), t = PhoneThumb(try sim(path))
            for p in [old, t] { p.touch(ThumbPoint(200, 500)); p.run(max: 90); p.move(to: ThumbPoint(200, 590), ticks: 12); p.hold(60 * 8); p.play() }
            XCTAssertGreaterThan(old.gapMm, 7000, "\(path): build 5 ignores the pull back")
            XCTAssertLessThan(t.gapMm, 5000, "\(path): the pocket caught up")
            XCTAssertGreaterThan(t.log.map(\.gapMm).min()!, 1500, "\(path): braking never feeds the board to the foam")
            XCTAssertFalse(t.done)
            t.move(to: ThumbPoint(200, 500), ticks: 10); t.hold(60 * 5); t.play()
            XCTAssertGreaterThan(t.gapMm, 6000, "\(path): released, the drive carries the board back out")
        }
    }

    /// The interaction Jack asked for: steering up the face, a right flick at about two thirds. The board carries on
    /// up (setup), commits near the lip, never passes it, and hands control back.
    func testARightFlickAtTwoThirdsSetsUpAndCompletesTheTopTurn() throws {
        for path in Self.waves {
            let t = try flickAt(path, 680)
            let setup = t.events.first { $0.type == "turn_setup" }, start = t.events.first { $0.type == "trick_started" && $0.text == "turn" }
            XCTAssertNotNil(start, "\(path): a top turn, not a cutback or a reversal")
            guard let st = start else { continue }
            if let s = setup {
                XCTAssertLessThanOrEqual(s.tick, st.tick)
                XCTAssertGreaterThanOrEqual(st.values["hQ10"]!, s.values["hQ10"]!, "\(path): it carried on up the face before the swing")
            }
            XCTAssertEqual(st.values["assisted"], 1)
            XCTAssertLessThanOrEqual(t.log.map(\.hQ).max()!, 1024, "\(path): never past the drawn lip")
            XCTAssertNotNil(t.events.first { $0.type == "trick_scored" }, "\(path): the turn completed")
            XCTAssertEqual(t.sim.st.mode, .ride); XCTAssertNil(t.fell)
            // Control is back: a drag up the face turns the board up again.
            let a0 = t.a
            t.lift(); t.tick(); t.touch(ThumbPoint(200, 600)); t.move(to: ThumbPoint(120, 600), ticks: 10); t.hold(30); t.play()
            XCTAssertGreaterThan(t.a, a0, "\(path): steering answers after the turn")
        }
    }

    /// Off (the A/B switch), the rules are build 5's: same stamp minus the options, and the manual turn starts at once.
    func testTheSwitchesGiveBuildFiveBack() throws {
        let off = try sim(Self.waves[0], FreeOptions(assistedTurns: false, stall: false)), on = try sim(Self.waves[0])
        XCTAssertEqual(on.rulesStamp, content.free.gameRulesVersion)
        XCTAssertEqual(off.rulesStamp, content.free.gameRulesVersion! + " -assist -stall")
        let t = try flickAt(Self.waves[0], 680, FreeOptions(assistedTurns: false))
        XCTAssertNil(t.events.first { $0.type == "turn_setup" })
    }
}
