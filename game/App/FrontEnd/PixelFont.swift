// The front end's type: an original 5 x 7 pixel font drawn in code (no font files, nothing licensed), upper case,
// digits and the punctuation the menus use. Each glyph is a white nearest-filtered texture; labels tint it.
import SpriteKit

enum PixelFont {
    static let cellW = 5, cellH = 7
    /// Pixels between glyphs, and the width of a space.
    static let tracking = 1, spaceW = 3

    /// Rows top to bottom, "#" set. Narrow glyphs are fewer than 5 wide.
    private static let rows: [Character: [String]] = [
        "A": [" ### ", "#   #", "#   #", "#####", "#   #", "#   #", "#   #"],
        "B": ["#### ", "#   #", "#   #", "#### ", "#   #", "#   #", "#### "],
        "C": [" ### ", "#   #", "#    ", "#    ", "#    ", "#   #", " ### "],
        "D": ["#### ", "#   #", "#   #", "#   #", "#   #", "#   #", "#### "],
        "E": ["#####", "#    ", "#    ", "#### ", "#    ", "#    ", "#####"],
        "F": ["#####", "#    ", "#    ", "#### ", "#    ", "#    ", "#    "],
        "G": [" ### ", "#   #", "#    ", "# ###", "#   #", "#   #", " ####"],
        "H": ["#   #", "#   #", "#   #", "#####", "#   #", "#   #", "#   #"],
        "I": ["###", " # ", " # ", " # ", " # ", " # ", "###"],
        "J": ["  ###", "   # ", "   # ", "   # ", "#  # ", "#  # ", " ##  "],
        "K": ["#   #", "#  # ", "# #  ", "##   ", "# #  ", "#  # ", "#   #"],
        "L": ["#    ", "#    ", "#    ", "#    ", "#    ", "#    ", "#####"],
        "M": ["#   #", "## ##", "# # #", "# # #", "#   #", "#   #", "#   #"],
        "N": ["#   #", "##  #", "# # #", "#  ##", "#   #", "#   #", "#   #"],
        "O": [" ### ", "#   #", "#   #", "#   #", "#   #", "#   #", " ### "],
        "P": ["#### ", "#   #", "#   #", "#### ", "#    ", "#    ", "#    "],
        "Q": [" ### ", "#   #", "#   #", "#   #", "# # #", "#  # ", " ## #"],
        "R": ["#### ", "#   #", "#   #", "#### ", "# #  ", "#  # ", "#   #"],
        "S": [" ####", "#    ", "#    ", " ### ", "    #", "    #", "#### "],
        "T": ["#####", "  #  ", "  #  ", "  #  ", "  #  ", "  #  ", "  #  "],
        "U": ["#   #", "#   #", "#   #", "#   #", "#   #", "#   #", " ### "],
        "V": ["#   #", "#   #", "#   #", "#   #", "#   #", " # # ", "  #  "],
        "W": ["#   #", "#   #", "#   #", "# # #", "# # #", "## ##", "#   #"],
        "X": ["#   #", "#   #", " # # ", "  #  ", " # # ", "#   #", "#   #"],
        "Y": ["#   #", "#   #", " # # ", "  #  ", "  #  ", "  #  ", "  #  "],
        "Z": ["#####", "    #", "   # ", "  #  ", " #   ", "#    ", "#####"],
        "0": [" ### ", "#   #", "#  ##", "# # #", "##  #", "#   #", " ### "],
        "1": [" # ", "## ", " # ", " # ", " # ", " # ", "###"],
        "2": [" ### ", "#   #", "    #", "   # ", "  #  ", " #   ", "#####"],
        "3": ["#### ", "    #", "    #", " ### ", "    #", "    #", "#### "],
        "4": ["   # ", "  ## ", " # # ", "#  # ", "#####", "   # ", "   # "],
        "5": ["#####", "#    ", "#### ", "    #", "    #", "#   #", " ### "],
        "6": [" ### ", "#    ", "#    ", "#### ", "#   #", "#   #", " ### "],
        "7": ["#####", "    #", "   # ", "  #  ", "  #  ", "  #  ", "  #  "],
        "8": [" ### ", "#   #", "#   #", " ### ", "#   #", "#   #", " ### "],
        "9": [" ### ", "#   #", "#   #", " ####", "    #", "    #", " ### "],
        ".": [" ", " ", " ", " ", " ", " ", "#"],
        ",": ["  ", "  ", "  ", "  ", "  ", " #", "# "],
        ":": [" ", " ", "#", " ", " ", "#", " "],
        ";": ["  ", "  ", " #", "  ", "  ", " #", "# "],
        "!": ["#", "#", "#", "#", "#", " ", "#"],
        "?": [" ### ", "#   #", "    #", "   # ", "  #  ", "     ", "  #  "],
        "'": ["#", "#", " ", " ", " ", " ", " "],
        "\"": ["# #", "# #", "   ", "   ", "   ", "   ", "   "],
        "-": ["    ", "    ", "    ", "####", "    ", "    ", "    "],
        "+": ["     ", "  #  ", "  #  ", "#####", "  #  ", "  #  ", "     "],
        "=": ["    ", "    ", "####", "    ", "####", "    ", "    "],
        "/": ["    #", "    #", "   # ", "  #  ", " #   ", "#    ", "#    "],
        "(": [" #", "# ", "# ", "# ", "# ", "# ", " #"],
        ")": ["# ", " #", " #", " #", " #", " #", "# "],
        "%": ["##  #", "##  #", "   # ", "  #  ", " #   ", "#  ##", "#  ##"],
        "#": [" # # ", " # # ", "#####", " # # ", "#####", " # # ", " # # "],
        "&": [" ##  ", "#  # ", "# #  ", " #   ", "# # #", "#  # ", " ## #"],
        "*": ["     ", "# # #", " ### ", "#####", " ### ", "# # #", "     "],
        "<": ["   #", "  # ", " #  ", "#   ", " #  ", "  # ", "   #"],
        ">": ["#   ", " #  ", "  # ", "   #", "  # ", " #  ", "#   "],
        "_": ["    ", "    ", "    ", "    ", "    ", "    ", "####"],
        "$": ["  #  ", " ####", "# #  ", " ### ", "  # #", "#### ", "  #  "],
        "·": [" ", " ", " ", "#", " ", " ", " "],
        "x": ["     ", "     ", "#   #", " # # ", "  #  ", " # # ", "#   #"],
        // Icons on otherwise unused characters: coin, star, lock, play, back arrow, gear, heart, check.
        "©": [" ### ", "#####", "## ##", "## ##", "## ##", "#####", " ### "],
        "★": ["  #  ", "  #  ", "#####", " ### ", " ### ", "## ##", "#   #"],
        "🔒": [" ### ", "#   #", "#   #", "#####", "## ##", "## ##", "#####"],
        "▶": ["#    ", "##   ", "###  ", "#### ", "###  ", "##   ", "#    "],
        "◀": ["    #", "   ##", "  ###", " ####", "  ###", "   ##", "    #"],
        "⚙": [" # # ", "#####", "## ##", "#   #", "## ##", "#####", " # # "],
        "✓": ["     ", "    #", "   ##", "#  # ", "## # ", " ##  ", "  #  "],
        "‖": ["## ##", "## ##", "## ##", "## ##", "## ##", "## ##", "## ##"],
        "↻": [" ### ", "#   #", "#    ", "#   #", "#  ##", "#   #", " ### "],
    ]

