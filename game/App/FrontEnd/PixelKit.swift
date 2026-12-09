// The front end's building blocks: the palette, pixel panels (drawn in code, nearest filtered), buttons that press
// down a pixel, chips, meters and a vertical scroller. Everything is sized in screen points and drawn on a pixel grid
// of `UI.px` points so it sits with the game's pixel art.
import SpriteKit
import SurfFrontEnd

enum UI {
    /// Screen points per UI pixel.
    static let px: CGFloat = 3

    // Sunset beach palette, matched to the approved pixel look (deep navy ink, teal water, warm sand, coral, gold).
    static let ink = SKColor(hex: 0x0E1530)
    static let night = SKColor(hex: 0x1A2448)
    static let deep = SKColor(hex: 0x123D66)
    static let sea = SKColor(hex: 0x1B6E8E)
    static let teal = SKColor(hex: 0x2FA3A8)
    static let foam = SKColor(hex: 0xEAF6F2)
    static let sand = SKColor(hex: 0xF2D59B)
    static let sandDark = SKColor(hex: 0xC99A5B)
    static let coral = SKColor(hex: 0xFF6B57)
    static let coralDark = SKColor(hex: 0xB8403A)
    static let gold = SKColor(hex: 0xFFC94A)
    static let goldDark = SKColor(hex: 0xB9852A)
    static let mint = SKColor(hex: 0x7BE0B0)
    static let grey = SKColor(hex: 0x8B93A8)
    static let shade = SKColor(white: 0, alpha: 0.55)

    static func rarity(_ r: ItemRarity?) -> SKColor {
        switch r {
        case .common?: return SKColor(hex: 0xC8CCD6)
        case .uncommon?: return SKColor(hex: 0x6FD36A)
        case .rare?: return SKColor(hex: 0x4FA8FF)
        case .epic?: return SKColor(hex: 0xC071FF)
        case .legendary?: return SKColor(hex: 0xFFB13B)
        case nil: return grey
        }
    }

    // MARK: panels

    private static var panels: [String: SKTexture] = [:]

    /// A pixel panel: chamfered corners, a 1 px border, a 1 px highlight inside the top edge and a 2 px drop shadow.
    /// Cached by size and colours. `w`, `h` in UI pixels.
    static func panel(w: Int, h: Int, fill: SKColor, border: SKColor, shadow: Bool = true, highlight: SKColor? = nil) -> SKTexture {
        let key = "\(w)x\(h)-\(fill.hex)-\(border.hex)-\(shadow)-\(highlight?.hex ?? -1)"
        if let t = panels[key] { return t }
        let sh = shadow ? 2 : 0
        let W = w, H = h + sh
        var px = [UInt32](repeating: 0, count: W * H)
        func put(_ x: Int, _ y: Int, _ c: UInt32) { if x >= 0, y >= 0, x < W, y < H { px[(H - 1 - y) * W + x] = c } }   // y down
        let f = fill.rgba, b = border.rgba, s = SKColor(white: 0, alpha: 0.45).rgba, hl = highlight?.rgba
        for y in 0..<H {
            for x in 0..<W {
                let top = y, inPanel = y < h
                // Chamfer: one pixel cut from each corner.
                let corner = (x == 0 || x == W - 1) && (y == 0 || y == h - 1)
                if inPanel {
                    if corner { continue }
                    let edge = x == 0 || x == W - 1 || top == 0 || top == h - 1
                    put(x, y, edge ? b : (hl != nil && top == 1 && x > 1 && x < W - 2 ? hl! : f))
                } else if x > 0 && x < W - 1 {
                    put(x, y, s)
                }
            }
        }
        let t = SKTexture(data: px.withUnsafeBufferPointer { Data(buffer: $0) }, size: CGSize(width: W, height: H))
        t.filteringMode = .nearest
        panels[key] = t
        return t
    }

