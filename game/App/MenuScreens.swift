// Placeholder title and results screens: text on a dimmed wave. No art yet.
import SpriteKit

final class MenuScreens: SKNode {
    private let shade = SKShapeNode()
    private let heading = SKLabelNode(fontNamed: "Courier-Bold")
    private let sub = SKLabelNode(fontNamed: "Courier-Bold")
    private let big = SKLabelNode(fontNamed: "Courier-Bold")
    private let detail = SKLabelNode(fontNamed: "Courier-Bold")
    private let prompt = SKLabelNode(fontNamed: "Courier-Bold")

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
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func layout(size: CGSize) {
        shade.path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        let x = size.width / 2
        // Kept above the surfer, who sits a little below the middle of the screen.
        heading.position = CGPoint(x: x, y: size.height * 0.74)
        sub.position = CGPoint(x: x, y: size.height * 0.69)
        big.position = CGPoint(x: x, y: size.height * 0.59)
        detail.position = CGPoint(x: x, y: size.height * 0.54)
        prompt.position = CGPoint(x: x, y: size.height * 0.22)
    }

    func show(_ screen: GameFlow.Screen, breakName: String) {
        isHidden = screen == .riding
        switch screen {
        case .title:
            heading.fontSize = 44
            heading.text = "SURF.EXE"
            sub.text = breakName
            big.text = ""
            detail.text = ""
            prompt.text = "TAP TO SURF"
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
            detail.text = "\(r.tricks) TRICK\(r.tricks == 1 ? "" : "S")  \(r.ticks / 60) S"
            prompt.text = "TAP TO CONTINUE"
        case .riding:
            break
        }
    }
}
