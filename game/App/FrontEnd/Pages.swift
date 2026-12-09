// Title, the beach menu with its four doors, the in-water HUD and the session-end summary.
import SpriteKit
import SurfFrontEnd

// MARK: - Title: tap anywhere

final class TitlePage: Page {
    override var backdropShade: CGFloat { 0 }
    private let tap = TapArea(size: .zero)
    private var prompt: PixelLabel?
    private var logo: SKNode?
    private var t = 0.0

    override var backgroundTap: Touchable? { tap }

    override func build() {
        let fe = self.fe
        tap.size = size
        tap.position = CGPoint(x: midX, y: size.height / 2)
        // A brand-new player goes straight into the water: the first wave teaches the controls. The menu comes after.
        tap.action = { if fe.isFirstTime { fe.surf(.freeSurf) } else { fe.go(.menu) } }
        addChild(tap)

        let logo = SKNode()
        let surf = PixelLabel("SURF", scale: min(14, size.width / 30), color: UI.gold, shadow: UI.coralDark)
        let exe = PixelLabel(".EXE", scale: min(8, size.width / 52), color: UI.foam, shadow: UI.ink)
        surf.position = CGPoint(x: 0, y: surf.size.height * 0.35)
        exe.position = CGPoint(x: surf.size.width * 0.18, y: -surf.size.height * 0.55)
        logo.addChild(surf)
        logo.addChild(exe)
        logo.position = CGPoint(x: midX, y: size.height * 0.80)
        addChild(logo)
        self.logo = logo

        let p = PixelLabel("TAP ANYWHERE", scale: 2.5, shadow: UI.ink)
        p.position = CGPoint(x: midX, y: bottom + max(70, size.height * 0.12))
        addChild(p)
        prompt = p

        let studio = PixelLabel("A CREATED GOOD GAME", scale: 1.5, color: UI.ink)
        studio.position = CGPoint(x: midX, y: bottom + 22)
        addChild(studio)
    }

    override func tick(_ dt: Double) {
        t += dt
        prompt?.alpha = 0.55 + 0.45 * CGFloat(abs(sin(t * 2.2)))
        logo?.position.y = (size.height * 0.80 + CGFloat(sin(t * 1.4)) * 3).rounded()
    }
}

// MARK: - The beach: four doors

final class MenuPage: Page {
    override var backdropShade: CGFloat { 0.0 }
    private var avatar: SKSpriteNode?
    private var t = 0.0
    private var blinkAt = 3.0

