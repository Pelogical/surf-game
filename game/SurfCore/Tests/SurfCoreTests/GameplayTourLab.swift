// Stage 1 of the Newport Tour journeys (Jack 2026-12-10: "complete career journeys from fresh installation through
// final championship using actual integrated scoring"). Lab profiles ride the waves the app would hand them at each
// tour stop and in Free Surf (CatchLineup.takeNext -> WaveDirector -> rideWave, the stop's condition and face band),
// with phone-thumb input, FreeSim and RideJudge. The rides go to a JSON file that SurfMeta's LabTourJourneyTests
// replays through the real career, heats, pay, packs and save. SurfMeta does not depend on SurfCore, hence the file.
//
//   TOUR_OUT=/w/tests/fixtures/lab/tour-rides.json swift test -c release --package-path game/SurfCore --filter testTourRidesExport
import XCTest
import Foundation
@testable import SurfCore

extension GameplayLab {
    struct TourStop: Decodable { let id: String; let waveCondition: String?; let waveMm: [Int]?; let playable: Bool? }
    struct Campaign: Decodable { let breaks: [TourStop] }

    /// One ride as PlayerProgress.finish would see it: the judged wave score (what heats and pay use), the goal
    /// families of what scored, and the catch record's set flag.
    struct TourRide: Codable { let outcome: String; let judgedMilli: Int; let rawMilli: Int; let families: [String: Int]; let set: Bool; let tubeTicks: Int; let heightMm: Int; let condition: String }
    struct TourRides: Codable { let rules: String; let wavesPerPool: Int; let note: String; let rides: [String: [String: [String: [TourRide]]]] }

    static let tourProfiles = ["first-time", "casual", "intermediate", "ripper", "barrel-specialist", "completionist"]
    static let tourBoards = ["shortboard", "fish", "longboard", "midlength", "gun"]

    func testTourRidesExport() throws {
        guard let out = ProcessInfo.processInfo.environment["TOUR_OUT"], !out.isEmpty else { throw XCTSkip("TOUR_OUT not set") }
        let n = Int(ProcessInfo.processInfo.environment["TOUR_WAVES"] ?? "") ?? 20
        let data = Self.repo.appendingPathComponent("data")
        let cfg = try WaveCatchConfig.load(data.appendingPathComponent("wave_catching.json"))
        let c = cfg.breaks!["newport"]!
        let place = LineupBreak(id: "newport", kind: c.kind, swellFt: Double(c.swellFtPermille) / 1000, ride: newport.generator, sectionTypes: content.sectionTypes)
        let campaign = try JSONDecoder().decode(Campaign.self, from: Data(contentsOf: data.appendingPathComponent("campaign.json")))
        // "free" = Free Surf at Newport (the director rotates conditions); then every playable stop holds its condition.
        let contexts: [(String, String?, [Int]?)] = [("free", nil, nil)] + campaign.breaks.filter { $0.playable == true }.map { ($0.id, $0.waveCondition, $0.waveMm) }
        var rules = ""
        var all: [String: [String: [String: [TourRide]]]] = [:]
        for name in Self.tourProfiles {
            let p = Self.profiles.first { $0.name == name }!
            for (ci, ctx) in contexts.enumerated() {
                for (bi, board) in Self.tourBoards.enumerated() {
                    // Seeds are a fixed function of profile, stop and board, so the file is reproducible.
                    let seed = 90_000 + ci * 1_000 + bi * 100 + Self.tourProfiles.firstIndex(of: name)!
                    var lineup = CatchLineup(cfg: cfg, place: place, seed: seed, auto: true)
                    var director = WaveDirector(cfg: design, seed: seed, firstCondition: ctx.1, holdCondition: ctx.1 != nil)
                    var pool: [TourRide] = []
                    for i in 0..<n {
                        let w = lineup.takeNext()
                        let plan = director.plan(isSet: w.wave.set, streakSet: false)
                        let wave = lineup.rideWave(w, design: design, plan: plan, heightBand: ctx.2)
                        let (r, _) = try ride(p, board: board, goofy: i % 4 >= 2, right: i % 2 == 1, wave: wave, ft: wave.heightMm * 10 / 3048,
                                              shape: plan.tier, seed: w.rideSeed, heldOut: false)
                        rules = r.rules
                        lineup.rideEnded(wiped: r.outcome == "wipeout" || r.outcome.hasPrefix("fall"))
                        pool.append(TourRide(outcome: r.outcome, judgedMilli: r.judgedMilli, rawMilli: r.rawMilli, families: r.families ?? [:],
                                             set: w.wave.set, tubeTicks: r.tubeTicks, heightMm: wave.heightMm, condition: plan.condition))
                    }
                    all[name, default: [:]][ctx.0, default: [:]][board] = pool
                }
            }
            let rs = all[name]!.values.flatMap { $0.values.flatMap { $0 } }
            print("TOUR-LAB \(name): \(rs.count) rides, judged mean \(rs.map(\.judgedMilli).reduce(0, +) / max(1, rs.count)), max \(rs.map(\.judgedMilli).max() ?? 0), tens \(rs.filter { $0.judgedMilli >= 10_000 }.count)")
        }
        let file = TourRides(rules: rules, wavesPerPool: n,
                             note: "GameplayTourLab.testTourRidesExport: lab profiles on the app's wave path per tour stop and board; default surfer stats (no ranks), no streak set waves",
                             rides: all)
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        try enc.encode(file).write(to: URL(fileURLWithPath: out))
    }
}
