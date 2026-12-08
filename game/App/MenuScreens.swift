// Placeholder title, surfer and results screens: text on a dimmed wave. No art yet. Hidden in the lineup and on the wave.
// The title has two pages: the main one (settings, board class, level) and the surfer page (stat tokens).
import SpriteKit
import SurfMeta

final class MenuScreens: SKNode {
    private let shade = SKShapeNode()
    private let heading = SKLabelNode(fontNamed: "Courier-Bold")
    private let sub = SKLabelNode(fontNamed: "Courier-Bold")
    private let big = SKLabelNode(fontNamed: "Courier-Bold")
    private let detail = SKLabelNode(fontNamed: "Courier-Bold")
    private let reward = SKLabelNode(fontNamed: "Courier-Bold")
    private let prompt = SKLabelNode(fontNamed: "Courier-Bold")
    private let list = SKNode()

    enum Page { case main, surfer, quiver, packs }
    /// Which title page is up. The scene switches it through the buttons.
    var page = Page.main

    /// Title-screen buttons. A tap on one acts on it; on the main page a tap anywhere else starts the ride.
    enum Button: Hashable {
        case stance, wave, practice, spot, quiver, surfer, packs, stat(Int), reset, back
        case nextClass, design(Int), more, buy(Int), odds, turn
    }
    /// Quiver page: the first design row shown, and whether the packs page lists the odds.
    var quiverOffset = 0
    var showOdds = false
    private static let designRows = 4
    private var labels: [Button: SKLabelNode] = [:]
    private var shown: [Button] = []
    private let buttonBack = SKShapeNode()
    private var listed: [String] = []
    private var listedHigh = false
    private var size = CGSize.zero
    private static let rows = 8, columns = 2
    /// Enough stat rows for the five stats approved in principle.
    private static let maxStats = 5

