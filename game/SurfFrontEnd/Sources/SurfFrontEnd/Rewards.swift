// Rewards in four tiers, by how much they matter (v2 doc, "Rewards and interruptions"). Only a celebration may stop
// play, and only when it is earned; cards wait for the gap between waves; toasts and tickers never block.
import Foundation

public enum RewardTier: Int, Comparable, Codable {
    /// Coins, XP, streak steps: numbers float up and settle in the HUD.
    case ticker = 0
    /// Level up, goal done, skill token: a slim banner for 2 s.
    case toast = 1
    /// New item, challenge complete, break opened: a small card between waves, 4 s, "Equip" or "Later".
    case card = 2
    /// Contest podium, region complete, Epic or Legendary pull: full screen.
    case celebration = 3

    public static func < (a: RewardTier, b: RewardTier) -> Bool { a.rawValue < b.rawValue }

    /// Seconds on screen when nobody touches it. A celebration stays until tapped.
    public var duration: Double? {
        switch self {
        case .ticker: return 1.2
        case .toast: return 2.0
        case .card: return 4.0
        case .celebration: return nil
        }
    }
}

public struct Reward: Equatable, Identifiable {
    public enum Action: Equatable { case none, equip(itemId: String), openPack(String), spendToken }
    public let id: Int
    public let tier: RewardTier
    public let title: String
    public let detail: String
    public let rarity: ItemRarity?
    public let action: Action

    public init(id: Int, tier: RewardTier, title: String, detail: String = "", rarity: ItemRarity? = nil, action: Action = .none) {
        self.id = id; self.tier = tier; self.title = title; self.detail = detail; self.rarity = rarity; self.action = action
    }
}

/// Where play is, which decides what may show.
public enum PlayPhase: Equatable {
    case riding
    /// The 2 s score card between waves in Free Surf, or the lineup before the next wave.
    case betweenWaves
    case menu
}

/// The queue of rewards waiting to be shown. One toast, one card and one celebration can be up at a time; tickers
/// are shown at once and never queue.
public struct RewardFeed: Equatable {
    private(set) public var waiting: [Reward] = []
    private var nextId = 1

    public init() {}

    @discardableResult
    public mutating func post(_ tier: RewardTier, _ title: String, detail: String = "", rarity: ItemRarity? = nil,
                              action: Reward.Action = .none) -> Reward {
        let r = Reward(id: nextId, tier: tier, title: title, detail: detail, rarity: rarity, action: action)
        nextId += 1
        waiting.append(r)
        return r
    }

    /// Which tiers may show in `phase`.
    public static func allowed(_ tier: RewardTier, in phase: PlayPhase) -> Bool {
        switch tier {
        case .ticker, .toast: return true
        case .card, .celebration: return phase != .riding
        }
    }

    /// The next reward of `tier` that may show now, removed from the queue. Celebrations come out first, then
    /// cards, in the order they were posted.
    public mutating func take(_ tier: RewardTier, phase: PlayPhase) -> Reward? {
        guard Self.allowed(tier, in: phase), let i = waiting.firstIndex(where: { $0.tier == tier }) else { return nil }
        return waiting.remove(at: i)
    }

    /// Whether anything that would stop play is waiting.
    public var celebrationWaiting: Bool { waiting.contains { $0.tier == .celebration } }

    public var isEmpty: Bool { waiting.isEmpty }
}
