// The arcade run's HUD and its punch (owner 2026-12-20: Ski Safari / Jetpack Joyride feel), drawn by GameScene over
// the side-on ride in landscape: a big score, the clock, the multiplier badge with its draining combo meter, the
// run's three goals, and the pop-ups (each move's points by the rider, "x3!", "COMBO LOST", "GOAL!").
// Drawing only: it reads ArcadeHUDState and ArcadeEvent and never writes the run or the rules.
import SpriteKit
import SurfFrontEnd

/// Screen shake and a short zoom pulse, eased back to exactly zero (presentation only: GameScene applies it to the
/// ride's drawing, never to the rules or the timing).
struct ArcadePunch {
    private(set) var shake: Double = 0          // points of amplitude now
    private(set) var zoom: Double = 0           // extra scale now (0.05 = 5 % bigger)
    private var shakeT = 0.0, zoomT = 0.0, shakeAmp = 0.0, zoomAmp = 0.0, phase = 0.0
    static let shakeSeconds = 0.28, zoomSeconds = 0.32

    /// A landed move: shake grows with its points (capped); a big move also pulses the zoom.
    mutating func hit(points: Int, big: Bool) {
        shakeAmp = max(shakeAmp * (1 - shakeT / Self.shakeSeconds), min(7, 1.5 + Double(points) / 70))
        shakeT = 0
        if big { pulse(0.06) }
    }

    /// A zoom pulse on its own (the multiplier stepping up).
    mutating func pulse(_ amount: Double) { zoomAmp = max(zoomAmp, amount); zoomT = 0 }

    mutating func advance(_ dt: Double) {
        phase += dt
        shakeT = min(Self.shakeSeconds, shakeT + dt)
        zoomT = min(Self.zoomSeconds, zoomT + dt)
        let k = 1 - shakeT / Self.shakeSeconds
        shake = shakeAmp * k * k
        if shakeT >= Self.shakeSeconds { shake = 0; shakeAmp = 0 }
        // Out fast, back slower: a pop, not a wobble.
        let z = zoomT / Self.zoomSeconds
        zoom = zoomT >= Self.zoomSeconds ? 0 : zoomAmp * (z < 0.25 ? z / 0.25 : 1 - (z - 0.25) / 0.75)
        if zoomT >= Self.zoomSeconds { zoomAmp = 0 }
    }

    /// The shake's offset now, whole points (0, 0 at rest).
    var offset: CGPoint {
        guard shake > 0.01 else { return .zero }
        return CGPoint(x: (shake * sin(phase * 91)).rounded(), y: (shake * cos(phase * 73)).rounded())
    }
}

final class ArcadeHUD: SKNode {
    private var size = CGSize.zero, safe = UIEdgeInsets.zero

    private let scoreLabel = PixelLabel("0", scale: 5, color: UI.foam, align: .left, shadow: UI.ink)
    private let clockLabel = PixelLabel("1:00", scale: 4, color: UI.foam, shadow: UI.ink)
    private let badge = SKNode()
    private var badgeBack = SKSpriteNode()
    private let badgeLabel = PixelLabel("x1", scale: 4, color: UI.ink)
    private let meterBack = SKSpriteNode(color: SKColor(white: 0, alpha: 0.55), size: .zero)
    private let meterFill = SKSpriteNode(color: UI.gold, size: .zero)
    private let goalsNode = SKNode()
    private let popLayer = SKNode()
    private let banner = SKNode()
    private let flash = SKSpriteNode(color: .white, size: .zero)
    /// Dark backings so the numbers read over white water and pale sky (simulator review 2026-12-20).
    private let scoreBack = SKSpriteNode(color: SKColor(hex: 0x0E1530, alpha: 0.55), size: .zero)
    private let clockBack = SKSpriteNode(color: SKColor(hex: 0x0E1530, alpha: 0.55), size: .zero)
    private let goalsBack = SKSpriteNode(color: SKColor(hex: 0x0E1530, alpha: 0.45), size: .zero)
    private var goalLines: [String] = []
    private var shownMultiplier = 0
    private var lastScore = 0
    private var shownScore = 0.0
    private var popStack = 0
    /// Where the rider is across the screen (scene x), so the big shouts land on the other side of the screen from
    /// the move pop-ups rising off the rider (simulator review 2026-12-21: "GOAL!" printed over "SNAP +16 x2").
    var riderX: CGFloat?
    private var popStackAge = 0.0
    static let meterW: CGFloat = 96

