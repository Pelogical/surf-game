// The front end's scene, in its own transparent SKView over the game: the backdrop, the current page, sheets, the
// in-water HUD (pause button, score card, toasts) and coach marks. It routes touches to whatever `Touchable` is
// frontmost, and lets touches fall through to the game while surfing.
import SpriteKit
import SurfFrontEnd

/// A screen of the front end. Pages rebuild from the model whenever it changes.
class Page: SKNode {
    unowned let fe: FrontEnd
    var size = CGSize.zero
    var safe = UIEdgeInsets.zero
    /// Show the living ocean behind this page, and how dark to shade it (0 = not at all).
    var backdropShade: CGFloat { 0.35 }
    var showsBackdrop: Bool { true }
    /// The scroller a drag should move, if any.
    var scroller: Scroller? { nil }
    /// A tap on empty page space. The title page uses this for "tap anywhere".
    var backgroundTap: Touchable? { nil }

    init(_ fe: FrontEnd) {
        self.fe = fe
        super.init()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Removes everything and builds the page again.
    func rebuild() {
        let keep = scroller?.offset ?? 0
        removeAllChildren()
        build()
        scroller?.scroll(toTop: keep)
    }

    func build() {}
    func tick(_ dt: Double) { scroller?.step(dt) }

    // Layout helpers, in scene points (origin bottom left).
    var top: CGFloat { size.height - safe.top }
    var bottom: CGFloat { safe.bottom }
    var midX: CGFloat { size.width / 2 }

    /// The page header: a back button, a title, and the SURF button that goes straight back into the water.
    func header(_ title: String, surf: Bool = true) {
        let fe = self.fe
        let y = top - 30
        let back = PixelButton("◀", size: CGSize(width: 48, height: 40), style: .dark) { fe.back() }
        back.position = CGPoint(x: 34, y: y)
        back.name = "back"
        addChild(back)
        let t = PixelLabel(title, scale: 3, shadow: UI.ink)
        t.position = CGPoint(x: midX, y: y)
        addChild(t)
        if surf {
            let s = PixelButton("SURF ▶", size: CGSize(width: 92, height: 40), style: .primary) { fe.returnToWater() }
            s.position = CGPoint(x: size.width - 56, y: y)
            s.name = "surf"
            addChild(s)
        }
    }

    /// Coins and level, small and quiet.
    func wallet(y: CGFloat) {
        guard fe.scope.systems.currency else { return }     // coins paused (product scope 2026-12-11)
        let p = fe.port.player
        let coins = PixelLabel("© " + Format.grouped(p.coins), scale: 2, color: UI.gold, align: .right, shadow: UI.ink)
        coins.position = CGPoint(x: size.width - 16, y: y)
        addChild(coins)
    }
}

final class FrontEndScene: SKScene {
    let fe: FrontEnd
    var safe = UIEdgeInsets.zero { didSet { layoutAll() } }

    private let ocean = OceanArt()
    private let shade = SKSpriteNode(color: .black, size: .zero)
    private let pageLayer = SKNode(), sheetLayer = SKNode(), hudLayer = SKNode(), toastLayer = SKNode(), coachLayer = SKNode()
    private(set) var page: Page?
    private var pageScreen: Screen?
    private var sheetNode: SheetNode?
    private let hud: WaterHUD
    private var lastTime: TimeInterval?
    /// Every frame, after the front end ticks (DEBUG persona driver).
    var onFrame: ((Double) -> Void)?
    private var haptics: UISelectionFeedbackGenerator?

    init(fe: FrontEnd, size: CGSize) {
        self.fe = fe
        hud = WaterHUD(fe)
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .clear
        anchorPoint = .zero
        ocean.node.zPosition = 0
        shade.anchorPoint = .zero
        shade.zPosition = 1
        pageLayer.zPosition = 10
        hudLayer.zPosition = 20
        sheetLayer.zPosition = 30
        toastLayer.zPosition = 40
        coachLayer.zPosition = 50
        for n in [ocean.node, shade, pageLayer, hudLayer, sheetLayer, toastLayer, coachLayer] { addChild(n) }
        hudLayer.addChild(hud)
        fe.onChange = { [weak self] in self?.refresh() }
        fe.onWave = { [weak self] report, summary in self?.hud.showScoreCard(report, summary) }
        fe.onCoach = { [weak self] text in self?.coach(text) }
        fe.onArcadeGap = { [weak self] report in self?.hud.showArcadeGap(report) }
        fe.onArcadeResult = { [weak self] result in self?.hud.showArcadeResult(result) }
        PixelButton.onPress = { MenuAudio.shared.play(.tap) }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        haptics = UISelectionFeedbackGenerator()
        view.isAccessibilityElement = false
        refresh()
    }

