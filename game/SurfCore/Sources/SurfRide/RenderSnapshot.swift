// The rendering-state contract (WS05 graphics evaluation, 2026-12-09): everything a renderer needs to draw one riding
// frame, read from the scene after its update and never written back. The CPU renderer (World + drawRider) and the
// experimental GPU renderer (SurfGPU) draw the same frame from the same rules, camera, pose and particles.
//
// Additive only: RideScene.frame(dt:body:draw:) with draw = false runs the update (tube space, compression, pose,
// camera, spray) without painting the pixel buffer, then `snapshot()` hands the frame to another renderer, or
// `redrawCPU()` paints it with the approved CPU renderer (after, for example, a camera override for a comparison).
import Foundation

public struct RenderSnapshot {
    /// One tapered capsule of the rider in world units, with its part (colour key) and body group (outline breaks).
    public struct Capsule {
        public var a: V3, b: V3, ra: Double, rb: Double
        public var part: RigPart
        public var group: UInt8
        /// Light, mid and shadow tones after the riding view's ocean tint (drawRider).
        public var tones: [RGB]
    }
    public struct Head {
        public var c: V3, r: Double, look: V3, up: V3
        public var skin: [RGB], hair: [RGB]
        public var hairStyle: String, headwear: String?
    }
    public struct Board {
        /// Centre, nose direction, toe-side direction and deck normal (world).
        public var p: V3, H: V3, Y: V3, Z: V3
        public var halfLength: Double, halfWidth: Double, thickness: Double
        public var deck: [RGB], bottom: [RGB], pad: [RGB], gfx: [RGB]
        public var deckUp: Bool
    }
    public struct Particle { public var p: V3; public var k: Double; public var big: Bool }
    public struct Wake { public var p: V3; public var age: Double; public var seed: Int }

    // camera, in the approved look's 130 x 282 pixel units (cx, cy, F); a renderer scales them to its own grid
    public var camPos: V3, camF: V3, camR: V3, camU: V3
    public var focal: Double, cx: Double, cy: Double
    public var baseW: Int, baseH: Int
    public var mirror: Bool
    // wave
    public var waveFt: Double, H0: Double, LP: Double, Xb: Double, SZ: Double
    public var flowT: Double, propT: Double, tms: Double
    public var palette: Palette
    public var ramp: [RGB], sky: [RGB], cloud: [RGB], foam: [RGB], sun: RGB, glint: RGB
    // light
    public var tubeDark: Double, exitLift: Double, tubeBlend: Double
    // rider
    public var riderVisible: Bool
    public var capsules: [Capsule]
    public var head: Head
    public var board: Board
    public var inkOutline: RGB
    public var particles: [Particle]
    public var wake: [Wake]
    public var riderP: V3
}

extension RideScene {
    /// Paints the current frame with the approved CPU renderer using the scene's current camera (World.cam), without
    /// advancing anything. Call after frame(dt:body:draw: false).
    public func redrawCPU() {
        let B = boardFrame()
        render(B, lastPose)
    }

