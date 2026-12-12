// Career (owner 2026-12-08): breaks open by difficulty tier plus the break's level, a stop is cleared by finishing 1st
// or 2nd in its contest, and a perfect 10 is an optional prestige challenge that never gates anything. The map shows
// 5 regions. Data: data/campaign.json (tiers, breaks) and data/contests.json (heats, rivals, prizes, challenges).
// Only Newport is playable; other breaks are data so the path shows, and a new break is a data entry plus waves.
import Foundation

public struct CampaignRules: Decodable, Equatable {
    public struct Tier: Decodable, Equatable {
        public let tier: Int
        public let name: String
        /// The tier whose contest clears open this one (0 = open from the start).
        public let opensAfterTier: Int
        public let clearsNeeded: Int
    }
    public struct Region: Decodable, Equatable {
        public let id: String
        public let name: String
    }
    public struct Break: Decodable, Equatable {
        public let id: String
        public let name: String
        public let tier: Int
        public let region: String
        public let level: Int
        /// False until the break has wave data.
        public let playable: Bool
        /// Board classes allowed in its contest (nil = any). Big-wave contests need the gun.
        public let contestBoards: [String]?
        /// The title its Perfect 10 gives.
        public let perfectTitle: String
        /// The break this stop is surfed at (nil = the stop is the break itself). A launch with one break runs several
        /// contest stops at it (data/campaign.json, Newport Tour).
        public let venue: String?
        /// The contest's own name, shown on the Career map ("Jetty Jam"); nil = the break's name.
        public let event: String?
        /// Fixed conditions for the contest (time of day, wind) using the front end's raw values; nil = the player's.
        public let conditions: Conditions?
        /// The first-clear prize, instead of the `contest-<id>` cosmetic.
        public let prize: TrackReward?
        /// A title for winning (1st place) this stop's contest.
        public let winTitle: String?
        /// The stop's own contest set-up over its tier's format.
        public let contest: StopContest?
        /// The wave_design.json condition the stop's waves are composed in (Career rides; nil = the director's pick).
        public let waveCondition: String?
        /// Face height band for the stop's waves, mm [low, high] (clamped by the game to the break's range).
        public let waveMm: [Int]?

        public struct Conditions: Decodable, Equatable {
            public let time: String?
            public let wind: String?
        }

        /// The break the stop is surfed at.
        public var venueId: String { venue ?? id }
        /// The name to show for the stop's contest.
        public var eventName: String { event ?? name }
        /// True for a real break (not an extra contest stop held at another break).
        public var isVenue: Bool { venue == nil || venue == id }
    }
    public struct Perfect10: Decodable, Equatable {
        public let rewards: [TrackReward]
        public let allBreaksReward: TrackReward
    }

    public let perfectScoreMilli: Int
    /// Finish at this place or better to clear a stop.
    public let clearPlace: Int
    public let tiers: [Tier]
    public let regions: [Region]
    public let breaks: [Break]
    public let perfect10: Perfect10

    public static func load(_ url: URL) throws -> CampaignRules {
        try JSONDecoder().decode(CampaignRules.self, from: Data(contentsOf: url))
    }

    public func breakInfo(_ id: String) -> Break? { breaks.first { $0.id == id } }
    /// Real breaks (what Free Surf lists), in Career order.
    public var venues: [Break] { breaks.filter(\.isVenue) }
    /// The break a stop is surfed at (the id itself for a break or an unknown id).
    public func venue(of stopId: String) -> String { breakInfo(stopId)?.venueId ?? stopId }
    /// Every stop held at `venueId`, in Career order.
    public func stops(at venueId: String) -> [Break] { breaks.filter { $0.venueId == venueId } }
    public func breaks(inTier t: Int) -> [Break] { breaks.filter { $0.tier == t } }
    public func breaks(inRegion r: String) -> [Break] { breaks.filter { $0.region == r } }
}

/// Everything Career needs, loaded together.
public struct CareerRules: Equatable {
    public let campaign: CampaignRules
    public let contests: ContestRules

    public init(campaign: CampaignRules, contests: ContestRules) { self.campaign = campaign; self.contests = contests }

