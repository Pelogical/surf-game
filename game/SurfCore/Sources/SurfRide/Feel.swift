// Game feel (WS04): one gameplay moment drives every feedback channel. The rules (FreeSim) emit events; FeelDirector
// turns each into a FeelBeat with a power 0..1 (tier, speed, wave size, momentum), and each beat into one coordinated
// FeelResponse: a camera punch, a spray burst, sounds with a little variation, at most one haptic, and how loud the HUD
// pop should be. The app plays the response and nothing else triggers ride feedback, so a big turn is one physical,
// visual, audible and tactile event, and a small correction is quiet on every channel. Numbers: data/feel.json.
// Presentation only: reads the rules, never writes them.
import Foundation
import SurfCore

public struct FeelTuning: Decodable {
    public struct Power: Decodable {
        public struct Ref: Decodable { public let small, big: Int }
        public let tierWeight, speedWeight, waveWeight, momentumWeight: Double
        public let waveRefMm: Ref
    }
    public struct RailEngage: Decodable { public let sfx: String; public let gain: [Double]; public let haptic: String; public let hapticFromPower: Double; public let intensity: [Double] }
    public struct Fan: Decodable { public let count: [Double]; public let minPower: Double }
    public struct Release: Decodable { public let gain, intensity, zoom: [Double]; public let zoomFromPower, shakeFromPower, shake, seconds: Double }
    public struct Turn: Decodable { public let railEngage: RailEngage; public let fan: Fan; public let release: Release }
    public struct Launch: Decodable { public let gain, intensity, lip: [Double] }
    public struct Land: Decodable { public let gain, intensity, zoom, shake: [Double]; public let seconds: Double; public let splash: [Double] }
    public struct Air: Decodable { public let launch: Launch; public let land: Land }
    public struct Pump: Decodable { public let strokeGain, strokeIntensity, onIntensity: Double }
    public struct Momentum: Decodable { public let milestones: [Double]; public let rearmBelow: Double; public let intensity: [Double] }
    public struct Barrel: Decodable { public let enterGain, exitGain, exitZoom, exitSeconds: Double }
    public struct KickOut: Decodable { public let gain, intensity: Double }
    public struct Haptics: Decodable { public let gapMs: Double }
    public struct Pops: Decodable { public let bigAddedMilli, smallAddedMilli: Int; public let fadeMs: [Double] }
    public struct Variation: Decodable { public let rate: [Double] }
    public struct Spray: Decodable { public let maxParticles: Int; public let weakTurnLoad: Double }
    public let power: Power
    public let turn: Turn
    public let air: Air
    public let pump: Pump
    public let momentum: Momentum
    public let barrel: Barrel
    public let kickOut: KickOut
    public let haptics: Haptics
    public let pops: Pops
    public let variation: Variation
    public let spray: Spray

    public static func load(_ data: Data) throws -> FeelTuning { try JSONDecoder().decode(FeelTuning.self, from: data) }
}

/// One moment of the ride, as every channel sees it.
public struct FeelBeat: Equatable {
    public enum Kind: String, CaseIterable {
        case railEngage, whip, turnRelease, snapRelease, carveRelease, floater
        case airLaunch, airLand
        case pumpOn, pumpStroke, momentumMilestone
        case barrelEnter, barrelExit, barrelFall
        case wipeout, kickOut
    }
    public var kind: Kind
    /// How big the moment is, 0..1.
    public var power: Double
    public var tier: Int
    public var name = ""
    /// For a wipeout: the white water got them (else over the top / the lip).
    public var foam = false
    public init(kind: Kind, power: Double, tier: Int = 0, name: String = "", foam: Bool = false) {
        self.kind = kind; self.power = power; self.tier = tier; self.name = name; self.foam = foam
    }
}

