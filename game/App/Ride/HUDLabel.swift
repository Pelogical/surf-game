// The ride's text (score, speed, trick pop-ups, pot, lineup hints, wipeout) in the front end's pixel font
// (App/FrontEnd/PixelFont.swift), with the few SKLabelNode properties GameScene uses, so the ride and the menus
// read as one game (QA D020). Drawing only.
import SpriteKit

final class HUDLabel: SKNode {
    private let label = PixelLabel("", scale: 2, color: .white, shadow: SKColor(white: 0, alpha: 0.75))

    var text: String? { didSet { label.text = text ?? ""; place() } }
    /// Points, as for SKLabelNode: about the height of a capital, mapped to whole or half font pixels.
    var fontSize: CGFloat = 16 { didSet { label.scale = max(1, (fontSize / 9 * 2).rounded() / 2); place() } }
    var fontColor: SKColor? = .white { didSet { label.color = fontColor ?? .white } }
    var horizontalAlignmentMode: SKLabelHorizontalAlignmentMode = .center {
        didSet {
            switch horizontalAlignmentMode {
            case .left: label.align = .left
            case .right: label.align = .right
            default: label.align = .center
            }
        }
    }
    var verticalAlignmentMode: SKLabelVerticalAlignmentMode = .baseline { didSet { place() } }

    override init() {
        super.init()
        addChild(label)
        place()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// The pixel label draws centred on its anchor; baseline and bottom put the text above the anchor, as SKLabelNode does.
    private func place() {
        let h = CGFloat(PixelFont.cellH) * label.scale
        switch verticalAlignmentMode {
        case .center: label.position.y = 0
        case .top: label.position.y = -h / 2
        default: label.position.y = h / 2
        }
    }

    override var frame: CGRect {
        let s = label.size
        return CGRect(x: position.x - s.width / 2, y: position.y, width: s.width, height: s.height)
    }
}
