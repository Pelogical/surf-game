import XCTest
import SurfCore
@testable import SurfRide

/// Game feel (WS04): one rules event, one coordinated response; timing follows the turn's own swing; small moves stay
/// quiet; every sound and haptic named exists in the production set.
final class FeelTests: XCTestCase {
    static let repo = RideAdapterTests.repo

    func tuning() throws -> FeelTuning { try FeelTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/feel.json"))) }

    func testEveryIdExistsInTheProductionSet() throws {
        let audio = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("art/production/audio/audio.json"))) as! [String: Any]
        let sfx = Set((audio["sfx"] as! [String: Any]).keys)
        XCTAssertTrue(FeelDirector.allSounds.isSubset(of: sfx), "missing sounds \(FeelDirector.allSounds.subtracting(sfx))")
        let hap = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("art/production/haptics/haptics.json"))) as! [String: Any]
        let pats = Set(hap["patterns"] as! [String])
        XCTAssertTrue(FeelDirector.allHaptics.isSubset(of: pats), "missing haptics \(FeelDirector.allHaptics.subtracting(pats))")
        // and every response the director can make names only those
        var f = FeelDirector(tuning: try tuning())
        for k in FeelBeat.Kind.allCases { for p in [0.0, 0.5, 1.0] { for tier in 0...3 {
            f.reset()
            let r = f.response(for: FeelBeat(kind: k, power: p, tier: tier, name: k == .snapRelease ? "snap" : "carve"))
            for s in r.sounds { XCTAssertTrue(FeelDirector.allSounds.contains(s.id), "\(k) -> \(s.id)") }
            if let h = r.haptic { XCTAssertTrue(FeelDirector.allHaptics.contains(h.id), "\(k) -> \(h.id)") }
        } } }
    }

    /// The turn's moments in order: load (rail engages: quiet, no camera), whip (the spray fan), release (the impact:
    /// haptic, sound, camera). Nothing strong fires before the board has turned.
    func testTurnBeatsFollowTheSwing() throws {
        var f = FeelDirector(tuning: try tuning())
        let start = f.beats(for: FreeEvent(type: "trick_started", tick: 10, name: "big hack", tier: 3), speedMmps: 9000, vCapMmps: 10000, waveMm: 3000, momentum: 0.8)
        XCTAssertEqual(start.map(\.kind), [.railEngage])
        let r0 = f.response(for: start[0])
        XCTAssertNil(r0.camera); XCTAssertNil(r0.spray)
        XCTAssertLessThan(r0.haptic?.intensity ?? 0, 0.5, "rail engage is a quiet rung")
        let hit = f.beats(for: FreeEvent(type: "trick_hit", tick: 16, name: "big hack", tier: 3), speedMmps: 9000, vCapMmps: 10000, waveMm: 3000, momentum: 0.8)
        let r1 = f.response(for: hit[0])
        XCTAssertEqual(r1.spray?.kind, .fan); XCTAssertNil(r1.haptic); XCTAssertNil(r1.camera)
        _ = f.frame(momentum: 0.8, riding: false, dtMs: 200)
        let rel = f.beats(for: FreeEvent(type: "trick_scored", tick: 22, name: "big hack", tier: 3), speedMmps: 9000, vCapMmps: 10000, waveMm: 3000, momentum: 0.8)
        XCTAssertEqual(rel.map(\.kind), [.snapRelease])
        let r2 = f.response(for: rel[0])
        XCTAssertNotNil(r2.camera); XCTAssertGreaterThan(r2.haptic?.intensity ?? 0, 0.8)
        XCTAssertEqual(r2.sounds.first?.id, "snap")
    }

    /// A small check turn at low speed on a small wave is quiet on every channel next to a big hack with momentum.
    func testSmallMovesAreQuietBigOnesAreNot() throws {
        var f = FeelDirector(tuning: try tuning())
        let small = f.power(tier: 0, speedMmps: 3000, vCapMmps: 10000, waveMm: 1200, momentum: 0)
        let big = f.power(tier: 3, speedMmps: 9500, vCapMmps: 10000, waveMm: 3700, momentum: 1)
        XCTAssertLessThan(small, 0.2); XCTAssertGreaterThan(big, 0.9)
        let rs = f.response(for: FeelBeat(kind: .turnRelease, power: small, tier: 0))
        _ = f.frame(momentum: 0, riding: false, dtMs: 500)
        let rb = f.response(for: FeelBeat(kind: .turnRelease, power: big, tier: 3))
        XCTAssertNil(rs.camera, "no camera reaction for a small correction")
        XCTAssertNil(f.response(for: FeelBeat(kind: .whip, power: small)).spray, "no spray fan for a small correction")
        XCTAssertLessThan(rs.haptic!.intensity, rb.haptic!.intensity)
        XCTAssertLessThan(rs.sounds[0].gain, rb.sounds[0].gain)
        XCTAssertEqual(rb.sounds[0].id, "carve_spray_large")
    }

    /// One haptic at a time: a weaker one right after a stronger one is dropped; after the gap it plays.
    func testHapticGap() throws {
        var f = FeelDirector(tuning: try tuning())
        XCTAssertNotNil(f.response(for: FeelBeat(kind: .airLand, power: 1)).haptic)
        XCTAssertNil(f.response(for: FeelBeat(kind: .pumpStroke, power: 0.3)).haptic)
        _ = f.frame(momentum: 0, riding: false, dtMs: 200)
        XCTAssertNotNil(f.response(for: FeelBeat(kind: .pumpStroke, power: 0.3)).haptic)
    }

    /// An air's score arrives as trick_scored after air_landed: the landing beat is the only one.
    func testAirLandingIsOneBeat() throws {
        var f = FeelDirector(tuning: try tuning())
        f.airIds = ["pop", "air", "big spin"]
        let launch = f.beats(for: FreeEvent(type: "air_started", tick: 1, name: "air", tier: 1), speedMmps: 8000, vCapMmps: 10000, waveMm: 2500, momentum: 0.5)
        XCTAssertEqual(launch.map(\.kind), [.airLaunch])
        let land = f.beats(for: FreeEvent(type: "air_landed", tick: 40, text: "clean"), speedMmps: 7000, vCapMmps: 10000, waveMm: 2500, momentum: 0.5)
        XCTAssertEqual(land.map(\.kind), [.airLand])
        XCTAssertEqual(land[0].power, launch[0].power, accuracy: 1e-9, "the landing is as big as the launch")
        XCTAssertEqual(f.beats(for: FreeEvent(type: "trick_scored", tick: 40, name: "air", tier: 1), speedMmps: 7000, vCapMmps: 10000, waveMm: 2500, momentum: 0.5).count, 0)
        // and a turn after it still scores its own beat
        XCTAssertEqual(f.beats(for: FreeEvent(type: "trick_scored", tick: 90, name: "snap", tier: 1), speedMmps: 7000, vCapMmps: 10000, waveMm: 2500, momentum: 0.5).map(\.kind), [.snapRelease])
    }

    /// Momentum milestones fire once each as the reserve builds, and re-arm only after it has drained.
    func testMomentumMilestones() throws {
        var f = FeelDirector(tuning: try tuning())
        var seen: [Int] = []
        for m in stride(from: 0.0, through: 1.0, by: 0.05) { seen += f.frame(momentum: m, riding: true, dtMs: 16).map(\.tier) }
        XCTAssertEqual(seen, [0, 1])
        for m in stride(from: 1.0, through: 0.3, by: -0.05) { seen += f.frame(momentum: m, riding: true, dtMs: 16).map(\.tier) }
        XCTAssertEqual(seen, [0, 1], "dropping back above the re-arm line does not repeat them")
        _ = f.frame(momentum: 0.02, riding: true, dtMs: 16)
        seen += f.frame(momentum: 0.6, riding: true, dtMs: 16).map(\.tier)
        XCTAssertEqual(seen, [0, 1, 0])
    }

    /// The real rules, a real flick: the body loads through the swing and extends in the regather; the beats arrive in
    /// order (rail engage at the start, fan at the half swing, impact at the end of the swing, before the regather).
    func testRealTurnTimeline() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        let sim = try FreeSim(content: content, wave: wave)
        var f = FeelDirector(tuning: try tuning())
        f.airIds = Set(content.free.air.names)
        let sc = RideScene()
        var ad = RideAdapter()
        var flicked = -1
        var log: [(tick: Int, kind: FeelBeat.Kind, power: Double)] = []
        var comps: [(t: Int, swing: Int, dur: Int, comp: Double)] = []
        for t in 0..<900 where sim.st.mode != .done {
            // trim, then climb and flick right (a top turn), as PumpTests does
            var inp = t < 360 ? FreeInput(steer: 0, thumb: 1) : FreeInput(steer: -60, thumb: 1)
            if t >= 360 && flicked < 0 && sim.st.h >= 560 && normAng(sim.st.ang) >= 40 { flicked = t; inp = FreeInput(steer: -60, swipe: 2, thumb: 1) }
            let ev = sim.step(inp)
            for e in ev {
                for b in f.beats(for: e, speedMmps: sim.st.v, vCapMmps: sim.F.vCapMmps, waveMm: wave.heightMm, momentum: Double(sim.st.mom) / 65536) {
                    log.append((sim.st.tick, b.kind, b.power))
                }
            }
            ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: false, fell: false, fallT: 0, to: sc, dt: 1.0 / 60)
            if sim.st.mode == .move { comps.append((sim.st.trT, sim.st.trSwing, sim.st.trDur, ad.body.comp ?? 0)) }
            if flicked >= 0 && sim.st.mode == .ride && t > flicked + 120 { break }
        }
        print("FEEL| flick \(flicked) end mode \(sim.st.mode) outcome \(sim.outcome) timeline " + log.map { "\($0.tick):\($0.kind.rawValue)@\(String(format: "%.2f", $0.power))" }.joined(separator: " "))
        guard flicked >= 0, let i0 = log.firstIndex(where: { $0.kind == .railEngage }) else { return XCTFail("no turn: \(log)") }
        let rest = Array(log[i0...])
        guard let w = rest.firstIndex(where: { $0.kind == .whip }),
              let r = rest.firstIndex(where: { [.turnRelease, .snapRelease, .carveRelease].contains($0.kind) }) else { return XCTFail("\(rest)") }
        XCTAssertLessThan(rest[0].tick, rest[w].tick); XCTAssertLessThan(rest[w].tick, rest[r].tick)
        // the body: deepest in the swing, extended by the end of the regather
        let swing = comps.filter { $0.t <= $0.swing }.map(\.comp), regather = comps.filter { $0.t > $0.swing }.map(\.comp)
        print("FEEL| comp swing max \(String(format: "%.2f", swing.max() ?? 0)) regather end \(String(format: "%.2f", regather.last ?? 0)) frames \(swing.count)+\(regather.count)")
        if let sMax = swing.max(), let rEnd = regather.last { XCTAssertGreaterThan(sMax, rEnd, "compressed in the whip, extended out of it") }
    }
}