/// What a beat does on each channel.
public struct FeelResponse: Equatable {
    public struct Sound: Equatable { public var id: String; public var gain: Double; public var rate: Double }
    public struct Haptic: Equatable { public var id: String; public var intensity: Double }
    public struct Camera: Equatable { public var zoom: Double; public var shake: Double; public var seconds: Double }
    public enum SprayKind: Equatable { case fan, lip, landing }
    public struct Spray: Equatable { public var kind: SprayKind; public var count: Int; public var power: Double }
    public var sounds: [Sound] = []
    public var haptic: Haptic? = nil
    public var camera: Camera? = nil
    public var spray: Spray? = nil
    public init() {}
}

public struct FeelDirector {
    public let tuning: FeelTuning
    /// Last momentum milestone reached (index into tuning.momentum.milestones), -1 = none since it last dropped.
    public private(set) var milestone = -1
    /// The air in progress: its launch power, so the landing matches it.
    private var airPower = 0.0
    private var lastHapticMs = -1e9, lastHapticIntensity = 0.0
    private var clockMs = 0.0
    private var wobble: UInt64 = 0x9E3779B9

    public init(tuning: FeelTuning) { self.tuning = tuning }

    public mutating func reset() { turnPower = nil; milestone = -1; airPower = 0; lastHapticMs = -1e9; lastHapticIntensity = 0; clockMs = 0 }

    // MARK: power

    /// 0..1 from the trick tier (0...3), speed against the board's cap, the wave's size and the momentum reserve.
    public func power(tier: Int, speedMmps: Int, vCapMmps: Int, waveMm: Int, momentum: Double) -> Double {
        let p = tuning.power
        let t = Double(max(0, min(3, tier))) / 3
        let v = vCapMmps > 0 ? min(1, max(0, Double(speedMmps) / Double(vCapMmps))) : 0
        let w = min(1, max(0, Double(waveMm - p.waveRefMm.small) / Double(max(1, p.waveRefMm.big - p.waveRefMm.small))))
        let m = min(1, max(0, momentum))
        return min(1, max(0, p.tierWeight * t + p.speedWeight * v + p.waveWeight * w + p.momentumWeight * m))
    }

    // MARK: events -> beats

    /// The beats one rules event makes. `momentum` is the reserve 0..1 (st.mom / 65536 when rhythm pumping is on).
    public mutating func beats(for e: FreeEvent, speedMmps: Int, vCapMmps: Int, waveMm: Int, momentum: Double) -> [FeelBeat] {
        // An assisted top turn carries its own power (FreeSim trPower: speed, approach, reach used at the lip); it leads
        // the mix for that turn so a weak turn is subtle on every channel and a powerful one spectacular.
        func pw(_ tier: Int) -> Double {
            let base = power(tier: tier, speedMmps: speedMmps, vCapMmps: vCapMmps, waveMm: waveMm, momentum: momentum)
            return turnPower.map { min(1, max(0, 0.35 * base + 0.65 * $0)) } ?? base
        }
        switch e.type {
        case "trick_started":
            if e.name == "floater" { turnPower = nil; return [FeelBeat(kind: .floater, power: pw(0), name: e.name)] }
            turnPower = e.values["powerQ10"].map { Double($0) / 1024 }
            return [FeelBeat(kind: .railEngage, power: pw(e.tier), tier: e.tier, name: e.name)]
        case "trick_hit":
            return [FeelBeat(kind: .whip, power: pw(e.tier), tier: e.tier, name: e.name)]
        case "air_started":
            airPower = pw(e.tier)
            return [FeelBeat(kind: .airLaunch, power: airPower, tier: e.tier, name: e.name)]
        case "air_landed":
            return [FeelBeat(kind: .airLand, power: max(airPower, pw(0)), name: e.text)]
        case "trick_scored":
            if e.name == "floater" { return [] }
            let k: FeelBeat.Kind = e.name.contains("carve") || e.name.contains("gouge") ? .carveRelease
                : e.name == "snap" || e.name.contains("hack") ? .snapRelease : .turnRelease
            // Air scores arrive with air_landed, which already made the landing beat.
            if airPower > 0 && airIds.contains(e.name) { airPower = 0; return [] }
            defer { turnPower = nil }
            return [FeelBeat(kind: k, power: pw(e.tier), tier: e.tier, name: e.name)]
        case "pump_on": return [FeelBeat(kind: .pumpOn, power: 0.4)]
        case "pump_stroke" where e.values["on"] == 1 && e.values["bottom"] == 1: return [FeelBeat(kind: .pumpStroke, power: 0.3)]
        case "pump": return [FeelBeat(kind: .pumpStroke, power: 0.5)]
        case "tube_entered": return [FeelBeat(kind: .barrelEnter, power: 1)]
        case "tube_exited": return [FeelBeat(kind: .barrelExit, power: 1)]
        case "tube_fall": return [FeelBeat(kind: .barrelFall, power: 1)]
        case "fell": return [FeelBeat(kind: .wipeout, power: 1, foam: e.text.contains("foam"))]
        default: return []
        }
    }

