// Loads the rider sprite sheet made by tools/art/sprites (art/sprites): its manifest for cells, pivot and frame order,
// and one sheet of palette indices, recoloured here by palette. Presentation only.
import Foundation
import Compression
import CoreGraphics

struct SpriteManifest: Decodable {
    struct Variant: Decodable { let id: String; let file: String }
    struct Held: Decodable { let key: String; let loop: [String] }
    struct Move: Decodable {
        let opportunity: Int
        let frames: [String]
        let kinds: [String]
        let phases: [String]
        let held: Held?
        /// More held keys after the first (steer holds up and down).
        let alsoHeld: [Held]?
        let shared: [String]?
    }
    let cell: [Int]
    let pivot: [Int]
    let pixelsPerBodyHeight: Int
    let sides: [String]
    let columns: [String]
    let partOrder: [String]
    let defaultPalette: [String]
    let variants: [Variant]
    let moves: [String: Move]
    /// A move's first key -> the in-between that leads into it from trim.
    let bridges: [String: String]?
    /// Per row, the columns drawn by the tool rather than taken from the approved reference.
    let provisional: [String: [String]]?
}

enum SpriteError: Error { case badPNG(String), missing(String) }

/// The PNGs the sprite tool writes: 8-bit indexed, one zlib stream. Returns the palette indices, row by row.
enum IndexedPNG {
    static func decode(_ data: Data) throws -> (w: Int, h: Int, pixels: [UInt8]) {
        let b = [UInt8](data)
        guard b.count > 8, b[0] == 0x89, b[1] == 0x50 else { throw SpriteError.badPNG("signature") }
        func u32(_ i: Int) -> Int { Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) }
        var i = 8, w = 0, h = 0, idat: [UInt8] = []
        while i + 8 <= b.count {
            let len = u32(i), type = String(bytes: b[(i + 4)..<(i + 8)], encoding: .ascii) ?? ""
            let body = (i + 8)..<(i + 8 + len)
            if type == "IHDR" {
                w = u32(i + 8); h = u32(i + 12)
                guard b[i + 16] == 8, b[i + 17] == 3 else { throw SpriteError.badPNG("not 8-bit indexed") }
            } else if type == "IDAT" { idat += b[body] }
            else if type == "IEND" { break }
            i += 12 + len
        }
        guard w > 0, h > 0, idat.count > 6 else { throw SpriteError.badPNG("no image data") }
        // zlib: a 2-byte header, raw deflate, a 4-byte checksum. Compression's ZLIB is raw deflate.
        let stride = w + 1
        var raw = [UInt8](repeating: 0, count: stride * h)
        let n = idat.withUnsafeBufferPointer { src in
            raw.withUnsafeMutableBufferPointer { dst in
                compression_decode_buffer(dst.baseAddress!, dst.count, src.baseAddress! + 2, src.count - 6, nil, COMPRESSION_ZLIB)
            }
        }
        guard n == raw.count else { throw SpriteError.badPNG("inflate gave \(n) of \(raw.count) bytes") }
        var out = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            let f = raw[y * stride], row = y * stride + 1
            for x in 0..<w {
                let v = raw[row + x]
                let a = x > 0 ? out[y * w + x - 1] : 0, up = y > 0 ? out[(y - 1) * w + x] : 0
                let c = x > 0 && y > 0 ? out[(y - 1) * w + x - 1] : 0
                let p: UInt8
                switch f {
                case 0: p = 0
                case 1: p = a
                case 2: p = up
                case 3: p = UInt8((Int(a) + Int(up)) / 2)
                case 4:
                    let pa = abs(Int(up) - Int(c)), pb = abs(Int(a) - Int(c)), pc = abs(Int(a) + Int(up) - 2 * Int(c))
                    p = pa <= pb && pa <= pc ? a : pb <= pc ? up : c
                default: throw SpriteError.badPNG("filter \(f)")
                }
                out[y * w + x] = v &+ p
            }
        }
        return (w, h, out)
    }
}

/// One look: the sheet's index cells and the palette that colours them.
final class RiderSprites {
    let manifest: SpriteManifest
    let cellW: Int, cellH: Int
    var pixelsPerBodyHeight: Int { manifest.pixelsPerBodyHeight }
    private let sheetW: Int
    private let indices: [UInt8]
    private(set) var palette: [UInt32]      // RGBA, index 0 transparent
    private var images: [String: CGImage] = [:]
    private var cells: [String: [UInt32]] = [:]

