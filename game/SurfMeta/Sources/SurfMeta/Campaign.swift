// The campaign (owner 2026-12-07): a break unlocks when the player has reached its level and has scored a perfect 10
// on one ride at the break before it. Numbers in data/campaign.json.
import Foundation

public struct CampaignRules: Decodable, Equatable {
    public struct Break: Decodable, Equatable {
        public let id: String
        public let name: String
        public let group: String
        public let level: Int
        /// False until the break has wave data.
        public let playable: Bool
    }

    public let perfectScoreMilli: Int
    public let breaks: [Break]

    public static func load(_ url: URL) throws -> CampaignRules {
        try JSONDecoder().decode(CampaignRules.self, from: Data(contentsOf: url))
    }
}

extension PlayerProfile {
    /// Breaks where the player has scored a perfect 10.
    public var perfectBreaks: [String] {
        get { perfects ?? [] }
        set { perfects = newValue }
    }

    /// Notes a ride's score at `breakId`. True if it was the first perfect 10 there.
    @discardableResult
    public mutating func recordScore(_ scoreMilli: Int, at breakId: String, campaign: CampaignRules) -> Bool {
        guard scoreMilli >= campaign.perfectScoreMilli, campaign.breaks.contains(where: { $0.id == breakId }),
              !perfectBreaks.contains(breakId) else { return false }
        perfectBreaks.append(breakId)
        return true
    }

    public func isUnlocked(_ breakId: String, campaign: CampaignRules) -> Bool {
        guard let i = campaign.breaks.firstIndex(where: { $0.id == breakId }) else { return false }
        if i == 0 { return true }
        return level >= campaign.breaks[i].level && perfectBreaks.contains(campaign.breaks[i - 1].id)
    }

    /// The first break still locked, and what it still needs.
    public func nextGoal(_ campaign: CampaignRules) -> (next: CampaignRules.Break, needsLevel: Bool, needsPerfectAt: String?)? {
        guard let i = campaign.breaks.indices.dropFirst().first(where: { !isUnlocked(campaign.breaks[$0].id, campaign: campaign) }) else { return nil }
        let b = campaign.breaks[i], before = campaign.breaks[i - 1]
        return (b, level < b.level, perfectBreaks.contains(before.id) ? nil : before.name)
    }
}
