// The menu's own pixel art, drawn in code: the standing hero avatar (more detailed than the riding sprite, from the
// same kind of palette) and the surfboards. Both are driven by item ids, so every equip shows at once.
//
// Provisional: this is the front end's stand-in until the art workstream's hero sprite lands in
// art/production/manifest.json; the ids and slots stay the same when it is swapped.
import SpriteKit
import SurfFrontEnd

/// A small RGBA canvas, y down, for building textures.
struct Pixmap {
    let w: Int, h: Int
    var px: [UInt32]

    init(_ w: Int, _ h: Int) { self.w = w; self.h = h; px = [UInt32](repeating: 0, count: w * h) }

    subscript(x: Int, y: Int) -> UInt32 {
        get { x >= 0 && y >= 0 && x < w && y < h ? px[y * w + x] : 0 }
        set { if x >= 0 && y >= 0 && x < w && y < h { px[y * w + x] = newValue } }
    }

    mutating func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        guard rw > 0, rh > 0 else { return }
        for yy in y..<(y + rh) { for xx in x..<(x + rw) { self[xx, yy] = c } }
    }

    /// Ink around every filled pixel that touches an empty one.
    mutating func outline(_ ink: UInt32) {
        let src = px
        func filled(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < w && y < h && src[y * w + x] != 0 }
        for y in 0..<h { for x in 0..<w where src[y * w + x] == 0 {
            if filled(x - 1, y) || filled(x + 1, y) || filled(x, y - 1) || filled(x, y + 1) { self[x, y] = ink }
        } }
    }

    func texture() -> SKTexture {
        var flipped = [UInt32](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { flipped[(h - 1 - y) * w + x] = px[y * w + x] } }
        let t = SKTexture(data: flipped.withUnsafeBufferPointer { Data(buffer: $0) }, size: CGSize(width: w, height: h))
        t.filteringMode = .nearest
        return t
    }
}

enum ArtColors {
    static func rgba(_ hex: Int) -> UInt32 { SKColor(hex: hex).rgba }

    /// Named colours the cosmetic ids use, light / base / dark.
    static let named: [String: (Int, Int, Int)] = [
        "red": (0xF06A5A, 0xC8382F, 0x7E2023), "navy": (0x4A5D9A, 0x283766, 0x151D3D), "teal": (0x5CD0C4, 0x22948E, 0x125A5A),
        "lime": (0xC8F26A, 0x86C93A, 0x4E7F24), "gold": (0xFFE07A, 0xE5A93A, 0x9A6A1E), "magenta": (0xFF7AD9, 0xD23DA8, 0x7C1F66),
        "sky": (0x9FDCFF, 0x55A9E6, 0x2D6AA0), "purple": (0xB592FF, 0x7B57D1, 0x45307F), "lava": (0xFFB15A, 0xF0542F, 0x8A2420),
        "aurora": (0x9CFFE0, 0x4FC8D8, 0x6A4FD0), "yellow": (0xFFF07A, 0xF2C53A, 0xA07A1E), "blue": (0x7AB8FF, 0x3A78D8, 0x1F3F80),
        "sunset": (0xFFC46A, 0xFF7A4F, 0xB0405A), "dusk": (0xC08ACF, 0x7A5A9F, 0x3F2F60), "reef": (0x7FE0C8, 0x3BAA8A, 0x1F6650),
        "coral": (0xFF9A86, 0xFF6B57, 0xB8403A), "night": (0x4A4F7A, 0x262A4A, 0x12152A), "acid": (0xE6FF5A, 0xA8E02A, 0x5E8A18),
        "white": (0xFFFFFF, 0xE4E8EE, 0xA9B1BF), "black": (0x4A4D58, 0x24262E, 0x101116), "camo": (0x9AA66A, 0x5F6B3A, 0x36401F),
        "koi": (0xFFE0C0, 0xFF8A3A, 0xC03A1A), "flames": (0xFFE07A, 0xFF7A2A, 0xB0301A), "holo": (0xD0FFF8, 0x9AD8FF, 0xC89AFF),
        "leopard": (0xF2D08A, 0xC99A4A, 0x5A3A1A), "circuit": (0x7AFFD0, 0x2AC0A0, 0x0E5A50), "stars": (0xFFF4C0, 0x3A3F8A, 0x1A1D4A),
        "tiedye": (0xFF8AD0, 0x8AD0FF, 0xFFE07A), "check": (0xFFFFFF, 0x24262E, 0x101116), "hibiscus": (0xFF9AB0, 0xE0406A, 0x8A1F3A),
        "palms": (0x9AE07A, 0x3A9A5A, 0x1F5A3A), "waves": (0x9FDCFF, 0x3A78D8, 0x1F3F80), "polka": (0xFFFFFF, 0xE0406A, 0x8A1F3A),
        "plaid": (0xF06A5A, 0x283766, 0x151D3D), "pinstripe": (0xE4E8EE, 0x283766, 0x151D3D), "bolt": (0xFFF07A, 0x283766, 0x151D3D),
        "teeth": (0xFFFFFF, 0x3A3F4A, 0x101116), "retro": (0xFFC46A, 0x22948E, 0xB0405A), "split": (0xFF6B57, 0x283766, 0x151D3D),
        "lane": (0xFFFFFF, 0x3A78D8, 0x1F3F80),
    ]

