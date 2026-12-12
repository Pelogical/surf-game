// Board-to-wave mechanics (Jack 2026-12-12, "Board orientation, rail engagement and dynamic surfer body mechanics").
// Presentation only: reads the rules' state through `rs` and never writes the rules.
//
// The board is laid on the wave surface it actually sits on (nose and tail sampled on the face, so the board's pitch
// follows the face's curvature along the line it travels), then banked onto a rail by a continuous rail engagement:
//
//   body axis  F = g * up + hold * uphill + a_lat * inside      (the force the rider has to stand against)
//   bank       = signed angle from the face normal to F about the board's length, x the board's rail share,
//                eased with a critically damped spring at the board's rail rate (smooth rail-to-rail changes)
//   engage     = |bank| / board's bank limit (0..1)
//
// `hold` is the pull down a steep face that the uphill rail resists while trimming across it, so a steep wall gives a
// set rail and a rider leaning into the wave even without turning; `a_lat` is the turn's centripetal pull (v x omega),
// so a bottom turn banks hard and leans the body deep into the face, and a top turn swaps to the other rail through
// zero. Whatever bank the board does not take shows as the body leaning past the board (into the wave): the rider is
// not rotated with the board. Weight fore/aft, the brake, the pump and landings pitch the nose. A hard turn lets the
// tail slide a few degrees (yaw ahead of the travel), more on loose boards.
import Foundation

/// How a board class carries the rail (from data/board_classes.json ride numbers, so one source of truth).
public struct BoardFeel: Equatable {
    /// Bank limit (degrees off the face).
    public var bankMax = 60.0
    /// Share of the needed bank the board takes (the rest is body lean past the board).
    public var railShare = 0.8
    /// Spring rate of rail changes (rad/s; higher = snappier rail-to-rail).
    public var railRate = 11.0
    /// Tail slide in hard turns (1 = shortboard).
    public var loose = 1.0
    /// Spray from the engaged rail (1 = shortboard).
    public var spray = 1.0
    /// How far the rider compresses as the rail loads (1 = shortboard).
    public var load = 1.0
    public init() {}

    /// The feel of a board class from its ride multipliers (Q10, 1024 = shortboard).
    public static func from(turnQ10: Int, railQ10: Int, steerQ10: Int, radiusQ10: Int) -> BoardFeel {
        let turn = Double(turnQ10) / 1024, rail = Double(railQ10) / 1024, steer = Double(steerQ10) / 1024, rad = Double(radiusQ10) / 1024
        var f = BoardFeel()
        f.bankMax = 60 * min(1.1, pow(turn, 0.55) * pow(rail, 0.25))
        f.railShare = min(0.95, 0.8 * pow(rail, 0.6))
        f.railRate = 11 * pow(turn, 0.9)
        f.loose = min(1.6, steer * steer / max(0.6, rail))
        f.spray = min(1.3, rail * pow(turn, 0.3))
        f.load = min(1.1, 1 / pow(rad, 0.5))
        return f
    }

    public static let shortboard = BoardFeel.from(turnQ10: 1024, railQ10: 1024, steerQ10: 1024, radiusQ10: 1024)
    public static let fish = BoardFeel.from(turnQ10: 1000, railQ10: 900, steerQ10: 1080, radiusQ10: 1150)
    public static let midlength = BoardFeel.from(turnQ10: 800, railQ10: 1080, steerQ10: 900, radiusQ10: 1320)
    public static let longboard = BoardFeel.from(turnQ10: 600, railQ10: 760, steerQ10: 760, radiusQ10: 1650)
    public static let gun = BoardFeel.from(turnQ10: 700, railQ10: 1260, steerQ10: 820, radiusQ10: 1450)

    /// By class id (data/board_classes.json); unknown ids ride as a shortboard.
    public static func named(_ id: String) -> BoardFeel {
        switch id {
        case "fish": return .fish
        case "midlength": return .midlength
        case "longboard": return .longboard
        case "gun": return .gun
        default: return .shortboard
        }
    }
}

