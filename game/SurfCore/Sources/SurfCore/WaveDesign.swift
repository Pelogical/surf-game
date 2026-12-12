// Wave design (Operation One More Wave, workstream 02): the wave is the level. A ride's WaveRecord is composed from
// readable sections (open wall, performance, aerial, hollow, crumble, fast, slow shoulder, closing) arranged by a
// personality, shaped by the session's Newport condition and the wave's tier (ordinary, set, exceptional).
// Port of tools/wavedesign/wavedesign.mjs: integer-only, same random draws in the same order, so it matches seed for
// seed (golden cases: tests/fixtures/wavedesign/cases.json). Data: data/wave_design.json.
// FreeSim rides the result as a plain Wave: every design section maps onto an existing rules type (`sim`).
import Foundation

public struct WaveDesignConfig: Decodable {
    public struct Look: Codable, Equatable { public let height, steep, reach, thick, crumble: Int }
    public struct SectionDef: Decodable {
        public let sim: String
        public let ms: [Int]
        public let peel: [Int]
        public let pace: String
        public let barrelH: [Int]?
        public let final: Bool?
        public let liftQ10: Int
        public let powerQ10: Int
        public let look: Look
    }
    public enum Slot: Decodable {
        case type(String), close, pick([String: Int], opt: Int?), chain(Int, Int)
        enum K: String, CodingKey { case pick, opt, chain }
        public init(from d: Decoder) throws {
            if let s = try? d.singleValueContainer().decode(String.self) { self = s == "@close" ? .close : .type(s); return }
            let c = try d.container(keyedBy: K.self)
            if let ch = try c.decodeIfPresent([Int].self, forKey: .chain) { self = .chain(ch[0], ch[1]); return }
            self = .pick(try c.decode([String: Int].self, forKey: .pick), opt: try c.decodeIfPresent(Int.self, forKey: .opt))
        }
    }
    public struct Personality: Decodable { public let name: String; public let tiers: [String]; public let minHeightMm: Int?; public let slots: [Slot] }
    public struct Tier: Decodable {
        public let rideMs: [Int]
        public let heightPermille, lengthPermille, maxHollow: Int
        public let closeSoftPermille: Int?
        /// Smallest wave of this tier (owner 2026-12-10, larger waves): a promoted ordinary catch still rides big.
        public let minHeightMm: Int?
        /// Section types an ordinary wave may open with (ordinary waves never open with a barrel at the takeoff).
        public let firstAllowed: [String]?
        /// Scales free-chain barrel odds for this tier (ordinary waves keep barrels rarer).
        public let hollowPermille: Int?
        public let personalities: [String: Int]
    }
    public struct Condition: Decodable {
        public let name: String
        public let free, sizePermille, peelPermille, hollowPermille, lengthPermille, barrelPermille: Int
        public let hollowMinMm: Int?
        public let personalityPermille: [String: Int]
        public let closeSoftPermille: Int?
        /// For the drawing, audio and environment (game-feel thread): SurfRide palette id, surface texture, wind, sound bed.
        public let palette, texture, wind, ambience: String
    }
    public struct Director: Decodable {
        public let exceptionalPermille, streakExceptionalPermille, firstExceptionalBy, pityWaves: Int
        public let conditionWaves: [Int]
        public let firstCondition: String
    }
    public struct Curated: Decodable {
        public let purpose, condition, tier, personality: String
        public let heightMm, seed: Int
        public let closing: String?
    }