    /// From data/campaign.json and data/contests.json in `dir` (or the app bundle's resources).
    public static func load(campaign: URL, contests: URL) throws -> CareerRules {
        CareerRules(campaign: try CampaignRules.load(campaign), contests: try ContestRules.load(contests))
    }
}

/// What Career shows next on the main menu's Continue Career.
public enum CareerStep: Equatable {
    /// An open stop: do its next challenge, or surf its contest.
    case stop(CampaignRules.Break, nextChallenge: Challenge?, contestCleared: Bool)
    /// Nothing open to do: the next stop and what it still needs.
    case locked(CampaignRules.Break, needsLevel: Int?, needsClears: Int?, inTier: Int?)
    case tourComplete
}

/// The result of a finished heat, applied to the profile.
public struct HeatOutcome: Equatable {
    public let breakId: String
    public let place: Int
    public let totalMilli: Int
    public let cleared: Bool
    public let firstClear: Bool
    public let payout: Payout
}

extension PlayerProfile {
    // MARK: perfect 10s (prestige)

    /// Breaks where the player has scored a perfect 10.
    public var perfectBreaks: [String] {
        get { perfects ?? [] }
        set { perfects = newValue }
    }

    /// Notes a ride's score at `breakId`. True if it was the first perfect 10 there. Pay its prestige rewards with
    /// `payPerfect10`.
    @discardableResult
    public mutating func recordScore(_ scoreMilli: Int, at breakId: String, campaign: CampaignRules) -> Bool {
        guard scoreMilli >= campaign.perfectScoreMilli, campaign.breaks.contains(where: { $0.id == breakId }),
              !perfectBreaks.contains(breakId) else { return false }
        perfectBreaks.append(breakId)
        return true
    }

    /// Pays the Perfect 10 rewards for `breakId` once: its board graphic (awaiting art), its title and a board pack;
    /// all breaks together add the Perfect Tour title. Never gates anything.
    @discardableResult
    public mutating func payPerfect10(at breakId: String, career: CareerRules, rules: ProgressionRules) -> Payout {
        var out = Payout(newLevel: level)
        guard perfectBreaks.contains(breakId), !prog.career.perfectRewarded.contains(breakId),
              let b = career.campaign.breakInfo(breakId) else { return out }
        var p = prog; p.career.perfectRewarded.append(breakId); progress = p
        out.grants.append(.perfect10(breakId))
        for r in career.campaign.perfect10.rewards {
            if r.kind == "title" {
                out.grants += give(TrackReward(kind: "title", rarity: nil, choose: nil, pack: nil, count: nil, style: nil,
                                               sessions: nil, design: nil, id: b.perfectTitle, label: b.perfectTitle),
                                   rules: rules, coins: &out.coins, source: "perfect10")
            } else if r.kind != "boardGraphic" {
                out.grants += give(r, rules: rules, coins: &out.coins, source: "perfect10")
            }
        }
        if career.campaign.breaks.allSatisfy({ prog.career.perfectRewarded.contains($0.id) }) {
            out.grants += give(career.campaign.perfect10.allBreaksReward, rules: rules, coins: &out.coins, source: "perfect10")
        }
        return out
    }

    // MARK: tiers and stops

    public func isCleared(_ breakId: String) -> Bool { prog.career.cleared.contains(breakId) }
    public func isWon(_ breakId: String) -> Bool { prog.career.wins.contains(breakId) }

    public func clears(inTier t: Int, campaign: CampaignRules) -> Int {
        campaign.breaks(inTier: t).filter { isCleared($0.id) }.count
    }

    public func isTierComplete(_ t: Int, campaign: CampaignRules) -> Bool {
        // Over the stops that exist in this build: an unbuilt break never holds back what the built ones earn.
        let all = campaign.breaks(inTier: t).filter(\.playable)
        return !all.isEmpty && all.allSatisfy { isCleared($0.id) }
    }

    public func isTierOpen(_ t: Int, campaign: CampaignRules) -> Bool {
        guard let tier = campaign.tiers.first(where: { $0.tier == t }) else { return false }
        if tier.opensAfterTier == 0 { return true }
        return isTierOpen(tier.opensAfterTier, campaign: campaign)
            && clears(inTier: tier.opensAfterTier, campaign: campaign) >= tier.clearsNeeded
    }