    override func build() {
        let fe = self.fe
        let m = MainMenuModel(port: fe.port, prefs: fe.prefs, now: fe.now())
        let w = size.width - 32

        // Top edge: level badge (opens Profile), XP, coins, settings. Small and quiet.
        let barY = top - 28
        let badge = PixelButton("LV " + m.level, size: CGSize(width: 74, height: 40), style: .dark) { fe.go(.profile) }
        badge.position = CGPoint(x: 16 + 37, y: barY)
        badge.name = "level"
        addChild(badge)
        let xp = PixelMeter(size: CGSize(width: 90, height: 9), color: UI.mint)
        xp.value = CGFloat(m.levelProgress)
        xp.position = CGPoint(x: 16 + 74 + 12 + 45, y: barY)
        addChild(xp)
        let gear = PixelButton("⚙", size: CGSize(width: 44, height: 40), style: .dark) { fe.go(.settings) }
        gear.position = CGPoint(x: size.width - 16 - 22, y: barY)
        gear.name = "settings"
        addChild(gear)
        let coins = PixelLabel("© " + m.coins, scale: 2, color: UI.gold, align: .right, shadow: UI.ink)
        coins.position = CGPoint(x: size.width - 16 - 44 - 12, y: barY)
        addChild(coins)

        // The doors, from the thumb up: Free Surf (biggest), Career, then My Surfer and Shop.
        var y = bottom + 16
        let freeH: CGFloat = 92
        let free = PixelButton("FREE SURF", sub: m.freeSurfSubtitle, size: CGSize(width: w, height: freeH), style: .primary, scale: 4) {
            fe.surf(.freeSurf)
        }
        free.position = CGPoint(x: midX, y: y + freeH / 2)
        free.name = "freeSurf"
        addChild(free)
        // The chevron opens the break sheet; anywhere else on the button surfs.
        let chev = PixelButton("▶", size: CGSize(width: 44, height: freeH - 24), style: .dark) { fe.present(.breakPicker) }
        chev.zRotation = 0
        chev.position = CGPoint(x: midX + w / 2 - 30, y: y + freeH / 2)
        chev.name = "breakPicker"
        addChild(chev)
        y += freeH + 12

        let careerH: CGFloat = 70, tourW: CGFloat = 64
        let careerW = w - tourW - 8
        let career = PixelButton(m.careerHeadline, sub: m.careerDetail, size: CGSize(width: careerW, height: careerH), style: .gold, scale: 3) {
            switch fe.port.career.next {
            case .challenge(let b, _, _), .contest(let b, _): fe.surf(.career(breakId: b))
            case .waiting: fe.go(.career)
            }
        }
        career.position = CGPoint(x: 16 + careerW / 2, y: y + careerH / 2)
        career.name = "career"
        addChild(career)
        let tour = PixelButton("TOUR", size: CGSize(width: tourW, height: careerH), style: .dark) { fe.go(.career) }
        tour.position = CGPoint(x: size.width - 16 - tourW / 2, y: y + careerH / 2)
        tour.name = "tour"
        addChild(tour)
        y += careerH + 12

        let halfW = (w - 12) / 2, rowH: CGFloat = 56
        let surfer = PixelButton("MY SURFER", size: CGSize(width: halfW, height: rowH), style: .secondary, scale: 2.5) { fe.go(.mySurfer(fe.prefs.surferTab)) }
        surfer.position = CGPoint(x: 16 + halfW / 2, y: y + rowH / 2)
        surfer.name = "mySurfer"
        addChild(surfer)
        if m.surferDot {
            let dot = SKSpriteNode(color: UI.coral, size: CGSize(width: 12, height: 12))
            dot.position = CGPoint(x: surfer.position.x + halfW / 2 - 10, y: surfer.position.y + rowH / 2 - 8)
            addChild(dot)
        }
        let shop = PixelButton("SHOP", sub: m.shopNew ? "NEW DROP" : "", size: CGSize(width: halfW, height: rowH), style: .secondary, scale: 2.5) {
            fe.go(.shop(.weekly))
        }
        shop.position = CGPoint(x: size.width - 16 - halfW / 2, y: y + rowH / 2)
        shop.name = "shop"
        addChild(shop)
        y += rowH + 8 + 22      // room for the board class label under the stage

        // The stage: your surfer and the board you ride next, standing on the sand.
        let stageTop = barY - 34, stageBottom = y + 6
        let stageH = max(120, stageTop - stageBottom)
        let scale = max(2, min(5, floor(stageH / CGFloat(HeroAvatar.h + 4))))
        let av = SKSpriteNode(texture: HeroAvatar.texture(outfit: fe.port.outfit, look: fe.prefs.appearance))
        av.size = CGSize(width: CGFloat(HeroAvatar.w) * scale, height: CGFloat(HeroAvatar.h) * scale)
        av.anchorPoint = CGPoint(x: 0.5, y: 0)
        av.position = CGPoint(x: midX - 24, y: stageBottom)
        addChild(av)
        avatar = av
        let avTap = TapArea(size: av.size) { fe.go(.mySurfer(.character)) }
        avTap.position = CGPoint(x: av.position.x, y: av.position.y + av.size.height / 2)
        avTap.pressTarget = av
        avTap.name = "avatar"
        addChild(avTap)

        let cls = fe.port.rideClass
        let board: SKSpriteNode
        if let b = fe.port.boards(ofClass: cls).first(where: { $0.equipped }) { board = BoardArt.node(b, scale: scale * 0.9) }
        else { board = BoardArt.node(cls: cls, scale: scale * 0.9) }
        // Boards taller than the surfer lean back a little.
        board.anchorPoint = CGPoint(x: 0.5, y: 0)
        board.position = CGPoint(x: av.position.x + av.size.width / 2 + board.size.width / 2 + 6, y: stageBottom)
        if board.size.height > av.size.height * 1.1 { board.zRotation = -0.12 }
        addChild(board)
        let bTap = TapArea(size: CGSize(width: board.size.width + 20, height: board.size.height)) { fe.go(.mySurfer(.quiver)) }
        bTap.position = CGPoint(x: board.position.x, y: board.position.y + board.size.height / 2)
        bTap.pressTarget = board
        bTap.name = "board"
        addChild(bTap)
        let clsLabel = PixelLabel(Format.label(cls), scale: 1.5, shadow: UI.ink)
        clsLabel.position = CGPoint(x: board.position.x, y: stageBottom - 12)
        addChild(clsLabel)

        // Packs earned in play wait here until opened.
        if m.packsWaiting > 0, let first = fe.port.packStack.first {
            let pack = PixelButton("PACK x\(m.packsWaiting)", size: CGSize(width: 96, height: 40), style: .gold) {
                fe.present(.packOpening(packId: first, fromStack: true))
            }
            pack.position = CGPoint(x: 16 + 48, y: stageBottom + 30)
            pack.name = "packStack"
            addChild(pack)
            if let h = fe.hint(.packStack) { (scene as? FrontEndScene)?.coach(h) }
        }
        // The first visit after the first session: one line on what the doors are for.
        if fe.port.player.rides > 0, let h = fe.hint(.welcome) { (scene as? FrontEndScene)?.coach(h) }
    }