    public let version: String
    public let enabled: Bool
    /// Wave size range, not in wave_design.json: data/breaks.json newport generator.heightMm (the catch generator's
    /// range), attached by load(_:breaks:) or withBreaks(_:). One source of truth for wave size.
    public var heightMm: [Int] = [1200, 3700]
    public let startSurferMm, minSectionMs, blendQ10, hollowMinMm, barrelMinMm, leadInMs: Int
    public let peelByWaveMm: [[Int]]
    public let sections: [String: SectionDef]
    public let pace: [String: [[Int]]]
    public let chain: [String: [String: Int]]
    public let forbid: [[String]]
    public let replace: [String: String]
    public let firstAllowed: [String]
    public let personalities: [String: Personality]
    public let closings: [String: Int]
    public let tiers: [String: Tier]
    public let conditions: [String: Condition]
    public let director: Director
    public let curated: [String: Curated]
    /// Free movement (Jack 2026-12-11): the open-face look, the Free Surf height band and the A/B/C prototype waves.
    public struct OpenFace: Decodable {
        public struct Proto: Decodable { public let personality: String; public let heightMm, seed: Int; public let condition, tier: String }
        public let look: Look
        public let heightBand: [Int]?
        /// Lower Trestles (Jack 2026-12-11): the one playable break. Rights and lefts have their own personalities.
        public struct Trestles: Decodable {
            public struct Side: Decodable { public let personalities, tiers, closings: [String: Int] }
            public let breakId: String
            public let heightBand: [Int]
            public let right, left: Side
            public let conditions: [String: Int]
        }
        public let trestles: Trestles?
        public let prototypes: [String: Proto]
    }
    public let openFace: OpenFace?

    private enum CodingKeys: String, CodingKey {
        case version, enabled, startSurferMm, minSectionMs, blendQ10, hollowMinMm, barrelMinMm, leadInMs, peelByWaveMm, sections,
             pace, chain, forbid, replace, firstAllowed, personalities, closings, tiers, conditions, director, curated, openFace
    }

    /// A Lower Trestles wave: a right (the long performance wall) or a left (shorter, vertical off the takeoff, then the
    /// roundhouse section). The seed picks personality, tier, condition, closing and (without `heightMm`) the height in
    /// the 8-12 ft band. nil without `openFace.trestles`.
    public func trestles(seed: Int, right: Bool, heightMm: Int? = nil) -> Wave? {
        guard let T = openFace?.trestles else { return nil }
        let side = right ? T.right : T.left
        var rng = Prng(seed: UInt32(truncatingIfNeeded: Int32(truncatingIfNeeded: seed)) ^ hashStr(hashInit(), right ? "lowers:right" : "lowers:left"))
        let pid = WaveDesign.pickKey(&rng, WaveDesign.keys(side.personalities), side.personalities)!
        let tier = WaveDesign.pickKey(&rng, WaveDesign.keys(side.tiers), side.tiers)!
        let cond = WaveDesign.pickKey(&rng, WaveDesign.keys(T.conditions), T.conditions)!
        let close = WaveDesign.pickKey(&rng, WaveDesign.keys(side.closings), side.closings)!
        let h = clampi(heightMm ?? (rng.range(T.heightBand[0], T.heightBand[1]) / 100 * 100), T.heightBand[0], T.heightBand[1])
        let w = WaveDesign.compose(self, seed: seed, heightMm: h, tier: tier, condition: cond, personality: pid, closing: close,
                                   heightBand: [h, h])
        var o = Wave(breakId: T.breakId, heightMm: w.heightMm, lengthMm: w.lengthMm, startSurferMm: w.startSurferMm, startFoamMm: w.startFoamMm,
                     sections: w.sections, seed: w.seed)
        o.design = w.design
        return o
    }

    /// A free-movement prototype wave (A open face, B dynamic, C advanced) by id; nil if unknown.
    public func prototype(_ id: String, seed: Int? = nil) -> Wave? {
        guard let p = openFace?.prototypes[id] else { return nil }
        return WaveDesign.compose(self, seed: seed ?? p.seed, heightMm: p.heightMm, tier: p.tier, condition: p.condition, personality: p.personality, closing: "close_soft")
    }

    /// Loads wave_design.json and attaches the size range from breaks.json (default: the sibling file).
    public static func load(_ url: URL, breaks: URL? = nil) throws -> WaveDesignConfig {
        let D = try JSONDecoder().decode(WaveDesignConfig.self, from: Data(contentsOf: url))
        return try D.withBreaks(Data(contentsOf: breaks ?? url.deletingLastPathComponent().appendingPathComponent("breaks.json")))
    }

