// What each screen says, worked out from the game's data and the saved picks. Kept here, away from drawing, so the
// wording and the badges can be tested.
import Foundation

public struct MainMenuModel: Equatable {
    public let level: String
    public let levelProgress: Double
    public let coins: String
    /// "NEWPORT · SHORTBOARD · MIDDAY" under Free Surf: exactly what you will surf.
    public let freeSurfSubtitle: String
    /// Career's button shows the next thing to do, not the whole tour.
    public let careerHeadline: String
    public let careerDetail: String
    /// Dot on My Surfer: a skill token or a new item.
    public let surferDot: Bool
    /// "NEW" on the Shop: the weekly drop changed since the last visit.
    public let shopNew: Bool
    /// Packs earned in play, waiting on the beach.
    public let packsWaiting: Int
    public let rideClass: String

    public init(port: GameDataPort, prefs: FrontEndPrefs, now: Date) {
        let p = port.player
        level = p.legendLevel > 0 ? "L\(p.legendLevel)" : "\(p.level)"
        levelProgress = p.progress
        coins = Format.grouped(p.coins)
        rideClass = port.rideClass
        let br = port.breakInfo(prefs.breakId).flatMap { $0.surfable ? $0 : nil } ?? port.activeBreak
        let cls = port.boardClasses.first { $0.id == port.rideClass }?.label ?? Format.label(port.rideClass)
        var parts = [br?.name.uppercased() ?? "NEWPORT", cls.uppercased(), prefs.conditions.label]
        if prefs.takeoff != .arcade { parts.append(prefs.takeoff.label) }
        freeSurfSubtitle = parts.joined(separator: " · ")
        switch port.career.next {
        case .challenge(let b, let i, let text):
            careerHeadline = "CONTINUE CAREER"
            careerDetail = "\((port.breakInfo(b)?.name ?? Format.label(b)).uppercased()) \(i + 1)/3: \(text.uppercased())"
        case .contest(let b, let text):
            careerHeadline = "CONTEST READY"
            careerDetail = "\((port.breakInfo(b)?.name ?? Format.label(b)).uppercased()): \(text.uppercased())"
        case .waiting(let text):
            careerHeadline = "CAREER"
            careerDetail = text.uppercased()
        }
        surferDot = p.tokens > 0 || prefs.unseenItems > 0
        shopNew = prefs.seenDrop != WeeklyClock.dropId(now)
        packsWaiting = port.packStack.count
    }
}

/// The shop's clock: the weekly drop changes Monday 00:00 UTC, daily picks at 00:00 UTC.
public enum WeeklyClock {
    static let day = 86_400.0
    /// 1970-01-01 was a Thursday: day 0 plus 3 days lands Mondays on multiples of 7.
    static let mondayOffset = 3 * day

    public static func week(_ now: Date) -> Int { Int(floor((now.timeIntervalSince1970 + mondayOffset) / (7 * day))) }
    public static func dayIndex(_ now: Date) -> Int { Int(floor(now.timeIntervalSince1970 / day)) }
    public static func dropId(_ now: Date) -> String { "w\(week(now))" }
    public static func weekEnds(_ now: Date) -> Date { Date(timeIntervalSince1970: Double(week(now) + 1) * 7 * day - mondayOffset) }
    public static func dayEnds(_ now: Date) -> Date { Date(timeIntervalSince1970: Double(dayIndex(now) + 1) * day) }
}

/// The shop page: sections in order, each with its items, and the chip row.
public struct ShopPage: Equatable {
    public struct Section: Equatable {
        public let section: ShopSection
        public let items: [ShopItem]
        public let subtitle: String
    }
    public let sections: [Section]

    public init(items: [ShopItem], now: Date) {
        sections = ShopSection.allCases.compactMap { s in
            let list = items.filter { $0.section == s }
            guard !list.isEmpty else { return nil }
            let sub: String
            switch s {
            case .weekly: sub = "NEW DROP IN " + Format.timeLeft(until: WeeklyClock.weekEnds(now), now: now)
            case .daily: sub = "REFRESHES IN " + Format.timeLeft(until: WeeklyClock.dayEnds(now), now: now)
            case .coins, .passes: sub = "NOT AVAILABLE IN THE BETA"
            case .packs: sub = "ODDS ON EVERY PACK"
            default: sub = ""
            }
            return Section(section: s, items: list, subtitle: sub)
        }
    }

    public var chips: [ShopSection] { sections.map(\.section) }

    /// Button text for an item: price, owned, or why it cannot be bought.
    public static func priceTag(_ item: ShopItem, coins: Int) -> String {
        if item.owned { return "OWNED" }
        switch item.price {
        case .free: return "FREE"
        case .coins(let c): return Format.grouped(c)
        case .realMoney(let label): return label
        }
    }

    public static func canAfford(_ item: ShopItem, coins: Int) -> Bool {
        if item.owned { return false }
        switch item.price {
        case .free: return true
        case .coins(let c): return coins >= c
        case .realMoney: return false
        }
    }
}

/// The Career button and the World Tour map.
public struct CareerModel: Equatable {
    public struct Region: Equatable {
        public let name: String
        public let stops: [CareerStop]
    }
    public let regions: [Region]
    public let current: CareerStop?
    public let next: CareerNext

    public init(_ c: CareerSnapshot) {
        var order: [String] = []
        var by: [String: [CareerStop]] = [:]
        for s in c.stops {
            if by[s.region] == nil { order.append(s.region) }
            by[s.region, default: []].append(s)
        }
        regions = order.map { Region(name: $0, stops: by[$0]!) }
        current = c.current
        next = c.next
    }

    public static func stateLine(_ s: CareerStop) -> String {
        switch s.state {
        case .cleared: return s.bestPlace.map { "CLEARED · BEST \(ordinal($0))" } ?? "CLEARED"
        case .current: return "\(s.challenges.filter(\.done).count)/\(s.challenges.count) CHALLENGES · CONTEST"
        case .open: return "OPEN"
        case .locked(let why): return why.uppercased()
        case .comingLater: return "COMING IN A LATER BUILD"
        }
    }

    public static func ordinal(_ n: Int) -> String {
        switch n { case 1: return "1ST"; case 2: return "2ND"; case 3: return "3RD"; default: return "\(n)TH" }
    }
}