    override func didChangeSize(_ oldSize: CGSize) { layoutAll() }

    private func layoutAll() {
        guard size.width > 0 else { return }
        ocean.resize(size)
        shade.size = size
        hud.layout(size: size, safe: safe)
        page.map { $0.size = size; $0.safe = safe; $0.rebuild() }
        sheetNode.map { $0.size = size; $0.safe = safe; $0.rebuild() }
    }

    // MARK: building pages

    private func makePage(_ s: Screen) -> Page? {
        switch s {
        case .title: return TitlePage(fe)
        case .menu: return MenuPage(fe)
        case .mySurfer(let tab): return SurferPage(fe, tab: tab)
        case .shop(let sec): return StorePage(fe, section: sec)
        case .career: return CareerPage(fe)
        case .profile: return ProfilePage(fe)
        case .settings: return SettingsPage(fe)
        case .sessionEnd: return SessionEndPage(fe)
        case .surfing: return nil
        }
    }

    /// Same page family: a tab or chip change rebuilds in place instead of transitioning.
    private func samePage(_ a: Screen?, _ b: Screen) -> Bool {
        switch (a, b) {
        case (.mySurfer?, .mySurfer), (.shop?, .shop): return true
        default: return a == b
        }
    }

    func refresh() {
        let screen = fe.nav.screen
        if samePage(pageScreen, screen), let p = page {
            if case .mySurfer(let t) = screen, let sp = p as? SurferPage { sp.tab = t }
            if case .shop(let s) = screen, let sp = p as? StorePage { sp.section = s }
            p.rebuild()
        } else {
            let old = page
            page = makePage(screen)
            pageScreen = screen
            if let p = page {
                p.size = size
                p.safe = safe
                pageLayer.addChild(p)
                p.build()
                if old != nil && !fe.prefs.reduceMotion {
                    p.alpha = 0
                    p.position = CGPoint(x: 0, y: -12)
                    p.run(.group([.fadeIn(withDuration: 0.18), .move(to: .zero, duration: 0.18)]))
                }
            }
            if let o = old {
                if fe.prefs.reduceMotion { o.removeFromParent() } else { o.run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()])) }
            }
        }
        view?.accessibilityValue = GameViewController.testState(fe.stateString + hitList())
        // Settings and the music for where the player is.
        MenuAudio.shared.apply(sounds: fe.prefs.sounds, music: fe.prefs.music, haptics: fe.prefs.haptics)
        let track: MenuAudio.Track
        switch screen {
        case .title: track = .title
        case .surfing: track = fe.port.heat != nil ? .contest : .session
        default: track = .menu
        }
        MenuAudio.shared.playMusic(track)
        // The ocean under every menu; the ride has its own sound.
        // In the water the ride drives the beds (GameScene.cueSink -> MenuAudio.setLoops); on land, the menu's ocean.
        if !screen.inWater { MenuAudio.shared.stopRideLoops(); MenuAudio.shared.startLoop("ocean_ambience_loop", gain: 0.6) }
        // Backdrop: the ocean behind every menu, hidden in the water (the game shows there).
        let water = screen.inWater
        ocean.node.isHidden = water || !(page?.showsBackdrop ?? true)
        shade.isHidden = water
        shade.alpha = page?.backdropShade ?? 0
        hud.isHidden = !water
        hud.refresh()
        // Sheets.
        if fe.nav.sheet != sheetNode?.sheet {
            sheetNode?.run(.sequence([.fadeOut(withDuration: 0.1), .removeFromParent()]))
            sheetNode = nil
            if let s = fe.nav.sheet {
                let n = SheetNode(fe, sheet: s)
                n.size = size
                n.safe = safe
                sheetLayer.addChild(n)
                n.build()
                n.alpha = 0
                n.run(.fadeIn(withDuration: 0.12))
                sheetNode = n
            }
        } else {
            sheetNode?.rebuild()
        }
    }

    /// A short message under the top edge (Tier 1 toast, hints, "not enough coins").
    func toast(_ title: String, detail: String = "", color: SKColor = UI.gold) {
        toastLayer.removeAllChildren()
        let w = min(size.width - 32, 340)
        let n = SKNode()
        let back = UI.panelNode(CGSize(width: w, height: detail.isEmpty ? 40 : 58), fill: UI.night, border: UI.ink, highlight: SKColor(hex: 0x2E3B6B))
        n.addChild(back)
        let t = PixelLabel(title, scale: 2, color: color)
        t.maxWidth = w - 20
        t.position = CGPoint(x: 0, y: detail.isEmpty ? 0 : 9)
        n.addChild(t)
        if !detail.isEmpty {
            let d = PixelLabel(detail, scale: 1.5)
            d.maxWidth = w - 20
            d.position = CGPoint(x: 0, y: -10)
            n.addChild(d)
        }
        let y = size.height - safe.top - 84
        n.position = CGPoint(x: size.width / 2, y: y + 30)
        n.alpha = 0
        toastLayer.addChild(n)
        n.run(.sequence([.group([.fadeIn(withDuration: 0.15), .moveTo(y: y, duration: 0.15)]), .wait(forDuration: 2.0),
                         .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    /// A one-time coach mark near the bottom; tap anywhere to dismiss, or it fades.
    func coach(_ text: String) {
        coachLayer.removeAllChildren()
        let w = min(size.width - 40, 320)
        let n = SKNode()
        let back = UI.panelNode(CGSize(width: w, height: 64), fill: UI.gold, border: UI.ink, highlight: SKColor(hex: 0xFFE59A))
        n.addChild(back)
        let t = PixelLabel(text, scale: 1.5, color: UI.ink)
        t.maxWidth = w - 24
        n.addChild(t)
        t.position = CGPoint(x: 0, y: t.size.height / 2 - 6)
        // In the water it sits low; on land the bottom is the menu's buttons (QA: it covered CONTINUE CAREER), so
        // it goes under the top bar, over the sky.
        // The landscape ride (look pass 2026-12-21): 150 points up is the middle of a 390-point screen, where the rider
        // is, so there it sits at the bottom edge, over the flats.
        let low = size.width > size.height ? safe.bottom + 44 : safe.bottom + 150
        n.position = CGPoint(x: size.width / 2, y: fe.nav.screen.inWater ? low : size.height - safe.top - 130)
        n.name = "coach"
        coachLayer.addChild(n)
        n.run(.sequence([.wait(forDuration: 4.5), .fadeOut(withDuration: 0.3), .removeFromParent()]))
    }

    /// Takes a coach card down early (the next wave's takeoff is starting under it).
    func dismissCoach() {
        for n in coachLayer.children { n.removeAllActions(); n.run(.sequence([.fadeOut(withDuration: 0.15), .removeFromParent()])) }
    }

    // MARK: frame

    private var heatRefresh = 0.0

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime.map { min(0.1, currentTime - $0) } ?? 0
        lastTime = currentTime
        if !ocean.node.isHidden { ocean.advance(dt) }
        fe.tick(dt)
        onFrame?(dt)
        // The first five minutes: praise lands over the wave at once; a newly opened system waits for the gap
        // between waves like any other card.
        for n in fe.takeOnboardingNotes() {
            switch n.kind {
            case .success: if fe.nav.screen.inWater { hud.praise(n.title) } else { toast(n.title, color: UI.mint) }
            case .reveal: fe.feed.post(.card, n.title, detail: n.detail)
            }
        }
        page?.tick(dt)
        sheetNode?.tick(dt)
        if !hud.isHidden { hud.tick(dt) }
        fe.tickHeat(dt, cardShowing: hud.cardShowing)
        heatRefresh += dt
        if heatRefresh > 0.5, !hud.isHidden { heatRefresh = 0; hud.refresh() }
        // Rewards: toasts any time; cards and celebrations only away from the wave.
        let phase: PlayPhase = fe.nav.screen.inWater ? (hud.cardShowing ? .betweenWaves : .riding) : .menu
        if toastLayer.children.isEmpty, let r = fe.feed.take(.toast, phase: phase) {
            if r.title.hasPrefix("LEVEL") { MenuAudio.shared.play(.levelUp) }
            toast(r.title, detail: r.detail)
        }
        if toastLayer.children.isEmpty, let r = fe.feed.take(.card, phase: phase) {
            MenuAudio.shared.play(.medal)
            toast(r.title, detail: r.detail, color: UI.rarity(r.rarity))
        }
        if toastLayer.children.isEmpty, let r = fe.feed.take(.celebration, phase: phase) {
            MenuAudio.shared.play(.unlock)
            toast("★ " + r.title + " ★", detail: r.detail, color: UI.gold)
        }
        // Keep the state (and the DEBUG hit list) current between page changes: waves, coins and fading-in controls.
        stateRefresh += dt
        if stateRefresh > 0.25 {
            stateRefresh = 0
            let v = GameViewController.testState(fe.stateString + hitList())
            if view?.accessibilityValue != v { view?.accessibilityValue = v }
        }
    }
    private var stateRefresh: Double = 0

    // MARK: touches

    /// DEBUG, for UI tests: `;hits=name@x,y|...` for every named, visible control on the current page, sheet and HUD,
    /// in view points (origin top-left), so tests tap controls by name rather than by coordinates.
    private func hitList() -> String {
        #if DEBUG
        var out: [String] = []
        func visit(_ n: SKNode) {
            guard !n.isHidden, n.alpha > 0.05 else { return }
            if n is Touchable, let name = n.name, !name.isEmpty, let parent = n.parent {
                let c = parent.convert(n.position, to: self)
                out.append("\(name)@\(Int(c.x)),\(Int(size.height - c.y))")
            }
            n.children.forEach(visit)
        }
        for layer in [sheetLayer, hudLayer, pageLayer] where !layer.isHidden { visit(layer) }
        // The screen's size too (the side-on ride turns it to landscape; the menus are portrait).
        return ";size=\(Int(size.width))x\(Int(size.height));hits=" + out.joined(separator: "|")
        #else
        return ""
        #endif
    }

    /// Whether the front end takes a touch at this view point; otherwise it falls through to the game.
    func wantsTouch(atView p: CGPoint) -> Bool {
        guard fe.nav.screen.inWater else { return true }
        // In the water a coach line never takes the thumb off the wave; only sheets and the pause button do.
        if fe.nav.sheet != nil { return true }
        return hud.takesTouch(at: CGPoint(x: p.x, y: size.height - p.y))
    }

    private var active: [UITouch: (node: Touchable?, scroller: Scroller?)] = [:]

    private func frontmost(_ p: CGPoint) -> (Touchable?, Scroller?) {
        for layer in [coachLayer, sheetLayer, hudLayer, pageLayer] where !layer.isHidden {
            if layer === coachLayer {
                // A coach line fades on any touch, and the touch still reaches what is under it: a hint must
                // never cost the player a tap.
                for c in layer.children where c.action(forKey: "dismiss") == nil {
                    c.removeAllActions()
                    c.run(.sequence([.fadeOut(withDuration: 0.15), .removeFromParent()]), withKey: "dismiss")
                }
                continue
            }
            if layer === sheetLayer, let s = sheetNode {
                let hit = find(in: s, p)
                return (hit.0 ?? s.backdropTap, hit.1)       // a sheet swallows every touch
            }
            if layer === pageLayer, let pg = page {
                let hit = find(in: pg, p)
                if hit.0 != nil || hit.1 != nil { return hit }
                return (pg.backgroundTap, nil)
            }
            let hit = find(in: layer, p)
            if hit.0 != nil || hit.1 != nil { return hit }
        }
        return (nil, nil)
    }

    /// The frontmost visible Touchable under `p` (scene coordinates) inside `root`, and the scroller it sits in.
    private func find(in root: SKNode, _ p: CGPoint, scroller: Scroller? = nil) -> (Touchable?, Scroller?) {
        for child in root.children.reversed() where !child.isHidden && child.alpha > 0.05 {
            if let s = child as? Scroller {
                let local = convert(p, to: s)
                guard s.contains(local: local) else { continue }
                let inner = find(in: s.content, p, scroller: s)
                return (inner.0, s)
            }
            let inner = find(in: child, p, scroller: scroller)
            if inner.0 != nil { return inner }
            if let t = child as? Touchable, t.hitTest(convert(p, to: child)) { return (t, scroller) }
        }
        return (nil, scroller)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            let (node, scroller) = frontmost(p)
            node?.touchBegan()
            scroller?.begin(p.y)
            active[t] = (node, scroller)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let a = active[t] else { continue }
            let p = t.location(in: self)
            if let s = a.scroller {
                s.drag(p.y)
                if s.travelled > 10, let n = a.node { n.touchMoved(inside: false); active[t] = (nil, s) ; continue }
            }
            if let d = a.node as? Draggable {
                let prev = t.previousLocation(in: self)
                d.drag(dx: p.x - prev.x)
            }
            if let n = a.node { n.touchMoved(inside: n.hitTest(convert(p, to: n))) }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let a = active.removeValue(forKey: t) else { continue }
            a.scroller?.end()
            if let n = a.node { n.touchEnded(inside: n.hitTest(convert(t.location(in: self), to: n))) }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let a = active.removeValue(forKey: t) else { continue }
            a.scroller?.end()
            a.node?.touchEnded(inside: false)
        }
    }
}

/// The front end's SKView: transparent, and only takes the touches the front end wants.
final class FrontEndView: SKView {
    weak var frontEnd: FrontEndScene?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let fe = frontEnd else { return false }
        return fe.wantsTouch(atView: point)
    }
}
