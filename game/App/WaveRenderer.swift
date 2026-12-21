// Over-the-shoulder drawing in pixel art, in the look approved on 2026-12-05 (style test 01 and the lip study,
// briefs/owner-direction-2026-12-05-art.md): the painted backdrop in two layers, the face in eight bands with ribs, the
// deep shadow under the thrown lip, the dithered foot, the lip thrown as an arch that turns to one connected mass of
// foam, spray off every foam edge, and the white water behind a switch. Everything is drawn into low-resolution pixel
// buffers in the style test's 32 colours (`waveArt` in data/presentation.json); the rider is the sprite tool's
// drawing, shown pixel for pixel. The camera is the portrait camera of prototype/app/render_ots.js, pulled in behind
// the rider (`ridingCamera`). Reads simulation state only. Animation runs on the simulation's tick, so a replay draws
// the same pictures.
import SpriteKit
import SurfCore

/// The sprite tool's scene palette (rig.mjs SCN), plus spray, wake and shadow tones drawn from it. The riding view no
/// longer uses it (sprint B, 2026-12-05); it is kept unchanged for the lineup (LineupRenderer), which is out of scope.
enum Palette {
    static let sky = [0x2B1055, 0x4A1A6B, 0x7B2B7F, 0xB8407A, 0xE8615F, 0xF79A4B, 0xFCD265].map { PixelCanvas.color($0) }
    static let bands = [0x1B6470, 0xBFF3E0, 0x63D6C0, 0x2BB3A6, 0x1B8C93, 0x17687F, 0x164A6B].map { PixelCanvas.color($0) }
    static let sea = PixelCanvas.color(0x1C6A78)
    static let foam = PixelCanvas.color(0xF4FFF9)
    static let puff = PixelCanvas.color(0xBFE6DC)
    static let puffShade = PixelCanvas.color(0x8CC9C4)
    static let line = PixelCanvas.color(0xA9EAD6)
    static let shadow = PixelCanvas.color(0x0E3A4A)
}

final class WaveRenderer: SKNode {
    private struct Projected { let point: CGPoint; let unit: CGFloat }
    typealias P = PixelCanvas.P

    // The camera is worked out in a 216 x 384 frame (side view: its own landscape frame), then scaled to fill the screen.
    private let frameW: Double, frameH: Double
    /// Side view (owner 2026-12-20): the camera out on the flats looking back at the face, slightly down the line.
    let side: Bool
    /// The drawn face's height relative to the behind view (side view only; 1 otherwise).
    private let faceScale: Double
    /// Side view: its numbers (the face cap) and its own colours (look pass 2026-12-21); nil in the behind view.
    private let sideView: Presentation.SideView?
    private let sideArt: Presentation.SideView.Art?
    /// Screen points per art pixel, as in the sprite viewer (390 x 844 points drawn at 195 x 422).
    static let pixelPoints: CGFloat = 2

    // Behind the rider: backdrop, water, lip, spray, wake, shadow. In front: trick spray, the foam warning and the
    // wipeout's foam.
    private let back = PixelCanvas(), front = PixelCanvas()
    // The drawing hangs from a pivot, so a wipeout can throw it.
    private let boardPivot = SKNode(), boardHolder = SKNode(), bodyPivot = SKNode(), bodyHolder = SKNode()
    private let rider = SKSpriteNode()
    private var sprites: RiderSprites?
    private var textures: [String: SKTexture] = [:]
    private var bodyHeightM = 1.7
    /// The board's track on the face: where it was, and how long ago.
    private var wake: [(s: Double, h: Double, age: Double)] = []

    private var size = CGSize.zero
    private var camX = 0.0, camY = 3.0
    /// The camera jumps to its place on the first frame of a ride instead of easing in from nowhere.
    private var camPlaced = false
    private let cam: Presentation.RidingCamera
    private let foamWarning: Presentation.FoamWarning
    let art: WaveArt
    private let backdrop: BackdropPicture?

    // Colours, as canvas pixel values.
    private let bands: [UInt32], ribTones: [UInt32], foot: [UInt32], shadow: UInt32, outline: UInt32
    /// The face's band heights and where the shadow under the lip starts (the side view has its own).
    private let bandTops: [Double], shadowTopH: Double
    /// Side view: the hollow under a thrown lip, deepest first.
    private let hollowTones: [UInt32]
    private let sheet: [UInt32], lipFoam: [UInt32], sprayTones: [UInt32], wwTones: [UInt32], glintTones: [UInt32]
    private let warningTones: [UInt32], wakeTones: [UInt32], airShadow: UInt32, wipeoutTones: [UInt32]
    private let sprayStyle: PixelCanvas.SprayStyle
    /// A smooth 1-D noise table (period 1024), for the white water's crumbling edges.
    private let edgeNoise: [Double]

    // Per-draw camera values.
    private var camS = 0.0, faceWidth = 1.0, foamS = 0.0
    /// The face as drawn this frame, metres flats to crest at a section lip of refLip (side view: capped). Tests read it.
    private(set) var drawnFace = 1.0
    private var scale = 1.0, offsetX = 0.0, offsetY = 0.0, horizon = 0.0, focal = 1.0
    private var cosYaw = 1.0, sinYaw = 0.0
    private var content: GameContent?
    /// The art clock: simulation ticks, plus the wipeout's own frames once the ride is over.
    private(set) var artTick = 0

    /// For tests and the debug overlay: screen points per metre at the rider, and the foam-warning rows, last frame.
    private(set) var riderUnit: CGFloat = 0
    private(set) var foamRows = 0
    /// For tests: the backdrop layers' left columns and the canvas row the picture's top was on, last frame.
    private(set) var backdropPlacement = (sky: 0, sea: 0, top: 0)
    /// Off: the camera, rider and wipeout are placed but nothing is painted into the canvases. Tests use it to check
    /// placement on every frame of long recorded rides.
    var paints = true
    /// The white-water variant drawn (`WhiteWaterStyles.selected` unless a test sets it).
    var whiteWater: String?
    /// Side view: tests set this to draw the covered barrel without riding into one (nil: the rules' own `inTube`).
    var coveredForReview: Bool?
    /// Side view: how far the lip has thrown over the rider, 0 open ... 1 covered, eased. Presentation only.
    private(set) var barrelK = 0.0
    /// Side view: the barrel's stretch along the line this frame (the foam ball to just past the rider).
    private var barrelS0 = 0.0, barrelS1 = 0.0