    override func tick(_ dt: Double) {
        t += dt
        blinkAt -= dt
        guard let av = avatar else { return }
        if blinkAt <= 0 {
            av.texture = HeroAvatar.texture(outfit: fe.port.outfit, look: fe.prefs.appearance, blink: true)
            if blinkAt < -0.12 {
                av.texture = HeroAvatar.texture(outfit: fe.port.outfit, look: fe.prefs.appearance)
                blinkAt = 2.5 + Double((Int(t * 1000) % 7)) * 0.4
            }
        }
    }
}

// MARK: - In the water: pause, score card, session line

final class WaterHUD: SKNode {
    unowned let fe: FrontEnd
    private var size = CGSize.zero, safe = UIEdgeInsets.zero
    private let pauseButton: PixelButton
    private let sessionLine = PixelLabel("", scale: 1.5, align: .right, shadow: UI.ink)
    private let objective = SKNode()
    private let tutorial = ControlsTutorial()
    private var card: SKNode?
    private var cardLeft = 0.0
    private(set) var cardShowing = false

    init(_ fe: FrontEnd) {
        self.fe = fe
        pauseButton = PixelButton("‖", size: CGSize(width: 46, height: 42), style: .ghost) { fe.pause() }
        super.init()
        pauseButton.name = "pause"
        addChild(pauseButton)
        addChild(sessionLine)
        addChild(objective)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    private var pauseX: CGFloat {
        #if DEBUG
        return size.width - 100       // clear of the game's DBG corner
        #else
        return size.width - 36
        #endif
    }

    func layout(size: CGSize, safe: UIEdgeInsets) {
        self.size = size
        self.safe = safe
        pauseButton.position = CGPoint(x: pauseX, y: size.height - safe.top - 40)
        sessionLine.position = CGPoint(x: size.width - 14, y: size.height - safe.top - 78)
    }

    func takesTouch(at p: CGPoint) -> Bool {
        !isHidden && pauseButton.hitTest(convert(p, to: pauseButton))
    }

    func refresh() {
        let l = fe.ledger
        if let h = fe.port.heat {
            // Contest HUD: clock, place, waves left and what one wave needs.
            let clock = String(format: "%d:%02d", h.secondsLeft / 60, h.secondsLeft % 60)
            var line = "\(clock)  \(Format.ordinal(h.place))/\(h.field)  WAVES \(h.wavesLeft)"
            if let n = h.needsMilli, n > 0 { line += "  NEED \(Format.score(n))" }
            if h.hasPriority { line += "  PRIORITY" }
            sessionLine.text = line
        } else {
            // A x1 streak is no streak: say nothing until the first wave raises it.
            let streak = fe.port.streakLabel.flatMap { $0.lowercased() == "x1" ? nil : "  " + $0 } ?? ""
            sessionLine.text = l.count == 0 ? (streak.isEmpty ? "" : "STREAK" + streak)
                : "SESSION \(Format.points(l.sessionScoreMilli))  BEST \(Format.score(l.bestWaveMilli))" + streak
        }
        if !isHidden, l.count == 0, card == nil, fe.prefs.showHints, !fe.prefs.hasSeen(.ride), tutorial.parent == nil {
            // The first ride: an animated thumb shows the three moves while the player surfs (never blocks the wave).
            _ = fe.hint(.ride)
            tutorial.start(width: size.width)
            tutorial.position = CGPoint(x: size.width / 2, y: safe.bottom + 120)
            addChild(tutorial)
        }
        if l.count > 0 || isHidden { tutorial.stop() }
        if !isHidden, case .surfing(.career(let b)) = fe.nav.screen, l.count == 0, objective.children.isEmpty {
            showObjective(b)
        }
        if isHidden { objective.removeAllChildren() }
    }

    /// Career: the objective card floats over the water for 3 s, then fades.
    private func showObjective(_ breakId: String) {
        let text: String
        switch fe.port.career.next {
        case .challenge(_, let i, let s): text = "CHALLENGE \(i + 1)/3: " + s.uppercased()
        case .contest(_, let s): text = "CONTEST: " + s.uppercased()
        case .waiting(let s): text = s.uppercased()
        }
        let name = fe.port.breakInfo(breakId)?.name.uppercased() ?? Format.label(breakId)
        let w = min(size.width - 40, 330)
        let back = UI.panelNode(CGSize(width: w, height: 70), fill: UI.night, border: UI.ink, highlight: SKColor(hex: 0x2E3B6B))
        objective.addChild(back)
        let a = PixelLabel(name, scale: 2.5, color: UI.gold)
        a.position = CGPoint(x: 0, y: 14)
        objective.addChild(a)
        let b = PixelLabel(text, scale: 1.5)
        b.maxWidth = w - 20
        b.position = CGPoint(x: 0, y: -10)
        objective.addChild(b)
        objective.position = CGPoint(x: size.width / 2, y: size.height * 0.62)
        objective.alpha = 1
        objective.run(.sequence([.wait(forDuration: 3), .fadeOut(withDuration: 0.4)]))
    }

    /// The score card: wave score, the trick chain, XP and coins, the streak. No button; the next wave follows.
    private var lastStreak = 1

    func showScoreCard(_ r: WaveReport, _ s: RideSummary) {
        card?.removeFromParent()
        if r.streak > lastStreak { MenuAudio.shared.play(.streakUp) }
        else if r.streak < lastStreak { MenuAudio.shared.play(.streakBreak) }
        else { MenuAudio.shared.play(.scorePop) }
        lastStreak = r.streak
        let n = SKNode()
        let w = min(size.width - 48, 300)
        let back = UI.panelNode(CGSize(width: w, height: 150), fill: SKColor(white: 0, alpha: 0.55), border: SKColor(white: 1, alpha: 0.6), shadow: false)
        n.addChild(back)
        let head: String
        switch r.outcome {
        case .kickedOut: head = s.barrel ? "BARREL!" : "KICK OUT"
        case .closedOut: head = "CLOSED OUT"
        case .wipedOut: head = "WIPEOUT"
        case .caughtInside: head = "CAUGHT INSIDE"
        }
        let h = PixelLabel(head, scale: 2, color: r.outcome.isWipeout ? UI.coral : UI.mint, shadow: UI.ink)
        h.position = CGPoint(x: 0, y: 52)
        n.addChild(h)
        let score = PixelLabel(Format.score(r.scoreMilli), scale: 7, color: .white, shadow: UI.ink)
        score.position = CGPoint(x: 0, y: 14)
        n.addChild(score)
        let chain = r.tricks.isEmpty ? "" : r.tricks.prefix(4).map { Format.label($0) }.joined(separator: " · ") + (r.tricks.count > 4 ? " +\(r.tricks.count - 4)" : "")
        let c = PixelLabel(chain, scale: 1.5)
        c.maxWidth = w - 20
        c.position = CGPoint(x: 0, y: -24)
        n.addChild(c)
        var pay = "+\(r.xp) XP  +\(r.coins) ©"
        if r.multiplierPermille != 1000 || r.streak > 1 { pay += "  STREAK " + Format.multiplier(r.multiplierPermille) }
        let p = PixelLabel(pay, scale: 2, color: UI.gold, shadow: UI.ink)
        p.position = CGPoint(x: 0, y: -50)
        n.addChild(p)
        n.position = CGPoint(x: size.width / 2, y: size.height * 0.60)
        n.setScale(0.9)
        n.alpha = 0
        n.run(.group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.15)]))
        addChild(n)
        card = n
        cardLeft = FrontEnd.scoreCardSeconds
        cardShowing = true
        refresh()
        if let hint = fe.hint(.nextWave) { (scene as? FrontEndScene)?.coach(hint) }
    }

    func tick(_ dt: Double) {
        guard cardShowing else { return }
        // The card waits while paused.
        if fe.nav.sheet != nil { return }
        cardLeft -= dt
        if cardLeft <= 0 {
            cardShowing = false
            card?.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
            card = nil
            fe.nextWave()
        }
    }
}

