// The player's progress in the app: the saved profile, the rules for levels and rewards, and what the last ride paid.
// Presentation-side: the rules only ever see the surfer stats this hands to FreeSim at the start of a ride.
import Foundation
import SurfCore
import SurfMeta
import SurfFrontEnd

final class PlayerProgress {
    let rules: ProgressionRules
    /// Pack prices, odds and contents (data/packs.json). Nil if missing: then no packs are offered.
    let packRules: PackRules?
    /// Which breaks unlock when (data/campaign.json). Nil if missing: then no campaign line shows.
    let campaign: CampaignRules?
    /// Set when the last ride scored the first perfect 10 at its break.
    private(set) var lastPerfect = false
    private(set) var profile: PlayerProfile
    private let store: ProfileStore?
    /// What the ride on the results screen paid out.
    private(set) var lastAward: RideAward?

    init(rules: ProgressionRules, packRules: PackRules? = nil, campaign: CampaignRules? = nil, store: ProfileStore?) {
        self.rules = rules
        self.packRules = packRules
        self.campaign = campaign
        self.store = store
        profile = store?.loadOrCreate(rules: rules) ?? PlayerProfile.new(rules: rules)
    }

    /// From the bundled data/progression.json and the standard save. Tests (and `-freshProfile YES`) keep nothing.
    static func bundled(_ bundle: Bundle = .main, defaults: UserDefaults = .standard) -> PlayerProgress? {
        guard let url = bundle.url(forResource: "progression", withExtension: "json"),
              let rules = try? ProgressionRules.load(url) else { return nil }
        // QA journeys may point the save elsewhere (game/App/Capture/QALaunch.swift, DEBUG only).
        let store = QALaunch.store(defaults, bundle: bundle) ?? (defaults.bool(forKey: "freshProfile") ? nil : try? ProfileStore.standard())
        let packs = bundle.url(forResource: "packs", withExtension: "json").flatMap { try? PackRules.load($0) }
        let campaign = bundle.url(forResource: "campaign", withExtension: "json").flatMap { try? CampaignRules.load($0) }
        let p = PlayerProgress(rules: rules, packRules: packs, campaign: campaign, store: store)
        if let c = bundle.url(forResource: "campaign", withExtension: "json"),
           let k = bundle.url(forResource: "contests", withExtension: "json") {
            p.career = try? CareerRules.load(campaign: c, contests: k)
        }
        p.storeRules = bundle.url(forResource: "store", withExtension: "json").flatMap { try? StoreRules.load($0) }
        p.catalog = bundle.url(forResource: "collection", withExtension: "json").flatMap { try? CollectionCatalog.load($0) }
        p.scope = Self.loadScope(bundle, defaults: defaults)
        p.applyScope()
        return p
    }

    // MARK: product scope (owner 2026-12-11: free surf at Lower Trestles; progression paused, everything free)

    /// What the player sees. Paused systems keep their code, data and the saved progress.
    var scope: ProductScope = .fullGame

    /// data/product_scope.json; `-fullGame YES` (internal builds) brings back every paused system for regression.
    static func loadScope(_ bundle: Bundle = .main, defaults: UserDefaults = .standard) -> ProductScope {
        if defaults.bool(forKey: "fullGame") { return .fullGame }
        return ProductScope.load(bundle.url(forResource: "product_scope", withExtension: "json").flatMap { try? Data(contentsOf: $0) })
    }

    /// Beta access: every board, wearable and style, granted with source "beta" (removable with revokeBetaAccess).
    func applyScope() {
        guard scope.allContentFree, let cat = catalog else { return }
        if profile.grantBetaAccess(catalog: cat, styles: storeRules) > 0 { save() }
    }

    /// Rides pay XP, coins, goals, challenges and packs only while those systems are on.
    var paysProgress: Bool { scope.showsProgression }

    // MARK: merged systems (WS03 career, WS04 economy). Nil when their data is missing: the front end falls back.

    /// Career stops, contests and challenges (data/campaign.json + data/contests.json).
    var career: CareerRules?
    /// Shop shelves, prices and riding style packages (data/store.json).
    var storeRules: StoreRules?
    /// Every board design and wearable (data/collection.json).
    var catalog: CollectionCatalog?

    /// The Free Surf session in progress: streak, session score and totals. Nil between sessions.
    private(set) var session: FreeSurfSession?
    /// What the last wave did in the session (for the score card).
    private(set) var lastWave: FreeSurfSession.WaveResult?