    /// The colour an id asks for by keyword, else a steady pick from its hash.
    static func forId(_ id: String, fallback: Int = 0) -> (UInt32, UInt32, UInt32) {
        let parts = id.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
        for p in parts.reversed() { if let c = named[p] { return (rgba(c.0), rgba(c.1), rgba(c.2)) } }
        let keys = ["red", "navy", "teal", "sky", "coral", "lime", "purple", "gold"]
        var h = fallback
        for u in id.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0xFFFF }
        let c = named[keys[h % keys.count]]!
        return (rgba(c.0), rgba(c.1), rgba(c.2))
    }

    static let skins: [String: (Int, Int, Int)] = [
        "skinFair": (0xFFE2CC, 0xF2C2A2, 0xC98E70), "skinLight": (0xFADBB8, 0xE8B88E, 0xB98258),
        "skinTan": (0xF0C08E, 0xD49A66, 0x9A643A), "skinOlive": (0xD9B07E, 0xB88A55, 0x7E5A32),
        "skinBrown": (0xB9825A, 0x8E5A36, 0x5E3820), "skinDeep": (0x8A5A3A, 0x613A22, 0x3A2214),
    ]
    static let hair: [String: (Int, Int)] = [
        "hairBrown": (0x8A5A36, 0x4E2E1A), "hairBlond": (0xFFE08A, 0xC99A3A), "hairBlack": (0x3A3A4A, 0x15151E),
        "hairAuburn": (0xC8603A, 0x7E3020), "hairPlatinum": (0xF4F4F0, 0xB9BCC4), "hairPink": (0xFF9AD0, 0xC0508A),
    ]
}

/// The detailed standing surfer for the menus.
enum HeroAvatar {
    static let w = 34, h = 68

    private static var cache: [String: SKTexture] = [:]

