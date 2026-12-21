// The approved pixel-art look of the riding view (owner, 2026-12-05; briefs/owner-direction-2026-12-05-art.md): the
// style test's 32-colour palette, its painted backdrop, the colours and shapes of the face, lip, spray and white
// water, and the white-water texture behind a switch. Every number is in data/presentation.json `waveArt`.
// Presentation only: nothing here is read by the rules.
import CoreGraphics
import Foundation
import ImageIO

struct WaveArt: Decodable {
    struct Backdrop: Decodable {
        /// The picture (bundled from art/backdrop) and the row its horizon is on.
        let file: String
        let horizonRow: Int
        /// Rows above `splitRow` are the sky layer (sky, clouds, sun, the far bluff); from it down, the far sea.
        let splitRow: Int
        /// Left column of the picture shown with the camera at rest, and how many art pixels each layer shifts per
        /// metre the camera moves across the face.
        let baseX: Int
        let skyPxPerM, seaPxPerM: Double
    }
    struct Face: Decodable {
        /// The drawn face (flats to crest) per metre of the wave record's height, at a section lip of `refLip`.
        let perWaveHeight: Double
        let refLip: Double
        /// Eight bands, dark under the lip to pale at the foot, and the seven heights (fraction of the face) between.
        let bands: [String]
        let bandTops: [Double]
        /// The colour of each band's ribs: one tone lighter than the band.
        let ribTones: [String]
        /// The deep shadow under the thrown lip: above `shadowTopH - shadowDepthH * throw`.
        let shadow: String
        let shadowTopH, shadowDepthH: Double
        /// The foot: the lowest band dithered (4 x 4 ordered) through `foot` into the flats from `footTopH` down to
        /// `footBottomH`; the last colour is the flats.
        let foot: [String]
        let footTopH, footBottomH: Double
    }
    struct Ribs: Decodable {
        /// Spacing along the line near the rider (within `nearRangeM` ahead) and further down; how many lines are kept,
        /// how many dashes of each are kept, where they fade out toward the flats, and how far ahead they are drawn.
        let nearSpacingM, farSpacingM, nearRangeM, keep, dashKeep, fadeBelowH, topH, aheadM: Double
    }
    struct Glints: Decodable {
        let perMetre: Int
        let rangeM: Double
        let lowH, highH: Double
        let colors: [String]
        let twinkleTicks: Int
    }
    struct Lip: Decodable {
        /// The throw is 1 next to the white water and falls to `minThrow` `featherM` down the line.
        let featherM, minThrow: Double
        /// Across, up and down reach of the arc, as fractions of the drawn face height.
        let reachX, rise, drop: Double
        /// The last `hookPart` of each lobe hooks down and back under.
        let hookPart, hookX, hookY: Double
        let aheadM: Double
        /// Strips of lip are drawn about this many art pixels apart on screen.
        let stripPx: Double
        /// The blue sheet near the crest (crest highlight, middle, inside) and the four foam tones in their clumps.
        let sheet: [String]
        let foam: [String]
        let foamCuts: [Double]
        /// Within this many art pixels of the screen edge the lip dissolves (ordered dither) instead of being cut.
        let edgeFadePx: Int
    }
    struct Spray: Decodable {
        let colors: [String]
        /// Reach in art pixels: `reachPerPx` of the pixels per metre of the foam it leaves, clamped.
        let reachPerPx, minReachPx, maxReachPx: Double
        /// It climbs `climb` times further than it spreads, up to `maxClimbPx`.
        let climb, maxClimbPx: Double
        let plumeDensity, haloDensity, outlineKeep: Double
        /// One droplet in `clusterEvery` is a 3-pixel cluster; the second tone fills in at `secondTone` of the rate.
        let clusterEvery: Int
        let secondTone: Double
        /// The spray is reseeded every `everyTicks` simulation ticks.
        let everyTicks: Int
    }
    struct WhiteWater: Decodable {
        let variants: [String]
        let `default`: String
        /// The tile for each variant (`%@` is the variant), from art/wave/tiles.
        let file: String
        /// Tones: white, palest, pale, light blue, navy (pockets only).
        let tones: [String]
        let texelsPerM: Int
        /// How fast the flow runs down the face, metres per second of simulation time.
        let flowMps: Double
        /// The crumbling leading edge reaches up to `edgeM` behind the foam front; the top piles up in lumps up to
        /// `topLumpH` of the face above the old crest; the white water reaches down to `lowH`.
        let edgeM, topLumpH, lowH: Double
    }
    struct Trick: Decodable {
        /// Pixels per droplet of the trick spray (Effects.swift), per art pixel of its old disc radius.
        let pixelsPerRadius: Double
        let maxPixels: Int
    }
    let palette: [String]
    let outline: String
    let backdrop: Backdrop
    let face: Face
    let ribs: Ribs
    let glints: Glints
    let lip: Lip
    let spray: Spray
    let whiteWater: WhiteWater
    let trickSpray: Trick
    /// Flecks of the foam warning, the wake, the air shadow and the wipeout's foam.
    let warning: [String]
    let wake: [String]
    let airShadow: String
    let wipeoutFoam: [String]