    private static var cache: [Character: SKTexture] = [:]

    static func width(of c: Character) -> Int {
        if c == " " { return spaceW }
        return rows[c]?.first?.count ?? cellW
    }

    /// Advance in font pixels for a whole string.
    static func width(_ s: String) -> Int {
        var w = 0
        for (i, c) in s.enumerated() { w += width(of: c) + (i > 0 ? tracking : 0) }
        return w
    }

    /// The glyph's texture, or nil for a space or an unknown character (shown as a gap).
    static func texture(_ c: Character) -> SKTexture? {
        if let t = cache[c] { return t }
        let up = c.uppercased()
        guard let r = rows[c] ?? (up.count == 1 ? rows[Character(up)] : nil) else { return nil }
        let w = r[0].count, h = cellH
        var px = [UInt32](repeating: 0, count: w * h)
        for (y, row) in r.enumerated() {
            for (x, ch) in row.enumerated() where ch == "#" {
                // SKTexture(data:) rows run bottom to top.
                px[(h - 1 - y) * w + x] = 0xFFFF_FFFF
            }
        }
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        let t = SKTexture(data: data, size: CGSize(width: w, height: h))
        t.filteringMode = .nearest
        cache[c] = t
        return t
    }
}

/// A line of pixel text. `scale` is screen points per font pixel; the label's position is its anchor point.
final class PixelLabel: SKNode {
    enum Align { case left, center, right }