    /// The highest tier with a cleared contest (1 if none).
    public func highestClearedTier(_ campaign: CampaignRules) -> Int {
        campaign.breaks.filter { isCleared($0.id) }.map(\.tier).max() ?? 1
    }

    /// A Career stop is open when its tier is open and the player has its level.
    public func isUnlocked(_ breakId: String, campaign: CampaignRules) -> Bool {
        guard let b = campaign.breakInfo(breakId) else { return false }
        return isTierOpen(b.tier, campaign: campaign) && level >= b.level
    }

    /// The tier a Free Surf session at `breakId` pays at: its own tier if Career has opened it, otherwise the highest
    /// cleared tier (so a pass-only break can't be farmed for a higher tier's pay).
    public func payTier(at breakId: String, campaign: CampaignRules) -> Int {
        guard let b = campaign.breakInfo(breakId) else { return 1 }
        // A break that hosts several Career stops pays at the highest of them the player has opened.
        if b.isVenue, let t = campaign.stops(at: b.id).filter({ $0.id != b.id && isUnlocked($0.id, campaign: campaign) }).map(\.tier).max(),
           t > b.tier { return t }
        return isUnlocked(breakId, campaign: campaign) ? b.tier : min(b.tier, highestClearedTier(campaign))
    }

    /// The first break still locked, and what it still needs. `needsPerfectAt` is always nil now (owner 2026-12-08:
    /// a perfect 10 no longer gates); kept so existing callers compile. Use `careerStep` for the full picture.
    public func nextGoal(_ campaign: CampaignRules) -> (next: CampaignRules.Break, needsLevel: Bool, needsPerfectAt: String?)? {
        // A stop the player can actually surf comes first (Newport Tour); an unbuilt break only once none is left.
        let locked = campaign.breaks.filter { !isUnlocked($0.id, campaign: campaign) }
        guard let b = locked.first(where: \.playable) ?? locked.first else { return nil }
        return (b, level < b.level, nil)
    }

    /// What Continue Career does: the first open stop with something left (challenges first, then the contest),
    /// otherwise the next locked stop and what it needs.
    public func careerStep(_ career: CareerRules) -> CareerStep {
        let c = career.campaign
        for b in c.breaks where b.playable && isUnlocked(b.id, campaign: c) {
            let next = (career.contests.challenges.breaks[b.id] ?? []).first { !isChallengeDone($0.id) }
            if next != nil || !isCleared(b.id) { return .stop(b, nextChallenge: next, contestCleared: isCleared(b.id)) }
        }
        let left = c.breaks.filter { !isUnlocked($0.id, campaign: c) || !isCleared($0.id) }
        guard let b = left.first(where: \.playable) ?? left.first else { return .tourComplete }
        if isUnlocked(b.id, campaign: c) {
            // Open but not built yet.
            return .locked(b, needsLevel: nil, needsClears: nil, inTier: nil)
        }
        let tier = c.tiers.first { $0.tier == b.tier }
        var clearsShort: Int? = nil, inTier: Int? = nil
        if let t = tier, t.opensAfterTier > 0, !isTierOpen(b.tier, campaign: c) {
            clearsShort = max(0, t.clearsNeeded - clears(inTier: t.opensAfterTier, campaign: c)); inTier = t.opensAfterTier
        }
        return .locked(b, needsLevel: level < b.level ? b.level : nil, needsClears: clearsShort, inTier: inTier)
    }

    /// Board classes allowed in `breakId`'s contest that the player owns.
    public func contestClasses(at breakId: String, campaign: CampaignRules, rules: ProgressionRules) -> [String] {
        let allowed = campaign.breakInfo(breakId)?.contestBoards ?? rules.boardClasses
        return ridableClasses(rules).filter { allowed.contains($0) }
    }

    // MARK: contests

    /// A seeded heat for `breakId`. The seed comes from the save's pack seed and the heat count, so a retry is a new heat.
    public func makeHeat(at breakId: String, career: CareerRules, playerName: String = "YOU") -> Heat? {
        guard let b = career.campaign.breakInfo(breakId) else { return nil }
        let base = packs?.seed ?? 0x5EED
        let seed = base ^ (UInt64(truncatingIfNeeded: prog.career.heatsSurfed + 1) &* 0x9E37_79B9_7F4A_7C15)
            ^ UInt64(truncatingIfNeeded: breakId.hashValueStable)
        return Heat(breakId: b.id, tier: b.tier, seed: seed, rules: career.contests, playerName: playerName, stop: b.contest)
    }