/// The mechanics' state, eased frame to frame, and what it decided this frame (read by tests and the debug overlay).
public struct BoardMechState {
    /// Bank (deg, + = the uphill / wave-side rail set into the face) and its spring velocity.
    public internal(set) var bank = 0.0
    var bankV = 0.0
    /// Rail engagement 0..1 (|bank| over the board's limit) and its sign (+1 wave-side rail, -1 the other).
    public internal(set) var engage = 0.0, side = 1.0
    /// Nose pitch from weight, brake, pump and landing (deg, + nose up), on top of the face's own curvature.
    public internal(set) var pitch = 0.0
    /// Tail slide: the board's heading ahead of its travel (deg).
    public internal(set) var yaw = 0.0
    /// The face's steepness under the board (deg from flat) and the slope's pitch along the travel (deg, + nose up).
    public internal(set) var steep = 0.0, facePitch = 0.0
    /// The body's axis (world, smoothed): what the rider leans along.
    public internal(set) var axis = V3(0, 1, 0)
    /// The body's lean past the board (deg, + into the wave).
    public internal(set) var lean = 0.0
    /// Turn load in g and the hold against the slope in g (for the overlay and spray).
    public internal(set) var loadG = 0.0, holdG = 0.0
    /// Where spray left the board this frame (world), for the debug overlay.
    public internal(set) var sprayAt: [V3] = []
    /// Engagement a moment ago, for the rail-release burst.
    var engageSlow = 0.0
    var live = false
    public init() {}
}

extension RideScene {
    static let G_WU = 9.8 / RideAdapter.M_PER_WU

    /// The uphill direction across the board (perpendicular to the board's length, in the face): +bank buries this rail.
    func uphillAcross(_ H: V3, _ N: V3) -> V3 { norm(cross(N, H)) }