    /// The same config with heightMm taken from breaks.json's break (newport) generator.heightMm.
    public func withBreaks(_ breaksJSON: Data, breakId: String = "newport") throws -> WaveDesignConfig {
        struct Breaks: Decodable { struct B: Decodable { struct G: Decodable { let heightMm: [Int] }; let id: String; let generator: G? }; let breaks: [B] }
        guard let g = try JSONDecoder().decode(Breaks.self, from: breaksJSON).breaks.first(where: { $0.id == breakId })?.generator else {
            throw NSError(domain: "WaveDesign", code: 1, userInfo: [NSLocalizedDescriptionKey: "breaks.json has no generator for \(breakId)"])
        }
        var D = self
        D.heightMm = g.heightMm
        return D
    }
}

/// What a composed wave is, carried on the record (drawing, audio, analytics, replays).
public struct WaveDesignTag: Codable, Equatable {
    public let version: String
    public let personality: String
    public let tier: String
    public let condition: String
}

/// The tier and condition the director picked for a wave.
public struct WavePlan: Equatable {
    public let tier: String
    public let condition: String
    public init(tier: String, condition: String) { self.tier = tier; self.condition = condition }
}

public enum WaveDesign {
    public static let types = ["open_wall", "performance", "aerial", "hollow", "crumble", "fast", "shoulder"]
    public static let features: Set<String> = ["performance", "aerial", "hollow", "fast"]

    @inline(__always) static func round100(_ v: Int) -> Int { (v + 50) / 100 * 100 }

    /// Weighted pick over keys in the given order; zero weights skipped; nil when nothing can be picked.
    static func pickKey(_ rng: inout Prng, _ keys: [String], _ w: [String: Int]) -> String? {
        var total = 0
        for k in keys { total += w[k] ?? 0 }
        if total <= 0 { return nil }
        var r = rng.int(total)
        for k in keys { let v = w[k] ?? 0; if v <= 0 { continue }; if r < v { return k }; r -= v }
        return nil
    }
    /// Data-object keys sorted (the JavaScript reference walks them sorted too).
    @inline(__always) static func keys(_ d: [String: Int]) -> [String] { d.keys.filter { !$0.hasPrefix("_") }.sorted() }

    public static func personalityWeights(_ D: WaveDesignConfig, tier: String, condition: String, heightMm: Int) -> [String: Int] {
        guard let T = D.tiers[tier], let C = D.conditions[condition] else { return [:] }
        var out: [String: Int] = [:]
        for id in keys(T.personalities) {
            guard let P = D.personalities[id], P.tiers.contains(tier) else { continue }
            if let m = P.minHeightMm, heightMm < m { continue }
            let scale = C.personalityPermille[id] ?? 1000
            out[id] = idiv(T.personalities[id]! * scale, 100)
        }
        return out
    }

    static func hollowMin(_ D: WaveDesignConfig, _ C: WaveDesignConfig.Condition) -> Int { C.hollowMinMm ?? D.hollowMinMm }

    static func chainNext(_ D: WaveDesignConfig, _ rng: inout Prng, _ prev: String, _ T: WaveDesignConfig.Tier, _ C: WaveDesignConfig.Condition, _ h: Int, _ hollows: Int, _ maxHollow: Int) -> String {
        let row = D.chain[prev] ?? D.chain["open_wall"] ?? [:]
        var w: [String: Int] = [:]
        for k in types {
            var v = (row[k] ?? 0) * 100
            if k == "hollow" {
                v = idiv(idiv(v * C.hollowPermille, 1000) * (T.hollowPermille ?? 1000), 1000)
                if h < hollowMin(D, C) || hollows >= maxHollow { v = 0 }
            }
            w[k] = v
        }
        return pickKey(&rng, types, w) ?? "open_wall"
    }

    static func closingPick(_ D: WaveDesignConfig, _ rng: inout Prng, _ T: WaveDesignConfig.Tier, _ C: WaveDesignConfig.Condition) -> String {
        if let soft = C.closeSoftPermille ?? T.closeSoftPermille, soft != 0 { return rng.int(1000) < soft ? "close_soft" : "closeout" }
        return pickKey(&rng, keys(D.closings), D.closings) ?? "closeout"
    }

