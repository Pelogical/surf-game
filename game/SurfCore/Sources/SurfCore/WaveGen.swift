// The deterministic WaveRecord generator, ported from tools/wavegen/wavegen.mjs (generateWave, wavegen-0.2.0).
// One record = one identity: the wave the player picks in the lineup is the wave they ride.
// Golden cases: tests/fixtures/wavegen/cases.json (tools/wavegen/make-swift-fixtures.mjs).
import Foundation

/// xorshift32, prototype/sim/prng.js.
public struct Prng {
    public private(set) var s: UInt32
    public init(seed: UInt32) {
        var v = seed ^ 0x9E37_79B9
        if v == 0 { v = 0x6D2B_79F5 }
        s = v
        for _ in 0..<8 { _ = next() }
    }
    public mutating func next() -> UInt32 {
        var x = s
        x ^= x << 13; x ^= x >> 17; x ^= x << 5
        s = x
        return x
    }
    public mutating func int(_ n: Int) -> Int { Int(next() % UInt32(n)) }
    /// lo...hi inclusive.
    public mutating func range(_ lo: Int, _ hi: Int) -> Int { lo + int(hi - lo + 1) }
}

public func hashStr(_ h0: UInt32, _ s: String) -> UInt32 {
    var h = h0
    for u in s.utf16 { h = (h ^ UInt32(u & 255)) &* 16_777_619 }
    return h
}

/// A break's generator block (data/breaks.json).
public struct BreakGenerator: Codable, Equatable {
    public let heightMm: [Int]
    public let groupCorrelationQ10: Int
    public let peelMmps: [Int]
    public let closeoutPeelMmps: Int
    public let sectionCount: [Int]
    public let sectionLengthMm: [Int]
    public let typeWeights: [String: Int]
    public let barrelMm: [Int]
    public let hollowMinHeightMm: Int?
    public let closeoutLengthMm: Int
}

public struct BreakInfo: Codable, Equatable {
    public let id: String
    public let name: String
    public let status: String
    public let generator: BreakGenerator
}

struct BreaksFile: Codable { let breaks: [BreakInfo] }

public extension WaveSection {
    init(type: String, startMm: Int, lengthMm: Int, peelMmps: Int, pace: [[Int]], barrelMm: Int?, sweetMm: Int? = nil) {
        self.type = type; self.startMm = startMm; self.lengthMm = lengthMm; self.peelMmps = peelMmps; self.pace = pace
        self.barrelMm = barrelMm; self.sweetMm = sweetMm
    }
}

public extension Wave {
    init(breakId: String, heightMm: Int, lengthMm: Int, startSurferMm: Int, startFoamMm: Int, sections: [WaveSection], seed: Int? = nil) {
        self.breakId = breakId; self.heightMm = heightMm; self.lengthMm = lengthMm; self.startSurferMm = startSurferMm
        self.startFoamMm = startFoamMm; self.sections = sections; self.seed = seed
    }
}

public enum WaveGen {
    public static let version = "wavegen-0.2.0"

    public static func loadBreaks(_ url: URL) throws -> [BreakInfo] {
        try JSONDecoder().decode(BreaksFile.self, from: Data(contentsOf: url)).breaks
    }

    /// minSweetGapMm in wavegen.mjs. `ticks` is fixed by the move data (182 today, recorded in the fixture).
    static func sweetGap(peel: Int, ticks: Int, tickHz: Int) -> Int {
        Int((Double(ticks) / Double(tickHz) * Double(peel) * 1.2).rounded(.up))
    }

    @inline(__always) static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    @inline(__always) static func round100(_ v: Int) -> Int { (v + 50) / 100 * 100 }   // v >= 0