    /// A panel sprite `size` points big (rounded to the pixel grid), anchored at its centre.
    static func panelNode(_ size: CGSize, fill: SKColor, border: SKColor, shadow: Bool = true, highlight: SKColor? = nil) -> SKSpriteNode {
        let w = max(4, Int((size.width / px).rounded())), h = max(4, Int((size.height / px).rounded()))
        let t = panel(w: w, h: h, fill: fill, border: border, shadow: shadow, highlight: highlight)
        let n = SKSpriteNode(texture: t, size: CGSize(width: CGFloat(w) * px, height: CGFloat(h + (shadow ? 2 : 0)) * px))
        n.anchorPoint = CGPoint(x: 0.5, y: (CGFloat(h) / 2 + (shadow ? 2 : 0)) / CGFloat(h + (shadow ? 2 : 0)))
        return n
    }

    /// A flat rectangle in pixel colours.
    static func rect(_ size: CGSize, _ color: SKColor) -> SKSpriteNode {
        let n = SKSpriteNode(color: color, size: size)
        return n
    }
}

extension SKColor {
    convenience init(hex: Int, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    /// RGBA in memory order for pixel buffers.
    var rgba: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return c(r) | c(g) << 8 | c(b) << 16 | c(a) << 24
    }

    var hex: Int { Int(rgba & 0xFFFFFF) }

    func mixed(_ o: SKColor, _ t: CGFloat) -> SKColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        o.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return SKColor(red: r + (r2 - r) * t, green: g + (g2 - g) * t, blue: b + (b2 - b) * t, alpha: a + (a2 - a) * t)
    }
}

/// Anything on a screen that takes a touch. The scene hit-tests these, frontmost first.
protocol Touchable: SKNode {
    /// In this node's own coordinates.
    func hitTest(_ p: CGPoint) -> Bool
    func touchBegan()
    func touchEnded(inside: Bool)
    func touchMoved(inside: Bool)
}

extension Touchable {
    func touchMoved(inside: Bool) {}
}

/// A Touchable that also follows the finger sideways (the globe).
protocol Draggable: Touchable {
    func drag(dx: CGFloat)
}

/// A hold-to-act button: fills while held, fires once when full, lifting early cancels (Hold to Buy).
final class HoldButton: SKNode, Touchable {
    let size: CGSize
    private var hold = HoldToBuy()
    private let meter: PixelMeter
    let label: PixelLabel
    var action: (() -> Void)?
    var isEnabled = true { didSet { alpha = isEnabled ? 1 : 0.5 } }

    init(_ title: String, size: CGSize, action: (() -> Void)? = nil) {
        self.size = size
        self.action = action
        meter = PixelMeter(size: CGSize(width: size.width - 12, height: 8), color: UI.gold, back: SKColor(white: 0, alpha: 0.4))
        label = PixelLabel(title, scale: 2.5)
        super.init()
        addChild(UI.panelNode(size, fill: UI.coral, border: UI.ink, highlight: SKColor(hex: 0xFF9A86)))
        label.position = CGPoint(x: 0, y: 6)
        addChild(label)
        meter.position = CGPoint(x: 0, y: -size.height / 2 + 12)
        addChild(meter)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func hitTest(_ p: CGPoint) -> Bool { isEnabled && abs(p.x) <= size.width / 2 && abs(p.y) <= size.height / 2 }
    func touchBegan() { hold.press(); PixelButton.onPress?() }
    func touchMoved(inside: Bool) { if !inside { hold.release(); meter.value = 0 } }
    func touchEnded(inside: Bool) { hold.release(); meter.value = CGFloat(hold.progress) }

    /// Called every frame by the sheet.
    func tick(_ dt: Double) {
        if hold.advance(dt) { action?() }
        meter.value = CGFloat(hold.progress)
    }
}

/// A button: a pixel panel with a label, pressed down by a pixel while held. Acts on lift, inside only.
final class PixelButton: SKNode, Touchable {
    enum Style { case primary, secondary, ghost, gold, dark }

    let size: CGSize
    private var face: SKSpriteNode
    let label: PixelLabel
    let sub: PixelLabel
    private let style: Style
    var action: (() -> Void)?
    var isEnabled = true { didSet { alpha = isEnabled ? 1 : 0.5 } }
    /// Haptic on press (set by the scene).
    static var onPress: (() -> Void)?

