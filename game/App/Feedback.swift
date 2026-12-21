// What a rules event feels and looks like: a haptic and a small camera push. Presentation only: it reads
// events and never writes the simulation. Numbers are in data/presentation.json.
import CoreHaptics
import SurfCore
import UIKit

struct Presentation: Decodable {
    struct Haptics: Decodable {
        let tierStrengthMilli: [Int]
        let tierStyle: [String]
        let airExtraMilli, floaterStrengthMilli: Int
    }
    struct Camera: Decodable {
        let tierZoomMilli: [Int]
        let durationMs: Int
    }
    struct Beat: Decodable { let atMs, strengthMilli: Int; let style: String }
    struct Fall: Decodable { let durationMs: Int; let beats: [Beat] }
    struct Wipeouts: Decodable { let overTop, whiteWater: Fall }
    struct Spray: Decodable {
        let minPeakHQ10, lifeMs: Int
        let tierCount, tierSpeedMmps, tierSizeMm: [Int]
        let floaterCount, floaterEveryTicks: Int
    }
    struct Rider: Decodable {
        let variant: String
        let ramps: [String: [String]]
        let bodyHeightM: Double
        let timingMs: [String: Int]
    }
    /// The riding camera (WaveRenderer). Fractions of the 216 x 384 camera frame, metres and radians.
    struct RidingCamera: Decodable {
        let distM, refDepthM, yaw, centreX, horizon, followX, baseX, followY, baseYM: Double
    }
    /// Foam flecks at the bottom edge while the white water closes in off screen.
    struct FoamWarning: Decodable {
        let startGapM, fullGapM: Double
        let maxRows: Int

        /// Art-pixel rows of flecks for a gap (metres from the rider back to the foam front).
        func rows(gapM: Double) -> Int {
            let r = (Double(maxRows) * (startGapM - gapM) / (startGapM - fullGapM)).rounded()
            return Int(min(Double(maxRows), max(0, r)))
        }
    }
    let haptics: Haptics
    let camera: Camera
    let wipeout: Wipeouts
    let spray: Spray
    let rider: Rider
    let ridingCamera: RidingCamera
    /// The side-on camera (owner 2026-12-20: side view with a slight down-the-line angle). Its own frame (landscape),
    /// its own camera numbers, and how much taller the face is drawn than in the behind-the-rider view. Optional so
    /// older presentation files still load.
    struct SideView: Decodable {
        let frameW, frameH, faceScale: Double
        let camera: RidingCamera
        /// Look pass 2026-12-21: the drawn face is drawn as is up to `fromM` and eases toward `toM` above it, so big
        /// records never fill the screen. Optional (nil: no cap).
        struct FaceCap: Decodable { let fromM, toM: Double }
        let faceCap: FaceCap?
        /// Look pass 2026-12-21 (owner: classic indie arcade): the side view's own face, lip and hollow colours and the
        /// far sea's lightened blues, all on the waveArt palette. Optional (nil: the behind view's colours).
        struct Art: Decodable {
            let bands: [String]
            let bandTops: [Double]
            let ribTones: [String]
            let foot: [String]
            let shadowTopH: Double
            let lipSheet: [String]
            let hollow: [String]
            let crestOutline: Bool
            let wakeLifeS: Double
            let backdropMap: [String: String]
        }
        let art: Art?

        /// The face as drawn: `raw` metres up to `fromM`, then easing toward `toM` (never above it).
        func drawnFace(_ raw: Double) -> Double {
            guard let c = faceCap, c.toM > c.fromM, raw > c.fromM else { return raw }
            let span = c.toM - c.fromM
            return c.fromM + span * (1 - exp(-(raw - c.fromM) / span))
        }
    }
    let sideView: SideView?
    let foamWarning: FoamWarning
    struct Finish: Decodable { let durationMs: Int }
    let finish: Finish

    /// Sprint A: the barrel view and the moment around it (BarrelRenderer, GameScene).
    struct Barrel: Decodable {
        struct SweetDeg: Decodable { let atMm, deg, maxAtMm, maxDeg: Int }
        struct Colors: Decodable {
            let wall, ceiling, exit, sky, flats: [String]
            let rib, ribDark, flatsGlint, foot, lane, tell, white: String
        }
        struct View: Decodable {
            let ringRadiusPx, surferX, surferY, cameraFollow: Double
            let foldMinDeg, foldMaxDeg, footDeg, footBlendPx, edgePx, exitRadiusPx, exitMinPx: Double
            let ribsPerRing, ribSpeedMmps, foamBallMaxPx, sprayPerSecond, sprayLifeMs: Double
            let laneDots: Int
            /// The water rushing up the wall (game-2.3.0 surges): streaks climb from the foot toward the lip at
            /// rushDegPerS when the updraft is rushRefHQ10PerS, faster or slower with the pull; rushStreakDeg apart.
            /// Nil: no streaks.
            let rushDegPerS: Double?, rushStreakDeg: Double?, rushRefHQ10PerS: Double?
        }
        struct Swing: Decodable { let inMs, outMs: Int }
        struct Tell: Decodable { let leadMs, lines, standPx, whitenAtQ10: Int; let lipLine: [[Double]] }
        struct Pot: Decodable { let countUpMs, bankHoldMs, lostHoldMs, fallMs: Int }
        struct Exit: Decodable { let sprayMs, pauseMs: Int }
        let profileDegByHQ10: [[Int]]
        let sweetDeg: SweetDeg
        let boardNoseDownDeg: Int
        let colors: Colors
        let view: View
        let swing: Swing
        let tell: Tell
        let pot: Pot
        let exit: Exit