    /// generateWave(content, breakId, seed, heightMm). `typeOrder` is section_types.json order, which is the order of
    /// the break's typeWeights (checked by a test), so the weighted pick matches JavaScript.
    public static func generate(breakId: String, gen G: BreakGenerator, sectionTypes: [SectionType], seed: Int,
                                heightMm: Int? = nil, sweetGapTicks: Int = 182, tickHz: Int = 60) -> Wave {
        var rng = Prng(seed: UInt32(truncatingIfNeeded: Int32(truncatingIfNeeded: seed)) ^ hashStr(hashInit(), breakId))
        func r1000(_ lo: Int, _ hi: Int) -> Int { round100(rng.range(lo, hi)) }
        let height = heightMm ?? r1000(G.heightMm[0], G.heightMm[1])
        let n = rng.range(G.sectionCount[0], G.sectionCount[1])
        let order = sectionTypes.map(\.id).filter { (G.typeWeights[$0] ?? 0) > 0 }
        func pick(skip: String) -> String {
            let entries = order.filter { $0 != skip }
            var total = 0
            for k in entries { total += G.typeWeights[k]! }
            var r = rng.int(total)
            for k in entries { let w = G.typeWeights[k]!; if r < w { return k }; r -= w }
            return entries[0]
        }
        var sections: [WaveSection] = []
        var cursor = 0, prevSweet: Int? = nil, prevType: String? = nil
        for i in 0..<n {
            var type = i == 0 ? "open_wall" : pick(skip: height < (G.hollowMinHeightMm ?? 0) ? "hollow" : "")
            if type == prevType && type != "open_wall" { type = "open_wall" }
            let barrelType = sectionTypes.first { $0.id == type }?.barrel ?? false
            let peel = r1000(G.peelMmps[0], G.peelMmps[1])
            var len = r1000(G.sectionLengthMm[0], G.sectionLengthMm[1])
            if barrelType { len = max(len, r1000(jsRound(Double(G.sectionLengthMm[1]) * 0.6), G.sectionLengthMm[1])) }
            else { len = min(len, 42000) }
            let pr = rng.range(barrelType ? 26 : 55, barrelType ? 34 : 72)
            var sweetOff = (len * pr + 5000) / 10000 * 100
            let need = sweetGap(peel: peel, ticks: sweetGapTicks, tickHz: tickHz)
            let earliest = prevSweet.map { $0 + need } ?? 10000 + Int((Double(need) * 0.55).rounded(.up))
            if cursor + sweetOff < earliest {
                sweetOff = (earliest - cursor + 99) / 100 * 100
                len = max(len, sweetOff + 8000)
            }
            var pace = [[0, 1024], [1024, 1024]], barrel = 0
            if barrelType {
                barrel = r1000(G.barrelMm[0], G.barrelMm[1])
                let k = rng.range(2, 3)
                pace = [[0, 1024], [280, 1024]]
                var u = 280
                for j in 0..<k {
                    let q = j % 2 == 0 ? rng.range(1075, 1140) : rng.range(930, 985)
                    u += rng.range(90, 130); pace.append([u, q]); u += rng.range(90, 130); pace.append([u, q])
                }
                pace.append([1024, 1024])
            }
            sections.append(WaveSection(type: type, startMm: cursor, lengthMm: len, peelMmps: peel, pace: pace, barrelMm: barrel,
                                        sweetMm: cursor + sweetOff))
            prevSweet = cursor + sweetOff; cursor += len; prevType = type
        }
        let coLen = max(G.closeoutLengthMm, 40000)
        let coNeed = sweetGap(peel: G.peelMmps[1], ticks: sweetGapTicks, tickHz: tickHz)
        let coSweet = max(cursor + 20000, (prevSweet ?? 0) + coNeed)
        let coTotal = max(coLen, coSweet - cursor + 16000)
        sections.append(WaveSection(type: "closeout", startMm: cursor, lengthMm: coTotal, peelMmps: G.closeoutPeelMmps,
                                    pace: [[0, 1024], [1024, 1024]], barrelMm: 0, sweetMm: coSweet))
        cursor += coTotal
        return Wave(breakId: breakId, heightMm: height, lengthMm: cursor, startSurferMm: 10000, startFoamMm: 0, sections: sections, seed: seed)
    }
}