    func startSession(at breakId: String, practice: Bool) {
        session = FreeSurfSession.start(at: breakId, profile: profile, campaign: campaign, practice: practice)
        lastWave = nil
    }

    @discardableResult
    func endSession() -> FreeSurfSession.Summary? {
        guard var s = session else { return nil }
        let summary = s.end(profile: &profile, keepRecords: paysProgress)
        profile.endSession()
        session = nil
        save()
        return summary
    }

    // MARK: Career heats (WS03 Heat)

    /// The contest in progress. Nil outside one.
    private(set) var heat: Heat?
    private var heatTime = 0.0
    /// The judged score of the player's last heat wave.
    private(set) var lastHeatWave: JudgedWave?

    func startHeat(at breakId: String) -> Bool {
        guard let k = career, let h = profile.makeHeat(at: breakId, career: k) else { return false }
        heat = h
        heatTime = 0
        session = nil
        lastHeatWave = nil
        return true
    }

    /// Runs the heat clock. Once the player has no waves left the rest of the heat plays out at once.
    func advanceHeat(_ dt: Double) -> [Heat.Event] {
        guard var h = heat, !h.isOver else { return [] }
        heatTime += dt
        let to = h.playerWavesLeft == 0 ? h.seconds : Int(heatTime)
        let events = h.advance(to: to)
        heat = h
        return events
    }

    func endHeat() -> HeatOutcome? {
        guard var h = heat, let k = career else { heat = nil; return nil }
        h.advance(to: h.seconds)
        let out = profile.finishHeat(h, career: k, rules: rules, day: DailyGoals.dayNumber(Date()))
        profile.endSession()
        heat = h
        save()
        return out
    }

    func clearHeat() { heat = nil; lastHeatWave = nil }

    /// Any SurfMeta change to the profile, saved afterwards.
    @discardableResult
    func update<T>(_ change: (inout PlayerProfile) throws -> T) rethrows -> T {
        let r = try change(&profile)
        save()
        return r
    }

    /// Quitting mid-wave: the streak resets (the session carries on if the player comes back).
    func quitMidWave() { session?.quitMidWave() }

    /// The streak label for the HUD (x1 ... x5), or nil outside a session.
    var streakLabel: String? { session.map { $0.label(rules) } }

    /// The judge's move families (data/trick_scoring.json), loaded once: what Career challenges and goals count.
    static let judgeFamilies: [String: String] = {
        guard let url = Bundle.main.url(forResource: "trick_scoring", withExtension: "json"),
              let d = try? JudgeData.load(url) else { return [:] }
        return d.moves.mapValues(\.family)
    }()

    /// The goal family of a landed move: judged moves by their trick-library family (bottom turns, style moves and
    /// exits count for nothing), FreeSim names by their wording.
    static func goalFamily(_ name: String, families: [String: String] = judgeFamilies) -> String? {
        let n = name.lowercased()
        if let f = families[n.replacingOccurrences(of: " ", with: "_")] {
            switch f {
            case "top_turn", "cutback", "carve": return "turn"
            case "air": return "air"
            case "tube": return "barrel"
            case "floater": return "floater"
            default: return nil
            }
        }
        return n.contains("air") ? "air" : (n.contains("tube") || n.contains("barrel")) ? "barrel"
            : n.contains("floater") ? "floater" : "turn"
    }

    static func report(_ r: RideResult, waveMilli: Int, boardClass: String, style: String?) -> RideReport {
        var families: [String: Int] = [:]
        for t in r.tricks { if let f = goalFamily(t.name) { families[f, default: 0] += 1 } }
        return RideReport(outcome: r.outcome, scoreMilli: waveMilli, maneuvers: families,
                          barrels: families["barrel"] ?? 0, boardClass: boardClass, ridingStyle: style)
    }

    /// The rules' default turn per speed tier (data/free.json loadout.turn). The scene sets it from the content.
    var defaultTurns = ["check", "snap", "hack"]
    /// The tier whose turn the player picks on the surfer page: the max-speed one, where Style's unlocks go.
    static let pickTier = 2

    /// The surfer stats and turns for the next ride, from the player's ranks and choices.
    /// The surfer stats rides use. Attributes paused: everyone rides the rank-0 stats (a new player's), whatever ranks
    /// the save holds (the ranks themselves are kept).
    var surferStats: (skill: Int, speed: Int, style: Int) {
        scope.systems.attributes ? profile.surferStats(rules) : PlayerProfile.new(rules: rules, seed: 0).surferStats(rules)
    }