    static func texture(outfit: [CosmeticSlot: String], look: Appearance, blink: Bool = false) -> SKTexture {
        let key = "\(outfit.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value)" })|\(look.hair)|\(look.hairColour)|\(look.skin)|\(blink)"
        if let t = cache[key] { return t }
        var m = Pixmap(w, h)
        let sk = ArtColors.skins[look.skin] ?? ArtColors.skins["skinTan"]!
        let skin = (ArtColors.rgba(sk.0), ArtColors.rgba(sk.1), ArtColors.rgba(sk.2))
        let hc = ArtColors.hair[look.hairColour] ?? ArtColors.hair["hairBrown"]!
        let hair = (ArtColors.rgba(hc.0), ArtColors.rgba(hc.1))
        let ink = ArtColors.rgba(0x141A30)
        let cx = w / 2

        // Body in skin: head, neck, torso, arms, legs, feet. Three tones, light from the upper left.
        func shaded(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: (UInt32, UInt32, UInt32)) {
            m.rect(x, y, rw, rh, c.1)
            m.rect(x, y, 1, rh, c.0)
            m.rect(x + rw - 1, y, 1, rh, c.2)
        }
        shaded(cx - 5, 6, 10, 11, skin)                 // head
        shaded(cx - 2, 17, 4, 2, skin)                  // neck
        shaded(cx - 7, 19, 14, 15, skin)                // torso
        shaded(cx - 10, 20, 3, 15, skin)                // left arm
        shaded(cx + 7, 20, 3, 15, skin)                 // right arm
        m.rect(cx - 10, 35, 3, 3, skin.1); m.rect(cx + 7, 35, 3, 3, skin.1)   // hands
        shaded(cx - 6, 34, 5, 27, skin)                 // left leg
        shaded(cx + 1, 34, 5, 27, skin)                 // right leg
        m.rect(cx - 7, 61, 6, 2, skin.2); m.rect(cx + 1, 61, 6, 2, skin.2)    // feet
        // Face: eyes, brows, a small smile.
        if blink { m.rect(cx - 3, 11, 2, 1, skin.2); m.rect(cx + 1, 11, 2, 1, skin.2) }
        else { m[cx - 3, 11] = ink; m[cx + 2, 11] = ink; m[cx - 3, 10] = ArtColors.rgba(0xFFFFFF); m[cx + 2, 10] = ArtColors.rgba(0xFFFFFF) }
        m.rect(cx - 2, 14, 4, 1, skin.2)
        m[cx, 12] = skin.2

        // Wetsuit, or trunks and a top.
        if let suit = outfit[.wetsuit] {
            // Wetsuits are black unless the id names a colour or a pattern.
            let named = suit.lowercased().split(separator: "-").contains { ArtColors.named[String($0)] != nil }
            let c = ArtColors.forId(named ? suit : "black")
            let spring = suit.contains("spring")
            shaded(cx - 7, 19, 14, 17, c)
            shaded(cx - 10, 20, 3, spring ? 5 : 15, c)
            shaded(cx + 7, 20, 3, spring ? 5 : 15, c)
            shaded(cx - 6, 34, 5, spring ? 7 : 26, c)
            shaded(cx + 1, 34, 5, spring ? 7 : 26, c)
            m.rect(cx - 1, 19, 2, 10, c.2)              // zip
            pattern(&m, suit, x: cx - 7, y: 22, w: 14, h: 12, c: c)
        } else {
            let trunks = outfit[.trunks] ?? "shorts-long"
            let c = ArtColors.forId(trunks)
            let len = trunks.contains("short") ? 6 : trunks.contains("mid") ? 9 : 12
            shaded(cx - 7, 32, 14, 4, c)                // waist
            shaded(cx - 7, 36, 6, len, c)
            shaded(cx + 1, 36, 6, len, c)
            m.rect(cx - 1, 36, 2, min(4, len), c.2)
            m.rect(cx - 7, 32, 14, 1, c.2)              // drawcord line
            pattern(&m, trunks, x: cx - 7, y: 36, w: 14, h: len, c: c)
            if let top = outfit[.top] {
                let t = ArtColors.forId(top)
                let sleeves = top.contains("vest") ? 0 : top.contains("short") ? 5 : 14
                shaded(cx - 7, 19, 14, 14, t)
                if sleeves > 0 { shaded(cx - 10, 20, 3, sleeves, t); shaded(cx + 7, 20, 3, sleeves, t) }
                pattern(&m, top, x: cx - 7, y: 21, w: 14, h: 10, c: t)
            }
        }

        // Hair (free appearance), drawn over the head.
        drawHair(&m, look.hair, cx: cx, c: hair)
        // Headwear.
        if let head = outfit[.head] {
            let c = ArtColors.forId(head)
            if head.contains("cap") {
                shaded(cx - 6, 3, 12, 4, c); m.rect(cx - 7, 6, 10, 1, c.2); m.rect(cx - 9, 6, 4, 2, c.1)
            } else if head.contains("hood") {
                shaded(cx - 6, 3, 12, 6, c); m.rect(cx - 7, 6, 2, 12, c.1); m.rect(cx + 5, 6, 2, 12, c.2)
            } else if head.contains("beanie") {
                shaded(cx - 6, 2, 12, 6, c); m.rect(cx - 6, 7, 12, 1, c.2); m.rect(cx - 1, 1, 2, 1, c.0)
            } else {                                        // headband
                m.rect(cx - 6, 7, 12, 2, c.1); m.rect(cx - 6, 7, 12, 1, c.0)
            }
        }
        if let acc = outfit[.accessory] {
            let c = ArtColors.forId(acc, fallback: 3)
            for i in 0..<7 { m[cx - 3 + i, 19 + (i == 0 || i == 6 ? 0 : i == 3 ? 2 : 1)] = c.0 }
        }
        m.outline(ink)
        let t = m.texture()
        cache[key] = t
        return t
    }

    private static func drawHair(_ m: inout Pixmap, _ style: String, cx: Int, c: (UInt32, UInt32)) {
        switch style {
        case "buzz":
            m.rect(cx - 5, 5, 10, 2, c.1)
        case "crop":
            m.rect(cx - 6, 4, 12, 3, c.0); m.rect(cx - 6, 7, 2, 2, c.1); m.rect(cx + 4, 7, 2, 2, c.1)
        case "long":
            m.rect(cx - 6, 3, 12, 4, c.0); m.rect(cx - 7, 6, 3, 14, c.1); m.rect(cx + 4, 6, 3, 14, c.1)
        case "curly":
            for i in 0..<7 { m.rect(cx - 7 + i * 2, 2 + (i % 2), 3, 4, i % 2 == 0 ? c.0 : c.1) }
            m.rect(cx - 7, 6, 2, 5, c.1); m.rect(cx + 5, 6, 2, 5, c.1)
        case "bun":
            m.rect(cx - 6, 4, 12, 3, c.0); m.rect(cx - 2, 0, 5, 4, c.1); m.rect(cx - 6, 7, 1, 3, c.1); m.rect(cx + 5, 7, 1, 3, c.1)
        case "mullet":
            m.rect(cx - 6, 3, 12, 4, c.0); m.rect(cx - 6, 7, 2, 3, c.1); m.rect(cx + 4, 7, 2, 12, c.1); m.rect(cx - 6, 14, 3, 5, c.1)
        case "dreads":
            m.rect(cx - 6, 3, 12, 4, c.1)
            for i in 0..<5 { m.rect(cx - 7 + i * 3, 6, 2, 8 + (i % 3) * 3, i % 2 == 0 ? c.0 : c.1) }
        default:                                                // mop
            m.rect(cx - 6, 3, 12, 4, c.0); m.rect(cx - 7, 5, 3, 6, c.1); m.rect(cx + 4, 5, 3, 6, c.1); m.rect(cx - 4, 7, 6, 1, c.1)
        }
    }

    /// A pattern by keyword (stripes, polka, check, camo, flowers, flames ...), in the item's light and dark tones.
    private static func pattern(_ m: inout Pixmap, _ id: String, x: Int, y: Int, w: Int, h: Int, c: (UInt32, UInt32, UInt32)) {
        let s = id.lowercased()
        for yy in y..<(y + h) {
            for xx in x..<(x + w) where m[xx, yy] == c.1 {
                let lx = xx - x, ly = yy - y
                var put: UInt32? = nil
                if s.contains("stripe") || s.contains("piping") || s.contains("pinstripe") || s.contains("lane") { if lx % 4 == 0 { put = c.0 } }
                else if s.contains("polka") || s.contains("stars") { if lx % 4 == 1 && ly % 4 == 1 { put = c.0 } }
                else if s.contains("check") || s.contains("plaid") { if (lx / 2 + ly / 2) % 2 == 0 { put = c.2 } }
                else if s.contains("camo") || s.contains("leopard") { if (lx * 7 + ly * 13 + lx * ly) % 9 < 3 { put = (lx + ly) % 2 == 0 ? c.0 : c.2 } }
                else if s.contains("hibiscus") || s.contains("palms") || s.contains("koi") { if (lx % 6 == 2 && ly % 6 == 2) || (lx % 6 == 3 && ly % 6 == 1) { put = c.0 } }
                else if s.contains("flames") || s.contains("lava") { if ly > h - 1 - ((lx * 3) % 5) { put = c.0 } }
                else if s.contains("waves") { if (ly + (lx / 2) % 2) % 4 == 0 { put = c.0 } }
                else if s.contains("split") || s.contains("sidepanel") || s.contains("panel") { if lx >= w / 2 { put = c.2 } }
                else if s.contains("hem") || s.contains("waist") { if ly >= h - 2 { put = c.0 } }
                else if s.contains("chevron") { if (lx + ly) % 6 == 0 || (w - lx + ly) % 6 == 0 { put = c.0 } }
                else if s.contains("tiedye") || s.contains("aurora") || s.contains("holo") || s.contains("sunset") { if (lx + ly * 2) % 7 < 2 { put = c.0 } else if (lx * 2 + ly) % 9 == 0 { put = c.2 } }
                else if s.contains("bolt") || s.contains("circuit") || s.contains("teeth") { if (lx == ly % w) || (ly % 5 == 0 && lx % 3 == 0) { put = c.0 } }
                if let p = put { m[xx, yy] = p }
            }
        }
    }
}