    init(presentation: Presentation, art: WaveArt = .bundled, side: Bool = false) {
        let sv = side ? presentation.sideView : nil
        self.side = sv != nil
        sideView = sv
        sideArt = sv?.art
        cam = sv?.camera ?? presentation.ridingCamera
        frameW = sv?.frameW ?? 216; frameH = sv?.frameH ?? 384
        faceScale = sv?.faceScale ?? 1
        foamWarning = presentation.foamWarning
        self.art = art
        let c = { (hex: [String]) in hex.map(WaveArt.color) }
        let sa = sv?.art
        bands = c(sa?.bands ?? art.face.bands); ribTones = c(sa?.ribTones ?? art.face.ribTones); foot = c(sa?.foot ?? art.face.foot)
        bandTops = sa?.bandTops ?? art.face.bandTops; shadowTopH = sa?.shadowTopH ?? art.face.shadowTopH
        shadow = WaveArt.color(art.face.shadow); outline = WaveArt.color(art.outline)
        hollowTones = c(sa?.hollow ?? [art.face.shadow, art.face.shadow, art.face.bands[0]])
        sheet = c(sa?.lipSheet ?? art.lip.sheet); lipFoam = c(art.lip.foam); sprayTones = c(art.spray.colors)
        wwTones = c(art.whiteWater.tones); glintTones = c(art.glints.colors)
        warningTones = c(art.warning); wakeTones = c(art.wake); airShadow = WaveArt.color(art.airShadow); wipeoutTones = c(art.wipeoutFoam)
        let sp = art.spray
        sprayStyle = PixelCanvas.SprayStyle(white: sprayTones[0], second: sprayTones[1], outline: outline,
                                            reachPerPx: sp.reachPerPx, minReach: sp.minReachPx, maxReach: sp.maxReachPx, climb: sp.climb,
                                            maxClimb: sp.maxClimbPx, plume: sp.plumeDensity, halo: sp.haloDensity, outlineKeep: sp.outlineKeep,
                                            clusterEvery: sp.clusterEvery, secondTone: sp.secondTone, dripless: sv != nil)
        var swaps: [UInt32: UInt32] = [:]
        for (a, b) in sa?.backdropMap ?? [:] { swaps[WaveArt.color(a)] = WaveArt.color(b) }
        backdrop = Bundle.main.url(forResource: art.backdrop.file, withExtension: nil)
            .flatMap { try? BackdropPicture(url: $0, palette: art.palette.map(WaveArt.color)) }?.mapped(swaps)
        edgeNoise = (0..<1024).map { ArtNoise.fbm(Double($0) / 3, 7) }
        super.init()
        addChild(back.node)
        bodyHolder.addChild(rider)
        bodyPivot.addChild(bodyHolder)
        boardPivot.addChild(boardHolder)
        addChild(boardPivot)
        addChild(bodyPivot)
        addChild(front.node)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func reset() { camX = 0; camY = 3; camPlaced = false; wake = []; barrelK = 0 }

    /// The rider's sheet. Cells are cut and coloured once and kept.
    func setRider(_ s: RiderSprites, bodyHeightM: Double) {
        sprites = s
        textures = [:]
        self.bodyHeightM = bodyHeightM
        rider.anchorPoint = s.anchor
    }

    private func texture(side: String, column: String) -> SKTexture? {
        let key = side + ":" + column
        if let t = textures[key] { return t }
        guard let im = sprites?.image(side: side, column: column) else { return nil }
        let t = SKTexture(cgImage: im)
        t.filteringMode = .nearest
        textures[key] = t
        return t
    }

    func resize(_ newSize: CGSize) {
        size = newSize
        scale = max(Double(size.width) / frameW, Double(size.height) / frameH)
        offsetX = (Double(size.width) - frameW * scale) / 2
        offsetY = (Double(size.height) - frameH * scale) / 2
        horizon = frameH * cam.horizon
        back.resize(newSize, pixel: Self.pixelPoints)
        front.resize(newSize, pixel: Self.pixelPoints)
    }

    /// The two canvases, for tests.
    var canvases: (back: PixelCanvas, front: PixelCanvas) { (back, front) }

    /// Frame coordinates (y down) to scene coordinates (y up).
    private func screen(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: offsetX + x * scale, y: Double(size.height) - (offsetY + y * scale))
    }

    // MARK: - The wave's shape

    /// Height of the crest above the flats at `s`: the wave's drawn face (owner 2026-12-05: Newport is head-high) shaped
    /// by the sections' lip. Drawing only; the rules never see it.
    private func crest(_ s: Double) -> Double {
        drawnFace * (content?.lipFraction(at: s, foam: foamS) ?? art.face.refLip) / art.face.refLip
    }

    /// World position of a point on the wave: across (+ = toward the flats) and up. `crestM` saves working it out again.
    @inline(__always) private func wavePoint(_ s: Double, _ hq: Double, crestM: Double? = nil) -> (x: Double, y: Double) {
        let up = hq > 0 ? pow(min(hq, 1.1), 1.8) * (crestM ?? crest(s)) : 0
        return ((0.5 - hq) * faceWidth, up)
    }

    /// Depth in front of the camera.
    @inline(__always) private func depth(_ s: Double, _ x: Double) -> Double {
        max(0.7, -(x - camX) * sinYaw + (s - camS) * cosYaw)
    }

    private func project(_ s: Double, _ x: Double, _ y: Double) -> Projected {
        let centerX = frameW * cam.centreX
        let dx = x - camX, dz0 = s - camS
        let xr = dx * cosYaw + dz0 * sinYaw
        let dz = max(0.7, -dx * sinYaw + dz0 * cosYaw)
        return Projected(point: screen(centerX + xr * focal / dz, horizon + (camY - y) * focal / dz), unit: CGFloat(focal / dz * scale))
    }

    /// A world point straight to canvas pixels (y down), with art pixels per metre there.
    @inline(__always) private func pix(_ s: Double, _ x: Double, _ y: Double) -> (x: Double, y: Double, unit: Double) {
        proj.at(s, x, y)
    }

    /// The camera's projection for this frame, folded into a few numbers: world (metres along the line, across,
    /// up) to canvas pixels (y down) and pixels per metre there.
    struct Projector {
        var camX = 0.0, camS = 0.0, camY = 0.0, cosYaw = 1.0, sinYaw = 0.0, focal = 1.0, x0 = 0.0, y0 = 0.0, k = 1.0
        @inline(__always) func at(_ s: Double, _ x: Double, _ y: Double) -> (x: Double, y: Double, unit: Double) {
            let dx = x - camX, dz0 = s - camS
            let xr = dx * cosYaw + dz0 * sinYaw
            let dz = max(0.7, -dx * sinYaw + dz0 * cosYaw)
            let u = focal / dz * k
            return (x0 + xr * u, y0 + (camY - y) * u, u)
        }
    }
    private var proj = Projector()

    private func setProjector() {
        let pp = Double(Self.pixelPoints)
        proj = Projector(camX: camX, camS: camS, camY: camY, cosYaw: cosYaw, sinYaw: sinYaw, focal: focal,
                         x0: (offsetX + frameW * cam.centreX * scale) / pp,
                         y0: Double(back.h) - (Double(size.height) - offsetY - horizon * scale) / pp, k: scale / pp)
    }

    private func onWave(_ s: Double, _ hq: Double, lift: Double = 0) -> Projected {
        let w = wavePoint(s, hq)
        return project(s, w.x, w.y + lift)
    }

    /// For tests: a point on the wave (lifted `lift` metres) in canvas pixels, y down, as drawn last frame.
    func pixelPoint(s: Double, h: Double, lift: Double = 0) -> (x: Double, y: Double) {
        let w = wavePoint(s, h)
        let p = pix(s, w.x, w.y + lift)
        return (p.x, p.y)
    }

    /// Screen points per metre at which the rider sprite is drawn: 2 points per art pixel, `pixelsPerBodyHeight` art
    /// pixels to a body of `bodyHeightM`.
    var riderPointsPerMetre: Double {
        Double(Self.pixelPoints) * Double(sprites?.pixelsPerBodyHeight ?? 76) / bodyHeightM
    }

    /// The rider drawing to show: sheet row and column. Steering shows through drawings; the sprite is never rotated.
    struct RiderDraw { var side = "BS", column = "trim" }

    /// The rider's sprite, for tests: its scale, rotation and frame.
    var riderSprite: SKSpriteNode { rider }
    /// The rider sprite's frame in this node's coordinates (where the pixel canvases sit).
    var riderFrame: CGRect {
        rider.frame.offsetBy(dx: bodyHolder.position.x + bodyPivot.position.x, dy: bodyHolder.position.y + bodyPivot.position.y)
    }

    /// For tests: draw only the backdrop (to check its layers), and time each pass (backdrop, surface, shading,
    /// ribs and glints, lip, outline, spray, front, upload) when `profile` is set.
    var backdropOnly = false
    var profile: [Double]?

    // MARK: - A frame

