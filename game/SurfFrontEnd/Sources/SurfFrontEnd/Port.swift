// What the front end reads from the rest of the game, and the few things it asks the game to do.
//
// The menus never read progression tables, economy numbers or gameplay rules directly. The app implements
// `GameDataPort` over SurfMeta and the bundled data (game/App/FrontEnd/MetaAdapter.swift); tests use `SamplePort`.
// When the progression, economy or career work adds a system, only the adapter changes.
import Foundation

public enum ItemRarity: String, Codable, CaseIterable, Comparable {
    case common, uncommon, rare, epic, legendary
    public var label: String { rawValue.uppercased() }
    public static func < (a: ItemRarity, b: ItemRarity) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// The top-edge numbers: level, XP toward the next one, coins and unspent skill tokens.
public struct PlayerSummary: Equatable {
    public var level: Int
    public var xp: Int
    /// XP the current level needs; nil at the level cap.
    public var xpForLevel: Int?
    public var coins: Int
    public var tokens: Int
    public var legendLevel: Int
    /// Waves ridden and the best wave score, for Profile.
    public var rides: Int
    public var bestWaveMilli: Int

    public init(level: Int, xp: Int, xpForLevel: Int?, coins: Int, tokens: Int, legendLevel: Int = 0, rides: Int = 0, bestWaveMilli: Int = 0) {
        self.level = level; self.xp = xp; self.xpForLevel = xpForLevel; self.coins = coins; self.tokens = tokens
        self.legendLevel = legendLevel; self.rides = rides; self.bestWaveMilli = bestWaveMilli
    }

    /// 0...1 toward the next level (1 at the cap).
    public var progress: Double {
        guard let need = xpForLevel, need > 0 else { return 1 }
        return min(1, max(0, Double(xp) / Double(need)))
    }
}

public struct BoardClassInfo: Equatable {
    public let id: String
    public let label: String
    /// One plain sentence: "Fast and loose, best in good waves".
    public let blurb: String
    public let unlocked: Bool
    /// Where a locked class comes from ("Clear Tier 1 in Career").
    public let unlockHint: String?

    public init(id: String, label: String, blurb: String, unlocked: Bool = true, unlockHint: String? = nil) {
        self.id = id; self.label = label; self.blurb = blurb; self.unlocked = unlocked; self.unlockHint = unlockHint
    }
}

/// One owned board, as the Quiver shows it.
public struct BoardInfo: Equatable {
    public let id: String
    public let cls: String
    public let name: String
    public let rarity: ItemRarity
    /// Look-only parts, for the board art: nose, tail, graphic, colour scheme index.
    public let nose: String, tail: String, graphic: String
    public let scheme: Int
    public let source: String
    public let acquiredAt: Date
    public let equipped: Bool

    public init(id: String, cls: String, name: String, rarity: ItemRarity, nose: String, tail: String, graphic: String,
                scheme: Int, source: String, acquiredAt: Date, equipped: Bool) {
        self.id = id; self.cls = cls; self.name = name; self.rarity = rarity; self.nose = nose; self.tail = tail
        self.graphic = graphic; self.scheme = scheme; self.source = source; self.acquiredAt = acquiredAt; self.equipped = equipped
    }
}

/// The avatar's wardrobe slots, in strip order. Hair and skin are free appearance, not items (see `SurferLook`).
public enum CosmeticSlot: String, CaseIterable, Codable {
    case head, top, trunks, wetsuit, accessory
    public var label: String {
        switch self {
        case .head: return "HEAD"
        case .top: return "TOP"
        case .trunks: return "TRUNKS"
        case .wetsuit: return "WETSUIT"
        case .accessory: return "EXTRA"
        }
    }
}

public struct CosmeticInfo: Equatable {
    public let id: String
    public let slot: CosmeticSlot
    public let name: String
    public let rarity: ItemRarity
    public let owned: Bool
    public let equipped: Bool
    /// For an item not owned: where it comes from ("Standard pack", "Level 8", "Shop").
    public let source: String?

