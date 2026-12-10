// A deterministic 24-second ride for renderer benchmarks on a device (WS05): no touches, no randomness. It writes a
// made-up rules state (FreeState) each frame and goes through the real RideAdapter, so the scene, camera, pose and
// spray work exactly as in a ride: down-the-line trim, linked bottom and top turns, a barrel section, an air, then
// round again. Benchmarks only; it is not gameplay.
import Foundation
import SurfCore
import SurfRide

public struct ScriptedRide {
    public static let loopSeconds = 24.0
    public var t = 0.0
    public var waveMm = 2134          // 7 ft, the standard Newport set
    var adapter = RideAdapter()
    public init() {}

    public mutating func reset(_ sc: RideScene) { t = 0; adapter.reset(); sc.resetRider() }

    /// Advances the script by dt and updates the scene (draw: false = only the update; the caller renders).
    public mutating func step(_ sc: RideScene, dt: Double, draw: Bool) {
        if t >= ScriptedRide.loopSeconds { reset(sc) }
        t += dt
        let U = Double(UNIT)
        let h0 = Double(waveMm) / 1000 / 2, peel = 6.0 * (h0 / 0.9144).squareRoot() * 0.6096      // m/s, World.PEEL
        let foam = 4.0 + peel * t
        let lead = 5.0 + 2.2 * sin(0.45 * t)
        let dsdt = peel + 2.2 * 0.45 * cos(0.45 * t)
        var st = FreeState()
        st.s = Int((foam + lead) * U); st.foam = Int(foam * U)
        let barrel = t >= 10 && t < 15, air = t >= 19.5 && t < 20.7
        var h = 0.55 + 0.3 * sin(2 * Double.pi * t / 2.6), dh = 0.3 * 2 * Double.pi / 2.6 * cos(2 * Double.pi * t / 2.6)
        if barrel { h = 0.42; dh = 0 }
        st.hF = Int(h * 65536)
        let face = 4.0                                                    // metres of face between trough and lip
        let ang = atan2(dh * face, dsdt) * 180 / Double.pi
        st.ang = Int(ang / 360 * 1024)
        st.v = Int((dsdt * dsdt + dh * face * dh * face).squareRoot() * 1000)
        if air {
            let a = (t - 19.5) / 1.2, z = 4 * a * (1 - a) * 1.6
            st.z = Int(z * U); st.vz = Int(1.6 * 4 * (1 - 2 * a) / 1.2 * 1000); st.rot = Int(a * 180)
            st.hF = 65536
        }
        st.inTube = barrel ? 1 : 0
        adapter.apply(st, waveHeightMm: waveMm, inBarrel: barrel, barrelAhead: t >= 8.5 && t < 15, fell: false, fallT: 0,
                      barrelSpanMm: t >= 8.5 && t < 15.5 ? (barrel ? 0 : 3000, 9000) : nil, to: sc, dt: dt)
        sc.frame(dt: dt, body: adapter.body, draw: draw)
    }
}