// MARK: - Session end: the one summary Free Surf has

final class SessionEndPage: Page {
    override var backdropShade: CGFloat { 0.55 }

    override func build() {
        let fe = self.fe
        if let h = fe.lastHeat { return buildHeat(h) }
        let l = fe.ledger
        let t = PixelLabel("SESSION OVER", scale: 3.5, color: UI.gold, shadow: UI.ink)
        t.position = CGPoint(x: midX, y: top - 50)
        addChild(t)
        let big = PixelLabel(Format.points(l.sessionScoreMilli), scale: 9, shadow: UI.ink)
        big.position = CGPoint(x: midX, y: top - 130)
        addChild(big)
        let sub = PixelLabel("SESSION SCORE", scale: 1.5, color: UI.foam)
        sub.position = CGPoint(x: midX, y: top - 172)
        addChild(sub)

        let rows: [(String, String)] = [
            ("WAVES", "\(l.count)"),
            ("BEST WAVE", Format.score(l.bestWaveMilli)),
            ("BEST TWO", Format.score(l.bestTwoMilli)),
            ("LONGEST STREAK", "\(l.longestStreak)"),
            ("XP", "+" + Format.grouped(l.xp)),
            ("COINS", "+" + Format.grouped(l.coins)),
        ] + (l.signatureTrick.map { [("SIGNATURE", Format.label($0))] } ?? []) + (l.levelsGained > 0 ? [("LEVELS", "+\(l.levelsGained)")] : [])
        let panelW = min(size.width - 40, 340), rowH: CGFloat = 30
        let panel = UI.panelNode(CGSize(width: panelW, height: CGFloat(rows.count) * rowH + 24), fill: UI.night, border: UI.ink,
                                 highlight: SKColor(hex: 0x2E3B6B))
        let panelTop = top - 200
        panel.position = CGPoint(x: midX, y: panelTop - panel.size.height / 2 + 6)
        addChild(panel)
        for (i, r) in rows.enumerated() {
            let y = panelTop - 22 - CGFloat(i) * rowH
            let a = PixelLabel(r.0, scale: 2, color: UI.foam, align: .left)
            a.position = CGPoint(x: midX - panelW / 2 + 18, y: y)
            addChild(a)
            let b = PixelLabel(r.1, scale: 2, color: UI.gold, align: .right)
            b.position = CGPoint(x: midX + panelW / 2 - 18, y: y)
            addChild(b)
        }

        let w = size.width - 32
        let again = PixelButton("SURF AGAIN", size: CGSize(width: w, height: 80), style: .primary, scale: 4) { fe.surfAgain() }
        again.position = CGPoint(x: midX, y: bottom + 16 + 40 + 64)
        again.name = "surfAgain"
        addChild(again)
        let menu = PixelButton("MENU", size: CGSize(width: w, height: 52), style: .dark, scale: 2.5) { fe.go(.menu) }
        menu.position = CGPoint(x: midX, y: bottom + 16 + 26)
        menu.name = "menu"
        addChild(menu)
    }

