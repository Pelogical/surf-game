// Real money and ads: DORMANT. The beta is earned-only (owner 2026-12-07: real-money coins come at launch), and
// nothing here talks to the App Store or an ad network. This is the shape the launch build plugs into:
// - data/monetization.json lists the planned products and ad placements, all switched off.
// - `PurchaseService` and `AdService` are the seams. The only implementations are local mocks; a StoreKit 2
//   service belongs in the app target (SurfMeta stays Foundation-only so it tests on Linux).
// - `Monetization.gate` is the one switch every caller checks. With the shipped config it always says no.
import Foundation

public struct MonetizationConfig: Decodable, Equatable {
    public struct CoinProduct: Decodable, Equatable {
        /// Planned App Store product id. Not registered in App Store Connect.
        public let productId: String
        public let coins: Int
        public let bonusCoins: Int
        /// Display price tier for previews only. The real price always comes from the App Store at launch.
        public let tierNote: String
    }
    public struct Unlock: Decodable, Equatable {
        public let productId: String
        public let label: String
        /// "remove_ads" and the like. Never anything that changes how a board rides.
        public let grants: String
    }
    public struct AdPlacement: Decodable, Equatable {
        public let id: String
        /// Only "rewarded" (the player chooses to watch). No interstitials or banners.
        public let format: String
        public let rewardCoins: Int
        public let dailyCap: Int
    }

    /// Master switches. Both false in every build until the owner approves launch monetization.
    public let purchasesEnabled: Bool
    public let adsEnabled: Bool
    /// True in the beta: coins come from playing only.
    public let earnedOnly: Bool
    public let coinProducts: [CoinProduct]
    public let unlocks: [Unlock]
    public let adPlacements: [AdPlacement]
    /// ISO region codes where packs may not be sold for purchased coins (paid random items). Packs stay
    /// available there for earned coins only.
    public let paidRandomItemsBlockedRegions: [String]

    public static func load(_ url: URL) throws -> MonetizationConfig {
        try JSONDecoder().decode(MonetizationConfig.self, from: Data(contentsOf: url))
    }

    /// The safe default when the file is missing: everything off.
    public static let off = MonetizationConfig(purchasesEnabled: false, adsEnabled: false, earnedOnly: true, coinProducts: [],
                                               unlocks: [], adPlacements: [], paidRandomItemsBlockedRegions: [])
}

/// A product as the store reports it.
public struct StoreProduct: Equatable {
    public let id: String
    public let displayName: String
    public let displayPrice: String
    public init(id: String, displayName: String, displayPrice: String) {
        self.id = id; self.displayName = displayName; self.displayPrice = displayPrice
    }
}

public enum PurchaseOutcome: Equatable {
    /// Paid; `transactionId` must be finished only after the grant is saved.
    case success(transactionId: String)
    case cancelled
    case pending
    case failed(String)
}

public enum MonetizationError: Error, Equatable { case disabled, unknownProduct, dailyCapReached }

/// Real-money purchases. A StoreKit 2 implementation goes in the app at launch.
public protocol PurchaseService {
    func products(ids: [String]) async throws -> [StoreProduct]
    func purchase(_ productId: String) async throws -> PurchaseOutcome
    /// Product ids of non-consumables the player owns (for restore).
    func entitlements() async throws -> [String]
}

/// Rewarded ads. An ad-network implementation goes in the app at launch, if the owner chooses ads at all.
public protocol AdService {
    func isReady(_ placement: String) async -> Bool
    /// True when the player watched to the end and earned the reward.
    func show(_ placement: String) async -> Bool
}

/// Local stand-in: returns the configured products with placeholder prices, and every purchase is refused
/// (or, for tests, approved without money changing hands).
public final class MockPurchaseService: PurchaseService {
    public let config: MonetizationConfig
    public var approve: Bool
    public private(set) var log: [String] = []
    private var counter = 0

    public init(config: MonetizationConfig, approve: Bool = false) { self.config = config; self.approve = approve }

    public func products(ids: [String]) async throws -> [StoreProduct] {
        config.coinProducts.filter { ids.contains($0.productId) }.map { StoreProduct(id: $0.productId, displayName: "\($0.coins) COINS", displayPrice: "MOCK") }
            + config.unlocks.filter { ids.contains($0.productId) }.map { StoreProduct(id: $0.productId, displayName: $0.label, displayPrice: "MOCK") }
    }

    public func purchase(_ productId: String) async throws -> PurchaseOutcome {
        log.append(productId)
        guard approve else { return .failed("mock store: purchases are off") }
        counter += 1
        return .success(transactionId: "mock-\(counter)")
    }

    public func entitlements() async throws -> [String] { [] }
}

public final class MockAdService: AdService {
    public var fill: Bool
    public init(fill: Bool = false) { self.fill = fill }
    public func isReady(_ placement: String) async -> Bool { fill }
    public func show(_ placement: String) async -> Bool { fill }
}

/// The single gate for anything involving money or ads.
public enum Monetization {
    public static func canSell(_ config: MonetizationConfig) -> Bool { config.purchasesEnabled && !config.earnedOnly }
    public static func canShowAds(_ config: MonetizationConfig) -> Bool { config.adsEnabled }

    /// Whether a pack may be bought with purchased coins in `region`. Earned coins can always buy packs.
    public static func paidPacksAllowed(_ config: MonetizationConfig, region: String?) -> Bool {
        guard let r = region?.uppercased() else { return true }
        return !config.paidRandomItemsBlockedRegions.contains(r)
    }

    /// Buys a coin product through `service` and credits the coins, only when selling is switched on.
    /// The caller saves the profile and then finishes the transaction.
    public static func buyCoins(_ productId: String, config: MonetizationConfig, service: PurchaseService,
                                profile: inout PlayerProfile, now: Date = Date()) async throws -> PurchaseOutcome {
        guard canSell(config) else { throw MonetizationError.disabled }
        guard let p = config.coinProducts.first(where: { $0.productId == productId }) else { throw MonetizationError.unknownProduct }
        let outcome = try await service.purchase(productId)
        if case .success(let tx) = outcome {
            let total = p.coins + p.bonusCoins
            profile.coins += total
            var e = profile.econ
            e.coinsPurchased += total
            e.record(.init(at: now, coins: total, reason: "iap:\(productId):\(tx)"))
            profile.economy = e
        }
        return outcome
    }
}

extension PlayerProfile {
    /// Rewarded-ad coins watched today (UTC day), for the daily cap. Dormant with ads off.
    public func adRewardsToday(_ placement: String, day: Int) -> Int {
        econ.ledger.filter { $0.reason == "ad:\(placement):\(day)" }.count
    }

    /// Credits a rewarded ad, within the placement's daily cap. Throws while ads are off.
    public mutating func creditRewardedAd(_ placement: String, config: MonetizationConfig, day: Int, now: Date = Date()) throws -> Int {
        guard Monetization.canShowAds(config) else { throw MonetizationError.disabled }
        guard let p = config.adPlacements.first(where: { $0.id == placement && $0.format == "rewarded" }) else { throw MonetizationError.unknownProduct }
        guard adRewardsToday(placement, day: day) < p.dailyCap else { throw MonetizationError.dailyCapReached }
        coins += p.rewardCoins
        var e = econ
        e.record(.init(at: now, coins: p.rewardCoins, reason: "ad:\(placement):\(day)"))
        economy = e
        return p.rewardCoins
    }
}