    public init(id: String, slot: CosmeticSlot, name: String, rarity: ItemRarity, owned: Bool, equipped: Bool, source: String? = nil) {
        self.id = id; self.slot = slot; self.name = name; self.rarity = rarity; self.owned = owned; self.equipped = equipped
        self.source = source
    }
}

/// A riding-style package (cosmetic only: the same physics and scoring for every style).
public struct StyleInfo: Equatable {
    public let id: String
    public let name: String
    public let archetype: String
    public let owned: Bool
    public let equipped: Bool
    /// Why it is locked, if it is ("Style rank 2", "Link 4 moves in one ride").
    public let lockedReason: String?
    public let priceCoins: Int?

    public init(id: String, name: String, archetype: String, owned: Bool, equipped: Bool, lockedReason: String? = nil, priceCoins: Int? = nil) {
        self.id = id; self.name = name; self.archetype = archetype; self.owned = owned; self.equipped = equipped
        self.lockedReason = lockedReason; self.priceCoins = priceCoins
    }
}

public struct AttributeInfo: Equatable {
    public let id: String
    public let label: String
    public let blurb: String
    public let rank: Int
    public let maxRank: Int
    /// Perks and where they unlock, e.g. [(5, "Quick recovery")]. Shown behind Details.
    public let perks: [Perk]

    public struct Perk: Equatable {
        public let rank: Int
        public let text: String
        public init(rank: Int, text: String) { self.rank = rank; self.text = text }
    }

    public init(id: String, label: String, blurb: String, rank: Int, maxRank: Int, perks: [Perk] = []) {
        self.id = id; self.label = label; self.blurb = blurb; self.rank = rank; self.maxRank = maxRank; self.perks = perks
    }
}

public enum Price: Equatable {
    case coins(Int)
    /// A real-money item. Never purchasable in this build: shown with its label and "Not available in the beta".
    case realMoney(String)
    case free
}

/// The shop's sections, in page order. Each is also a filter chip.
public enum ShopSection: String, CaseIterable, Codable {
    case weekly, daily, packs, styles, boards, coins, passes
    public var label: String {
        switch self {
        case .weekly: return "WEEKLY DROP"
        case .daily: return "DAILY PICKS"
        case .packs: return "PACKS"
        case .styles: return "STYLES"
        case .boards: return "BOARDS"
        case .coins: return "COINS"
        case .passes: return "PASSES"
        }
    }
}

/// What a shop item previews as.
public enum PreviewKind: Equatable {
    case cosmetic(CosmeticSlot), board(cls: String), style, pack, coins, pass
}

public struct ShopItem: Equatable {
    public let id: String
    public let section: ShopSection
    public let name: String
    public let detail: String
    public let rarity: ItemRarity?
    public let price: Price
    public let owned: Bool
    public let preview: PreviewKind
    /// When the offer ends (weekly and daily items).
    public let endsAt: Date?

    public init(id: String, section: ShopSection, name: String, detail: String, rarity: ItemRarity?, price: Price,
                owned: Bool, preview: PreviewKind, endsAt: Date? = nil) {
        self.id = id; self.section = section; self.name = name; self.detail = detail; self.rarity = rarity; self.price = price
        self.owned = owned; self.preview = preview; self.endsAt = endsAt
    }
}

public enum PurchaseResult: Equatable {
    case bought(equipped: Bool)
    case notEnoughCoins(short: Int)
    case unavailable(String)
    case alreadyOwned
}

/// One thing out of an opened pack, for the reveal.
public struct PackCard: Equatable {
    public enum Kind: Equatable { case board, cosmetic, duplicate, coins }
    public let kind: Kind
    public let name: String
    public let rarity: ItemRarity
    public let coins: Int
    public init(kind: Kind, name: String, rarity: ItemRarity, coins: Int = 0) {
        self.kind = kind; self.name = name; self.rarity = rarity; self.coins = coins
    }
}

public struct BreakInfo: Equatable {
    public let id: String
    public let name: String
    public let region: String
    /// Has waves in this build. Only Newport this sprint.
    public let playable: Bool
    /// Open in Free Surf.
    public let unlocked: Bool
    public let suggestedLevel: Int
    public let lockedReason: String?

    public init(id: String, name: String, region: String, playable: Bool, unlocked: Bool, suggestedLevel: Int, lockedReason: String? = nil) {
        self.id = id; self.name = name; self.region = region; self.playable = playable; self.unlocked = unlocked
        self.suggestedLevel = suggestedLevel; self.lockedReason = lockedReason
    }