    private struct File: Decodable { let waveArt: WaveArt }

    /// The `waveArt` block of presentation.json in `directory`.
    static func load(directory: URL) throws -> WaveArt {
        try JSONDecoder().decode(File.self, from: Data(contentsOf: directory.appendingPathComponent("presentation.json"))).waveArt
    }

    /// The app bundle's copy, loaded once.
    static let bundled: WaveArt = {
        do { return try load(directory: Bundle.main.resourceURL!) } catch { fatalError("waveArt: \(error)") }
    }()

    /// "#RRGGBB" to the canvas's pixel value.
    static func color(_ hex: String) -> UInt32 {
        PixelCanvas.color(Int(hex.dropFirst(), radix: 16) ?? 0)
    }

    /// Every colour the riding view may draw, as canvas pixel values.
    var paletteColors: Set<UInt32> { Set(palette.map(Self.color)) }
}

// MARK: - The backdrop picture, split into its two layers

/// The painted backdrop read into palette colours: rows of canvas pixel values, `w` wide.
struct BackdropPicture {
    let w: Int, h: Int
    let px: [UInt32]

    enum LoadError: Error { case missing(String) }

    private init(w: Int, h: Int, px: [UInt32]) { self.w = w; self.h = h; self.px = px }

    /// The same picture with some palette colours swapped for others (the side view's lighter far sea).
    func mapped(_ swaps: [UInt32: UInt32]) -> BackdropPicture {
        swaps.isEmpty ? self : BackdropPicture(w: w, h: h, px: px.map { swaps[$0] ?? $0 })
    }

