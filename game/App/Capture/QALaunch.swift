// QA launch hooks for the simulator journeys (game/AppUITests/Journeys*.swift). DEBUG builds only; a release build
// ignores every argument here.
//   -qaProfile NAME   use Application Support/SurfExe/qa/NAME.json as the save (relaunch journeys keep progress
//                     without touching the player's real save)
//   -qaReset YES      delete that save first (a fresh player)
//   -qaRides N        before the app loads it, surf N Free Surf waves on that save through the real payout
//                     (FreeSurfSession.finish: XP, coins, levels, level-track rewards, pack credits, goals)
//   -qaScore MILLI    the score of each of those waves (default 7500)
import Foundation
import SurfMeta

enum QALaunch {
    static func store(_ d: UserDefaults = .standard, bundle: Bundle = .main) -> ProfileStore? {
        #if DEBUG
        guard let name = d.string(forKey: "qaProfile"), !name.isEmpty,
              let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        else { return nil }
        let store = ProfileStore(url: base.appendingPathComponent("SurfExe/qa/\(name).json"))
        if d.bool(forKey: "qaReset") {
            // Every QA save shares one folder, so the backup beside it may be another profile's: a reset clears it too,
            // or loadOrCreate would restore that backup and the "fresh" player would start with someone else's rides.
            for u in [store.url, store.backupURL, store.unreadableURL] { try? FileManager.default.removeItem(at: u) }
        }
        let rides = d.integer(forKey: "qaRides")
        if rides > 0, let url = bundle.url(forResource: "progression", withExtension: "json"), let rules = try? ProgressionRules.load(url) {
            var p = store.loadOrCreate(rules: rules)
            let campaign = bundle.url(forResource: "campaign", withExtension: "json").flatMap { try? CampaignRules.load($0) }
            var s = FreeSurfSession.start(at: "newport", profile: p, campaign: campaign)
            let score = d.object(forKey: "qaScore") == nil ? 7_500 : d.integer(forKey: "qaScore")
            for _ in 0..<rides {
                var r = RideReport(outcome: "completed", scoreMilli: score)
                r.boardClass = p.rideClass
                s.finish(r, profile: &p, rules: rules)
            }
            _ = s.end(profile: &p)
            try? store.save(p)
        }
        return store
        #else
        return nil
        #endif
    }
}