    /// 12500 -> "12,500" (the front end's grouping, for files that also see SurfMeta's Format).
    static func grouped(_ n: Int) -> String { Format.grouped(n) }

    override init() {
        super.init()
        flash.anchorPoint = .zero
        flash.alpha = 0
        flash.zPosition = -1
        addChild(flash)
        scoreBack.anchorPoint = CGPoint(x: 0, y: 0.5)
        goalsBack.anchorPoint = CGPoint(x: 0, y: 1)
        for n in [scoreBack, clockBack, goalsBack, scoreLabel, clockLabel, badge, goalsNode, popLayer, banner] as [SKNode] { addChild(n) }
        badge.addChild(meterBack)
        badge.addChild(meterFill)
        meterBack.anchorPoint = CGPoint(x: 0, y: 0.5)
        meterFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        setBadge(1)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func layout(size: CGSize, safe: UIEdgeInsets) {
        self.size = size
        self.safe = safe
        flash.size = size
        let top = size.height - safe.top
        scoreLabel.position = CGPoint(x: safe.left + 20, y: top - 30)
        clockLabel.position = CGPoint(x: size.width / 2, y: top - 28)
        badge.position = CGPoint(x: size.width / 2 + 120, y: top - 28)
        goalsNode.position = CGPoint(x: safe.left + 20, y: top - 70)
        banner.position = CGPoint(x: size.width / 2, y: size.height * 0.62)
    }

    /// A new run: everything back to the start.
    func reset() {
        popLayer.removeAllChildren()
        banner.removeAllChildren()
        flash.removeAllActions(); flash.alpha = 0
        goalLines = []
        goalsNode.removeAllChildren()
        lastScore = 0; shownScore = 0
        shownMultiplier = 0
        setBadge(1)
    }

    private func setBadge(_ m: Int) {
        guard m != shownMultiplier else { return }
        shownMultiplier = m
        badgeBack.removeFromParent()
        let hot = m > 1
        badgeBack = UI.panelNode(CGSize(width: 78, height: 42), fill: hot ? UI.gold : SKColor(white: 0, alpha: 0.45),
                                 border: hot ? UI.ink : SKColor(white: 1, alpha: 0.5), shadow: hot)
        badge.insertChild(badgeBack, at: 0)
        badgeLabel.removeFromParent()
        badgeLabel.text = "x\(m)"
        badgeLabel.color = hot ? UI.ink : UI.foam
        badge.addChild(badgeLabel)
        meterBack.position = CGPoint(x: -Self.meterW / 2, y: -32)
        meterFill.position = meterBack.position
    }

    /// Once a frame with the run's numbers.
    func update(_ s: ArcadeHUDState, dt: Double) {
        // The score counts up quickly instead of jumping, so a big move reads as a big number.
        shownScore = s.score < lastScore ? Double(s.score) : shownScore + (Double(s.score) - shownScore) * min(1, dt * 12)
        if Double(s.score) - shownScore < 1 { shownScore = Double(s.score) }
        lastScore = s.score
        scoreLabel.text = Format.grouped(Int(shownScore.rounded()))
        clockLabel.text = s.clock
        let low = s.timeLeftMs <= 10_000 && !s.over
        clockLabel.color = low ? UI.coral : UI.foam
        var beat: CGFloat = 1
        if low {
            let k = max(0, 1 - Double(s.timeLeftMs % 1000) / 250)
            beat = 1 + 0.12 * CGFloat(k)
        }
        clockLabel.setScale(beat)
        setBadge(s.multiplier)
        meterBack.size = CGSize(width: Self.meterW, height: 8)
        meterFill.size = CGSize(width: Self.meterW * CGFloat(max(0, min(1, s.comboMeter))), height: 8)
        meterFill.color = s.comboMeter < 0.3 ? UI.coral : UI.gold
        meterBack.isHidden = s.comboMoves == 0
        meterFill.isHidden = meterBack.isHidden
        var lines: [String] = []
        for g in s.goals {
            let mark = g.done ? "✓ " : "· "
            let count = g.done ? "" : progress(g)
            lines.append(mark + g.goal.text + count)
        }
        if lines != goalLines {
            goalLines = lines
            goalsNode.removeAllChildren()
            for (i, g) in s.goals.enumerated() {
                let l = PixelLabel(lines[i], scale: 1.5, color: g.done ? UI.mint : UI.foam, align: .left, shadow: UI.ink)
                l.position = CGPoint(x: 0, y: -CGFloat(i) * 16)
                if g.done { l.alpha = 0.9 }
                goalsNode.addChild(l)
            }
        }
        scoreBack.position = CGPoint(x: scoreLabel.position.x - 10, y: scoreLabel.position.y)
        scoreBack.size = CGSize(width: scoreLabel.size.width + 22, height: scoreLabel.size.height + 14)
        clockBack.position = clockLabel.position
        clockBack.size = CGSize(width: clockLabel.size.width * beat + 22, height: clockLabel.size.height * beat + 14)
        let widest = goalsNode.children.compactMap { ($0 as? PixelLabel)?.size.width }.max() ?? 0
        goalsBack.isHidden = widest == 0
        goalsBack.position = CGPoint(x: goalsNode.position.x - 8, y: goalsNode.position.y + 10)
        goalsBack.size = CGSize(width: widest + 16, height: CGFloat(goalsNode.children.count) * 16 + 4)
        popStackAge += dt
        if popStackAge > 0.5 { popStack = 0 }
    }

    /// "  2/3" for goals that count up; nothing for the rest (score, multiplier, barrel time read as done or not).
    private func progress(_ g: ArcadeGoalStatus) -> String {
        switch g.goal.kind {
        case .variety, .family, .clean: return "  \(min(g.current, g.goal.target))/\(g.goal.target)"
        case .score, .multiplier, .barrel: return ""
        }
    }

    /// A move's points rising from the rider (scene point `at`).
    func pop(_ text: String, at: CGPoint, color: SKColor, scale: CGFloat) {
        let l = PixelLabel(text, scale: scale, color: color, shadow: UI.ink)
        // Pops that land close together stack upward instead of overprinting.
        // Under the goals list, never over it (a pop rises about 44 points as it fades).
        let y = min(size.height - safe.top - 175, at.y + 26 + CGFloat(popStack) * 18)
        popStack += 1; popStackAge = 0
        l.position = CGPoint(x: max(safe.left + 80, min(size.width - safe.right - 80, at.x)), y: y)
        l.setScale(0.6)
        popLayer.addChild(l)
        l.run(.sequence([.group([.scale(to: 1.15, duration: 0.08), .moveBy(x: 0, y: 10, duration: 0.08)]),
                         .scale(to: 1, duration: 0.06),
                         .group([.moveBy(x: 0, y: 34, duration: 0.7), .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.3)])]),
                         .removeFromParent()]))
    }

    /// A big line in the middle of the screen: "x3!", "COMBO LOST", "GOAL!".
    func shout(_ text: String, sub: String = "", color: SKColor, scale: CGFloat = 6, hold: Double = 0.5) {
        banner.removeAllChildren()
        banner.removeAllActions()
        let n = SKNode()
        let l = PixelLabel(text, scale: scale, color: color, shadow: UI.ink)
        n.addChild(l)
        if !sub.isEmpty {
            let s = PixelLabel(sub, scale: 2, color: UI.foam, shadow: UI.ink)
            s.position = CGPoint(x: 0, y: -CGFloat(PixelFont.cellH) * scale / 2 - 14)
            s.fitOneLine(riderX == nil ? size.width - 80 : size.width * 0.6)
            n.addChild(s)
        }
        banner.addChild(n)
        banner.alpha = 1
        if let rx = riderX, size.width > 0 {
            banner.position.x = rx < size.width / 2 ? size.width * 0.68 : size.width * 0.32
        }
        n.setScale(1.6)
        n.run(.sequence([.scale(to: 1, duration: 0.12), .wait(forDuration: hold), .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    /// A white flash over the ride (the multiplier stepped up).
    func flashWhite(_ alpha: CGFloat = 0.45) {
        flash.removeAllActions()
        flash.alpha = alpha
        flash.run(.fadeOut(withDuration: 0.18))
    }

    /// The badge kicks when the multiplier steps up.
    func kickBadge() {
        badge.removeAction(forKey: "kick")
        badge.setScale(1.5)
        badge.run(.scale(to: 1, duration: 0.18), withKey: "kick")
    }
}
