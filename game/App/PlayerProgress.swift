// The player's progress in the app: the saved profile, the rules for levels and rewards, and what the last ride paid.
// Presentation-side: the rules only ever see the surfer stats this hands to FreeSim at the start of a ride.
import Foundation
import SurfCore
import SurfMeta

final class PlayerProgress {
    let rules: ProgressionRules
    private(set) var profile: PlayerProfile
    private let store: ProfileStore?
    /// What the ride on the results screen paid out.
    private(set) var lastAward: RideAward?

    init(rules: ProgressionRules, store: ProfileStore?) {
        self.rules = rules
        self.store = store
        profile = store?.loadOrCreate(rules: rules) ?? PlayerProfile.new(rules: rules)
    }

    /// From the bundled data/progression.json and the standard save. Tests (and `-freshProfile YES`) keep nothing.
    static func bundled(_ bundle: Bundle = .main, defaults: UserDefaults = .standard) -> PlayerProgress? {
        guard let url = bundle.url(forResource: "progression", withExtension: "json"),
              let rules = try? ProgressionRules.load(url) else { return nil }
        let store = defaults.bool(forKey: "freshProfile") ? nil : try? ProfileStore.standard()
        return PlayerProgress(rules: rules, store: store)
    }

    /// The surfer stats for the next ride, from the player's ranks.
    var rideOptions: FreeOptions {
        let s = profile.surferStats(rules)
        return FreeOptions(surfer: SurferStats(skill: s.skill, speed: s.speed, style: s.style))
    }

    /// Pays out a finished ride once.
    func finish(_ result: RideResult) {
        lastAward = profile.award(outcome: result.outcome, scoreMilli: result.scoreMilli, rules: rules)
        save()
    }

    func clearAward() { lastAward = nil }

    func spendToken(on stat: String) { if profile.spendToken(on: stat, rules: rules) { save() } }
    func resetTokens() { if profile.resetTokens(rules: rules) { save() } }
    func nextRideClass() { profile.nextRideClass(rules); save() }

    private func save() { try? store?.save(profile) }

    // MARK: lines for the menus

    var levelLine: String {
        let p = profile
        if let need = p.xpToNextLevel(rules) { return "LVL \(p.level)  \(p.xp)/\(need) XP  \(p.coins) COINS" }
        return "LVL \(p.level) MAX  \(p.coins) COINS"
    }

    func awardLine(_ a: RideAward) -> String {
        "+\(a.xp) XP  +\(a.coins) COINS" + (a.levelsGained > 0 ? "  LEVEL UP! LVL \(a.newLevel)" : "")
    }

    func statLine(_ stat: ProgressionRules.Stat) -> String {
        "\(stat.label)  \(profile.rank(stat.id))/\(rules.maxRank)" + (profile.unspentTokens > 0 && profile.rank(stat.id) < rules.maxRank ? "  +" : "")
    }

    var resetLine: String {
        let cost = profile.resetCost(rules)
        return cost == 0 ? "RESET TOKENS  FREE" : "RESET TOKENS  \(cost) COINS"
    }
}