    /// The frame as the CPU renderer would draw it, for another renderer.
    public func snapshot() -> RenderSnapshot {
        let W = world, cam = W.cam, p = W.pal, RR = p.ramp
        let B = BoardBasis(H: rs.H, Y: rs.Y, Z: rs.Z)
        let sg: Double = rigGoofy ? -1 : 1
        let K = RideScene.RIG_K
        // rig space -> world (drawRider's view(): rig x -> board heading, rig y -> toe side, z -> deck normal)
        let toW = { (q: V3) -> V3 in self.rs.p + (B.H * q.x + B.Y * (sg * q.y) + B.Z * q.z) * K }
        let pose = lastPose, J = Rig.skeleton(pose), look = self.look
        func tint(_ c0: RGB) -> RGB {
            let lum = (c0.x * 0.3 + c0.y * 0.59 + c0.z * 0.11) / 255
            var c = mix3(mix3(c0, RR[3], (1 - lum) * 0.26), RR[6], 0.07)
            if rs.tube > 0.5 { c = mix3(c, RR[2], 0.25 * rs.tube) }
            return c
        }
        func tones(_ part: RigPart) -> [RGB] { (0..<3).map { tint(Rig.color(part, $0, look)) } }
        var caps: [RenderSnapshot.Capsule] = []
        func C(_ a: V3, _ b: V3, _ ra: Double, _ rb: Double, _ part: RigPart, _ g: UInt8) {
            caps.append(.init(a: toW(a), b: toW(b), ra: ra * K, rb: rb * K, part: part, group: g, tones: tones(part)))
        }
        // the same capsules as Rig.sprite (garment patterns and waist bands are not drawn by the prototype yet)
        let suit = look.suit, full = suit == "full", top = suit == nil ? look.top : nil
        let bp: RigPart = suit != nil ? .suit : top != nil ? .top : .skin
        for s in 0..<2 {
            let front = s == 0
            let h = front ? J.hF : J.hB, k = front ? J.kF : J.kB, a = front ? J.aF : J.aB, g: UInt8 = front ? 1 : 2
            let toe = front ? V3(0.035, 0.07, 0) : V3(0, 0.08, 0)
            C(k, a, 0.04, 0.028, full ? .suit : .skin, g)
            C(a - V3(toe.x * 0.4, toe.y * 0.4, 0.012), a + V3(toe.x, toe.y, -0.012), 0.026, 0.022, .skin, g)
            if suit != nil { C(h, full ? k : mix3(h, k, 0.62), 0.059, full ? 0.045 : 0.05, .suit, g); if !full { C(mix3(h, k, 0.62), k, 0.05, 0.044, .skin, g) } }
            else if let sh = look.shorts {
                let L: Double = sh == "mid" ? 1 : sh == "short" ? 0.9 : sh == "pro" ? 1.04 : 1.1
                C(h, mix3(h, k, min(1, L)), 0.07, 0.072, .shorts, g)
                if L < 1 { C(mix3(h, k, L), k, 0.05, 0.044, .skin, g) }
            } else { C(h, k, 0.058, 0.044, .skin, g) }
        }
        C(J.hF, J.hB, 0.08, 0.08, suit != nil ? .suit : look.shorts != nil ? .shorts : .skin, 3)
        C(J.P + J.sd * 0.07, J.N - J.sd * 0.05, 0.074, 0.09, bp, 3)
        C(J.sF, J.sB, 0.045, 0.045, bp, 3)
        for s in 0..<2 {
            let front = s == 0
            let sh = front ? J.sF : J.sB, e = front ? J.eF : J.eB, w = front ? J.wF : J.wB, g: UInt8 = front ? 4 : 5
            let hd = w + norm(w - e) * 0.03
            let sleeve: RigPart = suit != nil ? (full ? .suit : .panel) : top == "rash" ? .top : top == "tee" ? .top : .skin
            C(sh, e, 0.038, 0.03, sleeve == .suit ? .panel : sleeve, g)
            C(e, w, 0.03, 0.023, full || top == "rash" ? sleeve : .skin, g)
            C(w, hd, 0.027, 0.025, .skin, g)
        }
        C(J.N, J.H, 0.03, 0.03, .skin, 6)
        let bk = norm(V3(-J.lk.x, -J.lk.y, 0))
        if look.hair == "mop" { C(J.H + bk * 0.03, J.H + bk * 0.07 + J.up * -0.075, 0.05, 0.034, look.head == "hood" ? .hat : .hair, 6) }
        if look.hair == "long" && look.head != "hood" { C(J.H + bk * 0.035, J.N - J.sd * 0.13 + bk * 0.075, 0.062, 0.04, .hair, 6) }
        let dirW = { (q: V3) -> V3 in norm(B.H * q.x + B.Y * (sg * q.y) + B.Z * q.z) }
        let head = RenderSnapshot.Head(c: toW(J.H), r: 0.07 * K, look: dirW(J.lk), up: dirW(J.up), skin: tones(.skin),
                                       hair: tones(look.head == "hood" || look.head == "cap" ? .hat : .hair), hairStyle: look.hair, headwear: look.head)
        let toCam = cam.f * -1
        let board = RenderSnapshot.Board(p: rs.p, H: B.H, Y: B.Y * sg, Z: B.Z, halfLength: 0.52 * K, halfWidth: 0.135 * K, thickness: 0.03 * K,
                                         deck: tones(.deck), bottom: tones(.bottom), pad: tones(.pad), gfx: tones(.gfx), deckUp: dot(B.Z, toCam) > 0)
        let parts = wparts.map { RenderSnapshot.Particle(p: V3($0.x, $0.y, $0.z), k: $0.a / $0.life, big: $0.big) }
        let wake = trail.enumerated().map { RenderSnapshot.Wake(p: V3($0.element.x, $0.element.y + 0.02, $0.element.z), age: (W.tms - $0.element.t) / 1100, seed: $0.offset) }
        let dk = rs.tube * 0.2 * clamp(ts.now.depth / 1.2, 0.3, 1), lift = rs.exitFlash * 0.16
        let OUT = mix3(RR[0], RGB(10, 14, 30), 0.35)
        return RenderSnapshot(camPos: V3(cam.x, cam.y, cam.z), camF: cam.f, camR: cam.r, camU: cam.u,
                              focal: cam.F / World.pixelScale, cx: cam.cx / World.pixelScale, cy: cam.cy / World.pixelScale,
                              baseW: 130, baseH: 282, mirror: waveDir == .left,
                              waveFt: W.waveFt, H0: W.H0, LP: W.LP, Xb: W.Xb, SZ: W.SZ, flowT: W.flowT, propT: W.propT, tms: W.tms,
                              palette: W.palette, ramp: RR, sky: p.sky, cloud: p.cloud, foam: p.foam, sun: p.sun, glint: p.glint,
                              tubeDark: dk, exitLift: lift, tubeBlend: rs.tube,
                              riderVisible: rs.wipe == 0 || rs.wipe < 0.55, capsules: caps, head: head, board: board, inkOutline: OUT,
                              particles: parts, wake: wake, riderP: rs.p)
    }

    /// Points the camera from `pos` at `target` with a focal length in the approved look's pixel units, for replay and
    /// comparison cameras (beach-side, inside the barrel). The next frame() puts the riding camera back.
    public func overrideCamera(pos: V3, target: V3, focal: Double, cyFrac: Double = 0.45) {
        lookAt(pos, target)
        world.cam.F = focal * World.pixelScale; world.cam.cy = Double(World.H) * cyFrac; world.cam.cx = Double(World.W) / 2
        world.cam.basis()
    }

    /// Where the hollow is at X (lip tip z, ceiling y over z, face foot), for cameras placed inside the barrel.
    public func tubeCeiling(_ X: Double, _ z: Double) -> Double? { underside(X, z) }
    public var isFrontside: Bool { isFS }
}