    /// Eases the bank, pitch, yaw and body axis toward what the board's motion on the face asks for. Call before the
    /// board frame is built; writes rs.roll / rs.rail / rs.pitch so everything downstream (pose, barrel stance) agrees.
    func updateMechanics(_ c: BodyCommand, dt: Double) {
        let D = Rig.D, f = boardFeel
        // The face under the board: its normal and its slope along the line of travel.
        let F = faceFrame(rs.X, clamp(rs.s, 0, 1))
        let steep = acos(clamp(F.N.y, -1, 1)) / D
        let ph = rs.phi * D, H0 = norm(V3(1, 0, 0) * cos(ph) + F.U * sin(ph))
        let across = uphillAcross(H0, F.N)
        mech.steep = steep
        // The board's nose and tail on the surface: the chord's pitch is the face's curvature along the travel.
        let half = 0.45 * RideScene.RIG_K
        let ds = half * sin(ph) / max(0.3, F.L)
        let nose = faceFrame(rs.X + half * cos(ph), clamp(rs.s - ds, 0, 1)).p, tail = faceFrame(rs.X - half * cos(ph), clamp(rs.s + ds, 0, 1)).p
        let chord = norm(nose - tail)
        mech.facePitch = asin(clamp(dot(chord, F.N), -1, 1)) / D
        // Forces: gravity, the hold against sliding down the face (the uphill rail resists it), the turn's pull.
        let g = RideScene.G_WU
        let speedK = clamp(rs.v / 4, 0, 1)
        let downFace = sin(steep * D) * abs(cos(ph))                // how much of gravity pulls across the board
        let hold = g * downFace * 0.55 * speedK * (c.tube ? 1.25 : 1)
        let aLat = clamp(rs.omega * D * rs.v, -1.6 * g, 1.6 * g)     // + toward the wave (the uphill rail inside)
        mech.loadG = abs(aLat) / g; mech.holdG = hold / g
        let want0 = norm(V3(0, 1, 0) * g + across * hold), want = norm(V3(0, 1, 0) * g + across * (hold + aLat))
        // Bank = the turn's share + a set rail for the hold. The board stays on the face it rides (on a steep wall it
        // is steep, the uphill rail set a little into the face); the turn's pull rolls it further onto the inside rail.
        // The body stands along `want` (gravity + hold + turn), so on a steep wall it leans into the wave past the
        // board, and in a turn it leans with the bank.
        let nx = want0 - H0 * dot(want0, H0), wx = want - H0 * dot(want, H0)
        // (+ = toward `across`, the uphill rail: rotating about H by +a would move a vector toward -across)
        let turnNeed = -atan2(dot(cross(norm(nx), norm(wx)), H0), dot(norm(nx), norm(wx))) / D
        // A board that is not planing just lies on the face; the rail sets as it gets up to speed.
        let plane = clamp(rs.v / 3, 0, 1)
        var share = f.railShare * (c.tube ? 1.1 : 1) * (1 + 0.25 * min(1, mech.loadG)) * plane
        if c.drag { share *= 1.1 }
        let holdBank = (c.tube ? 12.0 : 9.0) * min(1, hold / (0.4 * g)) * plane * (c.drag ? 1.3 : 1)
        var target = clamp(turnNeed * share + holdBank, -f.bankMax, f.bankMax)
        // The lean past the board: the body axis against the deck normal, about the board's length.
        let fx = F.N - H0 * dot(F.N, H0)
        let need = -atan2(dot(cross(norm(fx), norm(wx)), H0), dot(norm(fx), norm(wx))) / D
        // Pumping presses rail to rail a little with each stroke (the legs do most of it).
        if c.pump > 0.001 { target += 7 * c.pump * sin(2 * Double.pi * (c.pumpPhase + 0.15)) }
        // Past about 90 % of the limit the rail chatters: the edge of control.
        let edge = max(0, abs(target) / f.bankMax - 0.88) / 0.12
        if edge > 0 { target += 2.5 * edge * sin(world.tms * 0.031) }
        // Critically damped spring (no overshoot, smooth through zero on a rail change). Inside the tube it is softer:
        // a stable, held line.
        let w = f.railRate * (c.tube ? 0.7 : 1)
        if dt > 0 {
            let acc = w * w * (target - mech.bank) - 2 * w * mech.bankV
            mech.bankV += acc * dt; mech.bank += mech.bankV * dt
        }
        // Engagement: how hard the rail is being used, the bank plus the hold it is carrying across a steep wall (so a
        // barrel line reads as a set rail even while the bank itself stays steady).
        mech.engage = min(1, abs(mech.bank) / max(1, f.bankMax) + 0.9 * hold / g)
        mech.side = mech.bank >= 0 ? 1 : -1
        // Pitch: weight on the front foot drops the nose, the brake and a stall lift it, the pump's drive presses it
        // down, a landing slaps it flat.
        var p = -5 * clamp(c.w, -1, 1)
        if c.drag { p += 7 }
        if c.pump > 0.001 {
            let tau = 2 * Double.pi
            p += c.pump * (-4 * max(0, sin(tau * c.pumpPhase)) + 2.5 * (0.5 + 0.5 * cos(tau * (c.pumpPhase + 0.03))))
        }
        p -= 3 * rs.land
        if dt > 0 { mech.pitch += (p - mech.pitch) * min(1, dt * 8) }
        // Yaw: in a hard turn the tail slides out a little, the nose leading the travel.
        let y = clamp(rs.omega * 0.025 * f.loose * clamp(mech.loadG, 0, 1.2), -9, 9)
        if dt > 0 { mech.yaw += (y - mech.yaw) * min(1, dt * 10) }
        // The body's axis: the force line, softened (a body does not snap), and the lean it makes past the board.
        if dt > 0 { mech.axis = norm(mix3(mech.axis, want, min(1, dt * 12))) } else { mech.axis = want }
        mech.lean = need - mech.bank
        // Hand the board's attitude to everything downstream.
        rs.roll = mech.bank
        rs.rail = clamp(mech.bank / 45, -1, 1)
        rs.pitch = mech.pitch
        mech.live = true
    }

