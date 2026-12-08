// Riding styles as whole cosmetic packages (owner 2026-12-08: Classic/Flow/Power/Progressive/Tube Specialist and
// the rest). The player's Style rank makes a package available and coins buy it; owned packages survive a respec.
// A style changes only how the body expresses a move, never the physics (data/riding_styles.json). Ranks and prices
// are in data/store.json `ridingStyles` until data/riding_styles.json (shared with gameplay) reaches this branch.
import Foundation

/// Where a riding-style package stands for this player.
public enum StyleStatus: Equatable {
    case equipped, owned, trial(sessionsLeft: Int), buyable(coins: Int), locked(needRank: Int), unknown
}

/// A temporary riding style (the level track's "trial for 1 session").
public struct StyleTrial: Codable, Equatable {
    public let style: String
    public var sessionsLeft: Int
    public let previous: String?
}

extension PlayerProfile {
    // MARK: riding styles

    /// The riding style used on the next ride: a running trial, else the equipped package, else the default.
    public func activeStyle(_ rules: StoreRules) -> String {
        econ.styleTrial?.style ?? econ.equippedStyle ?? rules.ridingStyles.default
    }

    public func ownsStyle(_ id: String, _ rules: StoreRules) -> Bool {
        id == rules.ridingStyles.default || econ.ownedStyles.contains(id)
    }

    public func styleStatus(_ id: String, rules: StoreRules) -> StyleStatus {
        if let t = econ.styleTrial, t.style == id { return .trial(sessionsLeft: t.sessionsLeft) }
        if activeStyle(rules) == id { return .equipped }
        if ownsStyle(id, rules) { return .owned }
        guard let p = rules.stylePackage(id) else { return .unknown }
        return rank("style") >= p.styleRank ? .buyable(coins: p.coins) : .locked(needRank: p.styleRank)
    }

    /// Buys a riding-style package (Style rank makes it available, coins buy it) and equips it.
    public mutating func buyStyle(_ id: String, rules: StoreRules, now: Date = Date()) throws {
        guard let p = rules.stylePackage(id) else { throw StoreError.unknown }
        guard !ownsStyle(id, rules) else { throw StoreError.alreadyOwned }
        guard rank("style") >= p.styleRank else { throw StoreError.locked(needRank: p.styleRank) }
        guard coins >= p.coins else { throw StoreError.notEnoughCoins }
        coins -= p.coins
        var e = econ
        e.ownedStyles.append(id)
        e.record(.init(at: now, coins: -p.coins, reason: "style:\(id)"))
        economy = e
        try equipStyle(id, rules: rules)
    }

    /// Gives a style for free (a reward). Owned styles are kept through a respec.
    public mutating func grantStyle(_ id: String, rules: StoreRules) {
        guard !ownsStyle(id, rules), rules.stylePackage(id) != nil else { return }
        var e = econ
        e.ownedStyles.append(id)
        economy = e
    }

    public mutating func equipStyle(_ id: String, rules: StoreRules) throws {
        guard ownsStyle(id, rules) else { throw StoreError.notAvailable }
        var e = econ
        e.equippedStyle = id == rules.ridingStyles.default ? nil : id
        if e.styleTrial != nil { e.styleTrial = nil }
        economy = e
    }

    /// Lends a style for a number of sessions (level track: "Groundswell for 1 session").
    public mutating func startStyleTrial(_ id: String, sessions: Int, rules: StoreRules) {
        guard sessions > 0, rules.stylePackage(id) != nil, !ownsStyle(id, rules) else { return }
        var e = econ
        e.styleTrial = StyleTrial(style: id, sessionsLeft: sessions, previous: e.equippedStyle)
        economy = e
    }

    /// Call when a surf session ends: counts down a trial and puts the previous style back when it runs out.
    public mutating func endSession() {
        var e = econ
        guard var t = e.styleTrial else { return }
        t.sessionsLeft -= 1
        e.styleTrial = t.sessionsLeft > 0 ? t : nil
        economy = e
    }
}