    var text: String { didSet { if text != oldValue { rebuild() } } }
    var scale: CGFloat { didSet { if scale != oldValue { rebuild() } } }
    var color: SKColor { didSet { glyphs.children.forEach { ($0 as? SKSpriteNode)?.color = color } } }
    var align: Align { didSet { rebuild() } }
    /// A one-pixel drop shadow below and right, for text over the water.
    var shadow: SKColor? { didSet { rebuild() } }
    /// Wraps to lines no wider than this (points); 0 = one line.
    var maxWidth: CGFloat = 0 { didSet { rebuild() } }

    private let glyphs = SKNode()
    private let shade = SKNode()
    private(set) var size = CGSize.zero

    init(_ text: String = "", scale: CGFloat = 2, color: SKColor = .white, align: Align = .center, shadow: SKColor? = nil) {
        self.text = text; self.scale = scale; self.color = color; self.align = align; self.shadow = shadow
        super.init()
        addChild(shade)
        addChild(glyphs)
        rebuild()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Keeps the text on one line inside `width`: shrinks the scale (not below `minScale`) before it would wrap.
    func fitOneLine(_ width: CGFloat, minScale: CGFloat = 1) {
        maxWidth = 0
        let w = CGFloat(PixelFont.width(text.uppercased()))
        guard w > 0, w * scale > width else { return }
        scale = max(minScale, (width / w * 2).rounded(.down) / 2)
        if w * scale > width { maxWidth = width }      // still too long at the smallest size: wrap after all
    }

    /// Splits on spaces so no line passes `maxWidth`.
    private func lines() -> [String] {
        let up = text.uppercased()
        guard maxWidth > 0 else { return up.components(separatedBy: "\n") }
        var out: [String] = []
        for para in up.components(separatedBy: "\n") {
            var line = ""
            for word in para.split(separator: " ", omittingEmptySubsequences: false).map(String.init) {
                let next = line.isEmpty ? word : line + " " + word
                if CGFloat(PixelFont.width(next)) * scale > maxWidth && !line.isEmpty {
                    out.append(line)
                    line = word
                } else {
                    line = next
                }
            }
            out.append(line)
        }
        return out
    }

    private func rebuild() {
        glyphs.removeAllChildren()
        shade.removeAllChildren()
        let ls = lines()
        let lineH = CGFloat(PixelFont.cellH + 3) * scale
        var widest: CGFloat = 0
        for (li, line) in ls.enumerated() {
            let w = CGFloat(PixelFont.width(line)) * scale
            widest = max(widest, w)
            var x: CGFloat
            switch align { case .left: x = 0; case .center: x = -w / 2; case .right: x = -w }
            x = x.rounded()
            let y = -CGFloat(li) * lineH - CGFloat(PixelFont.cellH) * scale / 2
            for (i, c) in line.enumerated() {
                if i > 0 { x += CGFloat(PixelFont.tracking) * scale }
                let cw = CGFloat(PixelFont.width(of: c)) * scale
                if let t = PixelFont.texture(c) {
                    let s = SKSpriteNode(texture: t, size: CGSize(width: cw, height: CGFloat(PixelFont.cellH) * scale))
                    s.anchorPoint = .zero
                    s.position = CGPoint(x: x, y: y.rounded())
                    s.color = color
                    s.colorBlendFactor = 1
                    glyphs.addChild(s)
                    if let sh = shadow {
                        let d = SKSpriteNode(texture: t, size: s.size)
                        d.anchorPoint = .zero
                        d.position = CGPoint(x: x + scale, y: y.rounded() - scale)
                        d.color = sh
                        d.colorBlendFactor = 1
                        shade.addChild(d)
                    }
                }
                x += cw
            }
        }
        size = CGSize(width: widest, height: CGFloat(ls.count) * lineH - 3 * scale)
    }
}