    static func layout(_ D: WaveDesignConfig, _ rng: inout Prng, _ pid: String, _ T: WaveDesignConfig.Tier, _ C: WaveDesignConfig.Condition, _ h: Int, _ closing: String?) -> [String] {
        guard let P = D.personalities[pid] else { return ["open_wall", "closeout"] }
        var out: [String] = []
        var hollows = 0
        for slot in P.slots {
            switch slot {
            case .close: out.append(closing ?? closingPick(D, &rng, T, C))
            case .type(let t): out.append(t)
            case .chain(let lo, let hi):
                let n = rng.range(lo, hi)
                for _ in 0..<n {
                    let t = chainNext(D, &rng, out.last ?? "open_wall", T, C, h, hollows, T.maxHollow)
                    if t == "hollow" { hollows += 1 }
                    out.append(t)
                }
            case .pick(let w, let opt):
                if let o = opt, rng.int(1000) >= o { continue }
                out.append(pickKey(&rng, keys(w), w) ?? "open_wall")
            }
        }
        return out
    }

    static func repair(_ D: WaveDesignConfig, _ types: [String], _ T: WaveDesignConfig.Tier, _ C: WaveDesignConfig.Condition, _ h: Int) -> [String] {
        var out = types
        let last = out.count - 1
        var hollows = 0
        for i in 0..<out.count {
            if i == last { break }
            var t = out[i]
            if t == "hollow" && (h < hollowMin(D, C) || hollows >= T.maxHollow) { t = D.replace["hollow"] ?? "performance" }
            if i == 0 && !(T.firstAllowed ?? D.firstAllowed).contains(t) { t = "open_wall" }   // tier may narrow it
            if i > 0 {
                let p = out[i - 1]
                for f in D.forbid where p == f[0] && t == f[1] { t = D.replace[f[1]] ?? "open_wall" }
                if t == p && t != "open_wall" { t = "open_wall" }
            }
            if i >= 2 && t == "open_wall" && out[i - 1] == "open_wall" && out[i - 2] == "open_wall" { t = "performance" }
            if t == "hollow" { hollows += 1 }
            out[i] = t
        }
        return out
    }

    static func pacePoints(_ D: WaveDesignConfig, _ rng: inout Prng, _ S: WaveDesignConfig.SectionDef, prevPeel: Int, peel: Int) -> [[Int]] {
        let start = clampi(idiv(prevPeel * 1024 + idiv(peel, 2), peel), 640, 1600)
        var keysQ: [[Int]]
        if S.pace == "barrel" {
            let k = rng.range(2, 3)
            keysQ = [[280, 1024]]
            var u = 280
            for j in 0..<k {
                let q = j % 2 == 0 ? rng.range(1075, 1140) : rng.range(930, 985)
                u += rng.range(90, 130); keysQ.append([u, q]); u += rng.range(90, 130); keysQ.append([u, q])
            }
            keysQ.append([1024, 1024])
        } else {
            keysQ = (D.pace[S.pace] ?? [[0, 1024], [1024, 1024]]).filter { $0[0] > 0 }
        }
        var out = [[0, start]]
        for k in keysQ {
            let p = k[0] < D.blendQ10 ? D.blendQ10 : k[0]
            if p > out[out.count - 1][0] { out.append([p, k[1]]) }
        }
        return out
    }

