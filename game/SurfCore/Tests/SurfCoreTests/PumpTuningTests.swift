// Tuning experiments for rhythm pumping and momentum: the same scripted thumbs as PumpTests, ridden with variations of
// data/free.json "rhythm" and "momentum", printed as a table (search the test log for "| tune"). No assertions: this is
// the bench the shipped numbers were picked on.
import XCTest
import Foundation
@testable import SurfCore

final class PumpTuningTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var newport = try! SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
    let lead = 60

    /// The content with some rhythm / momentum numbers replaced.
    func variant(_ rhythm: [String: Int] = [:], _ momentum: [String: Int] = [:]) throws -> SurfContent {
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(content.free)) as! [String: Any]
        var r = obj["rhythm"] as! [String: Any], m = obj["momentum"] as! [String: Any]
        for (k, v) in rhythm { r[k] = v }
        for (k, v) in momentum { m[k] = v }
        obj["rhythm"] = r; obj["momentum"] = m
        var c = content
        c.free = try JSONDecoder().decode(FreeData.self, from: JSONSerialization.data(withJSONObject: obj))
        return c
    }

    func run(_ c: SurfContent, ticks: Int, _ steer: (Int) -> Int) throws -> (on: Int?, paid: Int, v: [Int], mom: [Int], ons: Int) {
        let sim = try FreeSim(content: c, wave: newport, options: FreeOptions(waveLife: false))   // pumping on its own
        var on: Int? = nil, paid = 0, v: [Int] = [], mom: [Int] = [], ons = 0
        for t in 0..<ticks where sim.st.mode != .done {
            for e in sim.step(FreeInput(steer: t < lead ? 0 : steer(t - lead), thumb: 1)) {
                if e.type == "pump_on" { ons += 1; if on == nil { on = e.tick - lead } }
                if e.type == "pump_stroke" { paid += e.values["gainMmps"] ?? 0 }
            }
            v.append(sim.st.v); mom.append(sim.st.mom)
        }
        return (on, paid, v, mom, ons)
    }

    func pump(_ t: Int, _ amp: Double, _ half: Double) -> Int { Int((amp * sin(Double.pi * Double(t) / half)).rounded()) }

    func testSweep() throws {
        let variants: [(String, [String: Int], [String: Int])] = [
            ("shipped", [:], [:]),
            ("warmup 3 halves", ["warmupHalves": 3], [:]),
            ("warmup 5 halves", ["warmupHalves": 5], [:]),
            ("tolerance 30%", ["tolQ10": 300], [:]),
            ("tolerance 60%", ["tolQ10": 600], [:]),
            ("minHalf 6 (faster ok)", ["minHalfTicks": 6], [:]),
            ("maxHalf 60 (slower ok)", ["maxHalfTicks": 60], [:]),
            ("stroke 340 mm/s", ["strokeMmps": 340], [:]),
            ("stroke 620 mm/s", ["strokeMmps": 620], [:]),
            ("release fast (200)", ["releaseQ10": 200], [:]),
            ("mom gain x0.5", [:], ["perStrokeQ10": 512]),
            ("mom gain x2", [:], ["perStrokeQ10": 2048]),
            ("mom decay x0.5", [:], ["decayPerS": 130]),
            ("mom decay x2", [:], ["decayPerS": 520]),
            ("mom loss x2", [:], ["lossPerS": 1800]),
            ("mom band 300", [:], ["bandMmps": 300]),
        ]
        /// A human-ish thumb: each half stroke 18 ticks +-`jitter`, amplitude 16 +-30 %.
        func sloppy(_ jitter: Double) -> (Int) -> Int {
            var lcg: UInt64 = 11, ph = 0.0, half = 18.0, amp = 16.0
            return { _ in
                let before = Int(ph); ph += 1 / half
                if Int(ph) != before {
                    lcg = lcg &* 6364136223846793005 &+ 1442695040888963407
                    let u = Double(lcg >> 33) / Double(1 << 31)
                    half = 18 * (1 - jitter + 2 * jitter * u); amp = 16 * (0.7 + 0.6 * u)
                }
                return Int((amp * sin(Double.pi * ph)).rounded())
            }
        }
        print("| tune | variant | on after s | false on (of 4) | paid 6 s | v gain 6 s | mom 6 s % | kept 3 s later % | frantic paid | carve mom range % | sloppy 25% on | sloppy 40% on | sloppy 40% offs |")
        print("| tune | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
        for (name, r, m) in variants {
            let c = try variant(r, m)
            let p = try run(c, ticks: lead + 360 + 180) { t in t < 360 ? self.pump(t, 16, 18) : 0 }
            var falseOn = 0
            for steer in [{ (t: Int) in self.pump(t, 70, 72) }, { (t: Int) in self.pump(t, 60, 58) },
                          { (t: Int) in t % 400 < 30 ? -40 : 0 }, { (t: Int) in [20, -30, 10, -10, 35][(t / 70) % 5] }] {
                if try run(c, ticks: lead + 600, steer).ons > 0 { falseOn += 1 }
            }
            let fr = try run(c, ticks: lead + 360) { t in self.pump(t, 18, 5) }
            let carve = try run(c, ticks: lead + 360) { t in self.pump(t, 70, 60) }
            let i6 = min(p.v.count - 1, lead + 360), iEnd = p.v.count - 1
            let cm = carve.mom[lead...]
            let s25 = try run(c, ticks: lead + 360, sloppy(0.25)), s40 = try run(c, ticks: lead + 360, sloppy(0.4))
            func on(_ x: Int?) -> NSString { (x.map { String(format: "%.2f", Double($0) / 60) } ?? "-") as NSString }
            print(String(format: "| tune | %@ | %@ | %d | %d | %d | %.0f | %.0f | %d | %.1f | %@ | %@ | %d |", name as NSString,
                         on(p.on), falseOn, p.paid,
                         p.v[i6] - p.v[lead], Double(p.mom[i6]) / 655.36, 100 * Double(p.mom[iEnd]) / Double(max(1, p.mom[i6])),
                         fr.paid, Double(cm.max()! - cm.min()!) / 655.36, on(s25.on), on(s40.on), max(0, s40.ons - 1)))
        }
        // Cadence: when does a given stroke speed count as pumping on the shipped numbers?
        print("| cadence | half stroke s | full cycle s | on after s | paid 6 s |")
        for half in [5.0, 7, 9, 12, 15, 18, 24, 30, 38, 46, 54, 66] {
            let p = try run(content, ticks: lead + 360) { t in self.pump(t, 16, half) }
            print(String(format: "| cadence | %.2f | %.2f | %@ | %d |", half / 60, half / 30, (p.on.map { String(format: "%.2f", Double($0) / 60) } ?? "-") as NSString, p.paid))
        }
        print("| size | amplitude of 127 | on after s | paid 6 s |")
        for amp in [6.0, 9, 12, 16, 24, 40, 70, 110] {
            let p = try run(content, ticks: lead + 360) { t in self.pump(t, amp, 18) }
            print(String(format: "| size | %.0f | %@ | %d |", amp, (p.on.map { String(format: "%.2f", Double($0) / 60) } ?? "-") as NSString, p.paid))
        }
    }
}