/// Top-down surfboards for the quiver and the menu.
enum BoardArt {
    /// Length and width in pixels per class.
    static func dims(_ cls: String) -> (len: Int, wid: Int) {
        switch cls {
        case "longboard": return (72, 15)
        case "gun": return (64, 12)
        case "midlength": return (56, 14)
        case "fish": return (42, 15)
        default: return (48, 13)
        }
    }

    /// The six colour schemes (art/boards/index.json order): classic, clear, coral, ink, mint, sunset.
    static let schemes: [(base: Int, accent: Int)] = [(0xF6F1E4, 0x2F7FD8), (0xE8F4F8, 0x9FC8D8), (0xFF8A72, 0xFFF1D0),
                                                     (0x2A2F45, 0xFFC94A), (0x9BE8C8, 0x2F8A70), (0xFFB86B, 0xD04A6A)]

    private static var cache: [String: SKTexture] = [:]

    static func texture(cls: String, nose: String = "pointed", tail: String = "squash", graphic: String = "solid", scheme: Int = 0) -> SKTexture {
        let key = "\(cls)|\(nose)|\(tail)|\(graphic)|\(scheme)"
        if let t = cache[key] { return t }
        let (L, W) = dims(cls)
        var m = Pixmap(W + 2, L + 2)
        let sc = schemes[((scheme % schemes.count) + schemes.count) % schemes.count]
        let base = ArtColors.rgba(sc.base), accent = ArtColors.rgba(sc.accent)
        let shadeC = SKColor(hex: sc.base).mixed(.black, 0.18).rgba, light = SKColor(hex: sc.base).mixed(.white, 0.35).rgba
        let ink = ArtColors.rgba(0x141A30)
        let noseLen = nose == "full" ? 0.10 : nose == "rounded" || nose == "semi" ? 0.16 : 0.24
        let tailLen = 0.18
        for y in 0..<L {
            let t = Double(y) / Double(L - 1)
            var half: Double
            if t < noseLen {
                let u = t / noseLen
                half = Double(W) / 2 * (nose == "full" ? 0.55 + 0.45 * sqrt(u) : nose == "pointed" ? pow(u, 0.75) : sqrt(u))
            } else if t > 1 - tailLen {
                let u = (1 - t) / tailLen
                let end = tail == "pin" || tail == "round_pin" ? 0.15 : tail == "diamond" ? 0.35 : tail == "round" ? 0.25 : 0.55
                half = Double(W) / 2 * (end + (1 - end) * sqrt(u))
            } else {
                half = Double(W) / 2
            }
            let hw = max(1, Int(half.rounded()))
            for x in (W / 2 - hw)..<(W / 2 + hw) {
                var c = base
                let lx = x - (W / 2 - hw)
                if lx == 0 { c = light } else if lx == 2 * hw - 1 { c = shadeC }
                // Swallow and fish tails: a notch in the middle of the tail.
                if (tail == "swallow" || tail == "fish") && t > 0.95 && abs(x - W / 2) < Int((t - 0.95) / 0.05 * Double(W) / 3) + 1 { continue }
                // The graphic.
                switch graphic {
                case "stripes": if y % 8 < 2 && t > 0.2 && t < 0.85 { c = accent }
                case "rails": if lx < 2 || lx > 2 * hw - 3 { c = accent }
                case "nose_dip": if t < 0.18 { c = accent }
                case "tail_dip": if t > 0.82 { c = accent }
                case "sunburst":
                    let dy = Double(y) - Double(L) * 0.55, dx = Double(x - W / 2)
                    let r = sqrt(dx * dx + dy * dy)
                    if r < Double(W) * 0.45 { c = accent } else if r < Double(W) * 0.7 && Int(atan2(dy, dx) * 4).isMultiple(of: 2) { c = accent }
                case "checker": if t > 0.75 && ((x / 2 + y / 2) % 2 == 0) { c = accent }
                case "slash": if abs((y - L / 3) - (x - W / 2) * 3) < 3 { c = accent }
                case "split": if x >= W / 2 { c = accent }
                case "panel": if t > 0.3 && t < 0.7 && lx > 1 && lx < 2 * hw - 2 { c = accent }
                default: break
                }
                if x == W / 2 && graphic != "split" && c == base { c = shadeC }   // stringer
                m[x + 1, y + 1] = c
            }
        }
        m.outline(ink)
        let t = m.texture()
        cache[key] = t
        return t
    }

    static func node(_ b: BoardInfo, scale: CGFloat) -> SKSpriteNode {
        let t = texture(cls: b.cls, nose: b.nose, tail: b.tail, graphic: b.graphic, scheme: b.scheme)
        let n = SKSpriteNode(texture: t)
        n.size = CGSize(width: t.size().width * scale, height: t.size().height * scale)
        return n
    }

    static func node(cls: String, scale: CGFloat) -> SKSpriteNode {
        let t = texture(cls: cls)
        let n = SKSpriteNode(texture: t)
        n.size = CGSize(width: t.size().width * scale, height: t.size().height * scale)
        return n
    }
}