    override init() {
        super.init()
        zPosition = 15
        shade.fillColor = SKColor(white: 0, alpha: 0.45)
        shade.strokeColor = .clear
        addChild(shade)
        for (label, size) in [(heading, 44.0), (sub, 17), (big, 72), (detail, 17), (reward, 17), (prompt, 20)] {
            label.fontSize = size
            label.fontColor = .white
            addChild(label)
        }
        reward.fontColor = SKColor(red: 1, green: 0.85, blue: 0.3, alpha: 1)
        addChild(list)
        buttonBack.fillColor = SKColor(white: 0, alpha: 0.35)
        buttonBack.strokeColor = SKColor(white: 1, alpha: 0.6)
        buttonBack.lineWidth = 1
        addChild(buttonBack)
        let all: [Button] = [.stance, .wave, .practice, .spot, .quiver, .surfer, .packs, .reset, .back, .nextClass, .more, .odds, .turn]
            + (0..<Self.maxStats).map { Button.stat($0) } + (0..<Self.designRows).map { Button.design($0) } + (0..<2).map { Button.buy($0) }
        for b in all {
            let l = SKLabelNode(fontNamed: "Courier-Bold")
            l.fontSize = 15
            l.fontColor = .white
            l.verticalAlignmentMode = .center
            l.isHidden = true
            labels[b] = l
            addChild(l)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Rows start below the middle of the screen, clear of the tap the UI tests use to start a ride, and above the prompt.
    private var rowStep: CGFloat { min(46, size.height * 0.29 / 7) }

    private func buttonRect(row i: Int) -> CGRect {
        let step = rowStep, h = step - 8
        return CGRect(x: size.width / 2 - 140, y: size.height * 0.44 - CGFloat(i) * step - h / 2, width: 280, height: h)
    }

    /// The title-screen button under `p` (scene points, y up), if any.
    func hit(_ p: CGPoint) -> Button? {
        guard !isHidden else { return nil }
        for (i, b) in shown.enumerated() where buttonRect(row: i).insetBy(dx: -6, dy: -3).contains(p) { return b }
        return nil
    }

    func layout(size: CGSize) {
        self.size = size
        listed = []
        shown = []
        shade.path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        let x = size.width / 2
        // Kept above the surfer, who sits a little below the middle of the screen.
        heading.position = CGPoint(x: x, y: size.height * 0.74)
        sub.position = CGPoint(x: x, y: size.height * 0.69)
        big.position = CGPoint(x: x, y: size.height * 0.59)
        detail.position = CGPoint(x: x, y: size.height * 0.54)
        reward.position = CGPoint(x: x, y: size.height * 0.50)
        prompt.position = CGPoint(x: x, y: size.height * 0.1)
    }

    /// The tricks from the ride, below the surfer: one column, or two when they do not fit.
    /// With `high`, a short single column above the buttons instead (the packs page).
    private func fill(_ lines: [String], high: Bool = false) {
        guard lines != listed || high != listedHigh else { return }
        listed = lines
        listedHigh = high
        list.removeAllChildren()
        let two = !high && lines.count > Self.rows
        for (i, text) in lines.enumerated() {
            let label = SKLabelNode(fontNamed: "Courier-Bold")
            label.text = text
            label.fontSize = high ? 13 : (two ? 13 : 16)
            label.fontColor = .white
            let x = two ? size.width * (i < Self.rows ? 0.27 : 0.73) : size.width / 2
            label.position = high ? CGPoint(x: x, y: size.height * 0.60 - CGFloat(i) * 18)
                                  : CGPoint(x: x, y: size.height * 0.31 - CGFloat(i % Self.rows) * 22)
            list.addChild(label)
        }
    }

    /// Shows `buttons` as the rows, in order, with their texts.
    private func setButtons(_ rows: [(Button, String)]) {
        let next = rows.map(\.0)
        for (b, l) in labels { l.isHidden = !next.contains(b) }
        let path = CGMutablePath()
        for (i, (b, text)) in rows.enumerated() {
            let r = buttonRect(row: i)
            labels[b]?.text = text
            labels[b]?.position = CGPoint(x: r.midX, y: r.midY)
            path.addRect(r)
        }
        shown = next
        buttonBack.path = path
        buttonBack.isHidden = rows.isEmpty
    }

    func show(_ screen: GameFlow.Screen, breakName: String, settings: Settings = Settings(), progress: PlayerProgress? = nil) {
        isHidden = screen == .riding || screen == .lineup
        reward.text = ""
        switch screen {
        case .title where page == .surfer && progress != nil:
            let p = progress!
            heading.fontSize = 36
            heading.text = "SURFER"
            sub.text = p.levelLine
            big.text = ""
            detail.text = p.profile.unspentTokens == 1 ? "1 TOKEN TO SPEND" : "\(p.profile.unspentTokens) TOKENS TO SPEND"
            fill([])
            var rows: [(Button, String)] = p.rules.stats.prefix(Self.maxStats).enumerated().map { (Button.stat($0.offset), p.statLine($0.element)) }
            if p.canPickTurn { rows.append((.turn, p.turnLine)) }
            rows.append((.reset, p.resetLine))
            rows.append((.back, "BACK"))
            setButtons(rows)
            prompt.text = "LEVEL UP TO EARN TOKENS"
        case .title where page == .quiver && progress != nil:
            let p = progress!
            heading.fontSize = 36
            heading.text = "QUIVER"
            sub.text = p.levelLine
            big.text = ""
            detail.text = "RIDING  " + p.profile.rideClass.uppercased()
            fill([])
            let boards = p.quiverBoards
            if quiverOffset >= boards.count { quiverOffset = 0 }
            let shownBoards = boards.dropFirst(quiverOffset).prefix(Self.designRows)
            var rows: [(Button, String)] = [(.nextClass, "NEXT CLASS")]
            rows += shownBoards.enumerated().map { (Button.design($0.offset), p.quiverLine($0.element)) }
            if boards.count > Self.designRows { rows.append((.more, "MORE  \(quiverOffset / Self.designRows + 1)/\((boards.count + Self.designRows - 1) / Self.designRows)")) }
            rows.append((.back, "BACK"))
            setButtons(rows)
            prompt.text = "TAP A BOARD TO EQUIP IT"
        case .title where page == .packs && progress?.packRules != nil:
            let p = progress!, rules = p.packRules!
            heading.fontSize = 36
            heading.text = "PACKS"
            sub.text = p.levelLine
            big.text = ""
            detail.text = ""
            fill(showOdds ? rules.oddsLines("standard") : p.lastPack, high: true)
            var rows: [(Button, String)] = rules.packs.prefix(2).enumerated().map { (Button.buy($0.offset), "\($0.element.label)  \($0.element.priceCoins)") }
            rows.append((.odds, showOdds ? "HIDE ODDS" : "SHOW ODDS"))
            rows.append((.back, "BACK"))
            setButtons(rows)
            prompt.text = "COINS ARE EARNED BY RIDING"
        case .title:
            heading.fontSize = 44
            heading.text = "SURF.EXE"
            sub.text = breakName
            big.text = ""
            detail.text = progress?.levelLine ?? ""
            big.fontSize = 13
            big.text = progress?.campaignLine ?? ""
            fill([])
            var rows: [(Button, String)] = [
                (.stance, "STANCE  " + settings.stance.rawValue.uppercased()),
                (.wave, "WAVE  " + (settings.wave == .left ? "LEFT" : "RIGHT")),
                (.practice, settings.practice ? "PRACTICE  ON" : "PRACTICE  OFF"),
            ]
            // The spot is for practice only: the lineup brings its own waves.
            if settings.practice { rows.append((.spot, "SPOT  " + settings.spot.label)) }
            if let p = progress {
                rows.append((.quiver, "QUIVER  " + p.profile.rideClass.uppercased()))
                let tokens = p.profile.unspentTokens
                rows.append((.surfer, tokens > 0 ? "SURFER  \(tokens) TOKEN\(tokens == 1 ? "" : "S")" : "SURFER"))
                if p.packRules != nil { rows.append((.packs, "PACKS")) }
            }
            setButtons(rows)
            prompt.text = settings.practice ? "TAP TO SURF" : "TAP TO PADDLE OUT"
        case .results(let r):
            heading.fontSize = 30
            switch r.outcome {
            case "completed", "closeout": heading.text = "RIDE COMPLETE"
            case "foam": heading.text = "CAUGHT INSIDE"
            case "fall_lip": heading.text = "OVER THE TOP"
            default: heading.text = "WIPEOUT"
            }
            sub.text = "SCORE"
            big.fontSize = 72
            big.text = String(format: "%.1f", Double(r.judgedMilli ?? r.scoreMilli) / 1000)
            detail.text = "\(r.tricks.count) TRICK\(r.tricks.count == 1 ? "" : "S")  \(r.ticks / 60) S"
            if let p = progress, let a = p.lastAward { reward.text = p.awardLine(a) }
            fill(TrickList.lines(r.tricks, limit: Self.rows * Self.columns))
            setButtons([])
            prompt.text = "TAP TO CONTINUE"
        case .riding, .lineup:
            setButtons([])
        }
    }
}