    /// Career contest results: place, the field, what it paid, and what it opened.
    private func buildHeat(_ h: HeatResult) {
        let fe = self.fe
        if h.cleared { MenuAudio.shared.play(.trophy); if h.place == 1 { MenuAudio.shared.stinger() } }
        let headline = h.cleared ? (h.place == 1 ? "YOU WON!" : "STOP CLEARED") : "HEAT OVER"
        let t = PixelLabel(headline, scale: 3.5, color: h.cleared ? UI.gold : UI.coral, shadow: UI.ink)
        t.position = CGPoint(x: midX, y: top - 50)
        addChild(t)
        let big = PixelLabel(Format.ordinal(h.place), scale: 9, shadow: UI.ink)
        big.position = CGPoint(x: midX, y: top - 125)
        addChild(big)
        let sub = PixelLabel(h.breakName.uppercased() + " CONTEST", scale: 1.5, color: UI.foam)
        sub.position = CGPoint(x: midX, y: top - 165)
        addChild(sub)

        var rows: [(String, String, Bool)] = h.rows.map { (Format.ordinal($0.place) + "  " + $0.name, Format.score($0.totalMilli), $0.isPlayer) }
        rows.append(("XP", "+" + Format.grouped(h.xp), false))
        rows.append(("COINS", "+" + Format.grouped(h.coins), false))
        for r in h.rewards.prefix(4) { rows.append((r, "", false)) }
        if !h.cleared { rows.append(("FINISH TOP 2 TO CLEAR THE STOP", "", false)) }
        let panelW = min(size.width - 40, 340), rowH: CGFloat = 28
        let panel = UI.panelNode(CGSize(width: panelW, height: CGFloat(rows.count) * rowH + 24), fill: UI.night, border: UI.ink,
                                 highlight: SKColor(hex: 0x2E3B6B))
        let panelTop = top - 190
        panel.position = CGPoint(x: midX, y: panelTop - panel.size.height / 2 + 6)
        addChild(panel)
        for (i, r) in rows.enumerated() {
            let y = panelTop - 22 - CGFloat(i) * rowH
            let a = PixelLabel(r.0, scale: r.1.isEmpty ? 1.5 : 2, color: r.2 ? UI.mint : UI.foam, align: .left)
            a.maxWidth = panelW - 100
            a.position = CGPoint(x: midX - panelW / 2 + 18, y: y)
            addChild(a)
            if !r.1.isEmpty {
                let b = PixelLabel(r.1, scale: 2, color: UI.gold, align: .right)
                b.position = CGPoint(x: midX + panelW / 2 - 18, y: y)
                addChild(b)
            }
        }

        let w = size.width - 32
        let again = PixelButton(h.cleared ? "CAREER" : "TRY AGAIN", size: CGSize(width: w, height: 80), style: .primary, scale: 4) {
            if h.cleared { fe.go(.career) } else { fe.surfAgain() }
        }
        again.position = CGPoint(x: midX, y: bottom + 16 + 40 + 64)
        again.name = "surfAgain"
        addChild(again)
        let menu = PixelButton("MENU", size: CGSize(width: w, height: 52), style: .dark, scale: 2.5) { fe.go(.menu) }
        menu.position = CGPoint(x: midX, y: bottom + 16 + 26)
        menu.name = "menu"
        addChild(menu)
    }
}