    init(_ title: String, sub subtitle: String = "", size: CGSize, style: Style = .secondary, scale: CGFloat = 2, action: (() -> Void)? = nil) {
        self.size = size
        self.style = style
        self.action = action
        face = Self.makeFace(style, size)
        label = PixelLabel(title, scale: scale, color: Self.textColor(style), shadow: style == .ghost ? UI.ink : nil)
        sub = PixelLabel(subtitle, scale: 1.5, color: Self.textColor(style).withAlphaComponent(0.85))
        super.init()
        addChild(face)
        addChild(label)
        addChild(sub)
        layoutText()
        isUserInteractionEnabled = false
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    private static func makeFace(_ style: Style, _ size: CGSize) -> SKSpriteNode {
        switch style {
        case .primary: return UI.panelNode(size, fill: UI.coral, border: UI.ink, highlight: SKColor(hex: 0xFF9A86))
        case .gold: return UI.panelNode(size, fill: UI.gold, border: UI.ink, highlight: SKColor(hex: 0xFFE59A))
        case .secondary: return UI.panelNode(size, fill: UI.teal, border: UI.ink, highlight: SKColor(hex: 0x6FD0CC))
        case .dark: return UI.panelNode(size, fill: UI.night, border: UI.ink, highlight: SKColor(hex: 0x2E3B6B))
        case .ghost: return UI.panelNode(size, fill: SKColor(white: 0, alpha: 0.35), border: SKColor(white: 1, alpha: 0.7), shadow: false)
        }
    }

    private static func textColor(_ style: Style) -> SKColor {
        switch style { case .gold: return UI.ink; default: return .white }
    }

    func setTitle(_ t: String, sub s: String? = nil) {
        label.text = t
        if let s = s { sub.text = s }
        layoutText()
    }

    private func layoutText() {
        let hasSub = !sub.text.isEmpty
        label.maxWidth = size.width - 16
        // A subtitle stays on one line: it shrinks rather than wrap past the button's edge.
        sub.fitOneLine(size.width - 16)
        label.position = CGPoint(x: 0, y: hasSub ? 6 + sub.size.height / 2 : 0)
        sub.position = CGPoint(x: 0, y: -label.size.height / 2 - 2)
    }

    func hitTest(_ p: CGPoint) -> Bool {
        isEnabled && !isHidden && abs(p.x) <= size.width / 2 + 6 && abs(p.y) <= size.height / 2 + 6
    }

    private var pressed = false { didSet { setPressed(pressed) } }

    private func setPressed(_ on: Bool) {
        let d: CGFloat = on ? -UI.px : 0
        face.position.y = d
        label.position.y = (sub.text.isEmpty ? 0 : 6 + sub.size.height / 2) + d
        sub.position.y = -label.size.height / 2 - 2 + d
    }

    func touchBegan() { pressed = true; Self.onPress?() }
    func touchMoved(inside: Bool) { pressed = inside }
    func touchEnded(inside: Bool) {
        pressed = false
        if inside { action?() }
    }
}

/// A rounded chip in a row (shop filters, board classes, slots).
final class ChipButton: SKNode, Touchable {
    let size: CGSize
    private let back: SKSpriteNode
    private let onBack: SKSpriteNode
    let label: PixelLabel
    var action: (() -> Void)?
    var selected = false { didSet { onBack.isHidden = !selected; back.isHidden = selected; label.color = selected ? UI.ink : .white } }
    var dot = false { didSet { dotNode.isHidden = !dot } }
    private let dotNode = SKSpriteNode(color: UI.coral, size: CGSize(width: 6, height: 6))

    init(_ title: String, width: CGFloat? = nil, height: CGFloat = 30, action: (() -> Void)? = nil) {
        let w = width ?? CGFloat(PixelFont.width(title)) * 1.5 + 22
        let sz = CGSize(width: w, height: height)
        size = sz
        back = UI.panelNode(sz, fill: SKColor(white: 0, alpha: 0.4), border: SKColor(white: 1, alpha: 0.55), shadow: false)
        onBack = UI.panelNode(sz, fill: UI.gold, border: UI.ink, shadow: false)
        label = PixelLabel(title, scale: 1.5)
        self.action = action
        super.init()
        addChild(back)
        addChild(onBack)
        addChild(label)
        onBack.isHidden = true
        dotNode.position = CGPoint(x: w / 2 - 4, y: height / 2 - 4)
        dotNode.isHidden = true
        addChild(dotNode)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func hitTest(_ p: CGPoint) -> Bool { !isHidden && abs(p.x) <= size.width / 2 + 3 && abs(p.y) <= size.height / 2 + 6 }
    func touchBegan() { setScale(0.95); PixelButton.onPress?() }
    func touchMoved(inside: Bool) { setScale(inside ? 0.95 : 1) }
    func touchEnded(inside: Bool) { setScale(1); if inside { action?() } }
}

/// A tappable area with no look of its own (the avatar, the board, a card).
final class TapArea: SKNode, Touchable {
    var size: CGSize
    var action: (() -> Void)?
    var onHold: (() -> Void)?
    /// Squash the content while pressed.
    weak var pressTarget: SKNode?

