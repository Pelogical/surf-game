// Founder playtest 2026-12-10: the assisted top turn's camera choreography and its brief slowdown.
// While a top turn is set up the camera starts to come round; through the committed swing it zooms in, drops toward
// the water and swings shoreward, looking up at the surfer, then eases back to the chase camera during the recovery.
// The slowdown dips game time in the middle of the swing only. Both scale with the turn's power (FreeSim trPower).
// Presentation only: reads FreeState, never writes it. Numbers: data/maneuver_camera.json.
import Foundation
import SurfCore

public struct ManeuverCamTuning: Codable, Equatable {
    public var minEffect = 0.3, setupWeight = 0.45, inRate = 5.0, outRate = 1.8, holdAfterSwingQ = 0.35
    public var zoom = 0.32, back = 0.45, descend = 0.75, shore = 2.6, ahead = 0.9, lookUp = 0.55
    public var slowFromQ = 0.2, slowToQ = 0.85, slowAtWeak = 0.82, slowAtPowerful = 0.42
    /// Pocket in frame: the chase camera sits about 6.5 m (x the wave's size factor) behind the board, so white water
    /// further back than that is behind the lens. Past pocketFromWU (world units, 0.61 m) ahead of the white water the
    /// camera eases back pocketPull per unit, at most pocketMaxWU, so the breaking section stays at the edge of frame.
    public var pocketFromWU: Double? = nil, pocketPull: Double? = nil, pocketMaxWU: Double? = nil
    public init() {}
    public static func load(_ data: Data) throws -> ManeuverCamTuning { try JSONDecoder().decode(ManeuverCamTuning.self, from: data) }
}

public struct ManeuverCam {
    public var tuning: ManeuverCamTuning
    /// Off: no camera move and no slowdown (the A/B switch).
    public var enabled = true
    /// The camera blend toward the maneuver shot, 0..1 (already scaled by power).
    public private(set) var weight = 0.0
    /// Game seconds per real second the maneuver asks for (1 = none).
    public private(set) var timeScale = 1.0
    /// The power of the turn being shown, 0..1.
    public private(set) var power = 0.0
    public init(tuning: ManeuverCamTuning = ManeuverCamTuning()) { self.tuning = tuning }

    public mutating func reset() { weight = 0; timeScale = 1; power = 0 }

    static func smooth(_ x: Double) -> Double { let k = min(1, max(0, x)); return k * k * (3 - 2 * k) }

    /// Is this an assisted top turn (FreeSim top turn = trick code 2, committed with the assist)?
    static func assistedTurn(_ st: FreeState) -> Bool { st.mode == .move && st.trKind == 2 && st.trAssist != 0 && st.trSwing > 0 }

    /// One drawn frame of `dt` real seconds.
    public mutating func update(_ st: FreeState, dt: Double) {
        let T = tuning
        var target = 0.0
        timeScale = 1
        guard enabled else { weight = 0; return }
        if st.setupT > 0 && st.mode == .ride {
            power = max(power, 0.5)
            target = T.setupWeight
        } else if Self.assistedTurn(st) {
            power = Double(st.trPower) / 1024
            let u = Double(st.trT) / Double(st.trSwing)
            if u <= 1 + T.holdAfterSwingQ { target = 1 }
            // The slowdown: a sine bump across the middle of the swing.
            if u > T.slowFromQ && u < T.slowToQ {
                let k = sin(Double.pi * (u - T.slowFromQ) / (T.slowToQ - T.slowFromQ))
                let low = T.slowAtWeak + (T.slowAtPowerful - T.slowAtWeak) * power
                timeScale = 1 - (1 - low) * k
            }
        }
        let scale = T.minEffect + (1 - T.minEffect) * power
        let goal = target * scale
        let rate = goal > weight ? T.inRate : T.outRate
        weight += (goal - weight) * min(1, dt * rate)
        if weight < 0.001 && goal == 0 { weight = 0; power = 0 }
    }
}