    /// The committed assisted turn's power (0..1), from its trick_started until it scores.
    public private(set) var turnPower: Double? = nil

    /// Air names the scoring event uses (data/free.json air.names; the app sets them from the loaded rules).
    public var airIds: Set<String> = ["pop", "air", "big spin"]

    /// Once per frame: momentum milestones (a light pulse as the reserve passes each mark, re-armed after it drains).
    public mutating func frame(momentum: Double, riding: Bool, dtMs: Double) -> [FeelBeat] {
        clockMs += dtMs
        guard riding else { return [] }
        let marks = tuning.momentum.milestones
        if momentum < tuning.momentum.rearmBelow { milestone = -1 }
        var out: [FeelBeat] = []
        while milestone + 1 < marks.count && momentum >= marks[milestone + 1] {
            milestone += 1
            out.append(FeelBeat(kind: .momentumMilestone, power: marks[milestone], tier: milestone))
        }
        return out
    }

    // MARK: beats -> response

    private func lerp(_ r: [Double], _ k: Double) -> Double { r.count < 2 ? (r.first ?? 0) : r[0] + (r[1] - r[0]) * min(1, max(0, k)) }

    private mutating func rate() -> Double {
        wobble = wobble &* 6364136223846793005 &+ 1442695040888963407
        let u = Double((wobble >> 33) & 0xFFFF) / 65535
        return lerp(tuning.variation.rate, u)
    }