        /// Degrees round the barrel (from straight down, toward the wall) of a height on the face, h in Q10.
        func profileDeg(hQ10: Double) -> Double {
            let k = profileDegByHQ10
            if hQ10 <= Double(k[0][0]) { return Double(k[0][1]) }
            for i in 1..<k.count where hQ10 <= Double(k[i][0]) {
                let a = k[i - 1], b = k[i], t = (hQ10 - Double(a[0])) / Double(b[0] - a[0])
                return Double(a[1]) + (Double(b[1]) - Double(a[1])) * t
            }
            return Double(k[k.count - 1][1])
        }
    }
    struct BarrelHaptics: Decodable {
        struct Level: Decodable { let intensity, sharpness: Double }
        struct Texture: Decodable { let intensity, sharpness, edgeIntensity, edgeSharpness: Double }
        struct Hit: Decodable { let atMs: Int; let intensity, sharpness: Double }
        struct Ticks: Decodable { let count: Int; let fromStrength, toStrength: Double }
        let texture: Texture
        let pullIn: Level
        let exit: [Hit]
        let fall: Level
        let tellTicks: Ticks
    }
    struct SlowMotion: Decodable { let scale: Double; let easeInMs, maxHoldMs, easeOutMs: Int }
    let barrel: Barrel
    let barrelHaptics: BarrelHaptics
    let slowMotion: SlowMotion
}

enum Feedback {
    enum Style: String { case light, medium, heavy }
    struct Cue: Equatable {
        let strength: Double        // 0...1
        let style: Style
        let zoom: Double            // extra scale at the moment of the hit
    }

    /// `air` says the landed trick was an air (the event that scores it looks like any other).
    static func cue(for e: FreeEvent, air: Bool, tuning: Presentation) -> Cue? {
        let h = tuning.haptics
        if e.name == "floater" {
            // light, as it starts; nothing more when it comes off
            return e.type == "trick_started" ? Cue(strength: Double(h.floaterStrengthMilli) / 1000, style: .light, zoom: 0) : nil
        }
        guard e.type == "trick_scored" else { return nil }
        let tier = max(0, min(h.tierStrengthMilli.count - 1, e.tier))
        let strength = Double(h.tierStrengthMilli[tier] + (air ? h.airExtraMilli : 0)) / 1000
        return Cue(strength: min(1, strength), style: Style(rawValue: h.tierStyle[tier]) ?? .medium,
                   zoom: Double(tuning.camera.tierZoomMilli[tier]) / 1000)
    }
}

/// A short zoom that starts at full strength and eases out.
struct CameraKick {
    private var zoom = 0.0, duration = 0.0, left = 0.0

    var scale: Double {
        guard left > 0, duration > 0 else { return 1 }
        let k = left / duration
        return 1 + zoom * k * k
    }

    mutating func hit(zoom: Double, duration: Double) {
        guard zoom > 0 else { return }
        self.zoom = zoom
        self.duration = duration
        left = duration
    }

    mutating func advance(_ dt: Double) { left = max(0, left - dt) }
}

/// The phone's impact generators, one per weight.
final class Haptics {
    private var generators: [Feedback.Style: UIImpactFeedbackGenerator] = [:]

    init(view: UIView) {
        for (style, weight) in [(Feedback.Style.light, UIImpactFeedbackGenerator.FeedbackStyle.light), (.medium, .medium), (.heavy, .heavy)] {
            if #available(iOS 17.5, *) {
                generators[style] = UIImpactFeedbackGenerator(style: weight, view: view)
            } else {
                generators[style] = UIImpactFeedbackGenerator(style: weight)
            }
        }
    }

    /// Wakes the engine so the next hit is not late.
    func prepare() { generators.values.forEach { $0.prepare() } }

    /// The player's haptics setting (GameScene sets it every frame).
    var enabled = true

    func play(_ cue: Feedback.Cue) {
        guard enabled else { return }
        generators[cue.style]?.impactOccurred(intensity: CGFloat(cue.strength))
        generators[cue.style]?.prepare()
    }
}