    /// The ridden wave's face height (waveHeight in wavedesign.mjs). Director waves: catch height x condition x tier, never
    /// below the tier's minHeightMm (owner 2026-12-10, larger waves). A fixed personality (curated waves) keeps its height.
    /// `band` [lo, hi] (a Career stop's waveMm): the catch range maps linearly onto the band (ordinary catches low, sets
    /// high); condition and tier multipliers don't apply.
    public static func waveHeight(_ D: WaveDesignConfig, _ h0: Int, _ T: WaveDesignConfig.Tier, _ C: WaveDesignConfig.Condition, band: [Int]?, fixed: Bool) -> Int {
        let H = D.heightMm
        if let b = band, b.count >= 2 {
            let lo = clampi(b[0], H[0], H[1]), hi = clampi(max(b[0], b[1]), lo, H[1])
            let t = clampi(h0, H[0], H[1]) - H[0]
            return clampi(round100(lo + idiv(t * (hi - lo), max(1, H[1] - H[0]))), lo, hi)
        }
        let h = clampi(round100(idiv(idiv(h0 * C.sizePermille, 1000) * T.heightPermille, 1000)), H[0], H[1])
        let f = T.minHeightMm ?? 0
        if fixed || f <= H[0] { return h }
        // The break's range squeezed onto [minHeightMm, top]: small catches ride at the floor, bigger ones keep their order.
        return clampi(round100(f + idiv((h - H[0]) * (H[1] - f), max(1, H[1] - H[0]))), f, H[1])
    }

    /// Composes a ride. `heightMm` is the catch record's face height (the condition and tier scale it); `peelPermille`
    /// the catch record's peel factor; `closeout` a catch record that shuts down (a short closer).
    public static func compose(_ D: WaveDesignConfig, seed: Int, heightMm: Int?, tier: String = "ordinary", condition: String = "clean_overhead",
                               personality: String? = nil, closing: String? = nil, peelPermille: Int? = nil, closeout: Bool = false,
                               heightBand: [Int]? = nil) -> Wave {
        let T = D.tiers[tier] ?? D.tiers["ordinary"]!
        let C = D.conditions[condition] ?? D.conditions["clean_overhead"]!
        let tierId = D.tiers[tier] == nil ? "ordinary" : tier, condId = D.conditions[condition] == nil ? "clean_overhead" : condition
        let s32 = UInt32(truncatingIfNeeded: Int32(truncatingIfNeeded: seed))
        var rng = Prng(seed: s32 ^ hashStr(hashInit(), "wd:" + condId + ":" + tierId))
        let h0 = heightMm ?? D.heightMm[0]
        let h = waveHeight(D, h0, T, C, band: heightBand, fixed: personality != nil)

        var pid = personality
        if pid == nil {
            let w = personalityWeights(D, tier: tierId, condition: condId, heightMm: h)
            pid = closeout ? "short_closer" : (pickKey(&rng, keys(w), w) ?? "mixed")
        }
        let types = repair(D, layout(D, &rng, pid!, T, C, h, closing), T, C, h)

        let lenScale = idiv(C.lengthPermille * T.lengthPermille, 1000)
        var ms = types.map { t -> Int in let S = D.sections[t]!; return idiv(rng.range(S.ms[0], S.ms[1]) * lenScale, 1000) }
        if pid != "short_closer" {
            let total = ms.reduce(0, +)
            let want = clampi(total, T.rideMs[0], T.rideMs[1])
            if want != total { for i in 0..<ms.count { ms[i] = max(D.minSectionMs, idiv(ms[i] * want, total)) } }
        }

        let base = idiv(idiv(keysAt(D.peelByWaveMm, h) * C.peelPermille, 1000) * (peelPermille ?? 1000), 1000)
        var sections: [WaveSection] = []
        var cursor = 0, prevPeel = 0
        for (i, t) in types.enumerated() {
            let S = D.sections[t]!
            let peel = round100(idiv(base * rng.range(S.peel[0], S.peel[1]), 1000))
            let len = max(4000, round100(idiv(peel * ms[i], 1000)))
            let pace = pacePoints(D, &rng, S, prevPeel: i == 0 ? peel : prevPeel, peel: peel)
            var barrel = 0
            if let b = S.barrelH { barrel = max(D.barrelMinMm, round100(idiv(idiv(h * rng.range(b[0], b[1]), 1000) * C.barrelPermille, 1000))) }
            let sw = S.barrelH != nil ? rng.range(26, 34) : rng.range(55, 72)
            sections.append(WaveSection(type: S.sim, startMm: cursor, lengthMm: len, peelMmps: peel, pace: pace, barrelMm: barrel,
                                        sweetMm: cursor + idiv(len * sw + 5000, 10000) * 100, design: t, liftQ10: S.liftQ10, powerQ10: S.powerQ10))
            cursor += len; prevPeel = peel
        }
        return Wave(breakId: "newport", heightMm: h, lengthMm: cursor, startSurferMm: D.startSurferMm, startFoamMm: 0, sections: sections,
                    seed: Int(Int32(truncatingIfNeeded: seed)), design: WaveDesignTag(version: D.version, personality: pid!, tier: tierId, condition: condId))
    }