    /// The board's frame on the face from the mechanics: length along the surface chord (pitch from curvature and
    /// weight), tail-slide yaw about the deck normal, bank about the length.
    func mechBoardFrame() -> BoardBasis {
        let D = Rig.D
        let F = faceFrame(rs.X, clamp(rs.s, 0, 1))
        let ph = (rs.phi + mech.yaw) * D
        let half = 0.45 * RideScene.RIG_K
        let ds = half * sin(ph) / max(0.3, F.L)
        let nose = faceFrame(rs.X + half * cos(ph), clamp(rs.s - ds, 0, 1)).p, tail = faceFrame(rs.X - half * cos(ph), clamp(rs.s + ds, 0, 1)).p
        var H = norm(nose - tail)
        var N = norm(F.N - H * dot(F.N, H))
        // weight pitch: about the board's across axis
        let pt = mech.pitch * D
        let Hp = norm(H * cos(pt) + N * sin(pt)), Np = norm(N * cos(pt) - H * sin(pt))
        H = Hp; N = Np
        let Yr = cross(N, H), ro = mech.bank * D
        let Z = norm(N * cos(ro) + Yr * sin(ro)), Y = norm(Yr * cos(ro) - N * sin(ro))
        rs.H = H; rs.Y = Y; rs.Z = Z
        return BoardBasis(H: H, Y: Y, Z: Z)
    }

    /// The engaged rail's point at a share along the board (+1 nose, -1 tail), on the water.
    func railPoint(_ B: BoardBasis, along: Double) -> V3 {
        let side = mech.engage > 0.04 ? mech.side : 0
        return rs.p + B.H * (along * RideScene.RIG_K * 0.45) + B.Y * (side * 0.11 * RideScene.RIG_K) - B.Z * 0.03
    }

    /// Spray from where the board meets the water: the engaged rail's back third and the tail, scaled by speed,
    /// turn load and engagement; a burst off the rail when it releases quickly; a steady trail in the barrel.
    func emitRailSpray(_ B: BoardBasis, _ c: BodyCommand, _ dt: Double) {
        mech.sprayAt.removeAll(keepingCapacity: true)
        if rs.air { return }
        let e = mech.engage, f = boardFeel, load = min(1.3, mech.loadG)
        let tubeK = c.tube ? 0.5 : 1
        emitAcc += dt * f.spray * (rs.v * rs.v * 0.12 * (0.2 + e) + e * rs.v * (2 + 30 * load * load) * tubeK + pumpSpray * rs.v * 12)
        // Rail release: engagement falling fast from a loaded rail throws a sheet off it.
        let drop = mech.engageSlow - e
        if drop > 0.12 && mech.engageSlow > 0.45 && !c.tube { emitAcc += 10 * drop * rs.v * f.spray }
        if dt > 0 { mech.engageSlow += (e - mech.engageSlow) * min(1, dt * 4) }
        let n = min(Int(emitAcc.rounded(.down)), max(0, maxParticles - wparts.count)); emitAcc -= Double(Int(emitAcc.rounded(.down)))
        guard n > 0 else { return }
        // Thrown away from the buried rail's side, up off the water, and back along the travel.
        let out = B.Y * -mech.side
        for _ in 0..<n {
            let along = -(0.35 + random() * 0.65)                 // back two thirds of the rail, mostly the tail
            let at = railPoint(B, along: along)
            let pw = (0.5 + rs.v * 0.2) * (0.4 + e * (0.8 + load)) * (0.6 + random() * 0.7)
            let lift = c.tube ? 0.5 : 0.8 + random() * 0.6
            let d = norm(out * (0.6 + 1.1 * e) + rs.N * lift + rs.H * -(0.4 + 0.3 * random()))
            let vx = d.x * pw * 2 + rs.vel.x * 0.45 + (random() - 0.5) * 0.3, vy = d.y * pw * 2, vz = d.z * pw * 2 + (random() - 0.5) * 0.3
            let life = (0.25 + random() * 0.45 * (0.4 + e)) * (c.tube ? 0.7 : 1)
            wparts.append(Particle(x: at.x, y: at.y + 0.04, z: at.z, vx: vx, vy: vy, vz: vz, life: life, a: 0, big: random() < 0.08 + e * load * 0.3))
            if mech.sprayAt.count < 6 { mech.sprayAt.append(at) }
        }
    }

