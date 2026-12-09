import XCTest
import ImageIO
import UniformTypeIdentifiers
import SpriteKit
import SurfCore
@testable import SurfExe

/// The riding view's pixel art (sprint B, owner decisions of 2026-12-05): palette, whole-pixel movement, replays, and
/// the review frames for the owner. Frames are composited here exactly as SpriteKit shows them: the back canvas, the
/// rider sprite at 1 texture pixel per art pixel, then the front canvas.
final class WaveArtTests: XCTestCase {
    static let repo = RecordedRides.repo
    static let review = repo.appendingPathComponent("art/wave/review")
    static let size = CGSize(width: 390, height: 844)

    // MARK: - Rendering helpers

    struct Frame {
        let w: Int, h: Int
        var px: [UInt32]
        /// The canvases alone (without the rider sprite).
        var canvasOnly: [UInt32]
    }

    static func sprites(_ content: GameContent) throws -> RiderSprites {
        let look = content.presentation.rider
        return try RiderSprites(directory: Bundle.main.resourceURL!, variant: look.variant, ramps: look.ramps)
    }

    static func renderer(_ content: GameContent, whiteWater: String? = nil) throws -> WaveRenderer {
        let r = WaveRenderer(presentation: content.presentation)
        r.resize(size)
        r.setRider(try sprites(content), bodyHeightM: content.presentation.rider.bodyHeightM)
        r.whiteWater = whiteWater
        return r
    }

    /// The pixels on screen after a draw: back canvas, rider, front canvas.
    static func composite(_ r: WaveRenderer, sprites: RiderSprites, look: WaveRenderer.RiderDraw = .init()) -> Frame {
        let back = r.canvases.back, front = r.canvases.front
        var out = back.px
        let canvasOnly: [UInt32] = zip(back.px, front.px).map { b, f in f >> 24 != 0 ? f : b }
        if !r.riderSprite.isHidden, let im = sprites.image(side: look.side, column: look.column) {
            let f = r.riderFrame
            let x0 = Int((f.minX / 2).rounded()), y0 = Int(((size.height - f.maxY) / 2).rounded())
            let px = rgba(im)
            for j in 0..<im.height { for i in 0..<im.width {
                let v = px[j * im.width + i]
                guard v >> 24 != 0 else { continue }
                let x = x0 + i, y = y0 + j
                if x >= 0 && y >= 0 && x < back.w && y < back.h { out[y * back.w + x] = v }
            } }
        }
        let fp = front.px
        for i in out.indices where fp[i] >> 24 != 0 { out[i] = fp[i] }
        return Frame(w: back.w, h: back.h, px: out, canvasOnly: canvasOnly)
    }