    init(size: CGSize, action: (() -> Void)? = nil) {
        self.size = size
        self.action = action
        super.init()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func hitTest(_ p: CGPoint) -> Bool { !isHidden && abs(p.x) <= size.width / 2 && abs(p.y) <= size.height / 2 }
    func touchBegan() { pressTarget?.run(.scale(to: 0.96, duration: 0.05)) }
    func touchMoved(inside: Bool) {}
    func touchEnded(inside: Bool) {
        pressTarget?.run(.scale(to: 1, duration: 0.08))
        if inside { action?() }
    }
}

/// A horizontal fill bar in pixels: XP, skill meters, hold-to-buy.
final class PixelMeter: SKNode {
    let size: CGSize
    private let fill: SKSpriteNode
    var value: CGFloat = 0 { didSet { update() } }
    var color: SKColor { didSet { fill.color = color } }

    init(size: CGSize, color: SKColor = UI.gold, back: SKColor = UI.ink) {
        self.size = size
        self.color = color
        let frame = SKSpriteNode(color: back, size: size)
        fill = SKSpriteNode(color: color, size: CGSize(width: 0, height: size.height - 2 * UI.px / 1.5))
        super.init()
        addChild(frame)
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.position = CGPoint(x: -size.width / 2 + UI.px / 1.5, y: 0)
        addChild(fill)
        update()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    private func update() {
        let inner = size.width - 2 * UI.px / 1.5
        fill.size.width = max(0, min(1, value)) * inner
    }
}

/// A vertical scroller: drag to scroll, fling with momentum, content clipped to `size`. Children go in `content`,
/// laid out downward from y = 0 (top). Taps on content still reach buttons when the finger barely moved.
final class Scroller: SKNode {
    let size: CGSize
    let content = SKNode()
    private let crop = SKCropNode()
    var contentHeight: CGFloat = 0 { didSet { clamp() } }
    private(set) var offset: CGFloat = 0
    private var velocity: CGFloat = 0
    private var dragging = false
    private var lastY: CGFloat = 0
    private(set) var travelled: CGFloat = 0

    init(size: CGSize) {
        self.size = size
        super.init()
        let mask = SKSpriteNode(color: .white, size: size)
        crop.maskNode = mask
        addChild(crop)
        crop.addChild(content)
        content.position = CGPoint(x: 0, y: size.height / 2)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func contains(local p: CGPoint) -> Bool { abs(p.x) <= size.width / 2 && abs(p.y) <= size.height / 2 }

    func begin(_ y: CGFloat) { dragging = true; lastY = y; velocity = 0; travelled = 0 }

    func drag(_ y: CGFloat) {
        let d = y - lastY
        lastY = y
        travelled += abs(d)
        offset += d
        velocity = d * 60
        clamp(rubber: true)
    }

    func end() { dragging = false }

    /// Momentum and spring back, once a frame.
    func step(_ dt: Double) {
        guard !dragging else { return }
        if abs(velocity) > 1 {
            offset += velocity * CGFloat(dt)
            velocity *= CGFloat(pow(0.06, dt))
        }
        clamp()
    }

    func scroll(toTop y: CGFloat) {
        offset = y
        velocity = 0
        clamp()
    }

    private var maxOffset: CGFloat { max(0, contentHeight - size.height) }

    private func clamp(rubber: Bool = false) {
        if !rubber { offset = max(0, min(maxOffset, offset)) } else { offset = max(-40, min(maxOffset + 40, offset)) }
        content.position = CGPoint(x: 0, y: size.height / 2 + offset.rounded())
    }
}