    var rideOptions: FreeOptions {
        let s = surferStats
        return FreeOptions(surfer: SurferStats(skill: s.skill, speed: s.speed, style: s.style),
                           turnLoadout: profile.turns(defaults: defaultTurns),
                           assistedTurns: PlaytestSwitches.assistedTurns, stall: PlaytestSwitches.thumbBrake, ridingZone: PlaytestSwitches.ridingZone, assistedBarrel: PlaytestSwitches.assistedBarrel,
                           freeMovement: PlaytestSwitches.freeMovement, contextManeuvers: PlaytestSwitches.contextManeuvers, sustainedTurn: PlaytestSwitches.sustainedTurn, airRotate: PlaytestSwitches.airRotate, barrelDrag: PlaytestSwitches.barrelDrag)
    }

    /// Whether the surfer page offers a choice of big turn (something is unlocked).
    var canPickTurn: Bool { profile.choices(tier: Self.pickTier, defaults: defaultTurns, rules: rules).count > 1 }

    var turnLine: String {
        let t = profile.turns(defaults: defaultTurns)
        return "BIG TURN  " + (Self.pickTier < t.count ? t[Self.pickTier].uppercased() : "")
    }

    func nextTurn() { profile.nextTurn(tier: Self.pickTier, defaults: defaultTurns, rules: rules); save() }

    /// The 0-10 wave score for a ride's raw points (data/progression.json ride.waveScale). Show this, not raw points.
    func waveMilli(_ rawMilli: Int) -> Int { rules.ride.waveMilli(rawMilli) }

    /// Pays out a finished ride once. `result.scoreMilli` is the gameplay rules' raw points.
    func finish(_ result: RideResult, at breakId: String = "") {
        // Convert the rules' raw points to the 0-10 wave score once; everything below pays and judges from it.
        let wave = result.judgedMilli ?? waveMilli(result.scoreMilli)
        if var h = heat, let k = career {
            // A contest wave: judged into the heat; the heat pays when it ends.
            lastHeatWave = h.recordPlayerWave(rawMilli: wave, rules: k.contests)
            heat = h
            lastWave = nil
            lastAward = nil
            lastPerfect = campaign.map { profile.recordScore(wave, at: breakId, campaign: $0) } ?? false
            save()
            return
        }
        if var s = session {
            let style = storeRules.map { profile.activeStyle($0) }
            let w = s.finish(Self.report(result, waveMilli: wave, boardClass: profile.rideClass, style: style),
                                profile: &profile, rules: rules, career: career, packs: packRules, pays: paysProgress)
            session = s
            lastWave = w
            lastAward = nil
            lastPerfect = paysProgress ? campaign.map { profile.recordScore(wave, at: breakId, campaign: $0) } ?? false : false
            save()
            return
        }
        lastWave = nil
        guard paysProgress else { lastAward = nil; lastPerfect = false; return }
        lastAward = profile.award(outcome: result.outcome, scoreMilli: wave, rules: rules)
        lastPerfect = campaign.map { profile.recordScore(wave, at: breakId, campaign: $0) } ?? false
        save()
    }

    func clearAward() { lastAward = nil }

    func spendToken(on stat: String) { if profile.spendToken(on: stat, rules: rules) { save() } }
    func resetTokens() {
        guard profile.resetTokens(rules: rules) else { return }
        profile.dropLockedTurns(defaults: defaultTurns, rules: rules)
        save()
    }
    func nextRideClass() { profile.nextRideClass(rules); save() }

    /// Rides `cls` next, if the rules know it.
    func setRideClass(_ cls: String) {
        guard rules.boardClasses.contains(cls), profile.rideClass != cls else { return }
        profile.rideClass = cls
        save()
    }

    /// XP from outside a ride (first-session lesson grants): level-ups pay as usual. Saved at once.
    @discardableResult
    func grantXP(_ amount: Int) -> Payout {
        guard scope.systems.xp else { return Payout(newLevel: profile.level) }
        let p = profile.addXP(amount, rules: rules)
        save()
        return p
    }

    private func save() { try? store?.save(profile) }

    // MARK: packs

    /// What the last pack held, as lines for the packs page.
    private(set) var lastPack: [String] = []

