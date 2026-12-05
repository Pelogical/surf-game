// What a rules event feels and looks like: a haptic and a small camera push. Presentation only: it reads
// events and never writes the simulation. Numbers are in data/presentation.json.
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
    let foamWarning: FoamWarning
    struct Finish: Decodable { let durationMs: Int }
    let finish: Finish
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

    func play(_ cue: Feedback.Cue) {
        generators[cue.style]?.impactOccurred(intensity: CGFloat(cue.strength))
        generators[cue.style]?.prepare()
    }
}