    /// A curated wave by id (onboarding, comparisons, capture); nil for an unknown id.
    public static func curated(_ D: WaveDesignConfig, _ id: String) -> Wave? {
        guard let c = D.curated[id] else { return nil }
        return compose(D, seed: c.seed, heightMm: c.heightMm, tier: c.tier, condition: c.condition, personality: c.personality, closing: c.closing)
    }

    /// Planned ride time (ms) across a section: its length over its mean paced peel.
    public static func sectionMs(_ s: WaveSection) -> Int {
        var acc = 0
        let p = s.pace
        for i in 1..<p.count { acc += (p[i][0] - p[i - 1][0]) * (p[i][1] + p[i - 1][1]) }
        let meanQ10 = max(1, rdiv(acc, 2048))
        return rdiv(s.lengthMm * 1000 * 1024, s.peelMmps * meanQ10)
    }

    /// The section look (data) of a composed section, for the drawing; nil for records without a design type.
    public static func look(_ D: WaveDesignConfig, _ s: WaveSection) -> WaveDesignConfig.Look? { s.design.flatMap { D.sections[$0]?.look } }
}

/// Free Surf session pacing: which tier and Newport condition each wave gets. Deterministic from its seed.
public struct WaveDirector {
    public let cfg: WaveDesignConfig
    var rng: Prng
    public private(set) var waves = 0, since = 0, exceptional = 0
    public private(set) var condition: String
    var left = 0

    /// Keeps `condition` for the whole session (a Career stop's waveCondition).
    public let hold: Bool

    /// `holdCondition`: a Career session keeps `firstCondition` for every wave instead of rotating Newport's conditions.
    public init(cfg: WaveDesignConfig, seed: Int, firstCondition: String? = nil, holdCondition: Bool = false) {
        self.cfg = cfg
        rng = Prng(seed: UInt32(truncatingIfNeeded: Int32(truncatingIfNeeded: seed)) ^ hashStr(hashInit(), "wd:director"))
        condition = firstCondition ?? cfg.director.firstCondition
        hold = holdCondition && firstCondition.map { cfg.conditions[$0] != nil } == true
        left = rng.range(cfg.director.conditionWaves[0], cfg.director.conditionWaves[1])
    }

    /// The next wave's plan. `isSet`: the catch stream brought a set wave; `streakSet`: the streak's set-wave reward.
    public mutating func plan(isSet: Bool, streakSet: Bool) -> WavePlan {
        let G = cfg.director
        if left <= 0 && !hold {
            var w: [String: Int] = [:]
            for (k, c) in cfg.conditions where c.free > 0 { w[k] = c.free }
            w[condition] = 0
            condition = WaveDesign.pickKey(&rng, WaveDesign.keys(w), w) ?? G.firstCondition
            left = rng.range(G.conditionWaves[0], G.conditionWaves[1])
        }
        left -= 1
        waves += 1
        var tier = isSet || streakSet ? "set" : "ordinary"
        let roll = rng.int(1000)
        let chance = streakSet ? G.streakExceptionalPermille : G.exceptionalPermille
        let due = since + 1 >= G.pityWaves || (exceptional == 0 && waves >= G.firstExceptionalBy)
        if due || (tier == "set" && roll < chance) { tier = "exceptional" }
        if tier == "exceptional" { since = 0; exceptional += 1 } else { since += 1 }
        return WavePlan(tier: tier, condition: condition)
    }
}