    /// Buys and opens a pack. Returns false (and says why in `lastPack`) if it cannot.
    @discardableResult
    func openPack(_ id: String) -> Bool {
        guard let rules = packRules else { return false }
        do {
            let drops = try profile.openPack(id, rules: rules)
            lastPack = drops.map(Self.line)
            save()
            return true
        } catch PackError.notEnoughCoins {
            lastPack = ["NOT ENOUGH COINS"]
        } catch {
            lastPack = []
        }
        return false
    }

    func clearPack() { lastPack = [] }

    /// Buys and opens a pack for the front end's reveal. Nil if it cannot (not enough coins, unknown pack).
    func openPackDrops(_ id: String) -> [PackDrop]? {
        guard let rules = packRules, let drops = try? profile.openPack(id, rules: rules) else { return nil }
        save()
        return drops
    }

    /// Spends earned coins (the front end's provisional shop until the economy store lands). False if short.
    @discardableResult
    func spend(coins: Int) -> Bool {
        guard coins >= 0, profile.coins >= coins else { return false }
        profile.coins -= coins
        save()
        return true
    }

    /// Adds a bought wearable to the inventory.
    func addCosmetic(_ id: String, rarity: Rarity, source: String) {
        guard !profile.ownsCosmetic(id) else { return }
        profile.add(cosmetic: id, rarity: rarity, source: source)
        save()
    }

    static func line(_ d: PackDrop) -> String {
        switch d {
        case .item(let i):
            if let b = i.board { return "\(i.rarity.rawValue.uppercased()) \(b.cls.uppercased()) \(b.graphic.uppercased().replacingOccurrences(of: "_", with: " "))" }
            return "\(i.rarity.rawValue.uppercased()) \(i.cosmeticId?.uppercased() ?? "")"
        case .duplicate(let r, let c): return "\(r.rawValue.uppercased()) DUPLICATE  +\(c) COINS"
        case .coins(let r, let c): return "\(r.rawValue.uppercased())  +\(c) COINS"
        }
    }

    // MARK: quiver

    /// The owned designs of the class ridden next, equipped first.
    var quiverBoards: [OwnedItem] {
        let cls = profile.rideClass, on = profile.quiver[cls]
        return profile.boards(of: cls).sorted { a, b in (a.id == on ? 0 : 1, a.acquiredAt) < (b.id == on ? 0 : 1, b.acquiredAt) }
    }

    func quiverLine(_ i: OwnedItem) -> String {
        guard let b = i.board else { return "" }
        let mark = profile.quiver[b.cls] == i.id ? "* " : "  "
        return mark + "\(b.graphic.uppercased().replacingOccurrences(of: "_", with: " ")) \(b.tail.uppercased().replacingOccurrences(of: "_", with: " ")) \(i.rarity.rawValue.prefix(1).uppercased())"
    }

    func equip(_ id: String) { if profile.equip(id) { save() } }

    // MARK: lines for the menus

    var levelLine: String {
        let p = profile
        if let need = p.xpToNextLevel(rules) { return "LVL \(p.level)  \(p.xp)/\(need) XP  \(p.coins) COINS" }
        return "LVL \(p.level) MAX  \(p.coins) COINS"
    }

    func awardLine(_ a: RideAward) -> String {
        "+\(a.xp) XP  +\(a.coins) COINS" + (a.levelsGained > 0 ? "  LEVEL UP! LVL \(a.newLevel)" : "")
            + (lastPerfect ? "  PERFECT 10!" : "")
    }

    /// The next break to unlock and what it still needs, for the title screen.
    var campaignLine: String {
        guard let c = campaign else { return "" }
        guard let g = profile.nextGoal(c) else { return "EVERY BREAK UNLOCKED" }
        var needs: [String] = []
        if g.needsLevel { needs.append("LVL \(g.next.level)") }
        if let at = g.needsPerfectAt { needs.append("A 10 AT \(at.uppercased())") }
        let name = g.next.eventName.uppercased()
        return needs.isEmpty ? "\(name) UNLOCKED" : "NEXT: \(name)  " + needs.joined(separator: " + ")
    }

    func statLine(_ stat: ProgressionRules.Stat) -> String {
        "\(stat.label)  \(profile.rank(stat.id))/\(rules.maxRank)" + (profile.unspentTokens > 0 && profile.rank(stat.id) < rules.maxRank ? "  +" : "")
    }

    var resetLine: String {
        let cost = profile.resetCost(rules)
        return cost == 0 ? "RESET TOKENS  FREE" : "RESET TOKENS  \(cost) COINS"
    }
}
