// The barrel screenshot bots (BarrelScreenshotUITests, Debug builds): ordinary thumb inputs that ride a barrel into a
// named state. They live here, not in the app, so the Linux tests can prove each one still reaches its state when the
// barrel rules change (BarrelBotTests).

public enum BarrelBots {
    /// - Parameters:
    ///   - kind: none, hold, edgeHigh, edgeLow, high, low, foam (launch argument -barrelBot).
    ///   - shot: the state the frame freezes on (-barrelShot); "deep" makes the hold bot brake inside the barrel.
    public static func input(kind: String, shot: String?, sim: FreeSim) -> FreeInput {
        let st = sim.st, band = Double(sim.tubeBandHalf(st.tubeT)), inTube = st.inTube != 0
        let settled = inTube && st.tubeT > sim.tubePullTicks
        var offset = 0.0, brake = 0
        if sim.barrelAssist != nil {
            // Assisted barrel: a neutral thumb is eased to the sweet line and drifts out; deep is the brake; the roof
            // only takes a rider pushing up hard; the foam ball takes a rider who holds the full brake.
            switch kind {
            case "none": return FreeInput(steer: 0, swipe: 0, drag: 0, hold: 0, thumb: 1)
            case "high": if settled { return FreeInput(steer: -127, swipe: 0, drag: 0, hold: 0, thumb: 1) }
            // The edge shot waits for the barrel view to be fully up, then leans on the roof only as hard as it takes
            // (roofSteer), so the board stays against it for the whole grace instead of going straight through.
            // Barrel balance (free movement): the lift does the pushing; the edge bot just rides a line at the roof.
            case "edgeHigh" where sim.bal != nil: offset = inTube && st.tubeT > sim.tubePullTicks + 45 ? band * 1.05 : 0
            case "edgeHigh": if inTube && st.tubeT > sim.tubePullTicks + 30 { return FreeInput(steer: -100, swipe: 0, drag: 0, hold: 0, thumb: 1) }
            case "edgeLow", "low": offset = inTube ? -band * (kind == "low" ? 1.6 : 1.05) : 0
            case "foam": brake = inTube ? 127 : 0
            case "hold": brake = inTube && shot == "deep" ? (sim.bal != nil ? (st.tubeT < sim.tubePullTicks + 150 ? 80 : 0) : 100) : 0   // balance: brakes deep for the shot, then lets the barrel run it out
            default: break
            }
        } else {
            switch kind {
            case "none": return FreeInput(steer: 0, swipe: 0, drag: 0, hold: 0, thumb: 1)
            case "edgeHigh": offset = inTube ? band * 1.05 : 0
            case "edgeLow": offset = inTube ? -band * 1.05 : 0
            // Rides outside the band once the pull-in is over: a high or a low fall.
            case "high": offset = settled ? band * 1.6 : 0
            case "low": offset = settled ? -band * 1.6 : 0
            case "foam": offset = inTube ? Double(sim.tubeBandHalf(st.tubeT + 20)) * 0.85 : 0      // as the barrel_fall_foam fixture
            default: break
            }
        }
        let err = Double(st.h - sim.tubeSweet) - offset
        let steer = Int(max(-127, min(127, (err * 0.9 + (inTube ? 25 : 0)).rounded())))
        return FreeInput(steer: steer, swipe: 0, drag: 0, hold: 0, thumb: 1, brake: brake)
    }
}
