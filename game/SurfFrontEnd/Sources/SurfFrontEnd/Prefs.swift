// What the player last picked, saved the moment it changes and never asked again (design rule: choices are
// remembered, never re-confirmed). Plus the front end's own settings and which tutorials have been seen.
import Foundation

/// Where the prefs are kept. The app uses UserDefaults; tests use `MemoryStore`.
public protocol KeyValueStore: AnyObject {
    func data(for key: String) -> Data?
    func set(_ data: Data?, for key: String)
}

public final class MemoryStore: KeyValueStore {
    private var values: [String: Data] = [:]
    public init() {}
    public func data(for key: String) -> Data? { values[key] }
    public func set(_ data: Data?, for key: String) { values[key] = data }
}

/// How Free Surf waves are caught.
public enum TakeoffMode: String, Codable, CaseIterable {
    /// Auto-paddle, hold to pop up, the next wave arrives by itself (the default, decided 2026-12-08).
    case arcade
    // "Full session" (sit in the lineup and pick a wave) was removed with the lineup (One More Wave, 2026-12-09):
    // every Free Surf wave starts with the takeoff cutscene. A save that still says "fullSession" reads as arcade.
    /// Start already riding, to drill a move.
    case practice

    public var label: String {
        switch self {
        case .arcade: return "ARCADE"
        case .practice: return "PRACTICE"
        }
    }
}

public enum TimeOfDay: String, Codable, CaseIterable {
    case dawn, midday, golden
    public var label: String {
        switch self { case .dawn: return "DAWN"; case .midday: return "MIDDAY"; case .golden: return "GOLDEN HOUR" }
    }
}

public enum WindCondition: String, Codable, CaseIterable {
    case offshore, bumpy
    public var label: String { self == .offshore ? "OFFSHORE" : "BUMPY" }
}

public struct Conditions: Codable, Equatable {
    public var time: TimeOfDay = .midday
    public var wind: WindCondition = .offshore
    public init(time: TimeOfDay = .midday, wind: WindCondition = .offshore) { self.time = time; self.wind = wind }
    public var label: String { time.label }
}

public struct FrontEndPrefs: Codable, Equatable {
    public static let key = "frontEndPrefs.v1"

    public var breakId: String = "newport"
    public var conditions = Conditions()
    public var takeoff: TakeoffMode = .arcade
    public var surferTab: SurferTab = .character
    public var shopSection: ShopSection = .weekly
    /// Water gear or menu-only land fits, in My Surfer > Character.
    public var landFit = false
    /// Hair, hair colour and skin: free for everyone, never sold, never locked (decided).
    public var appearance = SurferLook()

    // Settings
    public var music: Int = 8          // 0...10
    public var sounds: Int = 10        // 0...10
    public var haptics = true
    public var reduceMotion = false
    public var showHints = true

    /// Tutorials and coach marks already shown.
    public var seen: Set<String> = []
    /// Shop drops the player has looked at (to clear the NEW badge).
    public var seenDrop: String?
    /// Items equipped or opened since last look, for the My Surfer dot.
    public var unseenItems: Int = 0
    /// Free-surf personal records per break (product scope 2026-12-11). Kept with the prefs, not the SurfMeta save, so
    /// the paused progression save is never touched by them.
    public var personalBests: [String: PersonalBests] = [:]

    public init() {}

    public static func load(_ store: KeyValueStore) -> FrontEndPrefs {
        guard let d = store.data(for: key), let p = try? JSONDecoder().decode(FrontEndPrefs.self, from: d) else { return FrontEndPrefs() }
        return p
    }

    public func save(_ store: KeyValueStore) {
        store.set(try? JSONEncoder().encode(self), for: Self.key)
    }

    // Decoding is lenient: a field added later falls back to its default, so an older save never resets the rest.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FrontEndPrefs()
        breakId = (try? c.decode(String.self, forKey: .breakId)) ?? d.breakId
        conditions = (try? c.decode(Conditions.self, forKey: .conditions)) ?? d.conditions
        takeoff = (try? c.decode(TakeoffMode.self, forKey: .takeoff)) ?? d.takeoff
        surferTab = (try? c.decode(SurferTab.self, forKey: .surferTab)) ?? d.surferTab
        shopSection = (try? c.decode(ShopSection.self, forKey: .shopSection)) ?? d.shopSection
        landFit = (try? c.decode(Bool.self, forKey: .landFit)) ?? d.landFit
        appearance = (try? c.decode(SurferLook.self, forKey: .appearance)) ?? d.appearance
        music = (try? c.decode(Int.self, forKey: .music)) ?? d.music
        sounds = (try? c.decode(Int.self, forKey: .sounds)) ?? d.sounds
        haptics = (try? c.decode(Bool.self, forKey: .haptics)) ?? d.haptics
        reduceMotion = (try? c.decode(Bool.self, forKey: .reduceMotion)) ?? d.reduceMotion
        showHints = (try? c.decode(Bool.self, forKey: .showHints)) ?? d.showHints
        seen = (try? c.decode(Set<String>.self, forKey: .seen)) ?? d.seen
        seenDrop = try? c.decode(String.self, forKey: .seenDrop)
        unseenItems = (try? c.decode(Int.self, forKey: .unseenItems)) ?? d.unseenItems
        personalBests = (try? c.decode([String: PersonalBests].self, forKey: .personalBests)) ?? d.personalBests
    }

    /// Folds a finished session into the break's records; returns the records as they were before it.
    @discardableResult
    public mutating func recordSession(_ l: SessionLedger, at breakId: String) -> PersonalBests {
        let before = personalBests[breakId] ?? PersonalBests()
        guard l.count > 0 else { return before }
        var after = before
        after.bestWaveMilli = max(before.bestWaveMilli, l.bestWaveMilli)
        after.bestSessionMilli = max(before.bestSessionMilli, l.sessionScoreMilli)
        after.mostWaves = max(before.mostWaves, l.count)
        after.bestStreak = max(before.bestStreak, l.longestStreak)
        personalBests[breakId] = after
        return before
    }

    // MARK: tutorials

    /// True the first time only (and never when hints are off).
    public mutating func firstTime(_ hint: Hint) -> Bool {
        guard showHints, !seen.contains(hint.rawValue) else { return false }
        seen.insert(hint.rawValue)
        return true
    }

    public func hasSeen(_ hint: Hint) -> Bool { seen.contains(hint.rawValue) }

    public mutating func resetHints() { seen = seen.filter { Hint(rawValue: $0) == nil } }
}