    /// `pose` replaces the session's blended pose (tests place the rider). `time` drives only the wipeout's churn;
    /// everything else that moves runs on the simulation's tick.
    func draw(session: GameSession, pose: Pose? = nil, dt: Double, time: Double, spray: Spray? = nil, wipeout: Wipeout? = nil, rider look: RiderDraw = RiderDraw()) {
        let sim = session.sim, st = sim.st, view = pose ?? session.pose
        content = session.content
        let faceLen = Double(sim.faceLen) / Double(UNIT)
        faceWidth = faceLen * 0.85
        drawnFace = Double(sim.wave.heightMm) / 1000 * art.face.perWaveHeight * faceScale
        // Side view: big records ease toward a cap, so the crest, sky and flats stay on screen round the rider.
        // The face's width shrinks with it, so its slope (and the flats' perspective below it) keeps its shape.
        if let sv = sideView { let raw = drawnFace; drawnFace = sv.drawnFace(raw); faceWidth *= drawnFace / max(0.01, raw) }
        foamS = view.foam
        cosYaw = cos(cam.yaw); sinYaw = sin(cam.yaw)
        let big = min(1, max(0, Double(sim.wave.heightMm - 1400) / 3200))
        artTick = st.tick + Int(((wipeout?.elapsed ?? 0) * 60).rounded(.down))
        if side {
            // The barrel moment is drawn in this view (no switch to the behind-view tube): the lip throws over the
            // rider while the rules say covered, and opens back out after.
            let covered = coveredForReview ?? (st.inTube != 0 && st.mode != .done)
            barrelK += ((covered ? 1 : 0) - barrelK) * (coveredForReview != nil ? 1 : min(1, dt * 7))
            if barrelK < 0.001 { barrelK = 0 }
            barrelS0 = view.foam; barrelS1 = max(view.s, view.foam + 1.5) + 1.1
        }

        // The world is drawn at the sprite's scale at `refDepthM` in front of the camera, on every phone size: a
        // taller screen sees more water, not a bigger world.
        let surferAt = wavePoint(view.s, view.h)
        let follow = camPlaced ? min(1, dt * 5) : 1
        camPlaced = true
        if side {
            // Side view: baseX metres out on the flats from the rider, turned `yaw` from straight down the line and
            // set back up the line so the rider sits on the centre column; the rider's depth is drawn at sprite scale.
            let back = cam.baseX + 4 * big
            focal = riderPointsPerMetre * back / sinYaw / scale
            camX += (surferAt.x * cam.followX + back - camX) * follow
            camY += (surferAt.y * cam.followY + cam.baseYM - camY) * follow
            camS = view.s - back * cosYaw / sinYaw
        } else {
            focal = riderPointsPerMetre * cam.refDepthM / scale
            camX += (surferAt.x * cam.followX + faceWidth * cam.baseX - camX) * follow
            camY += (surferAt.y * cam.followY + cam.baseYM + 3 * big - camY) * follow
            camS = view.s - (cam.distM + 6 * big)
        }
        setProjector()
        guard paints else {
            drawSurfer(st, view, look)
            drawWipeout(wipeout, view, time)
            return
        }

        func timed(_ k: Int, _ f: () -> Void) {
            guard profile != nil else { f(); return }
            // The drawing thread's own CPU time: a shared, busy machine changes it far less than the wall clock.
            let t0 = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID); f()
            profile![k] += Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - t0) / 1e9
        }
        timed(0) { drawBackdrop() }
        if backdropOnly { back.commit(); return }
        timed(1) { drawSurface() }
        timed(3) { if side { drawStreaks(); drawSideHollow(view) } else { drawRibs(view) }; drawGlints(); drawWake(st, view, dt) }
        timed(4) {
            if side && sideArt?.crestOutline == true { drawCrestOutline() }
            drawLip(view)
            if side && barrelK < 0.5 { drawSideCurl() }
        }
        // Navy round all the foam, then spray off its edges, reseeded every few ticks.
        timed(5) {
            back.outlineFoam(outline, minY: side ? 0 : Int(horizonRow) - 30, tops: &edgeTops, all: &edgeAll, under: side ? bands[1] : nil)
        }
        timed(6) { back.sprayFromFoam(tops: edgeTops, all: edgeAll, sprayStyle, seed: artTick / max(1, art.spray.everyTicks)) }

        timed(7) {
            front.clear()
            drawSurfer(st, view, look)
            if side { drawSideCurtain(view) } else { drawFoamWarning(gapM: view.s - view.foam) }
            drawSpray(spray)
            drawWipeout(wipeout, view, time)
        }
        timed(8) { back.commit(); front.commit() }
    }

    private var edgeTops: [PixelCanvas.Edge] = [], edgeAll: [PixelCanvas.Edge] = []

    private var horizonRow: Double { back.at(screen(0, horizon)).y }

    // MARK: - Backdrop

    /// The painted backdrop with its horizon on the camera's: the sky layer and the far sea each shift by a whole number
    /// of art pixels as the camera moves across the face, the sea more than the sky.
    private func drawBackdrop() {
        let hy = Int(horizonRow.rounded())
        guard let bd = backdrop else { back.rows(0, back.h, bands[3]); return }
        let b = art.backdrop, top = hy - b.horizonRow
        let across = camX - faceWidth * cam.baseX
        let spare = max(0, bd.w - back.w)
        let skyX = min(spare, max(0, b.baseX + Int((across * b.skyPxPerM).rounded())))
        let seaX = min(spare, max(0, b.baseX + Int((across * b.seaPxPerM).rounded())))
        backdropPlacement = (skyX, seaX, top)
        for y in 0..<back.h {
            let r = y - top
            // Side view: the landscape frame sees above the picture's top; repeating its top row there drew a stripe up
            // from the sun, so those rows take the top-left sky colour instead.
            if r < 0 && side { back.rows(y, y + 1, bd.px[0]) }
            else if r < 0 { back.blitRow(y, from: bd.px, srcW: bd.w, srcRow: 0, x0: skyX) }
            else if r < b.splitRow { back.blitRow(y, from: bd.px, srcW: bd.w, srcRow: r, x0: skyX) }
            else { back.blitRow(y, from: bd.px, srcW: bd.w, srcRow: min(bd.h - 1, r), x0: seaX) }
        }
    }

    // MARK: - The water's surface

    // Positions across the face: 0 = trough, 1 = lip, negative = out in the flats. Broken water is drawn up to 1.12 so
    // the white water can pile up in lumps above the old crest line.
    private static let flatsH: [Double] = [-14, -7, -3.5, -2, -1.4, -1.1, -0.85, -0.6, -0.4, -0.22, -0.04]
    private static let faceH: [Double] = (0...20).map { Double($0) * 0.05 }
    private static let brokenH: [Double] = [1.06, 1.12]

    /// The water's surface: along the line far to near, each slice from the flats to the lip, coloured span by span
    /// from the world position (metres along the line, fraction of the face) at every pixel.
    private func drawSurface() {
        back.clearFoam()
        let shade = makeShade()
        let shadeSpan: PixelCanvas.SpanShader = { shade.span($0, $1, $2, $3, $4, $5, $6) }
        var slices: [Double] = []
        var flats = Self.flatsH
        if side {
            // Side view: the slices run across the screen, evenly from well up the line behind the rider to far down
            // it, and the flats stop short of the camera standing out on them.
            var s = camS - 30
            while s < camS + 60 { slices.append(s); s += 0.5 }
            let nearest = 0.5 - (camX - 2) / faceWidth
            flats = [nearest] + Self.flatsH.filter { $0 > nearest }
        } else {
            var dz = 0.75
            while dz < 160 { slices.append(camS + dz); dz *= 1.1 }
        }
        var prev: [P] = [], prevS = 0.0, prevH: [Double] = []
        for s in slices.reversed() {
            let c = crest(s)
            let hs = flats + Self.faceH + (s < foamS ? Self.brokenH : [])
            let row = hs.map { h -> P in let w = wavePoint(s, h, crestM: c); let p = pix(s, w.x, w.y); return (p.x, p.y) }
            if !prev.isEmpty {
                for j in 0..<(min(row.count, prev.count) - 1) {
                    back.shadedQuad(prev[j], prev[j + 1], row[j + 1], row[j], (prevS, hs[j]), (prevS, hs[j + 1]), (s, hs[j + 1]), (s, hs[j]), shadeSpan)
                }
                if row.count > prev.count {
                    // The first broken slice: its lumps closed against the unbroken slice behind it at the crest.
                    let top = prev[prev.count - 1]
                    for j in (prev.count - 1)..<(row.count - 1) {
                        back.shadedQuad(top, top, row[j + 1], row[j], (prevS, prevH[prevH.count - 1]), (prevS, prevH[prevH.count - 1]), (s, hs[j + 1]), (s, hs[j]), shadeSpan)
                    }
                }
            }
            prev = row; prevS = s; prevH = hs
        }
    }

    /// The lip's throw at `s`: 1 next to the white water, falling to `minThrow` `featherM` down the line.
    @inline(__always) private func throwAt(_ s: Double) -> Double {
        max(minThrow, min(1, 1 - (s - foamS) / featherM))
    }
    /// Side view (look pass 2026-12-21): the curl is thrown only near the white water and feathers to a thin line along
    /// the crest down the line.
    private var featherM: Double { side ? 7 : art.lip.featherM }
    private var minThrow: Double { side ? 0.04 : art.lip.minThrow }

    /// What the surface shader needs, worked out once a frame: numbers and pointers only, so a Debug build reads them
    /// without the reference counting and access checks that class properties and arrays cost per pixel.
    private struct Shade {
        var foam = 0.0, fw = 1.0, lowH = 0.0, wwTop = 0.0, edgeM = 0.0, lump = 0.0, crumble = 0.0, flow = 0.0, unitK = 0.0
        /// Side view: metres the white water's leading edge leans back toward its top, so it reads as a rolling pile of
        /// foam from the side rather than a wall (0 in the behind view).
        var roundM = 0.0
        /// Side view (look pass 2026-12-21): the white water is a rolling pile of foam, lower than the crest, its top in
        /// round lumps and its front rounded back by `pileR` metres at the top. Off in the behind view.
        var pile = false, pileR = 0.0, curlInside: UInt32 = 0
        var footTop = 0.0, footBottom = 0.0, footSpan = 1.0, shTop = 0.0, shDepth = 0.0, minThrow = 0.0, featherM = 1.0
        var camX = 0.0, camS = 0.0, sinYaw = 0.0, cosYaw = 1.0
        var shadow: UInt32 = 0, flats: UInt32 = 0, footCount = 1, wwCount = 1, w = 1
        var tops: UnsafeMutablePointer<Double>, bands: UnsafeMutablePointer<UInt32>, foot: UnsafeMutablePointer<UInt32>
        var ww: UnsafeMutablePointer<UInt32>, edge: UnsafeMutablePointer<Double>
        var px: UnsafeMutablePointer<UInt32>, fm: UnsafeMutablePointer<UInt8>, fs: UnsafeMutablePointer<UInt8>
        var behind: UnsafeMutablePointer<UInt32>
        var style: WhiteWaterStyle?

        /// The colour of a water pixel when it is one flat colour for a run (a band, the shadow under the lip, the
        /// flats past the foot's dither); nil when it needs drawing on its own (white water, the dither, above the crest).
        @inline(__always) func flat(_ s: Double, _ h: Double) -> UInt32? {
            if s < foam && h > lowH && h < wwTop { return nil }
            if h > 1 { return nil }
            if h >= footTop {
                if s >= foam && h > shTop - shDepth * max(minThrow, min(1, 1 - (s - foam) / featherM)) { return shadow }
                var b = 7
                while b > 0 && h > tops[b - 1] { b -= 1 }
                return bands[b]
            }
            return h <= footBottom ? flats : nil
        }

        /// One water pixel that is not part of a flat run: white water behind a crumbling leading edge, lumpy along its
        /// top; broken water above the old crest (the sky shows); the foot's dither into the flats; or a band pixel
        /// next to the white water.
        func pixel(_ x: Int, _ y: Int, _ i: Int, _ s: Double, _ h: Double) {
            if pile && s < foam && h > lowH, let style {
                let d = foam - s
                let a = Int((h * fw * 2.5 + crumble * 3).rounded(.down)) & 1023
                let b = Int((s * 3.2 - crumble * 1.1).rounded(.down)) & 1023
                // The top: lower than the crest ahead, rising a little toward the back (the crest there is lower), in
                // lumps that tumble along on the tick.
                // Round puffs along the top (like the scallops of a cloud) that roll back as the foam tumbles.
                let puff = abs(sin(s * 2.3 + crumble * 1.6)).squareRoot() * 0.13
                let top = 0.8 + 0.2 * min(1, d / 2.5) + puff + lump * (edge[b] * 1.6 - 0.8) * 0.5
                if h >= top {
                    // Above the pile: the sky behind, or just behind the front, the dark inside of the curl.
                    fm[i] = 0
                    px[i] = d > pileR || h > 1 ? behind[i] : curlInside
                    return
                } else {
                    let q = min(1, max(0, (h - 0.3) / max(0.05, top - 0.3)))
                    let e = foam - edgeM * (0.15 + 0.45 * edge[a]) - pileR * (1 - (1 - q * q).squareRoot())
                    if s < e {
                        let unit = unitK / max(0.7, -((0.5 - h) * fw - camX) * sinYaw + (s - camS) * cosYaw)
                        let lod = unit > 60 ? 0 : unit > 28 ? 1 : 2
                        // White along the top, pale lower down, never the navy pockets (an arcade pile, not a cliff).
                        var t = min(style.tone(u: s, v: (1 - h) * fw - flow, lod: lod), 2)
                        if h > top - 0.14 { t = 0 } else if h > 0.3 { t = min(t, 1) } else { t = max(t, 1) }
                        px[i] = ww[min(t, wwCount - 1)]
                        fm[i] = 2
                        fs[i] = UInt8(min(255, unit))
                        return
                    }
                }
            } else if s < foam && h > lowH && h < wwTop, let style {
                let a = Int((h * fw * 7.5 + crumble * 3).rounded(.down)) & 1023
                let up = max(0, h - 0.35)
                let e = foam - edgeM * (0.25 + 0.75 * edge[a]) - roundM * up * up
                let b = Int((s * 6.6 - crumble * 1.5).rounded(.down)) & 1023
                if s < e && h < 1.0 + lump * (edge[b] * 1.6 - 0.55) {
                    let unit = unitK / max(0.7, -((0.5 - h) * fw - camX) * sinYaw + (s - camS) * cosYaw)
                    let lod = unit > 60 ? 0 : unit > 28 ? 1 : 2
                    let t = style.tone(u: s, v: (1 - h) * fw - flow, lod: lod)
                    px[i] = ww[min(t, wwCount - 1)]
                    fm[i] = 2
                    fs[i] = UInt8(min(255, unit))
                    return
                }
            }
            fm[i] = 0
            if h > 1 { px[i] = behind[i]; return }
            if h >= footTop {
                if s >= foam && h > shTop - shDepth * max(minThrow, min(1, 1 - (s - foam) / featherM)) { px[i] = shadow; return }
                var b = 7
                while b > 0 && h > tops[b - 1] { b -= 1 }
                px[i] = bands[b]
            } else {
                // 4 x 4 ordered dither down the foot's ramp.
                let f = min(1, max(0, (footTop - h) / footSpan)) * Double(footCount - 1)
                let k = min(footCount - 2, Int(f))
                px[i] = Double(ArtNoise.bayerTable[(y & 3) << 2 | (x & 3)]) + 0.5 < (f - Double(k)) * 16 ? foot[k + 1] : foot[k]
            }
        }

        /// Colours one span of the surface. Runs of one flat colour are filled at once (found by halving: along a span
        /// the position changes linearly, so each colour is one run); the rest is drawn pixel by pixel.
        func span(_ y: Int, _ x0: Int, _ x1: Int, _ u0: Double, _ du: Double, _ v0: Double, _ dv: Double) {
            let row = y * w
            var x = x0
            while x <= x1 {
                let k = Double(x - x0), s = u0 + du * k, h = v0 + dv * k
                guard let c = flat(s, h) else {
                    pixel(x, y, row + x, s, h)
                    x += 1
                    continue
                }
                var lo = x, hi = x1
                if hi > lo && flat(u0 + du * Double(hi - x0), v0 + dv * Double(hi - x0)) != c {
                    while hi - lo > 1 {
                        let m = (lo + hi) / 2, km = Double(m - x0)
                        if flat(u0 + du * km, v0 + dv * km) == c { lo = m } else { hi = m }
                    }
                } else {
                    lo = hi
                }
                let n = lo - x + 1
                (px + row + x).update(repeating: c, count: n)
                (fm + row + x).update(repeating: 0, count: n)
                x = lo + 1
            }
        }
    }

    private static func table<T>(_ a: [T]) -> UnsafeMutablePointer<T> {
        let p = UnsafeMutablePointer<T>.allocate(capacity: max(1, a.count))
        p.initialize(from: a, count: a.count)
        return p
    }
    private lazy var shadeTables = (tops: Self.table(bandTops), bands: Self.table(bands), foot: Self.table(foot),
                                    ww: Self.table(wwTones), edge: Self.table(edgeNoise))
    private var behind = UnsafeMutablePointer<UInt32>.allocate(capacity: 1), behindCount = 1

    deinit {
        behind.deallocate()
        let t = shadeTables
        t.tops.deallocate(); t.bands.deallocate(); t.foot.deallocate(); t.ww.deallocate(); t.edge.deallocate()
    }

    /// The shader for this frame. The backdrop as drawn is kept, for broken water piled above the old crest line
    /// that lets the sky show through.
    private func makeShade() -> Shade {
        let f = art.face, ww = art.whiteWater, t = shadeTables
        let n = back.w * back.h
        if behindCount != n { behind.deallocate(); behind = .allocate(capacity: n); behindCount = n }
        behind.update(from: back.pixels, count: n)
        let style = WhiteWaterStyles.style(whiteWater ?? WhiteWaterStyles.selected, ww)
        var c = Shade(tops: t.tops, bands: t.bands, foot: t.foot, ww: t.ww, edge: t.edge, px: back.pixels, fm: back.foamMask,
                      fs: back.foamScale, behind: behind, style: style)
        c.foam = foamS; c.fw = faceWidth; c.lowH = side ? -0.15 : ww.lowH; c.wwTop = style == nil ? -Double.infinity : 2.0
        c.edgeM = ww.edgeM; c.lump = ww.topLumpH * (side ? 1.4 : 1); c.roundM = 0; c.pile = side; c.pileR = 1.3; c.curlInside = hollowTones[hollowTones.count - 1]; c.crumble = Double(artTick) / 60 * 0.6
        c.flow = ww.flowMps * Double(artTick) / 60; c.unitK = focal * scale / Double(Self.pixelPoints)
        c.footTop = f.footTopH; c.footBottom = f.footBottomH; c.footSpan = f.footTopH - f.footBottomH
        c.shTop = shadowTopH; c.shDepth = f.shadowDepthH * (side ? 0.35 : 1); c.minThrow = minThrow; c.featherM = featherM
        c.camX = camX; c.camS = camS; c.sinYaw = sinYaw; c.cosYaw = cosYaw
        c.shadow = shadow; c.flats = foot[foot.count - 1]; c.footCount = foot.count; c.wwCount = wwTones.count; c.w = back.w
        return c
    }

    /// Thin ribs of water up the face, one tone lighter than the band they cross, broken into dashes: dense near the
    /// rider, sparse far down the line, fading out as they reach the flats. Fixed to the water, so they stream past.
    private func drawRibs(_ view: Pose) {
        let r = art.ribs, f = art.face
        let k0 = Int(((camS + 1.2) / r.nearSpacingM).rounded(.up)), k1 = Int(((view.s + r.aheadM) / r.nearSpacingM).rounded(.down))
        guard k0 <= k1 else { return }
        let farEvery = max(1, Int((r.farSpacingM / r.nearSpacingM).rounded()))
        let steps = Int(((r.topH - 0.03) / 0.02).rounded())
        for k in k0...k1 {
            let s = Double(k) * r.nearSpacingM
            if s < foamS + 0.3 { continue }
            if s > view.s + r.nearRangeM && k % farEvery != 0 { continue }
            if ArtNoise.hash(k, 5) < 1 - r.keep { continue }
            let c = crest(s), th = throwAt(s)
            var last: P?
            for j in 0...steps {
                let h = 0.03 + Double(j) * 0.02
                let w = wavePoint(s, h, crestM: c), p = pix(s, w.x, w.y)
                defer { last = (p.x, p.y) }
                guard let a = last, ArtNoise.hash(k, j / 5) > 1 - r.dashKeep else { continue }
                var b = 7
                while b > 0 && h > f.bandTops[b - 1] { b -= 1 }
                let inShadow = h > f.shadowTopH - f.shadowDepthH * th
                // Toward the flats, the rib thins out in an ordered dither.
                let fade = h < r.fadeBelowH ? Int(16 * (h - 0.03) / (r.fadeBelowH - 0.03)) : 16
                ribLine(a, (p.x, p.y), inShadow ? bands[0] : ribTones[b], keep: fade)
            }
        }
    }

    private func ribLine(_ a: P, _ b: P, _ c: UInt32, keep: Int) {
        let span = max(abs(b.x - a.x), abs(b.y - a.y))
        guard span.isFinite, span < 2000 else { return }
        let n = max(1, Int(span.rounded(.up)))
        for t in 0...n {
            let x = Int((a.x + (b.x - a.x) * Double(t) / Double(n)).rounded(.down)), y = Int((a.y + (b.y - a.y) * Double(t) / Double(n)).rounded(.down))
            guard x >= 0, y >= 0, x < back.w, y < back.h, back.foamMask[y * back.w + x] == 0 else { continue }
            if keep < 16 && ArtNoise.bayer(x, y) >= keep { continue }
            back.set(x, y, c)
        }
    }

    /// Short glints on the flats in white and the palest blue, fixed to the water and twinkling on the tick.
    private func drawGlints() {
        let g = art.glints
        let k0 = Int((camS + 1.2).rounded(.up)), k1 = Int((camS + g.rangeM).rounded(.down))
        guard k0 <= k1 else { return }
        let blink = artTick / max(1, g.twinkleTicks)
        for k in k0...k1 {
            for j in 0..<g.perMetre {
                let s = Double(k) + ArtNoise.hash(k, j * 3 + 1)
                if s < foamS { continue }
                if ArtNoise.hash3(k, j, blink) < 0.3 { continue }
                let h = g.lowH + (g.highH - g.lowH) * ArtNoise.hash(k, j * 3 + 2)
                let w = wavePoint(s, h), p = pix(s, w.x, w.y)
                let len = Int(2 + p.unit * 0.08)
                let col = glintTones[ArtNoise.hash(j, k) > 0.5 ? 0 : 1]
                let y = Int(p.y.rounded(.down)), x0 = Int(p.x.rounded(.down))
                guard y >= 0, y < back.h else { continue }
                for x in x0..<(x0 + len) where x >= 0 && x < back.w && back.foamMask[y * back.w + x] == 0 { back.set(x, y, col) }
            }
        }
    }

    // MARK: - The lip

    /// The lip, thrown from the crest toward the shore as an arch (up a little, forward, then down), furthest over next
    /// to the white water and only feathering far down the line. Near the crest it is a sheet of blue; at a ragged line
    /// it turns to foam, one connected mass whose edge is lobes of uneven size with small teeth and the odd claw, the
    /// last part of each lobe hooking down and back under. Drawn far to near in strips about a pixel apart.
    private func drawLip(_ view: Pose) {
        let L = art.lip, side = self.side
        let H0 = drawnFace, RX = L.reachX * H0, RU = L.rise * H0, DROP = L.drop * H0 * (side ? 0.45 : 1)
        let hookK = side ? 0.15 : 1.0
        func psiMax(_ s: Double) -> Double {
            let base = Double.pi * (0.26 + 0.40 * throwAt(s))
            let n = ArtNoise.fbm(s * 1.9 + 100)
            // Side view: a smooth roll with no claws or teeth (from the side, the lobes hung down like icicles).
            if side { return base * (0.80 + 0.30 * n) }
            let claw = max(0, ArtNoise.value(s * 4.3 + 50) - 0.62) * 1.6
            let small = abs(ArtNoise.value(s * 8.7 + 7) - 0.5) * 0.5
            return base * (0.58 + 0.60 * n + claw + small)
        }
        struct Strip { let s: Double, t: Double, pm: Double, crestX: Double, crestY: Double, unit: Double, at: P }
        var strips: [Strip] = []
        // Side view: the camera stands out on the flats, so the lip is seen well up the line behind it too; where the
        // lip is thrown over the rider (the barrel), drawSideCurtain draws it instead.
        var s = side ? max(foamS + (barrelK < 0.5 ? 0.4 : -0.3), camS - 30) : max(foamS - 0.3, camS + 0.8)
        if side && barrelK > 0.5 { s = max(s, barrelS1 - 0.2) }
        let end = view.s + L.aheadM
        // Strips about `L.stripPx` apart on screen: the crest's own movement on screen per metre, measured from the
        // last strip, with the throw's reach (which moves further) allowed for.
        var perM = 0.0
        while s < end {
            let c = wavePoint(s, 1, crestM: crest(s))
            let p = pix(s, c.x, c.y)
            if let last = strips.last {
                perM = ((p.x - last.at.x) * (p.x - last.at.x) + (p.y - last.at.y) * (p.y - last.at.y)).squareRoot() / (s - last.s)
            }
            strips.append(Strip(s: s, t: throwAt(s), pm: psiMax(s), crestX: c.x, crestY: c.y, unit: p.unit, at: (p.x, p.y)))
            let onScreen = max(perM, p.unit * 0.25) * (1 + RX * throwAt(s))
            s += max(0.02, min(0.5, L.stripPx / onScreen))
        }
        guard strips.count > 1 else { return }
        func point(_ st: Strip, _ psi: Double) -> P {
            var x = st.crestX + RX * st.t * (1 - cos(psi))
            var y = st.crestY + (psi < .pi / 2 ? RU * sin(psi) : RU - (RU + DROP * st.t) * (1 - sin(psi)))
            let e = max(0, psi - (1 - L.hookPart) * st.pm)
            x -= L.hookX * RX * st.t * e * e * hookK
            y -= L.hookY * H0 * st.t * e * hookK
            let q = pix(st.s, x, y)
            return (q.x, q.y)
        }
        let W = Double(back.w)
        // Each strip's outline (crest, then `np` points out along the throw) is shared by the pair on either side of
        // it: worked out once and kept for the next pair when it needs the same number of points.
        func outline(_ st: Strip, _ np: Int) -> [P] {
            var o: [P] = [st.at]
            o.reserveCapacity(np + 1)
            for k in 1...np { o.append(point(st, st.pm * Double(k) / Double(np))) }
            return o
        }
        var kept: (i: Int, np: Int, pts: [P]) = (-1, 0, [])
        for i in stride(from: strips.count - 2, through: 0, by: -1) {
            let a = strips[i], b = strips[i + 1]
            if (a.at.x < -60 && b.at.x < -60) || (a.at.x > W + 60 && b.at.x > W + 60) || (a.at.y < -60 && b.at.y < -60) { continue }
            let lenM = RX * a.t * a.pm + 0.3 * H0 * a.t
            let np = max(3, min(26, Int(lenM * a.unit / 1.5)))
            let ob = kept.i == i + 1 && kept.np == np ? kept.pts : outline(b, np)
            let oa = outline(a, np)
            kept = (i, np, oa)
            // Side view: a blue curl, thick at the crest, turning white only toward its feathered tip.
            let start = side ? 0.42 + 0.18 * ArtNoise.value(a.s * 3.7 + 9) : 0.10 + 0.16 * ArtNoise.value(a.s * 3.7 + 9)
            let scale = UInt8(min(255, a.unit))
            for k in 0..<np {
                let f = (Double(k) + 0.5) / Double(np)
                let pa = oa[k], pb = ob[k], qa = oa[k + 1], qb = ob[k + 1]
                // The piece nearest the camera runs off the side of the screen: it dissolves there instead of being cut.
                let cx = (pa.x + qa.x) / 2, edge = min(cx, W - cx)
                let keep = edge >= Double(L.edgeFadePx) ? 16 : max(0, Int(16 * edge / Double(L.edgeFadePx)))
                if keep == 0 { continue }
                if f < start {
                    let col = k == 0 ? sheet[0] : (f < start * 0.5 ? sheet[1] : sheet[2])
                    back.quad(pa, pb, qb, qa, col, foamKind: 0, keep: keep)
                } else {
                    let v = ArtNoise.fbm(a.s * 2.6, f * lenM * 3.4 + a.s * 0.9) + 0.22 * f - 0.10
                    let tone = L.foamCuts.firstIndex { v < $0 } ?? L.foamCuts.count
                    // Side view: down the line, where the lip only feathers, its white edge is a clean line with no
                    // spray off it (spray stays at the curl and the white water).
                    let spraying = !side || a.t > 0.75
                    back.quad(pa, pb, qb, qa, lipFoam[spraying ? tone : 0], foamKind: spraying ? 1 : nil, scale: scale, keep: keep)
                }
            }
        }
    }

    // MARK: - Side view (owner 2026-12-20)

    /// Side view (look pass 2026-12-21): the face's top edge as one dark line, down the line from the white water, so
    /// the wave reads as a clean shape against the sky. The lip and its foam are drawn over it near the curl.
    private func drawCrestOutline() {
        var s = max(foamS, camS - 30), last: (x: Double, y: Double)?
        let end = camS + 60
        while s < end {
            let c = wavePoint(s, 1, crestM: crest(s)), p = pix(s, c.x, c.y)
            if let a = last { back.line((a.x, a.y - 1), (p.x, p.y - 1), outline) }
            last = (p.x, p.y)
            s += max(0.08, min(0.6, 1.5 / max(1, p.unit)))
        }
    }

    /// Side view (look pass 2026-12-21): the breaking curl, the classic side-on shape. From the crest just ahead of the
    /// white water the lip pitches up and over toward it and lands on the foam pile: thick and blue where it leaves the
    /// crest, thinning to a white foam tip (outlined and sprayed with the rest of the foam). The dark inside of the curl
    /// under it is the surface shader's (`curlInside`).
    private func drawSideCurl() {
        let r = 1.3, n = 26
        let p0 = (s: foamS + 0.5, h: 1.0), p1 = (s: foamS - 0.7, h: 1.17), p2 = (s: foamS - r - 0.9, h: 0.8)
        func at(_ t: Double, _ down: Double) -> P {
            let u = 1 - t
            let s = u * u * p0.s + 2 * u * t * p1.s + t * t * p2.s
            let h = u * u * p0.h + 2 * u * t * p1.h + t * t * p2.h - down
            let w = wavePoint(s, h), q = pix(s, w.x, w.y)
            return (q.x, q.y)
        }
        let thick = { (t: Double) in 0.2 * (1 - t) + 0.035 }
        for j in 0..<n {
            let t0 = Double(j) / Double(n), t1 = Double(j + 1) / Double(n)
            let foamTip = t0 > 0.55
            for k in 0..<3 {
                let a0 = Double(k) / 3, a1 = Double(k + 1) / 3
                let o0 = at(t0, thick(t0) * a0), o1 = at(t1, thick(t1) * a0)
                let i0 = at(t0, thick(t0) * a1), i1 = at(t1, thick(t1) * a1)
                if foamTip {
                    let v = ArtNoise.fbm(t0 * 7 + Double(artTick) / 50, Double(k))
                    back.quad(o0, o1, i1, i0, lipFoam[v < 0.45 ? 0 : v < 0.6 ? 1 : 2], foamKind: 1, scale: 60)
                } else {
                    back.quad(o0, o1, i1, i0, k == 0 ? sheet[0] : k == 1 ? sheet[1] : sheet[2], foamKind: 0)
                    if k == 0 { back.line((o0.x, o0.y - 1), (o1.x, o1.y - 1), outline) }
                }
            }
        }
    }

    /// Side view: the face's texture as short streaks along the line, one tone lighter than the band they lie on.
    /// Fixed to the water, so they stream past as the rider moves. (The behind view's ribs run up the face; seen from
    /// the side they stood in vertical dashes that read as rain.)
    private func drawStreaks() {
        let spacing = 0.7
        let k0 = Int(((camS - 30) / spacing).rounded(.up)), k1 = Int(((camS + 60) / spacing).rounded(.down))
        guard k0 <= k1 else { return }
        for k in k0...k1 {
            let s = Double(k) * spacing
            if s < foamS + 0.4 { continue }
            for j in 0..<3 where ArtNoise.hash(k, j + 11) > 0.45 {
                let h = 0.1 + 0.78 * ArtNoise.hash(k, j + 21)
                let len = 0.5 + 1.6 * ArtNoise.hash(k, j + 31)
                if s + len < foamS + 0.4 { continue }
                let w0 = wavePoint(s, h), w1 = wavePoint(s + len, h)
                let p0 = pix(s, w0.x, w0.y), p1 = pix(s + len, w1.x, w1.y)
                var b = 7
                while b > 0 && h > bandTops[b - 1] { b -= 1 }
                let inShadow = h > shadowTopH - art.face.shadowDepthH * 0.35 * throwAt(s)
                // Toward the flats they thin out in an ordered dither, as the ribs did.
                let fade = h < 0.3 ? max(4, Int(16 * h / 0.3)) : 16
                ribLine((p0.x, p0.y), (p1.x, p1.y), inShadow ? bands[0] : ribTones[b], keep: fade)
            }
        }
    }

    /// Side view, covered: the face behind the rider goes dark under the thrown lip (the hollow), darkest deep in
    /// toward the foam ball and lighter toward the mouth, in a few dithered steps.
    private func drawSideHollow(_ view: Pose) {
        guard barrelK > 0.02 else { return }
        let s0 = barrelS0, s1 = min(barrelS1, view.s + 0.5), len = max(0.5, barrelS1 - s0)
        let keep = max(1, min(16, Int((16 * barrelK).rounded())))
        var s = s0
        while s < s1 {
            let n = min(s1, s + 0.2)
            let deep = (barrelS1 - s) / len        // 1 at the foam ball ... 0 at the mouth
            let tone = hollowTones[min(hollowTones.count - 1, max(0, Int((1 - deep) * Double(hollowTones.count))))]
            let ca = crest(s), cb = crest(n)
            let a0 = wavePoint(s, 0.04, crestM: ca), a1 = wavePoint(s, 1, crestM: ca)
            let b0 = wavePoint(n, 0.04, crestM: cb), b1 = wavePoint(n, 1, crestM: cb)
            let pa0 = pix(s, a0.x, a0.y), pa1 = pix(s, a1.x, a1.y), pb0 = pix(n, b0.x, b0.y), pb1 = pix(n, b1.x, b1.y)
            back.quad((pa0.x, pa0.y), (pa1.x, pa1.y), (pb1.x, pb1.y), (pb0.x, pb0.y), tone, foamKind: 0, keep: keep)
            s = n
        }
    }

    /// Side view, covered (look pass 2026-12-21): the lip pitched forward from the crest and hanging in front of the
    /// face along the barrel, as a classic side-on tube. Thick and dark where it leaves the crest, lighter as it thins,
    /// ending in a feathered white edge with spray falling off it. Deep in (toward the foam ball) it reaches the water;
    /// over the rider its edge lifts in a rounded arch above the head, so the rider shows inside the dark hollow; the
    /// foam ball churns at the back and the mouth curls white ahead of the rider. Presentation only.
    private func drawSideCurtain(_ view: Pose) {
        guard barrelK > 0.02 else { return }
        let s0 = barrelS0 - 0.2, s1 = barrelS1, k = barrelK, len = max(0.5, s1 - s0)
        let board = front.at(onWave(view.s, view.h, lift: view.z * 1.4).point)
        let headY = board.y - Double(sprites?.pixelsPerBodyHeight ?? 40) * 1.15 - 5
        let np = 14, arch = 1.7
        // The lip leaves the crest and falls out in front of the face (toward the camera) in a quarter ellipse that lands
        // on the water just past the trough deep in; toward the mouth it has not fallen as far.
        let reach = faceWidth * 1.08
        func column(_ s: Double) -> [P] {
            let deep = min(1, max(0, (s1 - s) / len))           // 1 deep in ... 0 at the mouth
            let fall = min(1, k * (0.3 + 0.95 * deep) / 1.25) * Double.pi / 2
            let c = wavePoint(s, 1, crestM: crest(s))
            let u = (s - view.s) / arch
            let window = abs(u) < 1 ? pow(cos(u * .pi / 2), 0.6) : 0
            var out: [P] = []
            out.reserveCapacity(np + 1)
            // Straight on screen from the crest to where the lip has fallen to, so the sheet never folds over itself.
            let top = pix(s, c.x, c.y), bot = pix(s, c.x + reach * sin(fall), c.y * cos(fall))
            for i in 0...np {
                let f = Double(i) / Double(np)
                let x = top.x + (bot.x - top.x) * f, y = top.y + (bot.y - top.y) * f
                out.append((x, y - window * max(0, y - headY)))
            }
            return out
        }
        var s = s0
        var prev = column(s)
        var edge: [P] = [prev[np]]
        while s < s1 {
            let n = min(s1, s + 0.2)
            let next = column(n)
            for i in 0..<np {
                let f = (Double(i) + 0.5) / Double(np)
                let a = prev[i], b = next[i], c = next[i + 1], d = prev[i + 1]
                let col: UInt32
                if f < 0.08 { col = sheet[0] }
                else if f < 0.36 { col = sheet[2] }
                else if f < 0.64 { col = sheet[1] }
                else if f < 0.8 { col = sheet[0] }
                else { col = lipFoam[ArtNoise.fbm(n * 2.6, f * 6 + Double(artTick) / 40) < 0.5 ? 0 : 1] }
                front.quad(a, b, c, d, col)
            }
            // The lip's top edge, dark against the sky.
            front.line((prev[0].x, prev[0].y - 1), (next[0].x, next[0].y - 1), outline)
            edge.append(next[np])
            prev = next; s = n
        }
        // The feathered edge: white drops falling off the bottom of the curtain, thinning further down.
        let seed = artTick / max(1, art.spray.everyTicks)
        for (j, e) in edge.enumerated() {
            for q in 0..<4 {
                let x = Int((e.x + (ArtNoise.hash3(j, q, seed) - 0.5) * 6).rounded(.down))
                let y = Int((e.y + 1 + ArtNoise.hash3(q, j, seed &+ 1) * 5).rounded(.down))
                if ArtNoise.hash3(x, y, seed &+ 2) < 0.55 { front.set(x, y, q == 0 ? lipFoam[0] : sprayTones[1]) }
            }
        }
        // The foam ball at the back of the barrel, churning on the tick.
        let tick = Double(artTick)
        for i in 0..<18 {
            let ss = barrelS0 + 0.3 + (ArtNoise.hash(i, 3) - 0.5) * 1.6
            let hh = 0.02 + 0.55 * ArtNoise.hash(i, 4)
            let w = wavePoint(ss, hh), p = pix(ss, w.x + 0.6, w.y)
            let r = p.unit * (0.18 + 0.22 * ArtNoise.hash(i, 5) + 0.06 * sin(tick / 7 + Double(i) * 1.7)) * k
            front.disc(p.x, p.y, r, i % 4 == 0 ? lipFoam[1] : lipFoam[0], rim: i % 2 == 0 ? lipFoam[1] : nil)
        }
        // The mouth: a white hook from the lip down to the curtain's edge, bulging ahead of the rider.
        let mouth = column(s1)
        guard let top = mouth.first, let bottom = mouth.last else { return }
        let tall = abs(bottom.y - top.y), m = 10
        var outer: [P] = [], inner: [P] = []
        for i in 0...m {
            let t = Double(i) / Double(m), y = top.y + (bottom.y - top.y) * t, x = top.x + (bottom.x - top.x) * t
            outer.append((x + tall * 0.30 * sin(Double.pi * t), y))
            inner.append((x + tall * 0.16 * sin(Double.pi * t), y))
        }
        for i in 0..<m {
            front.quad(inner[i], outer[i], outer[i + 1], inner[i + 1], i == 0 || i == m - 1 ? lipFoam[1] : lipFoam[0])
            front.line(inner[i], inner[i + 1], sheet[2], thick: 1)
            front.line(outer[i], outer[i + 1], outline, thick: 1)
        }
    }

    // MARK: - Wake, warning, spray, wipeout, rider

    /// The board leaves a two-line track on the face that fades from white to the palest blue.
    private func drawWake(_ st: FreeState, _ view: Pose, _ dt: Double) {
        for i in wake.indices { wake[i].age += dt }
        let life = side ? (sideArt?.wakeLifeS ?? 0.45) : 1.4
        wake.removeAll { $0.age > life }
        if st.mode != .done && st.mode != .air && view.z <= 0.01 && dt > 0 { wake.append((view.s, view.h, 0)) }
        if side { drawSprayTrail(life); return }
        guard wake.count > 1 else { return }
        for i in 1..<wake.count {
            let a = wake[i - 1], b = wake[i]
            let c = b.age < 0.35 ? wakeTones[0] : wakeTones[1]
            for side in [-0.03, 0.03] {
                let spread = side * (1 + b.age * 2)
                let wa = wavePoint(a.s, a.h + spread), wb = wavePoint(b.s, b.h + spread)
                let pa = pix(a.s, wa.x, wa.y), pb = pix(b.s, wb.x, wb.y)
                back.line((pa.x, pa.y), (pb.x, pb.y), c, dither: b.age > 0.8)
            }
        }
    }

    /// Side view (look pass 2026-12-21): a short, soft spray trail behind the board instead of the two wake lines (from
    /// the side they read as wires): puffs of single white and pale pixels that lift, spread and thin out within `life`
    /// seconds. Each puff's scatter is hashed from where on the water it was left, so it holds still as it fades.
    private func drawSprayTrail(_ life: Double) {
        for b in wake {
            let fade = min(1, b.age / life)
            let w = wavePoint(b.s, b.h), p = pix(b.s, w.x, w.y)
            guard p.x > -20, p.y > -20, p.x < Double(back.w) + 20, p.y < Double(back.h) + 20 else { continue }
            let seed = Int((b.s * 97).rounded(.down))
            let n = max(1, Int((4 * (1 - fade)).rounded()))
            let r = 1.2 + 4.5 * fade
            for k in 0..<n {
                let dx = (ArtNoise.hash3(seed, k, 5) - 0.5) * 2 * r
                let dy = -ArtNoise.hash3(k, seed, 9) * r * 0.9 - 1 - 3 * fade
                let x = Int((p.x + dx).rounded(.down)), y = Int((p.y + dy).rounded(.down))
                guard x >= 0, y >= 0, x < back.w, y < back.h else { continue }
                // Thins out as it fades: past halfway only every other puff pixel stays.
                if fade > 0.5 && ArtNoise.hash3(x, y, seed) < fade - 0.3 { continue }
                back.set(x, y, fade < 0.3 ? wakeTones[0] : wakeTones[1])
            }
        }
    }

    /// The white water closing in behind, off screen at this camera: foam flecks creep up from the bottom edge, densest
    /// on the bottom row, in white and pale blue.
    private func drawFoamWarning(gapM: Double) {
        let rows = foamWarning.rows(gapM: gapM)
        foamRows = rows
        guard rows > 0 else { return }
        let drift = artTick / 10
        for r in 0..<rows {
            let y = front.h - 1 - r
            // Out of 16: nearly solid at the bottom, thinning to a sparse speckle at the top row.
            let density = 2 + 14 * (rows - r) / rows
            for x in 0..<front.w {
                let n = ((x &+ drift) &* 73856093) ^ (y &* 19349663) ^ (x &* 83492791)
                let k = (n >> 4) & 15
                guard k < density, (x + y) & 1 == 0 || r < rows / 3 else { continue }
                front.set(x, y, (n >> 9) & 3 == 0 ? warningTones[1] : warningTones[0])
            }
        }
    }

    /// Trick spray (Effects.swift) in the lip spray's style: each drop a small scatter of single white pixels, one in
    /// twelve of them a 3-pixel cluster, with the pale second tone between.
    private func drawSpray(_ spray: Spray?) {
        guard let spray = spray else { return }
        let seed = artTick / max(1, art.spray.everyTicks)
        for (i, d) in spray.drops.enumerated() {
            let lip = wavePoint(d.s, 1.0)
            let p = pix(d.s, lip.x + d.x, lip.y + d.y)
            let r = p.unit * d.size * (1 - 0.7 * d.age / spray.life)
            let n = max(1, min(art.trickSpray.maxPixels, Int(r * art.trickSpray.pixelsPerRadius)))
            for k in 0..<n {
                let a = ArtNoise.hash3(i, k, seed) * 2 * .pi, dist = ArtNoise.hash3(k, i, seed &+ 1) * r
                let x = Int((p.x + cos(a) * dist).rounded(.down)), y = Int((p.y + sin(a) * dist).rounded(.down))
                let pick = ArtNoise.hash3(x, y, seed &+ 2)
                if pick < 0.8 {
                    front.set(x, y, sprayTones[0])
                    if pick < 0.08 { front.set(x + 1, y, sprayTones[0]); front.set(x, y - 1, sprayTones[0]) }
                } else {
                    front.set(x, y, sprayTones[1])
                }
            }
        }
    }

    /// Wipeouts: the drawings play the fall; here the drawing is thrown or drifts, and the foam rolls over.
    /// Over the top: thrown up and out the back, board and surfer parting, then gone behind the wave.
    /// White water: a wall of foam rolls over the surfer, who tumbles under as the board pops up.
    private func drawWipeout(_ wipeout: Wipeout?, _ view: Pose, _ time: Double) {
        let g = onWave(view.s, view.h)
        let u = g.unit, o = g.point
        func pose(_ pivot: SKNode, _ holder: SKNode, dx: CGFloat, dy: CGFloat, turn: CGFloat, alpha: CGFloat) {
            let centre = CGPoint(x: o.x, y: o.y + 0.5 * u), p = Self.pixelPoints
            // Thrown in whole art pixels, so the drawing stays on the canvases' pixel grid.
            pivot.position = CGPoint(x: centre.x + ((dx * u) / p).rounded() * p, y: centre.y + ((dy * u) / p).rounded() * p)
            holder.position = CGPoint(x: -centre.x, y: -centre.y)
            pivot.zRotation = turn
            pivot.alpha = alpha
        }
        guard let w = wipeout else {
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            pose(bodyPivot, bodyHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            return
        }
        let p = CGFloat(w.progress)
        switch w.kind {
        case .overTop:
            // Up for the first 45%, then down behind the lip and out of sight by 80%.
            let rise = sin(min(1, p / 0.45) * .pi / 2), fall = max(0, (p - 0.45) / 0.35)
            let gone = max(0, 1 - max(0, p - 0.65) / 0.15)
            // The drawings tumble; the drawing as a whole is thrown up and back, then drops behind the lip.
            pose(bodyPivot, bodyHolder, dx: -1.2 * p, dy: 2.4 * rise - 4.5 * fall * fall, turn: 0, alpha: gone)
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
        case .whiteWater:
            let under = min(1, p / 0.4)
            // The drawings go under and the board pops out; the drawing only drifts with the foam, and fades at the end.
            pose(bodyPivot, bodyHolder, dx: 0.4 * under, dy: -0.2 * under, turn: 0, alpha: max(0, 1 - max(0, p - 0.85) / 0.15))
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            guard paints else { return }
            // The foam swells over the spot (in front of the rider), then thins so the end of it is readable.
            let swell = min(1, p / 0.35), thin = p < 0.75 ? 1 : 1 - (p - 0.75) / 0.25 * 0.6
            for i in 0..<14 {
                let a = CGFloat(i) * 2.4, ring = CGFloat(i % 3) * 0.75
                let churn = CGFloat(sin(time * 14 + Double(i) * 1.9)) * 0.12
                let r = u * (0.35 + 0.85 * swell + churn) * thin
                let x = o.x + u * (cos(a) * ring * swell * 1.5), y = o.y + u * (sin(a) * ring * swell * 0.8 + 0.5 * swell)
                let q = front.at(CGPoint(x: x, y: y))
                front.disc(q.x, q.y, Double(r / front.pixel), i % 3 == 0 ? wipeoutTones[0] : wipeoutTones[1], rim: wipeoutTones[2])
            }
        }
    }

    private func drawSurfer(_ st: FreeState, _ view: Pose, _ look: RiderDraw) {
        let g = onWave(view.s, view.h, lift: view.z * 1.4)
        // In the air, a dithered shadow on the face below.
        if paints && view.z > 0.05 {
            let p = onWave(view.s, view.h), c = back.at(p.point), u = Double(p.unit / back.pixel)
            let rx = 0.9 * u, ry = max(0.5, 0.14 * u)
            let y0 = max(0, Int(c.y - ry)), y1 = min(back.h - 1, Int(c.y + ry))
            let x0 = max(0, Int(c.x - rx)), x1 = min(back.w - 1, Int(c.x + rx))
            if c.x.isFinite && c.y.isFinite && y0 <= y1 && x0 <= x1 { for y in y0...y1 {
                for x in x0...x1 where (x + y) & 1 == 0 {
                    let dx = (Double(x) - c.x) / rx, dy = (Double(y) - c.y) / ry
                    if dx * dx + dy * dy <= 1 { back.set(x, y, airShadow) }
                }
            } }
        }

        riderUnit = g.unit
        // The drawing's pivot (the board's centre) sits on the wave, drawn pixel for pixel: exactly 2 points per art
        // pixel, never rotated. The anchor is the pivot pixel's centre, so putting the position on a canvas pixel's
        // centre puts every sprite pixel on the canvases' grid.
        guard let t = texture(side: look.side, column: look.column) else { rider.isHidden = true; return }
        rider.isHidden = false
        if rider.texture !== t { rider.texture = t; rider.size = t.size() }
        let p = Self.pixelPoints
        rider.setScale(p)
        rider.zRotation = 0
        if g.point.x.isFinite && g.point.y.isFinite {
            rider.position = CGPoint(x: ((g.point.x / p).rounded(.down) + 0.5) * p, y: ((g.point.y / p).rounded(.down) + 0.5) * p)
        }
    }
}