    /// Reads the PNG and snaps every pixel to the nearest palette colour (the picture is already on the palette; this
    /// guards against any colour management on the way in).
    init(url: URL, palette: [UInt32]) throws {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            throw LoadError.missing(url.lastPathComponent)
        }
        let width = im.width, height = im.height
        var raw = [UInt32](repeating: 0, count: width * height)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        raw.withUnsafeMutableBytes { b in
            let ctx = CGContext(data: b.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
            ctx.draw(im, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        w = width; h = height
        let rgb = { (v: UInt32) -> (Int, Int, Int) in
            // Big-endian RGBA in memory: the first byte is red. Canvas values are RGBA in memory order too.
            let b = withUnsafeBytes(of: v) { Array($0) }
            return (Int(b[0]), Int(b[1]), Int(b[2]))
        }
        let pal = palette.map { ($0, rgb($0)) }
        var cache: [UInt32: UInt32] = [:]
        px = raw.map { v in
            if let c = cache[v] { return c }
            let (r, g, b) = rgb(v)
            let best = pal.min { a, c in
                let da = (a.1.0 - r) * (a.1.0 - r) + (a.1.1 - g) * (a.1.1 - g) + (a.1.2 - b) * (a.1.2 - b)
                let dc = (c.1.0 - r) * (c.1.0 - r) + (c.1.1 - g) * (c.1.1 - g) + (c.1.2 - b) * (c.1.2 - b)
                return da < dc
            }!.0
            cache[v] = best
            return best
        }
    }
}

// MARK: - Noise (presentation only: plain doubles, no random numbers, the same every run)

enum ArtNoise {
    /// A hash of two integers to 0..<1 (the reference study's `hsh`).
    @inline(__always) static func hash(_ a: Int, _ b: Int) -> Double {
        var n = UInt32(truncatingIfNeeded: a &* 73856093) ^ UInt32(truncatingIfNeeded: b &* 19349663)
        n = (n ^ (n >> 13)) &* 1274126177
        return Double(n & 0xffff) / 65536
    }
    @inline(__always) static func hash3(_ a: Int, _ b: Int, _ c: Int) -> Double { hash(a &+ c &* 83492791, b ^ (c &* 2654435761 & 0x7fffffff)) }

    /// Smooth value noise (the study's `vn`), optionally periodic in x and y.
    static func value(_ x: Double, _ y: Double = 0, period: Int = 0) -> Double {
        let xf = x.rounded(.down), yf = y.rounded(.down)
        var fx = x - xf, fy = y - yf
        fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
        var xi = Int(xf), yi = Int(yf)
        var xj = xi + 1, yj = yi + 1
        if period > 0 {
            xi = ((xi % period) + period) % period; yi = ((yi % period) + period) % period
            xj = ((xj % period) + period) % period; yj = ((yj % period) + period) % period
        }
        let a = hash(xi, yi), b = hash(xj, yi), c = hash(xi, yj), d = hash(xj, yj)
        return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
    }

    /// Three octaves (the study's `fbm`).
    static func fbm(_ x: Double, _ y: Double = 0) -> Double {
        0.6 * value(x, y) + 0.28 * value(x * 2.3 + 17, y * 2.3 + 5) + 0.12 * value(x * 5.1 + 3, y * 5.1 + 41)
    }

    /// The 4 x 4 ordered-dither threshold at a pixel, 0...15.
    @inline(__always) static func bayer(_ x: Int, _ y: Int) -> Int { bayerTable[(y & 3) << 2 | (x & 3)] }
    static let bayer4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    /// The same, in memory read through a pointer (cheap in Debug builds); index `(y & 3) << 2 | (x & 3)`.
    static let bayerTable: UnsafeMutablePointer<Int> = {
        let p = UnsafeMutablePointer<Int>.allocate(capacity: 16)
        p.initialize(from: bayer4, count: 16)
        return p
    }()
    /// Sixteen directions round the circle, (cos, sin).
    static let directions: [(Double, Double)] = (0..<16).map { (cos(Double($0) * .pi / 8), sin(Double($0) * .pi / 8)) }
}

// MARK: - White water (swappable)

/// The white water's texture: a tone (0 white ... 4 navy) for a point of the water, in metres along the line (`u`)
/// and down the face (`v`), at a level of detail (0 near, 2 far). Anchored to the water: the renderer passes world
/// coordinates, never screen ones. Owner 2026-12-05: not yet approved, so it is kept behind this switch; a new look
/// is a new tile (or a new type behind this protocol), nothing else changes.
protocol WhiteWaterStyle {
    var name: String { get }
    func tone(u: Double, v: Double, lod: Int) -> Int
}

/// A tile painted offline (tools/art/wave/whitewater.py, art/wave/tiles), periodic both ways, laid on the water at
/// `texelsPerM`. Far away the darkest tones drop out (`lodCaps`), so distant white water does not turn to speckle.
final class TiledWhiteWater: WhiteWaterStyle {
    let name: String
    let n: Int
    private let perM: Double
    // Kept for the app's life (tiles are made once): read through a pointer, cheap in a Debug build.
    private let tones: UnsafeMutablePointer<UInt8>

    init(name: String, picture: BackdropPicture, tones: [UInt32], texelsPerM: Int) {
        self.name = name
        n = min(picture.w, picture.h)
        perM = Double(texelsPerM)
        let t = UnsafeMutablePointer<UInt8>.allocate(capacity: n * n)
        for j in 0..<n { for i in 0..<n { t[j * n + i] = UInt8(tones.firstIndex(of: picture.px[j * picture.w + i]) ?? 0) } }
        self.tones = t
    }

    @inline(__always) func tone(u: Double, v: Double, lod: Int) -> Int {
        var i = Int((u * perM).rounded(.down)) % n, j = Int((v * perM).rounded(.down)) % n
        if i < 0 { i += n }
        if j < 0 { j += n }
        // Far away the darkest tones drop out: navy at middle distance, light blue too far off.
        return min(Int(tones[j * n + i]), 4 - min(lod, 2))
    }
}

enum WhiteWaterStyles {
    /// Which variant the riding view draws. Debug builds switch it from the overlay; a launch argument
    /// (`-whiteWater swirl`) or the saved choice picks it too.
    static var selected: String = UserDefaults.standard.string(forKey: "whiteWater") ?? WaveArt.bundled.whiteWater.default {
        didSet { UserDefaults.standard.set(selected, forKey: "whiteWater") }
    }

    private static var made: [String: WhiteWaterStyle] = [:]
    /// The variant called `name`, read from its tile once and kept; an unknown name gets the default.
    static func style(_ name: String, _ w: WaveArt.WhiteWater) -> WhiteWaterStyle? {
        let key = w.variants.contains(name) ? name : w.default
        if let s = made[key] { return s }
        let tones = w.tones.map(WaveArt.color)
        guard let url = Bundle.main.url(forResource: w.file.replacingOccurrences(of: "%@", with: key), withExtension: nil),
              let pic = try? BackdropPicture(url: url, palette: tones) else { return nil }
        let s = TiledWhiteWater(name: key, picture: pic, tones: tones, texelsPerM: w.texelsPerM)
        made[key] = s
        return s
    }
}
