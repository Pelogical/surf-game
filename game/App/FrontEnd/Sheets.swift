// Sheets over the current screen: pause, the break picker, item previews with Hold to Buy, pack odds, pack opening,
// a board's card and the class comparison. A sheet swallows every touch; tapping outside its panel closes it
// (except a pack opening, which must be finished).
import SpriteKit
import SurfFrontEnd

final class SheetNode: Page {
    let sheet: Sheet
    private var holds: [HoldButton] = []
    private var listScroller: Scroller?
    override var scroller: Scroller? { listScroller }
    private let dismissTap = TapArea(size: .zero)
    var backdropTap: Touchable? { dismissTap }

    // Pack opening state: decided once when the sheet opens, so a redraw never opens another pack.
    private var reveals: [PackCard]?
    private var revealed = 0
    private var packFailed = false

    init(_ fe: FrontEnd, sheet: Sheet) {
        self.sheet = sheet
        super.init(fe)
        if case .packOpening(let id, let fromStack) = sheet {
            reveals = id == FrontEnd.resumePackId ? fe.port.resumeReveal() : fe.port.openPack(id, fromStack: fromStack)
            packFailed = reveals == nil
            if let r = reveals, r.contains(where: { $0.rarity >= .epic }) {
                fe.feed.post(.celebration, r.first { $0.rarity >= .epic }!.rarity.label + " PULL", detail: r.first { $0.rarity >= .epic }!.name)
            }
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func build() {
        holds = []
        listScroller = nil
        let fe = self.fe
        // A pack opening gets the stage to itself; other sheets keep the page faintly visible.
        let dimAlpha: CGFloat
        if case .packOpening = sheet { dimAlpha = 0.85 } else { dimAlpha = 0.6 }
        let dim = SKSpriteNode(color: SKColor(white: 0, alpha: dimAlpha), size: size)
        dim.anchorPoint = .zero
        addChild(dim)
        dismissTap.size = size
        dismissTap.position = CGPoint(x: midX, y: size.height / 2)
        addChild(dismissTap)
        dismissTap.action = {
            switch fe.nav.sheet {
            case .packOpening?: break
            case .pause?: fe.resume()
            default: fe.dismissSheet()
            }
        }
        switch sheet {
        case .pause: buildPause()
        case .breakPicker: buildBreaks()
        case .preview(let id): buildPreview(id)
        case .odds(let id): buildOdds(id)
        case .packOpening(let id, _): buildPack(id)
        case .boardCard(let id): buildBoardCard(id)
        case .compareClasses: buildCompare()
        }
    }

    override func tick(_ dt: Double) {
        super.tick(dt)
        for h in holds { h.tick(dt) }
    }

    /// A centred panel `h` tall; returns its top edge.
    @discardableResult
    private func panel(_ h: CGFloat, title: String) -> CGFloat {
        let w = min(size.width - 24, 380)
        let p = UI.panelNode(CGSize(width: w, height: h), fill: UI.night, border: UI.ink, highlight: SKColor(hex: 0x2E3B6B))
        p.position = CGPoint(x: midX, y: size.height / 2)
        addChild(p)
        // The panel itself eats taps so only the dim area closes the sheet.
        let eat = TapArea(size: CGSize(width: w, height: h))
        eat.position = p.position
        addChild(eat)
        let t = PixelLabel(title, scale: 3, color: UI.gold, shadow: UI.ink)
        let topY = size.height / 2 + h / 2
        t.position = CGPoint(x: midX, y: topY - 28)
        addChild(t)
        return topY - 56
    }

    private var panelW: CGFloat { min(size.width - 24, 380) - 32 }

    // MARK: pause

    private func buildPause() {
        let fe = self.fe
        // Board class: switch instantly, applies to the next wave. A new player meets the quiver later (first five
        // minutes); until then Pause is resume, settings, end, and a way to skip the tips.
        let ob = fe.onboarding
        // An arcade run offers only the classes its stars have opened, from the first board earned (the stars are the
        // reveal); the starter alone needs no row.
        let classes: [(id: String, label: String)]
        if fe.inArcadeRun {
            let open = fe.arcadeBoardChoices.filter(\.open)
            classes = open.count > 1 ? open.map { (id: $0.id, label: $0.label) } : []
        } else {
            classes = ob.isRevealed(.quiver) ? fe.port.boardClasses.filter(\.unlocked).map { (id: $0.id, label: $0.label) } : []
        }
        let riding = fe.inArcadeRun ? fe.arcadeRideClass : fe.port.rideClass
        var rows: [(String, String, () -> Void)] = []
        if ob.isRevealed(.menu) {
            rows.append((fe.scope.systems.extraBreaks ? "CHANGE BREAK" : "CONDITIONS", "changeBreak", { fe.present(.breakPicker) }))
        }
        if ob.isRevealed(.menu) || ob.isRevealed(.attributes) {
            rows.append(("MY SURFER", "pauseSurfer", { fe.leavePaused(to: .mySurfer(ob.isRevealed(.menu) ? fe.prefs.surferTab : .attributes)) }))
        }
        rows.append(("SETTINGS", "pauseSettings", { fe.leavePaused(to: .settings) }))
        if ob.active { rows.append(("SKIP TIPS", "skipTips", { fe.skipTips(); fe.resume() })) }
        rows.append(("END SESSION", "endSession", { fe.endSession() }))
        // Landscape (the side-on ride pauses in landscape): a panel sized to what it holds, a shorter RESUME and the
        // rows in two columns.
        let wide = size.width > size.height
        let wideH = CGFloat(56 + 60 + (classes.isEmpty ? 0 : 46) + (rows.count + 1) / 2 * 48 + 12)
        var y = panel(wide ? min(size.height - 24, wideH) : min(size.height - 80, 470), title: "PAUSED")
        let w = panelW
        let resume = PixelButton("RESUME", size: CGSize(width: w, height: wide ? 50 : 64), style: .primary, scale: wide ? 3 : 4) { fe.resume() }
        resume.position = CGPoint(x: midX, y: y - (wide ? 25 : 32))
        resume.name = "resume"
        addChild(resume)
        y -= wide ? 60 : 80
        let cw = (w - CGFloat(max(0, classes.count - 1)) * 4) / CGFloat(max(1, classes.count))
        for (i, c) in classes.enumerated() {
            let chip = ChipButton(c.label, width: cw, height: 30) { fe.inArcadeRun ? fe.arcadePickBoard(c.id) : fe.setRideClass(c.id) }
            chip.label.scale = 1
            chip.selected = c.id == riding
            chip.name = "pauseBoard." + c.id
            chip.position = CGPoint(x: midX - w / 2 + cw / 2 + CGFloat(i) * (cw + 4), y: y - 15)
            addChild(chip)
        }
        if !classes.isEmpty { y -= 46 }
        if wide {
            let bw = (w - 8) / 2
            for (i, r) in rows.enumerated() {
                let b = PixelButton(r.0, size: CGSize(width: bw, height: 40), style: r.1 == "endSession" ? .dark : .secondary, scale: 2, action: r.2)
                b.position = CGPoint(x: midX + (i % 2 == 0 ? -1 : 1) * (bw / 2 + 4), y: y - 20)
                b.name = r.1
                addChild(b)
                if i % 2 == 1 || i == rows.count - 1 { y -= 48 }
            }
        } else {
            for r in rows {
                let b = PixelButton(r.0, size: CGSize(width: w, height: 48), style: r.1 == "endSession" ? .dark : .secondary, scale: 2.5, action: r.2)
                b.position = CGPoint(x: midX, y: y - 24)
                b.name = r.1
                addChild(b)
                y -= 58
            }
        }
        if let h = fe.hint(.pause) { (scene as? FrontEndScene)?.coach(h) }
    }

    // MARK: break picker

    private func buildBreaks() {
        let fe = self.fe
        let h = min(size.height - 60, 620)
        var y = panel(h, title: fe.scope.systems.extraBreaks ? "WHERE TO SURF" : "CONDITIONS")
        let w = panelW
        // Conditions and takeoff, saved the moment they change.
        func chips(_ items: [(String, Bool, () -> Void)], at yy: CGFloat) {
            let cw = (w - CGFloat(items.count - 1) * 4) / CGFloat(items.count)
            for (i, it) in items.enumerated() {
                let c = ChipButton(it.0, width: cw, height: 28, action: it.2)
                c.label.scale = 1
                c.selected = it.1
                c.position = CGPoint(x: midX - w / 2 + cw / 2 + CGFloat(i) * (cw + 4), y: yy)
                addChild(c)
            }
        }
        chips(TimeOfDay.allCases.map { t in (t.label, fe.prefs.conditions.time == t, { fe.setTime(t) }) }, at: y - 14)
        y -= 34
        chips(WindCondition.allCases.map { c in (c.label, fe.prefs.conditions.wind == c, { fe.setWind(c) }) }, at: y - 14)
        y -= 34
        chips(TakeoffMode.allCases.map { m in (m.label, fe.prefs.takeoff == m, { fe.setTakeoff(m) }) }, at: y - 14)
        y -= 40
        // Postcards.
        let s = Scroller(size: CGSize(width: w + 8, height: y - (size.height / 2 - h / 2) - 14))
        s.position = CGPoint(x: midX, y: y - s.size.height / 2)
        addChild(s)
        listScroller = s
        let cardH: CGFloat = 72
        for (i, b) in fe.port.breaks.enumerated() {
            let n = SKNode()
            let sel = b.id == fe.prefs.breakId
            let back = UI.panelNode(CGSize(width: w, height: cardH), fill: b.surfable ? UI.deep : SKColor(hex: 0x1A1F33),
                                    border: sel ? UI.gold : (b.surfable ? UI.teal : UI.grey))
            n.addChild(back)
            let name = PixelLabel((b.surfable ? "" : "🔒 ") + b.name.uppercased(), scale: 2.5, color: b.surfable ? .white : UI.grey, align: .left)
            name.position = CGPoint(x: -w / 2 + 14, y: 12)
            n.addChild(name)
            let sub = b.surfable ? (fe.scope.showsProgression ? "\(b.region.uppercased()) · SUGGESTED LV \(b.suggestedLevel)" : b.region.uppercased())
                : (b.playable ? "UNLOCK IN CAREER · OR ALL BREAKS PASS" : (b.lockedReason ?? "COMING IN A LATER BUILD").uppercased())
            let l = PixelLabel(sub, scale: 1, color: UI.foam, align: .left)
            l.maxWidth = w - 28
            l.position = CGPoint(x: -w / 2 + 14, y: -14)
            n.addChild(l)
            let tap = TapArea(size: CGSize(width: w, height: cardH)) {
                guard b.surfable else { return }
                fe.setBreak(b.id)
                if fe.nav.screen.inWater { fe.resume() } else { fe.surf(.freeSurf) }
            }
            tap.pressTarget = n
            tap.name = "break-\(b.id)"
            n.addChild(tap)
            n.position = CGPoint(x: 0, y: -cardH / 2 - 4 - CGFloat(i) * (cardH + 8))
            s.content.addChild(n)
        }
        s.contentHeight = CGFloat(fe.port.breaks.count) * (cardH + 8) + 8
    }

    // MARK: preview and Hold to Buy

    private func buildPreview(_ id: String) {
        let fe = self.fe
        let now = fe.now()
        guard let item = fe.port.shopItems(now: now).first(where: { $0.id == id }) else {
            panel(160, title: "GONE")
            return
        }
        let h = min(size.height - 60, 560)
        var y = panel(h, title: item.name)
        let w = panelW
        // The stage: outfits on your avatar, boards full size, styles and packs as badges.
        let stageH = h * 0.48
        switch item.preview {
        case .cosmetic(let slot):
            var outfit = fe.port.outfit
            outfit[slot] = item.id.hasPrefix("cosmetic:") ? String(item.id.dropFirst(9)) : item.id
            if slot == .wetsuit { outfit[.trunks] = nil; outfit[.top] = nil }
            let tex = HeroAvatar.texture(outfit: outfit, look: fe.prefs.appearance)
            let scale = max(2, floor(stageH / CGFloat(HeroAvatar.h)))
            let av = SKSpriteNode(texture: tex, size: CGSize(width: CGFloat(HeroAvatar.w) * scale, height: CGFloat(HeroAvatar.h) * scale))
            av.position = CGPoint(x: midX, y: y - stageH / 2)
            addChild(av)
        case .board(let cls):
            let b = BoardArt.node(cls: cls, scale: max(2, floor(stageH / CGFloat(BoardArt.dims(cls).len + 2))))
            b.position = CGPoint(x: midX, y: y - stageH / 2)
            addChild(b)
        default:
            let icon: String
            switch item.preview { case .pack: icon = "PACK"; case .coins: icon = "©"; case .pass: icon = "PASS"; default: icon = "★" }
            let badge = UI.panelNode(CGSize(width: 140, height: 140), fill: UI.gold, border: UI.ink, highlight: SKColor(hex: 0xFFE59A))
            badge.position = CGPoint(x: midX, y: y - stageH / 2)
            addChild(badge)
            let l = PixelLabel(icon, scale: 5, color: UI.ink)
            l.position = badge.position
            addChild(l)
        }
        y -= stageH + 8
        if let r = item.rarity {
            let rl = PixelLabel(r.label, scale: 2, color: UI.rarity(r))
            rl.position = CGPoint(x: midX, y: y)
            addChild(rl)
            y -= 22
        }
        let d = PixelLabel(item.detail, scale: 1.5, color: UI.foam)
        d.maxWidth = w
        d.position = CGPoint(x: midX, y: y)
        addChild(d)
        y -= max(24, d.size.height + 10)
        // Packs show their odds before any purchase.
        if item.preview == .pack, let packId = item.id.split(separator: ":").last.map(String.init) {
            let odds = PixelButton("ODDS", size: CGSize(width: 100, height: 30), style: .dark, scale: 1.5) { fe.present(.odds(packId: packId)) }
            odds.position = CGPoint(x: midX, y: y - 10)
            odds.name = "odds"
            addChild(odds)
            y -= 40
        }
        let bottomY = size.height / 2 - h / 2 + 46
        let coins = fe.port.player.coins
        if item.owned {
            let b = PixelButton("OWNED", size: CGSize(width: w, height: 60), style: .dark, scale: 3)
            b.isEnabled = false
            b.position = CGPoint(x: midX, y: bottomY)
            b.name = "owned"
            addChild(b)
        } else if case .realMoney(let label) = item.price {
            let b = PixelButton(label, sub: "NOT AVAILABLE", size: CGSize(width: w, height: 60), style: .dark, scale: 3)
            b.isEnabled = false
            b.position = CGPoint(x: midX, y: bottomY)
            b.name = "realMoney"
            addChild(b)
        } else if ShopPage.canAfford(item, coins: coins) {
            let isPack = item.preview == .pack
            let hold = HoldButton((isPack ? "HOLD TO BUY & OPEN  © " : "HOLD TO BUY & EQUIP  © ") + ShopPage.priceTag(item, coins: coins),
                                  size: CGSize(width: w, height: 60)) { [weak self] in
                self?.purchase(item)
            }
            hold.label.scale = 1.5
            hold.position = CGPoint(x: midX, y: bottomY)
            hold.name = "holdToBuy"
            addChild(hold)
            holds.append(hold)
            if let hint = fe.hint(.holdToBuy) { (scene as? FrontEndScene)?.coach(hint) }
        } else {
            let short: Int
            if case .coins(let c) = item.price { short = c - coins } else { short = 0 }
            let b = PixelButton("© " + ShopPage.priceTag(item, coins: coins), sub: "\(Format.grouped(short)) MORE COINS. KEEP SURFING!",
                                size: CGSize(width: w, height: 60), style: .dark, scale: 2.5)
            b.isEnabled = false
            b.position = CGPoint(x: midX, y: bottomY)
            b.name = "cantAfford"
            addChild(b)
        }
    }

    private func purchase(_ item: ShopItem) {
        let fe = self.fe
        let fs = scene as? FrontEndScene
        if item.preview == .pack, let packId = item.id.split(separator: ":").last.map(String.init) {
            fe.present(.packOpening(packId: packId, fromStack: false))
            return
        }
        switch fe.port.buy(item.id, now: fe.now()) {
        case .bought(let equipped):
            MenuAudio.shared.play(.purchase)
            fe.prefs.unseenItems += equipped ? 0 : 1
            fe.dismissSheet()
            fs?.toast(item.name, detail: equipped ? "BOUGHT AND EQUIPPED" : "BOUGHT", color: UI.rarity(item.rarity))
        case .notEnoughCoins(let short):
            MenuAudio.shared.play(.error)
            fs?.toast("NOT ENOUGH COINS", detail: "\(Format.grouped(short)) MORE TO GO", color: UI.coral)
        case .unavailable(let why):
            MenuAudio.shared.play(.error)
            fs?.toast(why, color: UI.coral)
        case .alreadyOwned:
            fe.dismissSheet()
        }
    }

    // MARK: odds

    private func buildOdds(_ id: String) {
        let lines = fe.port.packOdds(id)
        var y = panel(CGFloat(lines.count) * 26 + 130, title: "ODDS")
        let head = PixelLabel(fe.port.packLabel(id), scale: 2, color: .white)
        head.position = CGPoint(x: midX, y: y)
        addChild(head)
        y -= 30
        for l in lines {
            let t = PixelLabel(l, scale: 1.5, color: UI.foam)
            t.maxWidth = panelW
            t.position = CGPoint(x: midX, y: y)
            addChild(t)
            y -= 26
        }
    }

    // MARK: pack opening

    private func buildPack(_ id: String) {
        let fe = self.fe
        guard let r = reveals else {
            panel(180, title: "CAN'T OPEN")
            let l = PixelLabel(packFailed ? "NOT ENOUGH COINS" : "", scale: 2, color: UI.coral)
            l.position = CGPoint(x: midX, y: size.height / 2 - 10)
            addChild(l)
            let ok = PixelButton("OK", size: CGSize(width: 120, height: 44), style: .secondary) { fe.dismissSheet() }
            ok.position = CGPoint(x: midX, y: size.height / 2 - 60)
            addChild(ok)
            return
        }
        let title = PixelLabel(id == FrontEnd.resumePackId ? (fe.port.packRevealLabel() ?? "YOUR PACK") : fe.port.packLabel(id), scale: 3, color: UI.gold, shadow: UI.ink)
        title.position = CGPoint(x: midX, y: top - 60)
        addChild(title)
        let cardW = min(110, (size.width - 40) / CGFloat(max(1, r.count)) - 8), cardH = cardW * 1.45
        let startX = midX - CGFloat(r.count - 1) * (cardW + 8) / 2
        for (i, item) in r.enumerated() {
            let n = SKNode()
            let shown = i < revealed
            let back = UI.panelNode(CGSize(width: cardW, height: cardH), fill: shown ? UI.night : UI.coral,
                                    border: shown ? UI.rarity(item.rarity) : UI.ink, highlight: shown ? nil : SKColor(hex: 0xFF9A86))
            n.addChild(back)
            if shown {
                let rl = PixelLabel(item.rarity.label, scale: 1.5, color: UI.rarity(item.rarity))
                rl.position = CGPoint(x: 0, y: cardH / 2 - 18)
                n.addChild(rl)
                let icon = PixelLabel(item.kind == .board ? "BOARD" : item.kind == .coins || item.kind == .duplicate ? "©" : "★", scale: 3,
                                      color: UI.rarity(item.rarity))
                icon.position = CGPoint(x: 0, y: 6)
                n.addChild(icon)
                let nl = PixelLabel(item.name, scale: 1, color: .white)
                nl.maxWidth = cardW - 8
                nl.position = CGPoint(x: 0, y: -cardH / 2 + 30)
                n.addChild(nl)
                if item.coins > 0 {
                    let c = PixelLabel("+\(item.coins) ©", scale: 1.5, color: UI.gold)
                    c.position = CGPoint(x: 0, y: -cardH / 2 + 12)
                    n.addChild(c)
                }
                if i == revealed - 1 && !fe.prefs.reduceMotion {
                    n.setScale(1.15)
                    n.run(.scale(to: 1, duration: 0.18))
                }
            } else {
                let q = PixelLabel("?", scale: 6, color: .white, shadow: UI.coralDark)
                n.addChild(q)
            }
            n.position = CGPoint(x: startX + CGFloat(i) * (cardW + 8), y: size.height / 2 + 20)
            addChild(n)
        }
        let done = revealed >= r.count
        let b = PixelButton(done ? "DONE" : "TAP TO REVEAL", size: CGSize(width: min(size.width - 40, 300), height: 60),
                            style: done ? .primary : .gold, scale: 3) { [weak self] in
            guard let self = self else { return }
            if self.revealed >= r.count {
                fe.port.finishPackReveal()
                fe.dismissSheet()
            } else {
                if self.revealed == 0 { MenuAudio.shared.play(.packTear) }
                self.revealed += 1
                let card = r[self.revealed - 1]
                let cues: [ItemRarity: MenuAudio.Cue] = [.common: .revealCommon, .uncommon: .revealUncommon, .rare: .revealRare,
                                                         .epic: .revealEpic, .legendary: .revealLegendary]
                MenuAudio.shared.play(card.kind == .duplicate || card.kind == .coins ? .coins : cues[card.rarity] ?? .revealCommon)
                self.rebuild()
            }
        }
        b.position = CGPoint(x: midX, y: bottom + 70)
        b.name = done ? "packDone" : "reveal"
        addChild(b)
        dismissTap.action = { b.action?() }
    }

    // MARK: board card

    private func buildBoardCard(_ id: String) {
        let fe = self.fe
        let all = fe.port.boardClasses.flatMap { fe.port.boards(ofClass: $0.id) }
        guard let b = all.first(where: { $0.id == id }) else { panel(140, title: "BOARD"); return }
        let h = min(size.height - 60, 520)
        var y = panel(h, title: b.name)
        let art = BoardArt.node(b, scale: max(2, floor((h * 0.42) / CGFloat(BoardArt.dims(b.cls).len + 2))))
        art.position = CGPoint(x: midX, y: y - art.size.height / 2)
        addChild(art)
        y -= art.size.height + 16
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy"
        let lines = ["\(b.rarity.label) \(Format.label(b.cls))",
                     "\(Format.label(b.nose)) NOSE · \(Format.label(b.tail)) TAIL · \(Format.label(b.graphic))",
                     b.source == "beta" ? "IN YOUR QUIVER" : "FROM \(Format.label(b.source)) · \(f.string(from: b.acquiredAt).uppercased())",
                     "ONLY THE CLASS CHANGES HOW A BOARD RIDES"]
        for (i, l) in lines.enumerated() {
            let t = PixelLabel(l, scale: i == 0 ? 2 : 1.5, color: i == 0 ? UI.rarity(b.rarity) : (i == 3 ? UI.grey : UI.foam))
            t.maxWidth = panelW
            t.position = CGPoint(x: midX, y: y)
            addChild(t)
            y -= 26
        }
        let eq = PixelButton(b.equipped ? "RIDING THIS ONE" : "EQUIP", size: CGSize(width: min(panelW, 260), height: 52),
                             style: b.equipped ? .dark : .primary, scale: 2.5) { [weak self] in
            fe.port.equipBoard(b.id)
            fe.setRideClass(b.cls)
            fe.dismissSheet()
            (self?.scene as? FrontEndScene)?.toast(b.name, detail: "EQUIPPED")
        }
        eq.isEnabled = !b.equipped
        eq.position = CGPoint(x: midX, y: y - 34)
        eq.name = "equip"
        addChild(eq)
    }

    // MARK: class comparison

    private func buildCompare() {
        let classes = fe.port.boardClasses
        var y = panel(CGFloat(classes.count) * 70 + 80, title: "BOARD CLASSES")
        let w = panelW
        for c in classes {
            let art = BoardArt.node(cls: c.id, scale: 1)
            art.zRotation = .pi / 2
            art.position = CGPoint(x: midX - w / 2 + 40, y: y - 22)
            addChild(art)
            let a = PixelLabel(c.label, scale: 2, color: c.unlocked ? .white : UI.grey, align: .left)
            a.position = CGPoint(x: midX - w / 2 + 84, y: y - 10)
            addChild(a)
            let b = PixelLabel(c.unlocked ? c.blurb : (c.unlockHint ?? "LOCKED"), scale: 1, color: c.unlocked ? UI.foam : UI.gold, align: .left)
            b.maxWidth = w - 90
            b.position = CGPoint(x: midX - w / 2 + 84, y: y - 32)
            addChild(b)
            y -= 70
        }
    }
}
