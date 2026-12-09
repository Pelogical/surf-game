// Wave-dependent pacing (Jack 2026-12-09, "Wave Pacing and Dynamic Cinematic Camera"): a ride starts relaxed and
// small waves stay slow and forgiving; bigger, steeper, more powerful and faster-peeling sections ask for faster
// reactions. Wave height alone never sets the pace. Each section of the wave gets an intensity 0..1024 from its
// size, power, steepness (lip) and how fast it peels for its size; the rules ease toward the intensity of the
// section that is breaking, and the pocket drive (lead ahead of the white water, how quickly it closes a gap, how hard
// it may accelerate) and the board's acceleration on the face follow it. Peel speed itself is the wave's (the
// composer's peelByWaveMm and section peel, data/wave_design.json); forward drive, board speed and the momentum
// reserve stay separate quantities. Integer-only like the rest of the rules. Data: data/free.json `pacing`.
// Only with FreeOptions.pacing (and the pocket drive) on; off = the rules exactly as before.
import Foundation

extension FreeData {
    public struct Pacing: Codable {
        /// Intensity inputs: each is mapped linearly from [lo, hi] onto 0..1024, then weighted (weights sum 1024).
        public let sizeMm: [Int], sizeWeight: Int
        public let powerQ10: [Int], powerWeight: Int
        public let lipQ10: [Int], lipWeight: Int
        /// Peel speed against the reference for the wave's size: faster than expected = a more intense section.
        public let peelRefByWaveMm: [[Int]], peelSpanQ10: Int, peelWeight: Int
        /// How quickly the ride's intensity follows the breaking section (ms for a full step), so drive changes at a
        /// section seam take about this long and never snap.
        public let easeMs: Int
        /// The ride opens relaxed: intensity is capped at openCapQ10 for openMs after the takeoff, rising after it.
        public let openMs: Int, openCapQ10: Int
        /// By intensity (Q10): the comfortable lead ahead of the white water, the drive's time constant, its acceleration
        /// cap, and the board's acceleration on the face (gravity's share of dropping and climbing, Q10).
        public let leadMmByIntensity: [[Int]]
        public let tauMsByIntensity: [[Int]]
        public let maxAccMmps2ByIntensity: [[Int]]
        public let boardAccQ10ByIntensity: [[Int]]
    }
}

public enum Pacing {
    @inline(__always) static func ramp(_ v: Int, _ r: [Int]) -> Int {
        guard r.count == 2, r[1] != r[0] else { return 0 }
        return clampi(idiv((v - r[0]) * Q10, r[1] - r[0]), 0, Q10)
    }

    /// A section's intensity, 0..1024.
    public static func intensity(_ P: FreeData.Pacing, waveMm: Int, powerQ10: Int, lipQ10: Int, peelMmps: Int) -> Int {
        let ref = max(1, keysAt(P.peelRefByWaveMm, waveMm))
        let peelQ = idiv(peelMmps * Q10, ref)                                   // 1024 = as fast as expected for the size
        let peelI = clampi(Q10 / 2 + idiv((peelQ - Q10) * Q10, max(1, 2 * P.peelSpanQ10)), 0, Q10)
        let sum = ramp(waveMm, P.sizeMm) * P.sizeWeight + ramp(powerQ10, P.powerQ10) * P.powerWeight
            + ramp(lipQ10, P.lipQ10) * P.lipWeight + peelI * P.peelWeight
        return clampi(idiv(sum, Q10), 0, Q10)
    }
}
