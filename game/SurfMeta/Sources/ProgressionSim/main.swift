// Prints the pacing report for the casual, regular and core players (see PacingSim). Run from the repo root:
//   swift run --package-path game/SurfMeta ProgressionSim [days]
import Foundation
import SurfMeta

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let data = root.appendingPathComponent("data")
let rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
let career = try CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                  contests: data.appendingPathComponent("contests.json"))
let days = CommandLine.arguments.dropFirst().compactMap(Int.init).first ?? 365
var sim = PacingSim(rules: rules, career: career)
sim.packs = try PackRules.load(data.appendingPathComponent("packs.json"))
// Launch scope by default (only stops built in this build); --all plays every stop as if built.
sim.playableOnly = !CommandLine.arguments.contains("--all")
print(sim.playableOnly ? "Career scope: playable stops only (this build). Pass --all for the full tour." : "Career scope: every stop, as if built.")
let players: [PacingSim.Player] = [.casual, .regular, .core]
let reports = players.map { sim.run($0, days: days) }
print(PacingSim.table(reports, rules: rules))

for (p, r) in zip(players, reports) {
    print("== \(p.name): \(p.minutesPerDay) min a day (day 1: \(p.firstDayMinutes))")
    let tiers = r.heatsByTier.keys.sorted().map { t -> String in
        let h = r.heatsByTier[t]!, f = r.firstAttemptClears[t] ?? (0, 0)
        return "tier \(t): \(h.cleared)/\(h.entered) heats cleared, first try \(f.cleared)/\(f.tries)"
    }
    print("   contests: " + tiers.joined(separator: "; "))
    print("   clear days: " + career.campaign.breaks.map { "\($0.id) d\(r.clearDay[$0.id].map(String.init) ?? "-")" }.joined(separator: ", "))
    let fm = Double(p.firstDayMinutes), pd = Double(p.minutesPerDay)
    let capMin = r.minutesToCap ?? fm + Double(days - 1) * pd
    for (name, lo, hi) in [("first 30 min", 0.0, 30.0), ("days 1-3", 0.0, fm + 2 * pd), ("week 1", 0.0, fm + 6 * pd),
                           ("week 2 to level 25", fm + 6 * pd, capMin)] where hi > lo {
        print(String(format: "   %@: %d rewards, longest gap %.0f min (%.0f counting free packs)", name, r.majors(from: lo, to: hi),
                     r.longestGap(from: lo, to: hi), r.longestGap(from: lo, to: hi, packs: true)))
    }
    print("   best streak step seen: \(r.bestStreakSeen)")
}
// Contest odds over 40 seeds: first-try clear rate per tier and the day level 25 lands.
for p in players {
    var tries = [Int: (Int, Int)](), cap: [Int] = []
    for seed in 1...40 {
        let r = sim.run(p, days: days, seed: UInt64(seed))
        for (t, f) in r.firstAttemptClears { let o = tries[t] ?? (0, 0); tries[t] = (o.0 + f.tries, o.1 + f.cleared) }
        if let d = r.firstDayAtLevel[rules.levelCap] { cap.append(d) }
    }
    cap.sort()
    let odds = tries.keys.sorted().map { t in "tier \(t) \(Int(Double(tries[t]!.1) / Double(max(1, tries[t]!.0)) * 100))%" }
    print("== \(p.name), 40 seeds: first-try clears " + odds.joined(separator: ", ")
          + " | level 25 day median \(cap.isEmpty ? 0 : cap[cap.count / 2]) (range \(cap.first ?? 0)-\(cap.last ?? 0))")
}
let first = reports[1].events.filter { $0.major && $0.minute <= 40 + 6 * 30 }
print("== regular, first week:")
for e in first { print(String(format: "   day %d  %5.0f min  %@", e.day, e.minute, e.what)) }
