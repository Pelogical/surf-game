// Free Surf as one continuous session: what each wave paid, and the totals the score card and the session-end
// screen show. The streak and its multipliers come from the game; this only adds them up.
import Foundation

/// One finished wave, as the game reports it.
public struct WaveReport: Equatable {
    public let scoreMilli: Int
    /// Points this wave added to the session score (the wave score times the streak multiplier). The game decides.
    public let sessionPointsMilli: Int
    public let xp: Int
    public let coins: Int
    /// Streak after this wave (1 = no streak) and its multiplier in permille (1000 = x1).
    public let streak: Int
    public let multiplierPermille: Int
    public let outcome: Outcome
    /// Trick names in the order they landed.
    public let tricks: [String]
    public let levelsGained: Int

    public enum Outcome: String, Equatable {
        case kickedOut, wipedOut, caughtInside, closedOut
        public var isWipeout: Bool { self == .wipedOut || self == .caughtInside }
    }

    public init(scoreMilli: Int, sessionPointsMilli: Int? = nil, xp: Int, coins: Int, streak: Int = 1,
                multiplierPermille: Int = 1000, outcome: Outcome, tricks: [String] = [], levelsGained: Int = 0) {
        self.scoreMilli = scoreMilli
        self.sessionPointsMilli = sessionPointsMilli ?? scoreMilli * multiplierPermille / 1000
        self.xp = xp; self.coins = coins; self.streak = streak; self.multiplierPermille = multiplierPermille
        self.outcome = outcome; self.tricks = tricks; self.levelsGained = levelsGained
    }
}

public struct SessionLedger: Equatable {
    public private(set) var waves: [WaveReport] = []
    public init() {}

    public mutating func record(_ w: WaveReport) { waves.append(w) }

    public var count: Int { waves.count }
    public var sessionScoreMilli: Int { waves.reduce(0) { $0 + $1.sessionPointsMilli } }
    public var xp: Int { waves.reduce(0) { $0 + $1.xp } }
    public var coins: Int { waves.reduce(0) { $0 + $1.coins } }
    public var bestWaveMilli: Int { waves.map(\.scoreMilli).max() ?? 0 }
    /// Contest-style best two waves.
    public var bestTwoMilli: Int { waves.map(\.scoreMilli).sorted(by: >).prefix(2).reduce(0, +) }
    public var longestStreak: Int { waves.map(\.streak).max() ?? 0 }
    public var wipeouts: Int { waves.filter { $0.outcome.isWipeout }.count }
    public var levelsGained: Int { waves.reduce(0) { $0 + $1.levelsGained } }
    public var currentStreak: Int { waves.last?.streak ?? 1 }

    /// The most-landed trick this session, for the summary.
    public var signatureTrick: String? {
        var counts: [String: Int] = [:]
        for w in waves { for t in w.tricks { counts[t, default: 0] += 1 } }
        return counts.max { a, b in a.value == b.value ? a.key > b.key : a.value < b.value }?.key
    }
}

/// Text helpers shared by every screen. The game's pixel font is upper case only.
public enum Format {
    /// Wave scores show one decimal, like a judge's card: 7350 -> "7.3" (rounded down).
    public static func score(_ milli: Int) -> String {
        let tenths = max(0, milli) / 100
        return "\(tenths / 10).\(tenths % 10)"
    }

    /// Session scores are large and shown whole: 123456 -> "123".
    public static func points(_ milli: Int) -> String { grouped(max(0, milli) / 1000) }

    /// 12500 -> "12,500".
    public static func grouped(_ n: Int) -> String {
        let s = String(abs(n))
        var out = ""
        for (i, ch) in s.enumerated() {
            if i > 0 && (s.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return n < 0 ? "-" + out : out
    }

    /// Multiplier: 1500 permille -> "X1.5", 2000 -> "X2".
    public static func multiplier(_ permille: Int) -> String {
        let tenths = permille / 100
        return tenths % 10 == 0 ? "X\(tenths / 10)" : "X\(tenths / 10).\(tenths % 10)"
    }

    /// "ends in 3D 4H" / "5H 20M" / "12M".
    public static func timeLeft(until end: Date, now: Date) -> String {
        let s = max(0, Int(end.timeIntervalSince(now)))
        let d = s / 86_400, h = (s % 86_400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d)D \(h)H" }
        if h > 0 { return "\(h)H \(m)M" }
        return "\(max(1, m))M"
    }

    /// "shortboard" -> "SHORTBOARD", "lower_trestles" -> "LOWER TRESTLES".
    /// 1ST, 2ND, 3RD, 4TH ... 11TH, 12TH, 13TH, 21ST.
    public static func ordinal(_ n: Int) -> String {
        let tens = (n / 10) % 10, ones = n % 10
        let suffix = tens == 1 ? "TH" : ones == 1 ? "ST" : ones == 2 ? "ND" : ones == 3 ? "RD" : "TH"
        return "\(n)\(suffix)"
    }

    public static func label(_ id: String) -> String { id.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").uppercased() }
}

/// Hold to Buy & Equip: one gesture, no dialog, hard to do by accident. Lifting early cancels.
public struct HoldToBuy: Equatable {
    public static let seconds = 0.65
    public private(set) var held = 0.0
    public private(set) var holding = false
    public private(set) var fired = false

    public init() {}

    public mutating func press() { holding = true; held = 0; fired = false }

    /// Advances while held. True exactly once, the frame the hold completes.
    public mutating func advance(_ dt: Double) -> Bool {
        guard holding, !fired else { return false }
        held += dt
        if held >= Self.seconds { fired = true; holding = false; return true }
        return false
    }

    public mutating func release() { holding = false; if !fired { held = 0 } }

    public var progress: Double { min(1, held / Self.seconds) }
}