    /// Can be surfed right now.
    public var surfable: Bool { playable && unlocked }
}

public struct ChallengeInfo: Equatable {
    public let id: String
    public let text: String
    public let done: Bool
    public init(id: String, text: String, done: Bool) { self.id = id; self.text = text; self.done = done }
}

public struct CareerStop: Equatable {
    public enum State: Equatable { case cleared, current, open, locked(String), comingLater }
    public let breakId: String
    public let name: String
    public let region: String
    public let tier: Int
    public let state: State
    public let challenges: [ChallengeInfo]
    /// Best contest finish (1 = won), if any.
    public let bestPlace: Int?
    public let reward: String?
    /// The contest in a line: conditions, who to watch (Career data `contest.headline`).
    public var blurb: String? = nil

    public init(breakId: String, name: String, region: String, tier: Int, state: State, challenges: [ChallengeInfo] = [],
                bestPlace: Int? = nil, reward: String? = nil, blurb: String? = nil) {
        self.blurb = blurb
        self.breakId = breakId; self.name = name; self.region = region; self.tier = tier; self.state = state
        self.challenges = challenges; self.bestPlace = bestPlace; self.reward = reward
    }
}

/// What Continue Career does next.
public enum CareerNext: Equatable {
    case challenge(breakId: String, index: Int, text: String)
    case contest(breakId: String, text: String)
    /// Nothing playable left in this build.
    case waiting(String)
}

public struct CareerSnapshot: Equatable {
    public let stops: [CareerStop]
    public let next: CareerNext
    public init(stops: [CareerStop], next: CareerNext) { self.stops = stops; self.next = next }

    public var current: CareerStop? { stops.first { $0.state == .current } ?? stops.first }
}

/// How a Career stop is surfed: at which break, in which conditions (stops can share a break, e.g. the Newport Tour).
public struct CareerSetup: Equatable {
    public let venueId: String
    public let timeOfDay: String?
    public let wind: String?
    /// wave_design.json condition id and face height band (mm) for the stop's waves.
    public let waveCondition: String?
    public let waveMm: [Int]?
    public init(venueId: String, timeOfDay: String? = nil, wind: String? = nil, waveCondition: String? = nil, waveMm: [Int]? = nil) {
        self.venueId = venueId; self.timeOfDay = timeOfDay; self.wind = wind; self.waveCondition = waveCondition; self.waveMm = waveMm
    }
}

/// The game, as the menus see it.
/// A Career heat in progress, for the water HUD.
public struct HeatStatus: Equatable {
    public struct Row: Equatable {
        public let name: String
        public let totalMilli: Int
        public let place: Int
        public let isPlayer: Bool
        public init(name: String, totalMilli: Int, place: Int, isPlayer: Bool) {
            self.name = name; self.totalMilli = totalMilli; self.place = place; self.isPlayer = isPlayer
        }
    }
    public let secondsLeft: Int
    public let wavesLeft: Int
    public let place: Int
    public let field: Int
    /// The one-wave score that would move the player into a clearing place (nil: one wave can't; 0: already there).
    public let needsMilli: Int?
    public let hasPriority: Bool
    public let rows: [Row]
    public var over: Bool { secondsLeft == 0 }
    public init(secondsLeft: Int, wavesLeft: Int, place: Int, field: Int, needsMilli: Int?, hasPriority: Bool, rows: [Row]) {
        self.secondsLeft = secondsLeft; self.wavesLeft = wavesLeft; self.place = place; self.field = field
        self.needsMilli = needsMilli; self.hasPriority = hasPriority; self.rows = rows
    }
}

/// How a finished heat went, for the results page.
public struct HeatResult: Equatable {
    public let breakName: String
    public let place: Int
    public let cleared: Bool
    public let firstClear: Bool
    public let rows: [HeatStatus.Row]
    public let xp: Int
    public let coins: Int
    /// Reward lines (prize wearable, new stops, boards).
    public let rewards: [String]
    public init(breakName: String, place: Int, cleared: Bool, firstClear: Bool, rows: [HeatStatus.Row], xp: Int, coins: Int, rewards: [String]) {
        self.breakName = breakName; self.place = place; self.cleared = cleared; self.firstClear = firstClear
        self.rows = rows; self.xp = xp; self.coins = coins; self.rewards = rewards
    }
}

public protocol GameDataPort: AnyObject {
    /// What the player sees (data/product_scope.json). Default: the full game.
    var scope: ProductScope { get }
    var player: PlayerSummary { get }
    /// XP from outside a ride (lesson grants); the lines for what it unlocked. Default: nothing.
    func grantXP(_ amount: Int) -> [String]