/// Free appearance. Ids match art/cosmetics/catalog.json `freeAppearance`.
public struct SurferLook: Codable, Equatable {
    public static let hairStyles = ["mop", "buzz", "crop", "long", "curly", "bun", "mullet", "dreads"]
    public static let hairColours = ["hairBrown", "hairBlond", "hairBlack", "hairAuburn", "hairPlatinum", "hairPink"]
    public static let skins = ["skinFair", "skinLight", "skinTan", "skinOlive", "skinBrown", "skinDeep"]

    public var hair = "mop"
    public var hairColour = "hairBrown"
    public var skin = "skinTan"
    public init() {}

    public enum Part: CaseIterable { case hair, hairColour, skin }

    /// Steps one part to its next option.
    public mutating func next(_ part: Part) {
        func step(_ list: [String], _ v: String) -> String { list[((list.firstIndex(of: v) ?? -1) + 1) % list.count] }
        switch part {
        case .hair: hair = step(Self.hairStyles, hair)
        case .hairColour: hairColour = step(Self.hairColours, hairColour)
        case .skin: skin = step(Self.skins, skin)
        }
    }

    public mutating func set(_ part: Part, _ value: String) {
        switch part {
        case .hair: if Self.hairStyles.contains(value) { hair = value }
        case .hairColour: if Self.hairColours.contains(value) { hairColour = value }
        case .skin: if Self.skins.contains(value) { skin = value }
        }
    }
}

/// One-time coach marks. Each shows once, at the moment it is useful, and never blocks play.
public enum Hint: String, CaseIterable {
    case popUp = "hint.popUp"            // first Free Surf wave: hold to pop up
    case ride = "hint.ride"              // first ride: the one-thumb controls (decisions brief s4)
    case nextWave = "hint.nextWave"      // first score card: the next wave comes by itself
    case pause = "hint.pause"            // first session: pause to change board or end
    case holdToBuy = "hint.holdToBuy"    // first shop visit
    case token = "hint.token"            // first skill token
    case career = "hint.career"          // first Career objective
    case packStack = "hint.packStack"    // first earned pack
    case welcome = "hint.welcome"        // first time on the main menu (after the first session)
    case barrelAhead = "hint.barrelAhead" // first hollow section coming (launch review 2026-12-20): slow down for it
    case barrel = "hint.barrel"          // first time covered: the pull and how to hold against it (game-2.3.0)
    case stance = "hint.stance"          // the title asked the new player regular or goofy

    public var text: String {
        switch self {
        case .popUp: return "TAP TO PADDLE. HOLD TO POP UP AS THE WAVE LIFTS YOU"
        case .ride: return "DRAG TO CLIMB AND DROP. FLICK FOR TRICKS. SWEEP BACK AND FORTH TO PUMP"
        case .nextWave: return "THE NEXT WAVE IS ALREADY ON ITS WAY"
        case .pause: return "PAUSE TO SWITCH BOARDS OR END THE SESSION"
        case .holdToBuy: return "HOLD TO BUY. NOTHING IS SPENT BY A TAP"
        case .token: return "SPEND SKILL POINTS IN MY SURFER"
        case .career: return "FINISH TOP 2 IN THE CONTEST TO CLEAR A STOP"
        case .packStack: return "PACKS WAIT ON THE BEACH UNTIL YOU OPEN THEM"
        case .welcome: return "CAREER CLEARS STOPS AND WINS GEAR. FREE SURF IS ONE TAP, ANY TIME"
        case .barrelAhead: return "A BARREL IS COMING. PULL YOUR THUMB DOWN TO SLOW AND LET THE LIP COVER YOU"
        case .barrel: return "THE WATER PULLS YOU UP THE WALL. STEER DOWN THE FACE TO STAY IN, BUT NOT TOO LOW"
        case .stance: return "PICK REGULAR OR GOOFY ON THE TITLE"
        }
    }
}