    /// `ramps` replaces a part's three tones, e.g. ["skin": ["#FFE9A3", ...]].
    init(directory: URL, variant: String, ramps: [String: [String]] = [:]) throws {
        let dec = JSONDecoder()
        manifest = try dec.decode(SpriteManifest.self, from: Data(contentsOf: directory.appendingPathComponent("manifest.json")))
        guard let v = manifest.variants.first(where: { $0.id == variant }) else { throw SpriteError.missing(variant) }
        let png = try IndexedPNG.decode(Data(contentsOf: directory.appendingPathComponent(v.file)))
        cellW = manifest.cell[0]; cellH = manifest.cell[1]
        guard png.w == cellW * manifest.columns.count, png.h == cellH * manifest.sides.count else { throw SpriteError.badPNG("sheet size") }
        sheetW = png.w
        indices = png.pixels
        var hex = manifest.defaultPalette
        for (part, ramp) in ramps {
            guard let p = manifest.partOrder.firstIndex(of: part), ramp.count == 3 else { throw SpriteError.missing("ramp \(part)") }
            for t in 0..<3 { hex[1 + p * 3 + t] = ramp[t] }
        }
        palette = hex.map(Self.rgba)
    }

    static func rgba(_ h: String) -> UInt32 {
        let s = h.dropFirst()
        let v = UInt32(s.prefix(6), radix: 16) ?? 0
        let a: UInt32 = s.count >= 8 ? (UInt32(s.dropFirst(6).prefix(2), radix: 16) ?? 255) : 255
        return (v << 8) | a
    }

    /// Pivot as SpriteKit's anchor point (0...1, from the bottom left), on the pivot pixel's centre.
    var anchor: CGPoint {
        CGPoint(x: (Double(manifest.pivot[0]) + 0.5) / Double(cellW), y: 1 - (Double(manifest.pivot[1]) + 0.5) / Double(cellH))
    }

    func index(side: String, column: String, x: Int, y: Int) -> UInt8? {
        guard let r = manifest.sides.firstIndex(of: side), let c = manifest.columns.firstIndex(of: column) else { return nil }
        return indices[(r * cellH + y) * sheetW + c * cellW + x]
    }

    /// The cell as an image, coloured by the palette. Cached.
    func image(side: String, column: String) -> CGImage? {
        let key = side + ":" + column
        if let im = images[key] { return im }
        guard let r = manifest.sides.firstIndex(of: side), let c = manifest.columns.firstIndex(of: column) else { return nil }
        var px = [UInt8](repeating: 0, count: cellW * cellH * 4)
        for y in 0..<cellH {
            for x in 0..<cellW {
                let k = Int(indices[(r * cellH + y) * sheetW + c * cellW + x])
                guard k > 0, k < palette.count else { continue }
                let v = palette[k], o = (y * cellW + x) * 4
                px[o] = UInt8(v >> 24); px[o + 1] = UInt8((v >> 16) & 255); px[o + 2] = UInt8((v >> 8) & 255); px[o + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let im = CGImage(width: cellW, height: cellH, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: cellW * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        images[key] = im
        return im
    }

    /// The cell's pixels in PixelCanvas order (RGBA in memory, 0 transparent), row by row, cellW x cellH. Cached. The
    /// barrel view draws the rider straight into its pixel canvas with these: one sprite pixel per canvas pixel.
    func pixels(side: String, column: String) -> [UInt32]? {
        let key = side + ":" + column
        if let c = cells[key] { return c }
        guard let r = manifest.sides.firstIndex(of: side), let c = manifest.columns.firstIndex(of: column) else { return nil }
        var out = [UInt32](repeating: 0, count: cellW * cellH)
        for y in 0..<cellH {
            for x in 0..<cellW {
                let k = Int(indices[(r * cellH + y) * sheetW + c * cellW + x])
                guard k > 0, k < palette.count else { continue }
                let v = palette[k]
                out[y * cellW + x] = (v >> 24) | ((v >> 16) & 255) << 8 | ((v >> 8) & 255) << 16 | 255 << 24
            }
        }
        cells[key] = out
        return out
    }
}
