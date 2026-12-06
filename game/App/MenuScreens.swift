// Placeholder title and results screens: text on a dimmed wave. No art yet. Hidden in the lineup and on the wave.
import SpriteKit

final class MenuScreens: SKNode {
    private let shade = SKShapeNode()
    private let heading = SKLabelNode(fontNamed: "Courier-Bold")
    private let sub = SKLabelNode(fontNamed: "Courier-Bold")
    private let big = SKLabelNode(fontNamed: "Courier-Bold")
    private let detail = SKLabelNode(fontNamed: "Courier-Bold")
    private let prompt = SKLabelNode(fontNamed: "Courier-Bold")
    private let list = SKNode()
    /// Title-screen settings. A tap on one changes it; a tap anywhere else starts the ride.
    enum Button: CaseIterable { case stance, wave, practice, spot }
    private var buttons: [Button: SKLabelNode] = [:]
    private let buttonBack = SKShapeNode()
    private var listed: [String] = []
    private var size = CGSize.zero
    private static let rows = 8, columns = 2

    override init() {
        super.init()
        zPosition = 15
        shade.fillColor = SKColor(white: 0, alpha: 0.45)
        shade.strokeColor = .clear
        addChild(shade)
        for (label, size) in [(heading, 44.0), (sub, 17), (big, 72), (detail, 17), (prompt, 20)] {
            label.fontSize = size
            label.fontColor = .white
            addChild(label)
        }
        addChild(list)
        buttonBack.fillColor = SKColor(white: 0, alpha: 0.35)
        buttonBack.strokeColor = SKColor(white: 1, alpha: 0.6)
        buttonBack.lineWidth = 1
        addChild(buttonBack)
        for b in Button.allCases {
            let l = SKLabelNode(fontNamed: "Courier-Bold")
            l.fontSize = 18
            l.fontColor = .white
            l.verticalAlignmentMode = .center
            buttons[b] = l
            addChild(l)
        }
    }

    private func buttonRect(_ b: Button) -> CGRect {
        let i = CGFloat(Button.allCases.firstIndex(of: b)!)
        return CGRect(x: size.width / 2 - 130, y: size.height * 0.31 - i * 52 - 20, width: 260, height: 40)
    }

    /// The title-screen button under `p` (scene points, y up), if any.
    func hit(_ p: CGPoint) -> Button? {
        guard !isHidden else { return nil }
        return Button.allCases.first { buttons[$0]?.isHidden == false && buttonRect($0).insetBy(dx: -6, dy: -6).contains(p) }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func layout(size: CGSize) {
        self.size = size
        listed = []
        shade.path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        let x = size.width / 2
        // Kept above the surfer, who sits a little below the middle of the screen.
        heading.position = CGPoint(x: x, y: size.height * 0.74)
        sub.position = CGPoint(x: x, y: size.height * 0.69)
        big.position = CGPoint(x: x, y: size.height * 0.59)
        detail.position = CGPoint(x: x, y: size.height * 0.54)
        prompt.position = CGPoint(x: x, y: size.height * 0.1)
        let path = CGMutablePath()
        for b in Button.allCases {
            let r = buttonRect(b)
            buttons[b]?.position = CGPoint(x: r.midX, y: r.midY)
            path.addRect(r)
        }
        buttonBack.path = path
    }

    /// The tricks from the ride, below the surfer: one column, or two when they do not fit.
    private func fill(_ lines: [String]) {
        guard lines != listed else { return }
        listed = lines
        list.removeAllChildren()
        let two = lines.count > Self.rows
        for (i, text) in lines.enumerated() {
            let label = SKLabelNode(fontNamed: "Courier-Bold")
            label.text = text
            label.fontSize = two ? 13 : 16
            label.fontColor = .white
            let x = two ? size.width * (i < Self.rows ? 0.27 : 0.73) : size.width / 2
            label.position = CGPoint(x: x, y: size.height * 0.31 - CGFloat(i % Self.rows) * 22)
            list.addChild(label)
        }
    }

    func show(_ screen: GameFlow.Screen, breakName: String, settings: Settings = Settings()) {
        isHidden = screen == .riding || screen == .lineup
        let title = screen == .title
        buttonBack.isHidden = !title
        buttons[.stance]?.text = "STANCE  " + settings.stance.rawValue.uppercased()
        buttons[.wave]?.text = "WAVE  " + (settings.wave == .left ? "LEFT" : "RIGHT")
        buttons[.practice]?.text = settings.practice ? "PRACTICE  ON" : "PRACTICE  OFF"
        buttons[.spot]?.text = "SPOT  " + settings.spot.label

        for l in buttons.values { l.isHidden = !title }
        // The spot is for practice only: the lineup brings its own waves.
        buttons[.spot]?.isHidden = !title || !settings.practice
        let backs = CGMutablePath()
        for b in Button.allCases where buttons[b]?.isHidden == false { backs.addRect(buttonRect(b)) }
        buttonBack.path = backs
        switch screen {
        case .title:
            heading.fontSize = 44
            heading.text = "SURF.EXE"
            sub.text = breakName
            big.text = ""
            detail.text = ""
            prompt.text = settings.practice ? "TAP TO SURF" : "TAP TO PADDLE OUT"
            fill([])
        case .results(let r):
            heading.fontSize = 30
            switch r.outcome {
            case "completed", "closeout": heading.text = "RIDE COMPLETE"
            case "foam": heading.text = "CAUGHT INSIDE"
            case "fall_lip": heading.text = "OVER THE TOP"
            default: heading.text = "WIPEOUT"
            }
            sub.text = "SCORE"
            big.text = String(format: "%.1f", Double(r.scoreMilli) / 1000)
            detail.text = "\(r.tricks.count) TRICK\(r.tricks.count == 1 ? "" : "S")  \(r.ticks / 60) S"
            fill(TrickList.lines(r.tricks, limit: Self.rows * Self.columns))
            prompt.text = "TAP TO CONTINUE"
        case .riding, .lineup:
            break
        }
    }
}