    /// Applies a finished heat: clears the stop on 1st or 2nd (1st pays more and gives a trophy), pays the first-clear
    /// prize, opens what it opens and gives the midlength when tier 1 is complete. Repeat clears pay a quarter.
    @discardableResult
    public mutating func finishHeat(_ heat: Heat, career: CareerRules, rules: ProgressionRules, day: Int) -> HeatOutcome {
        let c = career.campaign, R = career.contests.rewards
        let place = heat.playerPlace
        let total = heat.competitors[0].total(counting: heat.counting)
        let cleared = place <= c.clearPlace
        let wasCleared = isCleared(heat.breakId)
        let openBefore = Set(c.breaks.filter { isUnlocked($0.id, campaign: c) }.map(\.id))
        var p = prog
        p.career.heatsSurfed += 1
        p.career.bestHeatMilli[heat.breakId] = max(p.career.bestHeatMilli[heat.breakId] ?? 0, total)
        if cleared, !p.career.cleared.contains(heat.breakId) { p.career.cleared.append(heat.breakId) }
        if place == 1, !p.career.wins.contains(heat.breakId) { p.career.wins.append(heat.breakId) }
        progress = p

        var out = Payout(newLevel: level)
        if cleared {
            let i = min(max(heat.tier, 1), R.clearXp.count) - 1
            var xp = R.clearXp[i], coinsWon = R.clearCoins[min(i, R.clearCoins.count - 1)]
            if place == 1 { xp = xp * R.firstPlacePermille / 1000; coinsWon = coinsWon * R.firstPlacePermille / 1000 }
            if wasCleared { xp = xp * R.repeatClearPermille / 1000; coinsWon = coinsWon * R.repeatClearPermille / 1000 }
            out.grants.append(.contestClear(breakId: heat.breakId, place: place))
            coins += coinsWon
            out.coins += coinsWon
            out.grants.append(.coins(coinsWon, reason: "contest"))
            out = out.merged(addXP(xp, rules: rules))
            let stop = c.breakInfo(heat.breakId)
            if !wasCleared {
                if let r = stop?.prize {
                    out.grants.append(.contestPrize(heat.breakId))
                    out.grants += give(r, rules: rules, coins: &out.coins, source: "contest")
                } else {
                    let prize = "contest-" + heat.breakId
                    if !ownsCosmetic(prize) { add(cosmetic: prize, rarity: .epic, source: "contest") }
                    out.grants.append(.contestPrize(prize))
                }
            }
            if place == 1, let t = stop?.winTitle, !prog.titles.contains(t) {
                var q = prog; q.titles.append(t); progress = q
                out.grants.append(.title(t))
            }
        }
        out.grants += grantEarnedBoards(rules: rules, campaign: c)
        out = out.merged(countGoals(RideReport(outcome: "heat", scoreMilli: 0), mode: .contest, streakStep: 0,
                                    breakTier: heat.tier, day: day, rules: rules, heats: 1))
        out.grants += announceOpenings(c, before: openBefore)
        return HeatOutcome(breakId: heat.breakId, place: place, totalMilli: total, cleared: cleared,
                           firstClear: cleared && !wasCleared, payout: out)
    }

    /// Notes stops that opened since `before` (level-ups open them too; call after any payout). Each shows once.
    public mutating func announceOpenings(_ campaign: CampaignRules, before: Set<String>? = nil) -> [Grant] {
        var p = prog
        var out: [Grant] = []
        for b in campaign.breaks where isUnlocked(b.id, campaign: campaign) && !p.career.opened.contains(b.id) {
            p.career.opened.append(b.id)
            if before?.contains(b.id) != true, b.level > 1 || b.tier > 1 { out.append(.breakOpened(b.id)) }
        }
        progress = p
        return out
    }
}

extension String {
    /// FNV-1a 32 of the UTF-8 bytes: stable across launches (Swift's hashValue is not).
    var hashValueStable: UInt32 {
        var h: UInt32 = 0x811C_9DC5
        for b in utf8 { h = (h ^ UInt32(b)) &* 0x0100_0193 }
        return h
    }
}
