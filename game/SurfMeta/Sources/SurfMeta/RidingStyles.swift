// Riding styles as whole cosmetic packages (owner 2026-12-08: Classic/Flow/Power/Progressive/Tube Specialist and
// the rest). The player's Style rank makes a package available and coins buy it; owned packages survive a respec.
// A style changes only how the body expresses a move, never the physics (data/riding_styles.json). Ranks and prices
// are in data/store.json `ridingStyles` until data/riding_styles.json (shared with gameplay) reaches this branch.
import Foundation

/// Where a riding-style package stands for this player.
public enum StyleStatus: Equatable {
    case equipped, owned
    /// Being tried now, with sessions left (counting the current one).
    case trial(sessionsLeft: Int)
    /// Free sessions to try it, not started (a level-track reward).
    case trialAvailable(sessions: Int)
    case buyable(coins: Int), locked(needRank: Int), unknown
}

/// The style being tried. Trial sessions themselves are counted in `prog.styleTrials` (shared with the level track).
public struct StyleTrial: Codable, Equatable {
    public let style: String
    /// Unused since trials moved to `prog.styleTrials`; kept so older saves load.
    public var sessionsLeft: Int
    /// The package to go back to when the trial ends.
    public let previous: String?
}

extension PlayerProfile {
    // MARK: riding styles

    /// Free trial sessions left for a style.
    public func trialSessions(_ id: String) -> Int { prog.styleTrials[id] ?? 0 }

    /// The style being tried, if its sessions have not run out.
    public var tryingStyle: String? {
        guard let t = econ.styleTrial, trialSessions(t.style) > 0 else { return nil }
        return t.style
    }

    /// The riding style used on the next ride: a running trial, else the equipped package, else the default.
    public func activeStyle(_ rules: StoreRules) -> String {
        tryingStyle ?? econ.equippedStyle ?? rules.ridingStyles.default
    }

    public func ownsStyle(_ id: String, _ rules: StoreRules) -> Bool {
        id == rules.ridingStyles.default || econ.ownedStyles.contains(id)
    }

    public func styleStatus(_ id: String, rules: StoreRules) -> StyleStatus {
        if tryingStyle == id { return .trial(sessionsLeft: trialSessions(id)) }
        if activeStyle(rules) == id { return .equipped }
        if ownsStyle(id, rules) { return .owned }
        if trialSessions(id) > 0 { return .trialAvailable(sessions: trialSessions(id)) }
        guard let p = rules.stylePackage(id) else { return .unknown }
        return rank("style") >= p.styleRank ? .buyable(coins: p.coins) : .locked(needRank: p.styleRank)
    }

    /// Buys a riding-style package (Style rank makes it available, coins buy it) and equips it. Any unused trial
    /// sessions of it are dropped: it is owned now.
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
        dropTrial(id)
        try equipStyle(id, rules: rules)
    }

    /// Gives a style for free (a reward). Owned styles are kept through a respec.
    public mutating func grantStyle(_ id: String, rules: StoreRules) {
        guard !ownsStyle(id, rules), rules.stylePackage(id) != nil else { return }
        var e = econ
        e.ownedStyles.append(id)
        economy = e
        dropTrial(id)
    }

    /// Equips an owned package, or starts trying one the player has trial sessions for.
    public mutating func equipStyle(_ id: String, rules: StoreRules) throws {
        var e = econ
        if ownsStyle(id, rules) {
            e.equippedStyle = id == rules.ridingStyles.default ? nil : id
            e.styleTrial = nil
        } else if trialSessions(id) > 0 {
            e.styleTrial = StyleTrial(style: id, sessionsLeft: trialSessions(id), previous: e.equippedStyle)
        } else {
            throw StoreError.notAvailable
        }
        economy = e
    }

    /// Gives trial sessions of a style and starts trying it (level track: "Groundswell for 1 session").
    public mutating func startStyleTrial(_ id: String, sessions: Int, rules: StoreRules) {
        guard sessions > 0, rules.stylePackage(id) != nil, !ownsStyle(id, rules) else { return }
        var p = prog
        p.styleTrials[id, default: 0] += sessions
        progress = p
        try? equipStyle(id, rules: rules)
    }

    /// Call once when a surf session (Free Surf session or Career heat) ends: uses up one session of the style
    /// being tried, and goes back to the equipped package when none are left.
    public mutating func endSession() {
        guard let id = tryingStyle else { return }
        var p = prog
        let left = (p.styleTrials[id] ?? 0) - 1
        p.styleTrials[id] = left > 0 ? left : nil
        progress = p
        if left <= 0 { var e = econ; e.styleTrial = nil; economy = e }
    }

    private mutating func dropTrial(_ id: String) {
        var p = prog
        p.styleTrials[id] = nil
        progress = p
        if econ.styleTrial?.style == id { var e = econ; e.styleTrial = nil; economy = e }
    }
}
