// Pocket and wave relationship (Jack 2026-12-10): where the board sits against the white water, by wave size and by
// what the thumb is doing, with the riding zone on and off (off = build 5's spacing). Every script goes through the
// phone's own thumb reader. Prints ZONE| rows for the brief.
import XCTest
import Foundation
@testable import SurfCore

final class RidingZoneTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))

    func wave(_ ft: Int, seed: Int = 4242) throws -> Wave {
        let b = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        return WaveGen.generate(breakId: "newport", gen: b.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10 / 100 * 100)
    }
    func thumb(_ ft: Int, _ o: FreeOptions, seed: Int = 4242) throws -> PhoneThumb {
        PhoneThumb(try FreeSim(content: content, wave: try wave(ft, seed: seed), options: o))
    }

    static let cx = 200.0, cy = 600.0
    /// The scripts: what the thumb does for the whole ride.
    static let scripts: [(String, (PhoneThumb) -> Void)] = [
        ("resting", { t in t.touch(ThumbPoint(cx, cy)); t.run() }),
        ("pumping", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 60)
            while !t.done && t.sim.st.tick < 60 * 90 {
                t.move(to: ThumbPoint(cx - 32, cy), ticks: 18); t.move(to: ThumbPoint(cx + 32, cy), ticks: 18); t.play()
            }
        }),
        ("carving", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 60)
            while !t.done && t.sim.st.tick < 60 * 90 {
                t.move(to: ThumbPoint(cx - 62, cy), ticks: 40); t.move(to: ThumbPoint(cx + 62, cy), ticks: 40); t.play()
            }
        }),
        ("top-turns", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 80)
            while !t.done && t.sim.st.tick < 60 * 90 {
                t.move(to: ThumbPoint(cx + 55, cy), ticks: 10); t.play()
                t.run(max: 150, until: { t.hQ < 260 })
                t.move(to: ThumbPoint(cx - 72, cy), ticks: 12); t.play()
                if !t.run(max: 240, until: { t.hQ >= 680 && t.a > 30 }) { continue }
                t.move(to: ThumbPoint(cx + 78, cy), ticks: 4); t.play()
                t.run(max: 30); t.run(max: 240, until: { t.sim.st.mode == .ride && t.sim.st.setupT == 0 })
                t.lift(); t.run(max: 4); t.touch(ThumbPoint(cx, cy)); t.run(max: 20)
            }
        }),
        ("pump-then-turn", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 60)
            while !t.done && t.sim.st.tick < 60 * 90 {
                for _ in 0..<5 { t.move(to: ThumbPoint(cx - 32, cy), ticks: 18); t.move(to: ThumbPoint(cx + 32, cy), ticks: 18) }
                t.play()
                t.move(to: ThumbPoint(cx - 72, cy), ticks: 12); t.play()
                if !t.run(max: 200, until: { t.hQ >= 680 && t.a > 30 }) { continue }
                t.move(to: ThumbPoint(cx + 78, cy), ticks: 4); t.play()
                t.run(max: 30); t.run(max: 240, until: { t.sim.st.mode == .ride && t.sim.st.setupT == 0 })
                t.lift(); t.run(max: 4); t.touch(ThumbPoint(cx, cy)); t.run(max: 20)
            }
        }),
    ]

    struct Row { var n = 0, mean = 0, p10 = 0, p90 = 0, maxGap = 0, far = 0, limit = 0, v = 0, mom = 0, pump = 0 }
    func measure(_ t: PhoneThumb, lead: Int) -> Row {
        let riding = t.log.filter { $0.mode != .done }
        guard !riding.isEmpty else { return Row() }
        let gaps = riding.map { $0.gapMm }.sorted()
        var r = Row()
        r.n = gaps.count; r.mean = gaps.reduce(0, +) / gaps.count
        r.p10 = gaps[gaps.count / 10]; r.p90 = gaps[gaps.count * 9 / 10]; r.maxGap = gaps.last!
        r.far = gaps.filter { $0 > lead + 3000 }.count * 100 / gaps.count
        r.limit = gaps.filter { $0 >= t.sim.F.limit.aheadMm - 50 }.count * 100 / gaps.count
        r.v = riding.map { $0.v }.reduce(0, +) / riding.count
        return r
    }

    func testWhereTheBoardRides() throws {
        for ft in [4, 6, 8, 12] {
            for (name, script) in Self.scripts {
                for zone in [false, true] {
                    let t = try thumb(ft, FreeOptions(ridingZone: zone))
                    var momSum = 0, pumpTicks = 0, n = 0
                    // Wrap the tick loop: the scripts call run/play, so sample the reserve from the log afterwards.
                    script(t)
                    n = max(1, t.log.count)
                    momSum = idiv(t.sim.st.mom, 64); pumpTicks = t.events.filter { $0.type == "pump_on" || $0.type == "rhythm_on" }.count
                    let r = measure(t, lead: t.sim.driveLead)
                    let tricks = t.events.filter { $0.type == "trick_started" }
                    let power = tricks.compactMap { $0.values["powerQ10"] }
                    let fell = t.fell?.text ?? "-"
                    print("ZONE|\(ft)ft|\(name)|zone=\(zone ? "on" : "off")|lead=\(t.sim.driveLead)|s=\(n / 60)|outcome=\(t.sim.outcome)|fell=\(fell)|gap mean=\(r.mean) p10=\(r.p10) p90=\(r.p90) max=\(r.maxGap)|far%=\(r.far)|limit%=\(r.limit)|v=\(r.v)|momEnd=\(momSum)|pumpOn=\(pumpTicks)|tricks=\(tricks.count)|power=\(power.isEmpty ? 0 : power.reduce(0, +) / power.count)|score=\(t.sim.st.score)")
                    if zone {
                        XCTAssertEqual(r.limit, 0, "\(ft) ft \(name): the board sat on the forward limit")
                    }
                }
            }
        }
    }

    /// Does riding nearer the pocket cost turning players points? Mean rules score over seeds, zone off and on, at the
    /// sizes the game is played at (Jack 2026-12-10: standard waves are 6-8 ft, progressing to 8-12 ft).
    func testTurningScoresBySize() throws {
        for ft in [6, 8, 10, 12] {
            for (name, script) in Self.scripts where name == "top-turns" || name == "pump-then-turn" {
                var sum = [0, 0], tricks = [0, 0], falls = [0, 0], power = [0, 0]
                let seeds = [4242, 4243, 4244, 4245, 4246, 4247, 4248, 4249]
                for seed in seeds {
                    for (i, zone) in [false, true].enumerated() {
                        let t = try thumb(ft, FreeOptions(ridingZone: zone), seed: seed)
                        script(t)
                        sum[i] += t.sim.st.score
                        let tr = t.events.filter { $0.type == "trick_started" }
                        tricks[i] += tr.count; power[i] += tr.compactMap { $0.values["powerQ10"] }.reduce(0, +)
                        if let f = t.fell {
                            falls[i] += 1
                            let at = t.log.last { $0.tick <= f.tick }
                            let before = t.events.last { $0.tick <= f.tick && ($0.type == "trick_started" || $0.type == "tube_entered" || $0.type == "turn_setup") }
                            print("ZONEFALL|\(ft)ft|\(name)|seed=\(seed)|zone=\(zone)|reason=\(f.text ?? "-")|outcome=\(t.sim.outcome)|tick=\(f.tick)|hQ=\(at?.hQ ?? -1)|gap=\(at?.gapMm ?? -1)|after=\(before?.type ?? "-"):\(before?.name ?? "") @\(before?.tick ?? -1)")
                        }
                    }
                }
                print("ZONESCORE|\(ft)ft|\(name)|seeds=\(seeds.count)|score off=\(sum[0] / seeds.count) on=\(sum[1] / seeds.count)|tricks off=\(tricks[0]) on=\(tricks[1])|meanPower off=\(power[0] / max(1, tricks[0])) on=\(power[1] / max(1, tricks[1]))|falls off=\(falls[0]) on=\(falls[1])")
            }
        }
    }

    /// Gameplay lab finding (2026-12-10): one right flick while trimming (a cutback), then a still thumb, ended the ride
    /// in the white water within a second. A cutback comes back off the white water instead.
    func testACutbackThenAStillThumbIsNotRunDown() throws {
        var rides = 0, lost = 0
        for ft in [6, 8, 11] {
            for seed in [4242, 4243, 4244, 4245] {
                for at in [15, 120, 300] {
                    let t = try thumb(ft, FreeOptions(), seed: seed)
                    t.touch(ThumbPoint(Self.cx, Self.cy)); t.run(max: at)
                    t.move(to: ThumbPoint(Self.cx + 150, Self.cy), ticks: 4); t.hold(60 * 4); t.play()
                    rides += 1
                    let trick = t.events.first { $0.type == "trick_started" }
                    let minGap = t.log.map(\.gapMm).min() ?? 0
                    if t.done { lost += 1 }
                    print("ZONECUT|\(ft)ft|seed=\(seed)|flickAt=\(at)|trick=\(trick?.name ?? "-")|rebound=\(t.events.contains { $0.type == "foam_rebound" })|outcome=\(t.sim.outcome)|endTick=\(t.sim.st.tick)|minGap=\(minGap)|gapEnd=\(t.gapMm)")
                    XCTAssertFalse(t.done, "\(ft) ft seed \(seed) flick at \(at): \(t.sim.outcome)")
                }
            }
        }
        print("ZONECUT|rides=\(rides)|ended=\(lost)")
    }
}
