// Debug builds only: what the rules and the input are seeing, plus a per-tick trace written to the app's
// Documents folder while the overlay is on.
#if DEBUG
import SpriteKit
import SurfCore

final class DebugOverlay: SKNode {
    private let text = (0..<13).map { _ in SKLabelNode(fontNamed: "Menlo-Bold") }
    private let box = SKShapeNode(), zero = SKShapeNode(), trace = SKShapeNode()
    private var headings: [Int] = []
    private var flicks: [String] = []
    private var notes: [String] = []
    private var lastGain = 0, lastSwing = 0, links = 0
    private var size = CGSize.zero, top: CGFloat = 0
    /// The white-water switch (sprint B): the owner compares the variants on the phone.
    private let whiteWater = WhiteWaterSwitch()

    private var file: FileHandle?
    var rulesVersion = ""
    private var pending = ""

    override init() {
        super.init()
        zPosition = 20
        box.fillColor = SKColor(white: 0, alpha: 0.55); box.strokeColor = .clear
        zero.strokeColor = SKColor(white: 1, alpha: 0.35)
        trace.strokeColor = .yellow; trace.lineWidth = 1.5
        for n in [box, zero, trace] { addChild(n) }
        addChild(whiteWater)
        for label in text {
            label.fontSize = 11; label.horizontalAlignmentMode = .left; label.fontColor = .white
            addChild(label)
        }
        isHidden = true
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func layout(size: CGSize, safeTop: CGFloat) {
        self.size = size; top = size.height - safeTop - 62
        whiteWater.position = CGPoint(x: size.width - 78, y: size.height - safeTop - 46)   // beside DBG, above the text
    }

    func toggle() {
        isHidden.toggle()
        if isHidden { stopRecording() } else { startRecording() }
    }

    /// Once per simulation tick, after the step.
    func record(_ input: FreeInput, _ thumb: ThumbInput, _ sim: FreeSim, _ events: [FreeEvent]) {
        let st = sim.st, heading = normAng(st.ang)
        headings.append(heading)
        if headings.count > 180 { headings.removeFirst() }
        if input.swipe != 0 {
            let name = [1: "UP", 2: "RIGHT", 4: "LEFT"][input.swipe] ?? "?"
            flicks.append(String(format: "%@ %.0f,%.0f t%d", name, thumb.flickTravel.dx, thumb.flickTravel.dy, st.tick))
            if flicks.count > 3 { flicks.removeFirst() }
        }
        for e in events {
            if e.type == "flow" { lastSwing = e.values["swing"] ?? 0; lastGain = e.values["gainMmps"] ?? 0; links = e.values["links"] ?? 0 }
            if e.type == "pump_stroke" { lastSwing = e.values["rail"] ?? 0; lastGain = e.values["gainMmps"] ?? 0; links = e.values["links"] ?? 0 }
            if ["swipe_missed", "air_queued", "trick_buffered", "trick_started", "trick_extended", "air_started"].contains(e.type) {
                let smooth = e.values["smooth"] == 1 ? " (smooth)" : ""
                notes.append("\(e.type) \(e.name)\(smooth) t\(e.tick)")
                if notes.count > 3 { notes.removeFirst() }
            }
        }
        if st.flowN == 0 && st.pCount == 0 { links = 0 }
        guard file != nil else { return }
        let p = thumb.thumbPosition
        let names = events.map { $0.type }.joined(separator: " ")
        pending += "\(st.tick),\(input.thumb),\(p.map { String(Int($0.x)) } ?? ""),\(p.map { String(Int($0.y)) } ?? ""),\(input.steer ?? 0),\(input.swipe),"
        let l = thumb.lifted
        pending += "\(heading),\(st.h),\(st.v),\(st.carry),\(st.mode.rawValue),\(st.nPumps),\(st.flowN),\(names),"
        pending += "\(l.map { String(Int($0.x)) } ?? ""),\(l.map { String(Int($0.y)) } ?? "")\n"
        if pending.count > 4000 { flush() }
    }

    /// The rider drawing on screen: move, frame number in the move, column, and whether it is a key.
    var riderLine = ""

    /// The last 120 frames: time between frames, and time spent in the scene's update (rules, animator, drawing).
    private var frames: [(interval: Double, work: Double)] = []
    func frameTime(interval: Double, work: Double) {
        frames.append((interval, work))
        if frames.count > 120 { frames.removeFirst() }
    }
    var frameLine: String {
        guard !frames.isEmpty else { return "" }
        let n = Double(frames.count), i = frames.map(\.interval), w = frames.map(\.work)
        return String(format: "frame avg %.1f worst %.1f ms  work %.1f / %.1f (120)", i.reduce(0, +) / n * 1000, (i.max() ?? 0) * 1000,
                      w.reduce(0, +) / n * 1000, (w.max() ?? 0) * 1000)
    }

    func refresh(_ input: FreeInput, _ thumb: ThumbInput, _ sim: FreeSim) {
        guard !isHidden else { return }
        let st = sim.st, heading = normAng(st.ang)
        var lines = [
            String(format: "heading %4d (%4.0f deg)  steer %4d", heading, Double(heading) * 360 / 1024, input.steer ?? 0),
            String(format: "speed %5.1f m/s  carry %5.1f  tier %d", Double(st.v) / 1000, Double(st.carry) / 1000, sim.tier),
            "height \(st.h)/1024  mode \(st.mode)  hold \(st.relT)",
            "pump \(st.nPumps)  chain \(links)  last +\(lastGain) swing \(lastSwing)" + (sim.rhythmOn ? String(format: "  %@ %d t  mom %.0f%%", st.pOn != 0 ? "ON" : "--", st.pHalfQ4 >> 4, Double(st.mom) / 655.36) : ""),
            String(format: "thumb travel %4.0f,%4.0f  (flick %d)", thumb.travel.dx, thumb.travel.dy, thumb.tuning.flickPt),
            "flicks: " + (flicks.last ?? "none"),
            riderLine,
            frameLine,
        ]
        lines += flicks.dropLast().reversed().map { "        " + $0 }
        lines += notes.reversed()
        for (i, label) in text.enumerated() {
            label.text = i < lines.count ? lines[i] : ""
            label.position = CGPoint(x: 14, y: top - CGFloat(i) * 14)
        }
        let textBottom = top - CGFloat(text.count) * 14
        let graph = CGRect(x: 14, y: textBottom - 66, width: size.width - 28, height: 66)
        box.path = CGPath(rect: CGRect(x: 8, y: graph.minY - 6, width: size.width - 16, height: top + 16 - graph.minY + 6), transform: nil)
        let mid = CGMutablePath()
        mid.addLines(between: [CGPoint(x: graph.minX, y: graph.midY), CGPoint(x: graph.maxX, y: graph.midY)])
        zero.path = mid
        // Last three seconds of heading; up on the graph = nose up the face. Full height is +-64 units.
        let path = CGMutablePath()
        for (i, h) in headings.enumerated() {
            let p = CGPoint(x: graph.minX + graph.width * CGFloat(i) / 179,
                            y: graph.midY + graph.height / 2 * max(-1, min(1, CGFloat(h) / 64)))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        trace.path = path
    }

    private func startRecording() {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = dir.appendingPathComponent("trace-\(Int(Date().timeIntervalSince1970)).csv")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        file = try? FileHandle(forWritingTo: url)
        pending = "# rules \(rulesVersion)\ntick,thumb,x,y,steer,swipe,heading,height,speed,carry,mode,strokes,chain,events,lx,ly\n"
    }

    func flush() {
        if let data = pending.data(using: .utf8), !data.isEmpty { try? file?.write(contentsOf: data) }
        pending = ""
    }

    private func stopRecording() {
        flush()
        try? file?.close()
        file = nil
    }
}
/// Tap to switch the riding view's white water to the next variant (`waveArt.whiteWater.variants`). It takes its own
/// touches, so the ride does not see them; it shows only while the overlay is open.
private final class WhiteWaterSwitch: SKLabelNode {
    override init() {
        super.init()
        fontName = "Menlo-Bold"; fontSize = 13; fontColor = .yellow
        horizontalAlignmentMode = .right
        isUserInteractionEnabled = true
        refresh()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    private func refresh() { text = "WW: \(WhiteWaterStyles.selected)" }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let all = WaveArt.bundled.whiteWater.variants
        let i = all.firstIndex(of: WhiteWaterStyles.selected) ?? -1
        WhiteWaterStyles.selected = all[(i + 1) % all.count]
        refresh()
    }
}
#endif
