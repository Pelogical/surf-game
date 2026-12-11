// My Surfer: one screen, the avatar always on stage, four categories under it (Character, Quiver, Style, Skills).
// Character uses the retro paint-program window look (decided 2026-12-04, for this screen only): slots beside the
// character, the palette of items along the bottom. Every tap equips at once; nothing asks for confirmation.
import SpriteKit
import SurfFrontEnd

final class SurferPage: Page {
    var tab: SurferTab
    private var slotIndex = 0
    private var quiverClass: String?
    private var showDetails = false
    private var listScroller: Scroller?
    override var scroller: Scroller? { listScroller }
    override var backdropShade: CGFloat { 0.6 }

    /// Character slots in strip order: free appearance first, then the wardrobe.
    private enum Slot: Equatable {
        case look(SurferLook.Part), item(CosmeticSlot)
        var label: String {
            switch self {
            case .look(.hair): return "HAIR"
            case .look(.hairColour): return "COLOUR"
            case .look(.skin): return "SKIN"
            case .item(let s): return s.label
            }
        }
    }
    private let slots: [Slot] = [.look(.hair), .look(.hairColour), .look(.skin), .item(.head), .item(.top), .item(.trunks), .item(.wetsuit), .item(.accessory)]

    init(_ fe: FrontEnd, tab: SurferTab) {
        self.tab = tab
        super.init(fe)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func build() {
        let fe = self.fe
        header("MY SURFER")
        // Category tabs.
        // SKILLS is hidden while attributes are paused (product scope 2026-12-11).
        let tabs = fe.scope.surferTabs
        let n = CGFloat(tabs.count)
        let chipW = (size.width - 32 - (n - 1) * 6) / n
        for (i, t) in tabs.enumerated() {
            let c = ChipButton(t.label, width: chipW, height: 34) { fe.switchTo(.mySurfer(t)) }
            c.selected = t == tab
            c.dot = t == .attributes && fe.port.player.tokens > 0
            c.position = CGPoint(x: 16 + chipW / 2 + CGFloat(i) * (chipW + 6), y: top - 80)
            c.name = "tab-\(t.rawValue)"
            addChild(c)
        }
        let stageTop = top - 104
        switch tab {
        case .character: buildCharacter(stageTop)
        case .quiver: buildQuiver(stageTop)
        case .style: buildStyle(stageTop)
        case .attributes: if tabs.contains(.attributes) { buildSkills(stageTop) } else { buildCharacter(stageTop) }
        }
    }

    /// The avatar on its stage, `h` points tall, centred at `x`.
    @discardableResult
    private func stage(x: CGFloat, top: CGFloat, h: CGFloat, withBoard: Bool = false) -> SKSpriteNode {
        let scale = max(2, floor(h / CGFloat(HeroAvatar.h)))
        let av = SKSpriteNode(texture: HeroAvatar.texture(outfit: fe.port.outfit, look: fe.prefs.appearance))
        av.size = CGSize(width: CGFloat(HeroAvatar.w) * scale, height: CGFloat(HeroAvatar.h) * scale)
        av.anchorPoint = CGPoint(x: 0.5, y: 1)
        av.position = CGPoint(x: x, y: top)
        addChild(av)
        if withBoard {
            let cls = fe.port.rideClass
            let b = fe.port.boards(ofClass: cls).first { $0.equipped }
            let bn = b.map { BoardArt.node($0, scale: scale * 0.85) } ?? BoardArt.node(cls: cls, scale: scale * 0.85)
            bn.anchorPoint = CGPoint(x: 0.5, y: 0)
            bn.position = CGPoint(x: x + av.size.width / 2 + bn.size.width / 2 + 4, y: top - av.size.height)
            if bn.size.height > av.size.height { bn.zRotation = -0.1 }
            addChild(bn)
        }
        return av
    }

    private func makeList(top: CGFloat) -> Scroller {
        let h = top - bottom - 8
        let s = Scroller(size: CGSize(width: size.width, height: max(60, h)))
        s.position = CGPoint(x: midX, y: bottom + 8 + s.size.height / 2)
        addChild(s)
        listScroller = s
        return s
    }

    // MARK: Character (paint-program window)

    private func buildCharacter(_ stageTop: CGFloat) {
        let fe = self.fe
        let winW = size.width - 24, winH = min(size.height * 0.46, 380)
        let win = UI.panelNode(CGSize(width: winW, height: winH), fill: SKColor(hex: 0xD9D4C7), border: UI.ink)
        win.position = CGPoint(x: midX, y: stageTop - winH / 2)
        addChild(win)
        // Title bar.
        let bar = SKSpriteNode(color: SKColor(hex: 0x2B3A8A), size: CGSize(width: winW - 6, height: 22))
        bar.position = CGPoint(x: midX, y: stageTop - 14)
        addChild(bar)
        let title = PixelLabel("SURFER.PNT", scale: 1.5, align: .left)
        title.position = CGPoint(x: midX - winW / 2 + 12, y: stageTop - 14)
        addChild(title)
        for i in 0..<3 {
            let box = SKSpriteNode(color: SKColor(hex: 0xD9D4C7), size: CGSize(width: 12, height: 12))
            box.position = CGPoint(x: midX + winW / 2 - 14 - CGFloat(i) * 16, y: stageTop - 14)
            addChild(box)
        }
        // Canvas: checker background with the surfer in the middle.
        let canvasW = winW - 120, canvasH = winH - 40
        let canvas = SKSpriteNode(color: .white, size: CGSize(width: canvasW, height: canvasH))
        canvas.position = CGPoint(x: midX - winW / 2 + 8 + canvasW / 2 + 102, y: stageTop - 30 - canvasH / 2)
        addChild(canvas)
        stage(x: canvas.position.x, top: canvas.position.y + canvasH / 2 - 8, h: canvasH - 16)

        // Tool column: the slots beside the character.
        let colX = midX - winW / 2 + 8 + 48
        let rowH = min(34, (canvasH) / CGFloat(slots.count))
        for (i, s) in slots.enumerated() {
            let c = ChipButton(s.label, width: 96, height: rowH - 4) { [weak self] in self?.slotIndex = i; self?.rebuild() }
            c.selected = i == slotIndex
            c.position = CGPoint(x: colX, y: stageTop - 30 - rowH / 2 - CGFloat(i) * rowH)
            c.name = "slot-\(s.label)"
            addChild(c)
        }

        // Palette along the bottom: the options for the chosen slot.
        let s = makeList(top: stageTop - winH - 8)
        let slot = slots[min(slotIndex, slots.count - 1)]
        let tileW: CGFloat = 76, tileH: CGFloat = 76, gap: CGFloat = 8
        let perRow = max(1, Int((size.width - 24 + gap) / (tileW + gap)))
        let startX = -CGFloat(perRow - 1) * (tileW + gap) / 2
        var tiles: [(String, ItemRarity?, Bool, Bool, String?, () -> Void)] = []   // label, rarity, selected, owned, note, action
        var tileIds: [String] = []   // node names for UI tests, parallel to tiles
        switch slot {
        case .look(let part):
            let opts: [String], current: String
            switch part {
            case .hair: opts = SurferLook.hairStyles; current = fe.prefs.appearance.hair
            case .hairColour: opts = SurferLook.hairColours; current = fe.prefs.appearance.hairColour
            case .skin: opts = SurferLook.skins; current = fe.prefs.appearance.skin
            }
            for o in opts {
                let label = o.replacingOccurrences(of: "hair", with: "").replacingOccurrences(of: "skin", with: "")
                tileIds.append("look-\(o)")
                tiles.append((label, nil, o == current, true, nil, { [weak self] in
                    fe.prefs.appearance.set(part, o)
                    fe.port.setLook(fe.prefs.appearance)
                    self?.rebuild()
                }))
            }
        case .item(let cs):
            let items = fe.port.cosmetics(in: cs)
            if cs != .trunks {
                let none = fe.port.outfit[cs] == nil
                tileIds.append("cosmetic-none")
                tiles.append(("NONE", nil, none, true, nil, { [weak self] in
                    fe.port.equipCosmetic(nil, in: cs)
                    self?.rebuild()
                }))
            }
            for it in items {
                tileIds.append("cosmetic-\(it.id)")
                tiles.append((it.name, it.rarity, it.equipped, it.owned, it.owned ? nil : (it.source ?? "SHOP"), { [weak self] in
                    if it.owned {
                        fe.port.equipCosmetic(it.id, in: cs)
                        self?.rebuild()
                    } else {
                        (self?.scene as? FrontEndScene)?.toast(it.name, detail: "FROM " + (it.source ?? "THE SHOP"))
                    }
                }))
            }
        }
        for (i, t) in tiles.enumerated() {
            let n = SKNode()
            let rim = t.2 ? UI.gold : UI.rarity(t.1)
            let back = UI.panelNode(CGSize(width: tileW, height: tileH), fill: t.3 ? UI.night : SKColor(hex: 0x1A1F33), border: rim)
            n.addChild(back)
            if case .look(let part) = slot, part != .hair {
                // Colour swatches for hair colour and skin.
                let hex: Int
                if part == .skin { hex = ArtColors.skins[SurferLook.skins[i]]?.1 ?? 0x888888 }
                else { hex = ArtColors.hair[SurferLook.hairColours[i]]?.0 ?? 0x888888 }
                let sw = SKSpriteNode(color: SKColor(hex: hex), size: CGSize(width: 36, height: 30))
                sw.position = CGPoint(x: 0, y: 8)
                n.addChild(sw)
            } else if case .item(let cs) = slot, t.0 != "NONE" {
                let items = fe.port.cosmetics(in: cs)
                let idx = cs == .trunks ? i : i - 1
                if idx >= 0 && idx < items.count {
                    let c = ArtColors.forId(items[idx].id)
                    let sw = SKSpriteNode(color: SKColor(hex: Int(c.1 & 0xFF) << 16 | Int((c.1 >> 8) & 0xFF) << 8 | Int((c.1 >> 16) & 0xFF)),
                                          size: CGSize(width: 36, height: 26))
                    sw.position = CGPoint(x: 0, y: 10)
                    n.addChild(sw)
                }
            }
            let l = PixelLabel(t.0, scale: 1, color: t.3 ? .white : UI.grey)
            l.maxWidth = tileW - 8
            l.position = CGPoint(x: 0, y: -18)
            n.addChild(l)
            if !t.3 {
                let lock = PixelLabel("🔒", scale: 1.5, color: UI.grey)
                lock.position = CGPoint(x: tileW / 2 - 10, y: tileH / 2 - 10)
                n.addChild(lock)
            }
            let tap = TapArea(size: CGSize(width: tileW, height: tileH), action: t.5)
            tap.pressTarget = n
            tap.name = i < tileIds.count ? tileIds[i] : "tile-\(i)"
            n.addChild(tap)
            let row = i / perRow, col = i % perRow
            n.position = CGPoint(x: startX + CGFloat(col) * (tileW + gap), y: -tileH / 2 - 4 - CGFloat(row) * (tileH + gap))
            s.content.addChild(n)
        }
        s.contentHeight = CGFloat((tiles.count + perRow - 1) / perRow) * (tileH + gap) + 8
    }

    // MARK: Quiver

    private func buildQuiver(_ stageTop: CGFloat) {
        let fe = self.fe
        let classes = fe.port.boardClasses
        let selected = quiverClass ?? fe.port.rideClass
        // The rack: one chip per class, locked ones say how they are earned.
        let chipW = (size.width - 32 - CGFloat(classes.count - 1) * 4) / CGFloat(max(1, classes.count))
        // Five chips share one row: short names, one text size for all (QA D024).
        let short = ["shortboard": "SHORT", "midlength": "MID", "longboard": "LONG"]
        var chips: [ChipButton] = []
        for (i, c) in classes.enumerated() {
            let chip = ChipButton((c.unlocked ? "" : "🔒") + (short[c.id] ?? c.label), width: chipW, height: 30) { [weak self] in
                self?.quiverClass = c.id
                if c.unlocked { fe.setRideClass(c.id) } else { self?.rebuild() }
            }
            chip.selected = c.id == selected
            chip.label.scale = 2
            chip.label.fitOneLine(chipW - 8, minScale: 1)
            chip.position = CGPoint(x: 16 + chipW / 2 + CGFloat(i) * (chipW + 4), y: stageTop - 16)
            chip.name = "class-\(c.id)"
            addChild(chip)
            chips.append(chip)
        }
        if let common = chips.map({ $0.label.scale }).min() { chips.forEach { $0.label.scale = common } }
        let info = classes.first { $0.id == selected }
        let blurb = PixelLabel(info.map { $0.unlocked ? $0.blurb : ($0.unlockHint ?? "LOCKED") } ?? "", scale: 1.5, color: info?.unlocked == false ? UI.gold : UI.foam)
        blurb.maxWidth = size.width - 140
        blurb.position = CGPoint(x: midX - 40, y: stageTop - 46)
        addChild(blurb)
        let compare = PixelButton("COMPARE", size: CGSize(width: 96, height: 30), style: .dark, scale: 1.5) { fe.present(.compareClasses) }
        compare.position = CGPoint(x: size.width - 16 - 48, y: stageTop - 46)
        compare.name = "compare"
        addChild(compare)

        // Your collection for the class: tall boards, tap to equip, "i" for the board's card.
        let s = makeList(top: stageTop - 68)
        let boards = fe.port.boards(ofClass: selected)
        if boards.isEmpty {
            let l = PixelLabel(info?.unlocked == false ? "EARN THIS CLASS TO START ITS COLLECTION" : "NO BOARDS YET", scale: 1.5, color: UI.grey)
            l.maxWidth = size.width - 40
            l.position = CGPoint(x: 0, y: -40)
            s.content.addChild(l)
            s.contentHeight = 80
            return
        }
        let tileW: CGFloat = 100, gap: CGFloat = 10
        let tallest = boards.map { BoardArt.dims($0.cls).len }.max() ?? 48
        let scale = max(2, min(3, floor(220 / CGFloat(tallest + 2))))
        let tileH = CGFloat(tallest + 2) * scale + 56
        let perRow = max(1, Int((size.width - 24 + gap) / (tileW + gap)))
        let startX = -CGFloat(perRow - 1) * (tileW + gap) / 2
        for (i, b) in boards.enumerated() {
            let n = SKNode()
            let back = UI.panelNode(CGSize(width: tileW, height: tileH), fill: b.equipped ? SKColor(hex: 0x263463) : UI.night,
                                    border: b.equipped ? UI.gold : UI.rarity(b.rarity))
            n.addChild(back)
            let art = BoardArt.node(b, scale: scale)
            art.position = CGPoint(x: 0, y: 14)
            n.addChild(art)
            let l = PixelLabel(b.name, scale: 1.5, color: .white)
            l.fitOneLine(tileW - 8, minScale: 1)
            l.position = CGPoint(x: 0, y: -tileH / 2 + 32)
            n.addChild(l)
            let r = PixelLabel(b.equipped ? "RIDING" : b.rarity.label, scale: 1.5, color: b.equipped ? UI.gold : UI.rarity(b.rarity))
            r.position = CGPoint(x: 0, y: -tileH / 2 + 12)
            n.addChild(r)
            let tap = TapArea(size: CGSize(width: tileW, height: tileH)) { [weak self] in
                fe.port.equipBoard(b.id)
                fe.setRideClass(b.cls)
                self?.rebuild()
            }
            tap.pressTarget = n
            tap.name = "boardCell-\(b.id)"
            n.addChild(tap)
            let inf = PixelButton("i", size: CGSize(width: 26, height: 26), style: .dark, scale: 1.5) { fe.present(.boardCard(boardId: b.id)) }
            inf.position = CGPoint(x: tileW / 2 - 16, y: tileH / 2 - 16)
            inf.name = "boardInfo-\(b.id)"
            n.addChild(inf)
            let row = i / perRow, col = i % perRow
            n.position = CGPoint(x: startX + CGFloat(col) * (tileW + gap), y: -tileH / 2 - 4 - CGFloat(row) * (tileH + gap))
            s.content.addChild(n)
        }
        s.contentHeight = CGFloat((boards.count + perRow - 1) / perRow) * (tileH + gap) + 8
    }

    // MARK: Riding style

    private func buildStyle(_ stageTop: CGFloat) {
        let fe = self.fe
        let note = PixelLabel("STYLES CHANGE HOW YOUR SURFER LOOKS, NEVER HOW THE BOARD RIDES", scale: 1.5, color: UI.foam)
        note.maxWidth = size.width - 40
        note.position = CGPoint(x: midX, y: stageTop - 14)
        addChild(note)
        let s = makeList(top: stageTop - 40)
        let w = size.width - 32, h: CGFloat = 84
        for (i, st) in fe.port.styles.enumerated() {
            let n = SKNode()
            let back = UI.panelNode(CGSize(width: w, height: h), fill: st.equipped ? SKColor(hex: 0x263463) : UI.night,
                                    border: st.equipped ? UI.gold : (st.owned ? UI.teal : UI.grey))
            n.addChild(back)
            let a = PixelLabel(st.name, scale: 2.5, color: .white, align: .left)
            a.fitOneLine(w * 0.55, minScale: 1.5)
            a.position = CGPoint(x: -w / 2 + 16, y: 24)
            n.addChild(a)
            // The archetype (and any trial note) gets the full width under the name and the tag; it wraps, never runs off.
            let b = PixelLabel(st.archetype, scale: 1.5, color: UI.foam, align: .left)
            b.maxWidth = w - 32
            b.position = CGPoint(x: -w / 2 + 16, y: -2)
            n.addChild(b)
            let tag: String, col: SKColor
            if st.equipped { tag = "EQUIPPED"; col = UI.gold }
            else if st.owned { tag = "EQUIP"; col = UI.mint }
            else if let why = st.lockedReason { tag = "🔒 " + why; col = UI.grey }
            else if let p = st.priceCoins { tag = "© " + Format.grouped(p); col = UI.gold }
            else { tag = "LOCKED"; col = UI.grey }
            let t = PixelLabel(tag, scale: 1.5, color: col, align: .right)
            t.fitOneLine(w * 0.4)
            t.position = CGPoint(x: w / 2 - 14, y: 24)
            n.addChild(t)
            let tap = TapArea(size: CGSize(width: w, height: h)) { [weak self] in
                if st.owned { fe.port.equipStyle(st.id); self?.rebuild() }
                else if st.lockedReason == nil && st.priceCoins != nil { fe.present(.preview(itemId: "style:" + st.id)) }
                else { (self?.scene as? FrontEndScene)?.toast(st.name, detail: "UNLOCK: " + (st.lockedReason ?? "KEEP SURFING")) }
            }
            tap.pressTarget = n
            tap.name = "style-\(st.id)"
            n.addChild(tap)
            n.position = CGPoint(x: 0, y: -h / 2 - 4 - CGFloat(i) * (h + 10))
            s.content.addChild(n)
        }
        s.contentHeight = CGFloat(fe.port.styles.count) * (h + 10) + 8
    }

    // MARK: Skills (attributes)

    private func buildSkills(_ stageTop: CGFloat) {
        let fe = self.fe
        let tokens = fe.port.player.tokens
        let head = PixelLabel(tokens > 0 ? "\(tokens) SKILL POINT\(tokens == 1 ? "" : "S") TO SPEND" : "LEVEL UP TO EARN SKILL POINTS",
                              scale: 2, color: tokens > 0 ? UI.gold : UI.foam, shadow: UI.ink)
        head.position = CGPoint(x: midX, y: stageTop - 16)
        addChild(head)
        let s = makeList(top: stageTop - 40)
        let w = size.width - 32, h: CGFloat = showDetails ? 132 : 104
        let attrs = fe.port.attributes
        for (i, a) in attrs.enumerated() {
            let n = SKNode()
            let back = UI.panelNode(CGSize(width: w, height: h), fill: UI.night, border: tokens > 0 && a.rank < a.maxRank ? UI.gold : UI.ink,
                                    highlight: SKColor(hex: 0x2E3B6B))
            n.addChild(back)
            let l = PixelLabel(a.label, scale: 3, align: .left, shadow: UI.ink)
            l.position = CGPoint(x: -w / 2 + 16, y: h / 2 - 22)
            n.addChild(l)
            let r = PixelLabel("\(a.rank)/\(a.maxRank)", scale: 2.5, color: UI.gold, align: .right)
            r.position = CGPoint(x: w / 2 - 70, y: h / 2 - 22)
            n.addChild(r)
            let meter = PixelMeter(size: CGSize(width: w - 110, height: 14), color: UI.mint)
            meter.value = CGFloat(a.rank) / CGFloat(max(1, a.maxRank))
            meter.position = CGPoint(x: -w / 2 + 16 + (w - 110) / 2, y: h / 2 - 48)
            n.addChild(meter)
            let b = PixelLabel(a.blurb, scale: 1.5, color: UI.foam, align: .left)
            b.maxWidth = w - 110
            b.position = CGPoint(x: -w / 2 + 16, y: h / 2 - 70)
            n.addChild(b)
            if showDetails {
                let perks = a.perks.map { "RANK \($0.rank): \($0.text)" }.joined(separator: "  ")
                let p = PixelLabel(perks.isEmpty ? "NO PERKS LISTED YET" : perks, scale: 1, color: UI.grey, align: .left)
                p.maxWidth = w - 32
                p.position = CGPoint(x: -w / 2 + 16, y: -h / 2 + 18)
                n.addChild(p)
            }
            let plus = PixelButton("+", size: CGSize(width: 56, height: 56), style: tokens > 0 && a.rank < a.maxRank ? .gold : .dark, scale: 4) { [weak self] in
                if fe.port.spendToken(on: a.id) {
                    (self?.scene as? FrontEndScene)?.toast(a.label + " \(a.rank + 1)", detail: a.blurb)
                }
                self?.rebuild()
            }
            plus.isEnabled = tokens > 0 && a.rank < a.maxRank
            plus.position = CGPoint(x: w / 2 - 40, y: h / 2 - 52)
            plus.name = "stat-\(a.id)"
            n.addChild(plus)
            n.position = CGPoint(x: 0, y: -h / 2 - 4 - CGFloat(i) * (h + 10))
            s.content.addChild(n)
        }
        let details = PixelButton(showDetails ? "HIDE DETAILS" : "DETAILS", size: CGSize(width: 160, height: 36), style: .dark, scale: 1.5) { [weak self] in
            guard let self = self else { return }
            self.showDetails.toggle()
            self.rebuild()
        }
        details.position = CGPoint(x: 0, y: -CGFloat(attrs.count) * (h + 10) - 26)
        s.content.addChild(details)
        s.contentHeight = CGFloat(attrs.count) * (h + 10) + 60
        if tokens > 0, let hint = fe.hint(.token) { (scene as? FrontEndScene)?.coach(hint) }
    }
}