    // Quiver
    var boardClasses: [BoardClassInfo] { get }
    func boards(ofClass cls: String) -> [BoardInfo]
    /// The class the player rides next.
    var rideClass: String { get }
    func setRideClass(_ cls: String)
    @discardableResult func equipBoard(_ id: String) -> Bool

    // Character
    func cosmetics(in slot: CosmeticSlot) -> [CosmeticInfo]
    /// Equipped cosmetic id per slot, for drawing the avatar.
    var outfit: [CosmeticSlot: String] { get }
    @discardableResult func equipCosmetic(_ id: String?, in slot: CosmeticSlot) -> Bool

    // Riding style
    var styles: [StyleInfo] { get }
    @discardableResult func equipStyle(_ id: String) -> Bool

    // Attributes
    var attributes: [AttributeInfo] { get }
    @discardableResult func spendToken(on id: String) -> Bool

    // Shop and packs
    func shopItems(now: Date) -> [ShopItem]
    func buy(_ id: String, now: Date) -> PurchaseResult
    /// Packs earned in play, waiting to be opened (pack ids).
    var packStack: [String] { get }
    func packLabel(_ id: String) -> String
    func packOdds(_ id: String) -> [String]
    /// Opens a pack from the stack, or buys and opens one from the shop. Nil if it cannot.
    func openPack(_ id: String, fromStack: Bool) -> [PackCard]?
    /// A pack opened but not finished last time (the app closed mid-reveal): its cards and title, shown again at launch.
    func resumeReveal() -> [PackCard]?
    func packRevealLabel() -> String?
    /// The opening sheet closed: the reveal is done and will not show again.
    func finishPackReveal()

    // Breaks and career
    var breaks: [BreakInfo] { get }
    var career: CareerSnapshot { get }

    // Free Surf session (streak, session score) and the free look
    /// A Free Surf session starts: streaks and session totals count from here.
    func beginSession(breakId: String, practice: Bool)
    /// The session ends (Session End or leaving the water).
    func finishSession()
    /// The streak label for the HUD (x1 ... x5), nil outside a session or in Practice.
    var streakLabel: String? { get }
    /// What the last wave earned besides XP and coins (challenges, goals, packs, levels), in plain words.
    var waveRewards: [String] { get }
    /// The saved free look (hair, colour, skin), nil if the save has none yet.
    var savedLook: SurferLook? { get }
    func setLook(_ look: SurferLook)

    // Career heats
    /// Starts the contest at a stop. False if it can't run.
    func beginHeat(breakId: String) -> Bool
    /// Where and in what conditions a Career stop is surfed (nil: the stop is its own break, player's conditions).
    func careerSetup(stopId: String) -> CareerSetup?
    /// Runs the heat clock on; returns lines to toast (rival scores, the horn).
    func advanceHeat(seconds: Double) -> [String]
    var heat: HeatStatus? { get }
    /// Ends the heat (horn or leaving) and pays it.
    func finishHeat() -> HeatResult?
}

public extension GameDataPort {
    var scope: ProductScope { .fullGame }
    /// XP from outside a ride (lesson grants); returns the lines for what it unlocked (levels, items).
    func grantXP(_ amount: Int) -> [String] { [] }
    func resumeReveal() -> [PackCard]? { nil }
    func packRevealLabel() -> String? { nil }
    func finishPackReveal() {}
    func beginSession(breakId: String, practice: Bool) {}
    func finishSession() {}
    var streakLabel: String? { nil }
    var waveRewards: [String] { [] }
    var savedLook: SurferLook? { nil }
    func setLook(_ look: SurferLook) {}
    func beginHeat(breakId: String) -> Bool { false }
    func careerSetup(stopId: String) -> CareerSetup? { nil }
    func advanceHeat(seconds: Double) -> [String] { [] }
    var heat: HeatStatus? { nil }
    func finishHeat() -> HeatResult? { nil }

    var activeBreak: BreakInfo? { breaks.first { $0.surfable } }
    func breakInfo(_ id: String) -> BreakInfo? { breaks.first { $0.id == id } }
}