    /// The water the engaged rail pushes aside: a thin foam line along the buried rail's back half, brighter with
    /// speed and engagement (drawn on the water, under the rider).
    func drawRailWash(_ B: BoardBasis) {
        if rs.air || mech.engage < 0.08 { return }
        let W = World.W, Hh = World.H, p = world.pal
        let k = clamp(mech.engage * min(1, rs.v / 5), 0, 1)
        var a = 0.25
        while a >= -1.05 {
            let q = railPoint(B, along: a) + B.Y * (mech.side * 0.02)
            if let pr = world.cam.proj(q.x, q.y + 0.01, q.z) {
                let x = Int(jround(pr.x)), y = Int(jround(pr.y))
                if x >= 0 && y >= 0 && x < W && y < Hh, Double(world.zbuf[y * W + x]) >= pr.z - 0.6 {
                    let t = (0.25 - a) / 1.3
                    if hsh(Double(Int(a * 40)), (world.tms / 70).rounded(.down)) < k * (0.45 + 0.55 * t) {
                        world.put(x, y, t > 0.6 ? p.foam[0] : p.foam[1])
                    }
                }
            }
            a -= 0.05
        }
    }

    // MARK: debug overlay

    /// Development overlay: face normal (cyan), board length and deck normal (white, yellow), body axis (magenta),
    /// rail engagement bar (red, wave-side rail up), feet (green), centre of mass over the deck (orange), spray origins
    /// (red dots). Drawn into the frame before the left-wave mirror so it sits on the rider.
    func drawMechDebug(_ B: BoardBasis, _ pose: RigPose) {
        let p0 = rs.p, K = RideScene.RIG_K
        func seg(_ a: V3, _ b: V3, _ col: RGB) {
            guard let pa = world.cam.proj(a.x, a.y, a.z), let pb = world.cam.proj(b.x, b.y, b.z) else { return }
            let n = max(1, Int(max(abs(pb.x - pa.x), abs(pb.y - pa.y))))
            for i in 0...n {
                let t = Double(i) / Double(n), x = Int(jround(pa.x + (pb.x - pa.x) * t)), y = Int(jround(pa.y + (pb.y - pa.y) * t))
                if x >= 0 && y >= 0 && x < World.W && y < World.H { world.put(x, y, col) }
            }
        }
        func dotAt(_ a: V3, _ col: RGB) {
            guard let pa = world.cam.proj(a.x, a.y, a.z) else { return }
            let x = Int(jround(pa.x)), y = Int(jround(pa.y))
            if x >= 0 && y >= 0 && x < World.W && y < World.H { world.put(x, y, col) }
        }
        let F = faceFrame(rs.X, clamp(rs.s, 0, 1))
        seg(p0, p0 + F.N * 0.9 * K, RGB(80, 240, 255))                       // local slope (face normal)
        seg(p0 - B.H * 0.5 * K, p0 + B.H * 0.6 * K, RGB(255, 255, 255))       // board length (pitch, yaw)
        seg(p0, p0 + B.Z * 0.7 * K, RGB(255, 230, 40))                       // deck normal (bank)
        seg(p0, p0 + mech.axis * 1.0 * K, RGB(255, 60, 220))                 // body axis (lean)
        // feet and centre of mass, from the rig's stance space
        let ts: Double = rigGoofy ? -1 : 1
        func w(_ r: V3) -> V3 { p0 + B.H * (r.x * K) + B.Y * (r.y * ts * K) + B.Z * (r.z * K) }
        dotAt(w(pose.fa ?? V3(0.23, 0, 0.035)), RGB(60, 255, 90)); dotAt(w(pose.ba ?? V3(-0.27, 0, 0.035)), RGB(60, 255, 90))
        let com = w(V3(pose.P.x, pose.P.y, 0.04))
        seg(w(pose.P), com, RGB(255, 150, 40)); dotAt(com, RGB(255, 150, 40))
        for s in mech.sprayAt { dotAt(s, RGB(255, 40, 40)) }
        // engagement bar beside the rider: height = engage, red = wave-side rail, blue = the other
        if let pr = world.cam.proj(p0.x, p0.y, p0.z) {
            let x0 = Int(jround(pr.x)) + 10, y0 = Int(jround(pr.y)), h = Int(jround(mech.engage * 14))
            for i in 0..<15 { for dx in 0..<2 {
                let y = y0 - i, x = x0 + dx
                guard x >= 0 && y >= 0 && x < World.W && y < World.H else { continue }
                world.put(x, y, i < h ? (mech.side > 0 ? RGB(255, 50, 50) : RGB(60, 120, 255)) : RGB(20, 20, 30))
            } }
        }
    }
}