    /// The response to one beat. Haptics are thinned here: inside the gap after a stronger haptic a weaker one is dropped.
    public mutating func response(for b: FeelBeat) -> FeelResponse {
        var r = FeelResponse()
        let p = b.power, T = tuning
        switch b.kind {
        case .railEngage:
            let e = T.turn.railEngage
            r.sounds = [.init(id: e.sfx, gain: lerp(e.gain, p), rate: rate())]
            if p >= e.hapticFromPower { r.haptic = .init(id: e.haptic, intensity: lerp(e.intensity, p)) }
        case .whip:
            if p >= T.turn.fan.minPower { r.spray = .init(kind: .fan, count: Int(lerp(T.turn.fan.count, p).rounded()), power: p) }
        case .turnRelease, .snapRelease, .carveRelease:
            let e = T.turn.release, tier = max(0, min(3, b.tier))
            let id: String, hap: String
            switch b.kind {
            case .snapRelease: id = "snap"; hap = "snap_hit"
            case .carveRelease: id = tier >= 2 ? "carve_spray_large" : "carve_spray_medium"; hap = "power_carve"
            default: id = ["carve_spray_small", "carve_spray_medium", "carve_spray_large", "carve_spray_large"][tier]; hap = "turn_end_t\(tier)"
            }
            r.sounds = [.init(id: id, gain: lerp(e.gain, p), rate: rate())]
            r.haptic = .init(id: hap, intensity: lerp(e.intensity, p))
            if p >= e.zoomFromPower {
                let k = (p - e.zoomFromPower) / max(0.01, 1 - e.zoomFromPower)
                r.camera = .init(zoom: lerp(e.zoom, k), shake: p >= e.shakeFromPower ? e.shake * (p - e.shakeFromPower) / max(0.01, 1 - e.shakeFromPower) : 0, seconds: e.seconds)
            }
        case .floater:
            r.sounds = [.init(id: "floater_slide", gain: 0.8, rate: rate())]
            r.haptic = .init(id: "floater", intensity: 0.6)
        case .airLaunch:
            let e = T.air.launch
            r.sounds = [.init(id: "air_whoosh", gain: lerp(e.gain, p), rate: rate())]
            r.haptic = .init(id: "air_takeoff", intensity: lerp(e.intensity, p))
            r.spray = .init(kind: .lip, count: Int(lerp(e.lip, p).rounded()), power: p)
        case .airLand:
            let e = T.air.land
            r.sounds = [.init(id: p > 0.7 ? "landing_heavy" : "landing", gain: lerp(e.gain, p), rate: rate())]
            r.haptic = .init(id: "air_land_clean", intensity: lerp(e.intensity, p))
            r.camera = .init(zoom: lerp(e.zoom, p), shake: lerp(e.shake, p), seconds: e.seconds)
            r.spray = .init(kind: .landing, count: Int(lerp(e.splash, p).rounded()), power: p)
        case .pumpOn:
            r.haptic = .init(id: "pump_on", intensity: T.pump.onIntensity)
        case .pumpStroke:
            r.sounds = [.init(id: "pump", gain: T.pump.strokeGain, rate: rate())]
            r.haptic = .init(id: "pump", intensity: T.pump.strokeIntensity)
        case .momentumMilestone:
            r.haptic = .init(id: "momentum_up", intensity: lerp(T.momentum.intensity, Double(b.tier)))
        case .barrelEnter:
            // The barrel's haptics (pull-in hit, texture, exit, fall) belong to BarrelHaptics in the app: sound only here.
            r.sounds = [.init(id: "barrel_enter", gain: T.barrel.enterGain, rate: 1)]
        case .barrelExit:
            r.sounds = [.init(id: "barrel_exit_spit", gain: T.barrel.exitGain, rate: rate())]
            r.camera = .init(zoom: T.barrel.exitZoom, shake: 0, seconds: T.barrel.exitSeconds)
        case .barrelFall:
            r.sounds = [.init(id: "wave_crash_large", gain: 1, rate: rate())]
        case .wipeout:
            r.sounds = [.init(id: "wipeout", gain: 1, rate: rate())]
            r.haptic = .init(id: b.foam ? "wipeout_whitewater" : "wipeout_over_top", intensity: 1)
        case .kickOut:
            r.sounds = [.init(id: "kick_out", gain: T.kickOut.gain, rate: rate())]
            r.haptic = .init(id: "kick_out", intensity: T.kickOut.intensity)
        }
        if let h = r.haptic {
            if clockMs - lastHapticMs < T.haptics.gapMs && h.intensity < lastHapticIntensity { r.haptic = nil }
            else { lastHapticMs = clockMs; lastHapticIntensity = h.intensity }
        }
        return r
    }

    /// How loud the HUD pop for a judged move is: 0 small, 1 normal, 2 big.
    public func popRank(addedMilli: Int, tier: Int = 0) -> Int {
        if addedMilli >= tuning.pops.bigAddedMilli || tier >= 3 { return 2 }
        return addedMilli >= tuning.pops.smallAddedMilli ? 1 : 0
    }

    /// Every sound and haptic id a response can name (checked against the production manifests by a test).
    public static let allSounds: Set<String> = ["rail_engage", "snap", "carve_spray_small", "carve_spray_medium", "carve_spray_large",
        "floater_slide", "air_whoosh", "landing", "landing_heavy", "pump", "barrel_enter", "barrel_exit_spit", "wave_crash_large",
        "wipeout", "kick_out"]
    public static let allHaptics: Set<String> = ["rail_engage", "snap_hit", "power_carve", "turn_end_t0", "turn_end_t1", "turn_end_t2",
        "turn_end_t3", "floater", "air_takeoff", "air_land_clean", "pump_on", "pump", "momentum_up", "wipeout_whitewater",
        "wipeout_over_top", "kick_out"]
}
