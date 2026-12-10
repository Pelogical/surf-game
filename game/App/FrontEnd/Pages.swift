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
        tap.action = { fe.titleTapped() }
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
        // First five minutes: Career and the Shop open after a few waves; until then the door says so.
        let ob = fe.onboarding
        let careerOpen = ob.isRevealed(.career), shopOpen = ob.isRevealed(.shop)
        let career = PixelButton(careerOpen ? m.careerHeadline : "CAREER", sub: careerOpen ? m.careerDetail : "OPENS AFTER A FEW MORE WAVES",
                                 size: CGSize(width: careerW, height: careerH), style: careerOpen ? .gold : .dark, scale: 3) { [weak self] in
            guard careerOpen else { (self?.scene as? FrontEndScene)?.toast("SURF A FEW MORE WAVES", detail: "CAREER OPENS WHEN YOU KNOW THE BASICS"); return }
            switch fe.port.career.next {
            case .challenge(let b, _, _), .contest(let b, _): fe.surf(.career(breakId: b))
            case .waiting: fe.go(.career)
            }
        }
        career.position = CGPoint(x: 16 + careerW / 2, y: y + careerH / 2)
        career.name = "career"
        addChild(career)
        let tour = PixelButton("TOUR", size: CGSize(width: tourW, height: careerH), style: .dark) { if careerOpen { fe.go(.career) } }
        tour.alpha = careerOpen ? 1 : 0.4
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
        let shop = PixelButton("SHOP", sub: !shopOpen ? "SOON" : m.shopNew ? "NEW DROP" : "", size: CGSize(width: halfW, height: rowH),
                               style: shopOpen ? .secondary : .dark, scale: 2.5) { [weak self] in
            guard shopOpen else { (self?.scene as? FrontEndScene)?.toast("THE SHOP OPENS SOON", detail: "COINS COME FROM SURFING. KEEP RIDING"); return }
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
    private let tutorial = LessonPromptNode()
    private let praiseNode = SKNode()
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
        addChild(praiseNode)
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
            // A x1 streak is no streak: say nothing until the first wave raises it. A new player sees no numbers up
            // here until the score and the streak have been introduced (first five minutes).
            let ob = fe.onboarding
            let streak = ob.isRevealed(.streak) ? fe.port.streakLabel.flatMap { $0.lowercased() == "x1" ? nil : "  " + $0 } ?? "" : ""
            let totals = ob.isRevealed(.waveScore) && l.count > 0
            sessionLine.text = totals ? "SESSION \(Format.points(l.sessionScoreMilli))  BEST \(Format.score(l.bestWaveMilli))" + streak
                : (streak.isEmpty ? "" : "STREAK" + streak)
        }
        updatePrompt()
        if !isHidden, case .surfing(.career(let b)) = fe.nav.screen, l.count == 0, objective.children.isEmpty {
            showObjective(b)
        }
        if isHidden { objective.removeAllChildren() }
    }

    /// The lesson line over the wave (first five minutes): shown when the onboarding says so, gone the moment the
    /// player does it. Sits low, takes no touches, never covers the surfer's part of the screen.
    private func updatePrompt() {
        let p = isHidden || cardShowing || fe.nav.sheet != nil || !fe.prefs.showHints ? nil : fe.onboarding.prompt
        if let p = p {
            if tutorial.showing != p {
                if tutorial.parent == nil { addChild(tutorial) }
                tutorial.show(p, width: size.width)
                tutorial.position = CGPoint(x: size.width / 2, y: safe.bottom + 110)
            }
        } else {
            tutorial.stop()
        }
    }

    /// A short success line over the wave ("FIRST TURN!"), a second and a half.
    func praise(_ text: String) {
        praiseNode.removeAllChildren()
        praiseNode.removeAllActions()
        let l = PixelLabel(text, scale: 3, color: UI.mint, shadow: UI.ink)
        praiseNode.addChild(l)
        praiseNode.position = CGPoint(x: size.width / 2, y: size.height * 0.70)
        praiseNode.alpha = 0
        praiseNode.setScale(0.8)
        MenuAudio.shared.play(.medal)
        updatePrompt()
        praiseNode.run(.sequence([.group([.fadeIn(withDuration: 0.12), .scale(to: 1, duration: 0.12)]), .wait(forDuration: 1.4),
                                  .fadeOut(withDuration: 0.3)]))
    }

    /// Career: the objective card floats over the water for 3 s, then fades.
    private func showObjective(_ breakId: String) {
        let text: String
        switch fe.port.career.next {
        case .challenge(let stop, let i, let s):
            let n = fe.port.career.stops.first { $0.breakId == stop }?.challenges.count ?? 3
            text = "CHALLENGE \(i + 1)/\(n): " + s.uppercased()
        case .contest(_, let s): text = "CONTEST: " + s.uppercased()
        case .waiting(let s): text = s.uppercased()
        }
        let name = (fe.port.career.stops.first { $0.breakId == breakId }?.name ?? fe.port.breakInfo(breakId)?.name)?.uppercased() ?? Format.label(breakId)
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
        var head: String
        switch r.outcome {
        case .kickedOut: head = s.barrel ? "BARREL!" : "KICK OUT"
        case .closedOut: head = "CLOSED OUT"
        case .wipedOut: head = "WIPEOUT"
        case .caughtInside: head = "CAUGHT INSIDE"
        }
        // First five minutes: the first wave's card has no score yet (a 0.0 is no welcome), just what they did.
        let ob = fe.onboarding
        let showScore = fe.cardShows(.waveScore)
        if !showScore && !r.outcome.isWipeout { head = ob.config.firstWaveHeadline }
        let h = PixelLabel(head, scale: 2, color: r.outcome.isWipeout ? UI.coral : UI.mint, shadow: UI.ink)
        h.position = CGPoint(x: 0, y: 52)
        n.addChild(h)
        // While the tips run, an unscored wave shows how long they rode, not a big 0.0 (QA review).
        let number = showScore && !(r.scoreMilli == 0 && ob.active)
        let bigText = number ? Format.score(r.scoreMilli)
            : ob.config.firstWaveLine.replacingOccurrences(of: "%S", with: String(Int(ob.rideClock.rounded())))
        let score = PixelLabel(bigText, scale: number ? 7 : 2.5, color: .white, shadow: UI.ink)
        score.maxWidth = w - 20
        score.position = CGPoint(x: 0, y: 14)
        n.addChild(score)
        let chain = r.tricks.isEmpty ? "" : r.tricks.prefix(4).map { Format.label($0) }.joined(separator: " · ") + (r.tricks.count > 4 ? " +\(r.tricks.count - 4)" : "")
        let c = PixelLabel(chain, scale: 1.5)
        c.maxWidth = w - 20
        c.position = CGPoint(x: 0, y: -24)
        n.addChild(c)
        var pay = fe.cardShows(.payout) ? "+\(r.xp) XP  +\(r.coins) ©" : ""
        if fe.cardShows(.streak), r.multiplierPermille != 1000 || r.streak > 1 { pay += (pay.isEmpty ? "" : "  ") + "STREAK " + Format.multiplier(r.multiplierPermille) }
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
        if fe.ledger.count >= 1, let hint = fe.hint(.nextWave) { (scene as? FrontEndScene)?.coach(hint) }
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
            // A coach card belongs to the score card: it must not cover the next takeoff or the hand-off (QA).
            (scene as? FrontEndScene)?.dismissCoach()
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


// MARK: - The lesson line (first five minutes)

/// One lesson at a time, drawn low over the wave with a pixel thumb that shows the gesture: a slow side-to-side
/// swing (MOVE), a climb then a quick flick (TURN), small quick sweeps (BUILD ENERGY). Takes no touches.
final class LessonPromptNode: SKNode {
    private(set) var showing: LessonPrompt?
    private let label = PixelLabel("", scale: 1.75, color: UI.ink)
    private let thumb = SKSpriteNode()

    override init() {
        super.init()
        isUserInteractionEnabled = false
        zPosition = 5
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func show(_ p: LessonPrompt, width: CGFloat) {
        removeAction(forKey: "out")
        let fresh = showing == nil || parent == nil
        showing = p
        removeAllChildren()
        let w = min(width - 40, 320)
        let demo = p.demo != "none"
        let back = UI.panelNode(CGSize(width: w, height: demo ? 84 : 52), fill: UI.gold, border: UI.ink, highlight: SKColor(hex: 0xFFE59A))
        back.alpha = 0.92
        addChild(back)
        label.text = p.text
        label.maxWidth = w - 24
        label.position = CGPoint(x: 0, y: demo ? 18 : 0)
        addChild(label)
        if demo {
            thumb.texture = Self.thumbTexture
            thumb.size = CGSize(width: 24, height: 30)
            thumb.position = CGPoint(x: 0, y: -20)
            thumb.removeAllActions()
            addChild(thumb)
            let move: SKAction
            switch p.demo {
            case "swing":
                move = .sequence([.moveBy(x: -40, y: 0, duration: 0.7), .moveBy(x: 80, y: 0, duration: 1.2), .moveBy(x: -40, y: 0, duration: 0.7)])
            case "flick":
                move = .sequence([.moveBy(x: -60, y: 0, duration: 0.6), .wait(forDuration: 0.2), .moveBy(x: 140, y: 0, duration: 0.1),
                                  .wait(forDuration: 0.4), .move(to: CGPoint(x: 0, y: -20), duration: 0.4)])
            default:   // "pump": steady sweeps, about a quarter second each, wide enough to count (minPumpSwing ~ 22 pt)
                move = .sequence([.moveBy(x: -30, y: 0, duration: 0.25), .moveBy(x: 60, y: 0, duration: 0.25), .moveBy(x: -30, y: 0, duration: 0.25)])
            }
            thumb.run(.repeatForever(move))
        }
        if fresh {
            alpha = 0
            run(.fadeIn(withDuration: 0.25))
        }
    }

    func stop() {
        guard parent != nil, action(forKey: "out") == nil else { return }
        showing = nil
        run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]), withKey: "out")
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