    static func rgba(_ im: CGImage) -> [UInt32] {
        var px = [UInt32](repeating: 0, count: im.width * im.height)
        px.withUnsafeMutableBytes { b in
            let ctx = CGContext(data: b.baseAddress, width: im.width, height: im.height, bitsPerComponent: 8, bytesPerRow: im.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
            ctx.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height))
        }
        return px
    }

    /// Writes RGBA pixels as a PNG, enlarged `k` times nearest-neighbour; `crop` in art pixels.
    static func writePNG(_ f: Frame, _ url: URL, k: Int = 2, crop: CGRect? = nil) throws {
        let c = crop ?? CGRect(x: 0, y: 0, width: f.w, height: f.h)
        let cw = Int(c.width), ch = Int(c.height), cx = Int(c.minX), cy = Int(c.minY)
        var out = [UInt32](repeating: 0, count: cw * k * ch * k)
        for y in 0..<(ch * k) { for x in 0..<(cw * k) {
            let sx = cx + x / k, sy = cy + y / k
            out[y * cw * k + x] = sx >= 0 && sy >= 0 && sx < f.w && sy < f.h ? f.px[sy * f.w + sx] | 0xFF00_0000 : 0xFF00_0000
        } }
        let data = out.withUnsafeBufferPointer { Data(buffer: $0) } as CFData
        let im = CGImage(width: cw * k, height: ch * k, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: cw * k * 4,
                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                         provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, im, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }

    /// Two frames side by side with a grey gap.
    static func sideBySide(_ a: Frame, _ b: Frame) -> Frame {
        let gap = 6, w = a.w + gap + b.w
        var px = [UInt32](repeating: PixelCanvas.color(0x808080), count: w * a.h)
        for y in 0..<a.h {
            for x in 0..<a.w { px[y * w + x] = a.px[y * a.w + x] }
            for x in 0..<b.w { px[y * w + a.w + gap + x] = b.px[y * b.w + x] }
        }
        return Frame(w: w, h: a.h, px: px, canvasOnly: px)
    }

    struct Scene {
        let name: String
        var wave: String? = nil      // a WaveRecord in data/waves, or Newport's representative wave
        let ahead: Double            // metres of the rider ahead of the foam front
        let h: Double                // fraction of the face
        var s: Double = 60
        var tick = 600
        var look = WaveRenderer.RiderDraw()
    }

    /// One frame of a scene: the session's state with the rider placed; the camera settled over a few frames.
    static func render(_ sc: Scene, content base: GameContent, whiteWater: String? = nil) throws -> (Frame, WaveRenderer) {
        var content = base
        if let w = sc.wave { content = base.riding(wave: try SurfContent.loadWave(repo.appendingPathComponent("data/waves/\(w).json"))) }
        let session = try GameSession(content: content)
        let r = try renderer(content, whiteWater: whiteWater)
        let st = session.sim.st
        var pose = Pose(st)
        pose.s = sc.s; pose.h = sc.h; pose.foam = sc.s - sc.ahead; pose.z = 0
        r.draw(session: session, pose: pose, dt: 1 / 60.0, time: 0, rider: sc.look)
        return (composite(r, sprites: try sprites(content), look: sc.look), r)
    }

    static let scenes = [
        Scene(name: "01-takeoff", ahead: 2.2, h: 0.62, look: .init(side: "BS", column: "trim")),
        Scene(name: "02-trim-mid-face", ahead: 9, h: 0.42),
        Scene(name: "03-at-the-lip", ahead: 8, h: 0.9),
        Scene(name: "04-white-water-closing", ahead: 3.2, h: 0.28),
        Scene(name: "05-tube-lab", wave: "tube_lab", ahead: 5, h: 0.45),
    ]

    /// Writes the review frames to art/wave/review when the runner has WRITE_REVIEW=1
    /// (xcodebuild: TEST_RUNNER_WRITE_REVIEW=1).
    func testWriteReviewFrames() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WRITE_REVIEW"] == "1", "set WRITE_REVIEW=1 to write them")
        let content = try GameContent(bundle: .main)
        for sc in Self.scenes {
            let (f, _) = try Self.render(sc, content: content)
            try Self.writePNG(f, Self.review.appendingPathComponent("\(sc.name).png"))
        }
        // Both white-water variants side by side, and 4x enlargements of the lip and the white water.
        let ww = Scene(name: "white-water", ahead: 2.6, h: 0.45)
        let (a, _) = try Self.render(ww, content: content, whiteWater: "rapids")
        let (b, _) = try Self.render(ww, content: content, whiteWater: "swirl")
        try Self.writePNG(Self.sideBySide(a, b), Self.review.appendingPathComponent("06-white-water-rapids-vs-swirl.png"))
        try Self.writePNG(a, Self.review.appendingPathComponent("x4-white-water-rapids.png"), k: 4, crop: CGRect(x: 0, y: 250, width: 120, height: 120))
        try Self.writePNG(b, Self.review.appendingPathComponent("x4-white-water-swirl.png"), k: 4, crop: CGRect(x: 0, y: 250, width: 120, height: 120))
        let (lip, _) = try Self.render(Self.scenes[1], content: content)
        try Self.writePNG(lip, Self.review.appendingPathComponent("x4-lip.png"), k: 4, crop: CGRect(x: 0, y: 80, width: 130, height: 130))
    }

    // MARK: - Tests

    /// Every pixel the riding view paints is one of the style test's 32 colours: all the scenes, both white-water
    /// variants, trick spray, an air's shadow, the foam warning and the white-water wipeout. (The rider sprite is the
    /// sprite tool's own drawing in its own colours and is not part of the canvases.)
    func testEveryPixelOfARidingFrameIsOnThePalette() throws {
        let content = try GameContent(bundle: .main)
        let palette = WaveArt.bundled.paletteColors
        XCTAssertEqual(WaveArt.bundled.palette.count, 32)
        var checked = 0
        func check(_ r: WaveRenderer, _ what: String) {
            for (n, c) in [("back", r.canvases.back), ("front", r.canvases.front)] {
                var off: [UInt32: Int] = [:]
                for v in c.px where !(n == "front" && v >> 24 == 0) && !palette.contains(v) { off[v, default: 0] += 1 }
                XCTAssertTrue(off.isEmpty, "\(what) \(n): \(off.count) colours off the palette, e.g. \(String(format: "%08X", off.keys.first ?? 0))")
                checked += c.px.count
            }
        }
        for sc in Self.scenes {
            for ww in WaveArt.bundled.whiteWater.variants {
                let (_, r) = try Self.render(sc, content: content, whiteWater: ww)
                check(r, "\(sc.name) \(ww)")
            }
        }
        // Spray, an air and both wipeouts on a fresh ride.
        let session = try GameSession(content: content)
        let r = try Self.renderer(content)
        var spray = Spray(tuning: content.presentation.spray)
        spray.burst(at: session.pose.s + 2, tier: 2, power: 1)
        spray.advance(0.1)
        var pose = session.pose
        pose.z = 0.6; pose.foam = pose.s - 3
        r.draw(session: session, pose: pose, dt: 1 / 60.0, time: 0, spray: spray)
        check(r, "spray and air")
        XCTAssertGreaterThan(r.foamRows, 0, "the foam warning shows at 3 m")
        for kind in [Wipeout.Kind.whiteWater, .overTop] {
            var w = Wipeout(kind: kind, tuning: content.presentation)
            _ = w.advance(0.5)
            r.draw(session: session, dt: 1 / 60.0, time: 0.5, wipeout: w)
            check(r, "wipeout \(kind)")
        }
        print("ART palette: checked \(checked) canvas pixels")
    }

    /// The backdrop layers are the picture shifted by whole art pixels, by different amounts as the camera moves; the
    /// white water is fixed to the water, so a point of the water keeps its tone when the camera moves.
    func testBackdropAndWhiteWaterMoveInWholeArtPixels() throws {
        let content = try GameContent(bundle: .main)
        let art = WaveArt.bundled
        let bd = try BackdropPicture(url: Bundle.main.url(forResource: art.backdrop.file, withExtension: nil)!, palette: art.palette.map(WaveArt.color))
        var skies = Set<Int>(), seas = Set<Int>(), pairs = Set<[Int]>()
        for h in stride(from: 0.0, through: 1.0, by: 0.1) {
            let (_, r) = try Self.render(Scene(name: "", ahead: 9, h: h), content: content)
            let c = r.canvases.back, p = r.backdropPlacement, px = c.px
            skies.insert(p.sky); seas.insert(p.sea); pairs.insert([p.sky, p.sea])
            // Sky rows well above the horizon: exactly the picture's rows, shifted by the sky layer's whole-pixel offset.
            let hy = p.top + art.backdrop.horizonRow
            for y in stride(from: max(0, p.top), to: min(c.h, hy - 30), by: 1) {
                for x in 0..<c.w {
                    XCTAssertEqual(px[y * c.w + x], bd.px[(y - p.top) * bd.w + p.sky + x], "sky at \(x),\(y), h \(h)")
                }
            }
            // The far sea: with only the backdrop drawn, every row from the horizon down is the picture shifted by the
            // sea layer's offset (the water covers most of it in a full frame).
            r.backdropOnly = true
            let session = try GameSession(content: content)
            var pose = Pose(session.sim.st)
            pose.s = 60; pose.h = h; pose.foam = 51
            r.draw(session: session, pose: pose, dt: 1 / 60.0, time: 0)
            r.backdropOnly = false
            let only = r.canvases.back.px
            XCTAssertEqual(r.backdropPlacement.sea, p.sea)
            for y in stride(from: max(0, hy), to: min(c.h, p.top + bd.h), by: 1) {
                for x in 0..<c.w where only[y * c.w + x] != bd.px[(y - p.top) * bd.w + p.sea + x] {
                    XCTFail("sea at \(x),\(y), h \(h)"); break
                }
            }
        }
        XCTAssertGreaterThan(skies.count, 1, "the sky layer shifts as the camera follows the rider")
        XCTAssertGreaterThan(seas.count, skies.count, "the far sea shifts more than the sky")

        // The white water: the same points of the water, seen from two camera places.
        let a = try Self.render(Scene(name: "", ahead: 3.0, h: 0.5), content: content, whiteWater: "rapids").1
        let wa = a.canvases.back.px, foamA = a.canvases.back.foam
        let ptsA = Self.waterPoints(a)
        let b = try Self.render(Scene(name: "", ahead: 3.0, h: 0.35), content: content, whiteWater: "rapids").1
        let wb = b.canvases.back.px, foamB = b.canvases.back.foam
        let ptsB = Self.waterPoints(b)
        var n = 0, same = 0
        let w = a.canvases.back.w
        for (pa, pb) in zip(ptsA, ptsB) {
            let ia = Int(pa.y) * w + Int(pa.x), ib = Int(pb.y) * w + Int(pb.x)
            guard foamA[ia] == 2, foamB[ib] == 2 else { continue }
            n += 1
            if wa[ia] == wb[ib] { same += 1 }
        }
        print("ART white water: \(same) of \(n) water points keep their tone when the camera moves")
        XCTAssertGreaterThan(n, 40)
        XCTAssertGreaterThan(Double(same) / Double(n), 0.85)
    }

    /// Points of the white water (metres along, fraction of the face) on the canvas, inside it.
    static func waterPoints(_ r: WaveRenderer) -> [(x: Double, y: Double)] {
        var out: [(x: Double, y: Double)] = []
        let c = r.canvases.back
        for i in 0..<40 { for j in 0..<16 {
            let s = 60 - 3.0 - 0.9 - Double(i) * 0.04, h = 0.15 + Double(j) * 0.04
            let p = r.pixelPoint(s: s, h: h)
            out.append(p.x >= 0 && p.y >= 0 && p.x < Double(c.w) && p.y < Double(c.h) ? p : (0, 0))
        } }
        return out
    }

    /// Two renders of the same recorded tick are identical: everything that moves runs on the simulation's tick, not
    /// the wall clock, so a replay shows the same pictures.
    func testTwoRendersOfTheSameRecordedTickAreIdentical() throws {
        let content = try GameContent(bundle: .main)
        let ride = try RecordedRides.all().first { $0.name == "cutback_carve" }!
        func render(clock: Double) throws -> ([UInt32], [UInt32], Int) {
            let session = try GameSession(content: content.riding(wave: ride.wave), options: ride.options)
            var k = 0, spray = Spray(tuning: content.presentation.spray)
            while k < 420 && !session.finished {
                _ = session.advance(1 / 60.0, input: { defer { k += 1 }; return ride.inputs[min(k, ride.inputs.count - 1)] })
                spray.follow(session.sim.st, turnCode: content.surf.free.tricks["turn"]!.code, s: session.pose.s,
                             floaterRideTicks: content.surf.free.floater.rideTicks)
                spray.advance(1 / 60.0)
            }
            spray.burst(at: session.pose.s, tier: 1, power: 0.5)
            let r = try Self.renderer(content)
            r.draw(session: session, dt: 1 / 60.0, time: clock, spray: spray)
            return (r.canvases.back.px, r.canvases.front.px, r.artTick)
        }
        let a = try render(clock: 0), b = try render(clock: 1234.5)
        XCTAssertGreaterThan(a.2, 0)
        XCTAssertEqual(a.2, b.2)
        XCTAssertTrue(a.0 == b.0, "back canvas differs")
        XCTAssertTrue(a.1 == b.1, "front canvas differs")
    }

    /// The two white-water variants both load from their tiles and differ.
    func testBothWhiteWaterVariantsLoad() throws {
        let ww = WaveArt.bundled.whiteWater
        XCTAssertEqual(ww.variants.count, 2)
        XCTAssertTrue(ww.variants.contains(ww.default))
        let content = try GameContent(bundle: .main)
        let sc = Scene(name: "", ahead: 2.6, h: 0.45)
        let a = try Self.render(sc, content: content, whiteWater: ww.variants[0]).1.canvases.back.px
        let b = try Self.render(sc, content: content, whiteWater: ww.variants[1]).1.canvases.back.px
        for v in ww.variants { XCTAssertNotNil(WhiteWaterStyles.style(v, ww), v) }
        XCTAssertNotEqual(a, b)
    }

    /// The foam outline is the darkest navy, darker than any water it can sit on.
    func testFoamOutlineIsDarkerThanTheWater() {
        let art = WaveArt.bundled
        func lum(_ hex: String) -> Double {
            let v = Int(hex.dropFirst(), radix: 16)!
            return 0.299 * Double(v >> 16 & 255) + 0.587 * Double(v >> 8 & 255) + 0.114 * Double(v & 255)
        }
        let water = art.face.bands + [art.face.shadow] + art.face.foot + art.lip.sheet + art.face.ribTones
        for c in water { XCTAssertLessThan(lum(art.outline), lum(c), c) }
        for c in water + art.lip.foam + art.whiteWater.tones + art.spray.colors + [art.outline] {
            XCTAssertTrue(art.palette.contains(c), "\(c) is on the palette")
        }
    }

    /// Time per drawing pass over 120 frames of a recorded ride (Debug, simulator: for finding the cost, not a claim
    /// about the phone).
    func testProfileDrawPasses() throws {
        let content = try GameContent(bundle: .main)
        let ride = try RecordedRides.all().first { $0.name == "cutback_carve" }!
        for guess in [true] {
            let session = try GameSession(content: content.riding(wave: ride.wave), options: ride.options)
            let r = try Self.renderer(content)
            r.profile = Array(repeating: 0, count: 9)
            var k = 0
            for _ in 0..<120 where !session.finished {
                _ = session.advance(1 / 60.0, input: { defer { k += 1 }; return ride.inputs[min(k, ride.inputs.count - 1)] })
                r.draw(session: session, dt: 1 / 60.0, time: 0)
            }
            let names = ["backdrop", "surface", "-", "ribs", "lip", "outline", "spray", "front", "upload"]
            print("ART profile CPU ms/frame: " + zip(names, r.profile!).map { "\($0) \(String(format: "%.1f", $1 * 1000 / 120))" }.joined(separator: ", ") + String(format: ", total %.1f", r.profile!.reduce(0, +) * 1000 / 120))
        }
    }
}