/// The barrel's haptics (sprint A): a continuous low texture while covered that rises and sharpens near either band
/// edge, and transients for the lip landing over (pull-in), the exit and a fall. Core Haptics where the phone has it;
/// otherwise the impact taps above. Every number is in data/presentation.json "barrelHaptics".
final class BarrelHaptics {
    let tuning: Presentation.BarrelHaptics
    /// One switch for all of it. The app has no haptics setting yet; a setting would set this.
    var enabled = true
    private let taps: Haptics?
    private var engine: CHHapticEngine?
    private var texture: CHHapticAdvancedPatternPlayer?
    private var lastTapEdge = -1.0

    init(tuning: Presentation.BarrelHaptics, taps: Haptics?) {
        self.tuning = tuning
        self.taps = taps
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let e = try? CHHapticEngine() else { return }
        e.isAutoShutdownEnabled = true
        e.resetHandler = { [weak self] in try? self?.engine?.start(); self?.texture = nil }
        engine = e
    }

    /// Core Haptics is there (false on the simulator and older phones: the taps stand in).
    var rich: Bool { engine != nil }

    /// The texture at `edge` 0 (on the sweet line) ... 1 (at or past a band edge): (intensity, sharpness).
    static func textureLevel(_ t: Presentation.BarrelHaptics.Texture, edge: Double) -> (intensity: Double, sharpness: Double) {
        let k = min(1, max(0, edge)), e = k * k
        return (t.intensity + (t.edgeIntensity - t.intensity) * e, t.sharpness + (t.edgeSharpness - t.sharpness) * e)
    }

    func startTexture() {
        guard enabled, let e = engine, texture == nil else { return }
        let ev = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0)], relativeTime: 0, duration: 30)
        do {
            try e.start()
            let p = try e.makeAdvancedPlayer(with: CHHapticPattern(events: [ev], parameters: []))
            p.loopEnabled = true
            try p.start(atTime: CHHapticTimeImmediate)
            texture = p
            setEdge(0)
        } catch { texture = nil }
    }

    /// Called every frame while covered. `depth` 0...1 (tubeView depthQ10): the rumble grows deeper in the tube.
    func setEdge(_ edge: Double, depth: Double = 0) {
        guard enabled else { return }
        var l = Self.textureLevel(tuning.texture, edge: edge)
        l.intensity = min(1, l.intensity * (0.8 + 0.35 * max(0, min(1, depth))))
        if let p = texture {
            try? p.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: Float(l.intensity), relativeTime: 0),
                                   CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: Float(l.sharpness), relativeTime: 0)], atTime: CHHapticTimeImmediate)
        } else if engine == nil, edge >= 0.75, lastTapEdge < 0.75 {
            // Without Core Haptics: one light tap each time the rider comes near an edge.
            taps?.play(Feedback.Cue(strength: l.intensity, style: .light, zoom: 0))
        }
        lastTapEdge = edge
    }

    func stopTexture() {
        try? texture?.stop(atTime: CHHapticTimeImmediate)
        texture = nil
        lastTapEdge = -1
    }

    private func transients(_ hits: [Presentation.BarrelHaptics.Hit], fallback: Feedback.Style) {
        guard enabled else { return }
        if let e = engine {
            let evs = hits.map { CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float($0.intensity)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float($0.sharpness))], relativeTime: Double($0.atMs) / 1000) }
            if (try? e.start()) != nil, let p = try? e.makePlayer(with: CHHapticPattern(events: evs, parameters: [])) {
                try? p.start(atTime: CHHapticTimeImmediate)
                return
            }
        }
        if let first = hits.first { taps?.play(Feedback.Cue(strength: first.intensity, style: fallback, zoom: 0)) }
    }

    func pullIn() { transients([.init(atMs: 0, intensity: tuning.pullIn.intensity, sharpness: tuning.pullIn.sharpness)], fallback: .heavy) }
    func exit() { stopTexture(); transients(tuning.exit, fallback: .heavy) }
    func fall() { stopTexture(); transients([.init(atMs: 0, intensity: tuning.fall.intensity, sharpness: tuning.fall.sharpness)], fallback: .heavy) }
    /// Tell tick `i` of `tuning.tellTicks.count`: light, building.
    func tellTick(_ i: Int) {
        guard enabled else { return }
        let t = tuning.tellTicks, k = t.count > 1 ? Double(i) / Double(t.count - 1) : 1
        taps?.play(Feedback.Cue(strength: t.fromStrength + (t.toStrength - t.fromStrength) * k, style: .light, zoom: 0))
    }
}