// MARK: - The first-ride controls lesson

/// Three looping steps drawn with a pixel thumb: drag up and down to climb and drop, flick for a trick, sweep side to
/// side to pump. Sits low on the screen, takes no touches, and goes away after the first wave.
final class ControlsTutorial: SKNode {
    private let steps: [(String, String)] = [
        ("DRAG UP TO CLIMB, DOWN TO DROP", "drag"),
        ("FLICK AT THE LIP FOR A TRICK", "flick"),
        ("SWEEP BACK AND FORTH TO PUMP", "pump"),
    ]
    private var index = 0
    private let label = PixelLabel("", scale: 1.75, color: UI.ink)
    private let thumb = SKSpriteNode()
    private let trail = SKShapeNode()

    override init() {
        super.init()
        isUserInteractionEnabled = false
        zPosition = 5
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func start(width: CGFloat) {
        removeAllChildren()
        removeAllActions()
        let w = min(width - 40, 320)
        let back = UI.panelNode(CGSize(width: w, height: 112), fill: UI.gold, border: UI.ink, highlight: SKColor(hex: 0xFFE59A))
        back.alpha = 0.95
        addChild(back)
        let head = PixelLabel("YOUR FIRST WAVE", scale: 1.5, color: UI.ink)
        head.position = CGPoint(x: 0, y: 40)
        addChild(head)
        label.maxWidth = w - 24
        label.position = CGPoint(x: 0, y: 20)
        addChild(label)
        thumb.texture = Self.thumbTexture
        thumb.size = CGSize(width: 24, height: 30)
        addChild(thumb)
        alpha = 0
        run(.fadeIn(withDuration: 0.3))
        index = 0
        show()
    }

    func stop() {
        guard parent != nil, action(forKey: "out") == nil else { return }
        run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]), withKey: "out")
    }

    private func show() {
        let (text, kind) = steps[index % steps.count]
        label.text = text
        thumb.removeAllActions()
        thumb.position = CGPoint(x: 0, y: -22)
        let move: SKAction
        switch kind {
        case "drag":
            move = .sequence([.moveBy(x: 0, y: 14, duration: 0.5), .moveBy(x: 0, y: -28, duration: 0.8), .moveBy(x: 0, y: 14, duration: 0.5)])
        case "flick":
            move = .sequence([.moveBy(x: -20, y: 0, duration: 0.4), .moveBy(x: 30, y: 16, duration: 0.12), .wait(forDuration: 0.3),
                              .move(to: CGPoint(x: 0, y: -22), duration: 0.3)])
        default:
            move = .sequence([.moveBy(x: -34, y: 0, duration: 0.45), .moveBy(x: 68, y: 0, duration: 0.6), .moveBy(x: -34, y: 0, duration: 0.45)])
        }
        thumb.run(.repeatForever(move))
        run(.sequence([.wait(forDuration: 3.2), .run { [weak self] in
            guard let self = self else { return }
            self.index += 1
            self.show()
        }]), withKey: "step")
    }

    /// A small pixel thumb pointing up (drawn in code, 8x10).
    static let thumbTexture: SKTexture = {
        let rows = [
            "..XXXX..",
            ".XssssX.",
            ".XssssX.",
            ".XssssX.",
            ".XssssX.",
            "XXssssXX",
            "XssssssX",
            "XssssssX",
            ".XssssX.",
            "..XXXX..",
        ]
        var px = [UInt32](repeating: 0, count: 8 * 10)
        for (y, r) in rows.reversed().enumerated() {
            for (x, ch) in r.enumerated() where x < 8 {
                px[y * 8 + x] = ch == "X" ? 0xFF1A_1420 : ch == "s" ? 0xFF8A_B4F0 : 0
            }
        }
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        let t = SKTexture(data: data, size: CGSize(width: 8, height: 10))
        t.filteringMode = .nearest
        return t
    }()
}
