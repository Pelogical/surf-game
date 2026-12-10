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
}
