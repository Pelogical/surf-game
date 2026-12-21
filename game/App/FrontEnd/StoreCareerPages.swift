// The Shop (one scrolling storefront, Weekly Drop on top, filter chips that jump to each section), the World Tour
// (a globe you spin, level and XP on top, the current stop expanded with a Surf button), Settings and Profile.
import SpriteKit
import SurfFrontEnd

// MARK: - Shop

final class StorePage: Page {
    var section: ShopSection
    private var listScroller: Scroller?
    override var scroller: Scroller? { listScroller }
    override var backdropShade: CGFloat { 0.6 }
    private var sectionTops: [ShopSection: CGFloat] = [:]
    private var jumpTo: ShopSection?

    init(_ fe: FrontEnd, section: ShopSection) {
        self.section = section
        jumpTo = section
        super.init(fe)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func rebuild() {
        super.rebuild()
        if let j = jumpTo, let y = sectionTops[j] { listScroller?.scroll(toTop: y); jumpTo = nil }
    }

    override func build() {
        let fe = self.fe
        let now = fe.now()
        header("SHOP")
        wallet(y: top - 72)
        let page = ShopPage(items: fe.port.shopItems(now: now), now: now)
        // Sticky chips.
        var x: CGFloat = 16
        for s in page.chips {
            let cw = CGFloat(PixelFont.width(s.label)) + 18
            let c = ChipButton(s.label, width: cw, height: 28) { [weak self] in
                self?.jumpTo = s
                fe.switchTo(.shop(s))
            }
            c.label.scale = 1
            c.position = CGPoint(x: x + cw / 2, y: top - 100)
            c.selected = s == section
            c.name = "chip-\(s.rawValue)"
            addChild(c)
            x += cw + 4
        }
        let listTop = top - 120
        let s = Scroller(size: CGSize(width: size.width, height: max(80, listTop - bottom - 4)))
        s.position = CGPoint(x: midX, y: bottom + 4 + s.size.height / 2)
        addChild(s)
        listScroller = s
        var y: CGFloat = -8
        let w = size.width - 24
        for sec in page.sections {
            sectionTops[sec.section] = -y - 8
            let head = PixelLabel(sec.section.label, scale: 2.5, color: UI.gold, align: .left, shadow: UI.ink)
            head.position = CGPoint(x: -w / 2, y: y - 12)
            s.content.addChild(head)
            if !sec.subtitle.isEmpty {
                let sub = PixelLabel(sec.subtitle, scale: 1, color: UI.foam, align: .right)
                sub.position = CGPoint(x: w / 2, y: y - 12)
                s.content.addChild(sub)
            }
            y -= 32
            // The weekly drop is the one big card; everything else sits two to a row.
            let bigCount = sec.section == .weekly ? min(1, sec.items.count) : 0
            for item in sec.items.prefix(bigCount) {
                let card = itemCard(item, size: CGSize(width: w, height: 190), big: true)
                card.position = CGPoint(x: 0, y: y - 95)
                s.content.addChild(card)
                y -= 200
            }
            let rest = Array(sec.items.dropFirst(bigCount))
            if sec.items.isEmpty {
                let none = PixelLabel("NOTHING HERE RIGHT NOW. CHECK BACK SOON", scale: 1.5, color: UI.grey)
                none.position = CGPoint(x: 0, y: y - 16)
                s.content.addChild(none)
                y -= 36
            }
            do {
                let cols = 2, gap: CGFloat = 10
                let cw = (w - gap) / CGFloat(cols), ch: CGFloat = 150
                for (i, item) in rest.enumerated() {
                    let card = itemCard(item, size: CGSize(width: cw, height: ch), big: false)
                    card.position = CGPoint(x: -w / 2 + cw / 2 + CGFloat(i % cols) * (cw + gap), y: y - ch / 2 - CGFloat(i / cols) * (ch + gap))
                    s.content.addChild(card)
                }
                y -= CGFloat((rest.count + cols - 1) / cols) * (ch + gap)
            }
            y -= 14
        }
        s.contentHeight = -y + 20
    }

    private func itemCard(_ item: ShopItem, size cs: CGSize, big: Bool) -> SKNode {
        let fe = self.fe
        let n = SKNode()
        let rim = UI.rarity(item.rarity)
        let back = UI.panelNode(cs, fill: big ? SKColor(hex: 0x263463) : UI.night, border: item.rarity == nil ? UI.teal : rim,
                                highlight: SKColor(hex: 0x2E3B6B))
        n.addChild(back)
        // Art.
        let artY = big ? 10 : cs.height / 2 - 58
        switch item.preview {
        case .cosmetic(let slot):
            var outfit = fe.port.outfit
            outfit[slot] = item.id
            if slot == .wetsuit { outfit[.trunks] = nil; outfit[.top] = nil }
            let scale: CGFloat = big ? 2 : 1
            let av = SKSpriteNode(texture: HeroAvatar.texture(outfit: outfit, look: fe.prefs.appearance))
            av.size = CGSize(width: CGFloat(HeroAvatar.w) * scale, height: CGFloat(HeroAvatar.h) * scale)
            av.position = CGPoint(x: big ? -cs.width / 2 + 60 : 0, y: artY)
            n.addChild(av)
        case .board(let cls):
            let b = BoardArt.node(cls: cls, scale: 1)
            b.zRotation = big ? 0 : .pi / 2
            b.position = CGPoint(x: big ? -cs.width / 2 + 60 : 0, y: artY)
            n.addChild(b)
        default:
            let icon: String
            switch item.preview { case .pack: icon = "PACK"; case .coins: icon = "©"; case .pass: icon = "PASS"; default: icon = "★" }
            let l = PixelLabel(icon, scale: big ? 5 : 3, color: UI.gold, shadow: UI.ink)
            l.position = CGPoint(x: big ? -cs.width / 2 + 60 : 0, y: artY)
            n.addChild(l)
        }
        let textX: CGFloat = big ? -cs.width / 2 + 120 : 0
        let align: PixelLabel.Align = big ? .left : .center
        let name = PixelLabel(item.name, scale: big ? 2.5 : 1.5, color: .white, align: align)
        if big { name.fitOneLine(cs.width - 136, minScale: 1.5) } else { name.maxWidth = cs.width - 10 }
        name.position = CGPoint(x: textX, y: big ? 44 : -cs.height / 2 + 50)
        n.addChild(name)
        if big {
            // Stacked under the name, so a long name never runs into the tag line.
            var ty = name.position.y - name.size.height - 6
            let d = PixelLabel((item.rarity?.label ?? "") + (item.detail.isEmpty ? "" : "  " + item.detail), scale: 1.5, color: rim, align: .left)
            d.maxWidth = cs.width - 136
            d.position = CGPoint(x: textX, y: ty)
            n.addChild(d)
            ty -= d.size.height + 6
            if let e = item.endsAt {
                let t = PixelLabel("ENDS IN " + Format.timeLeft(until: e, now: fe.now()), scale: 1.5, color: UI.foam, align: .left)
                t.position = CGPoint(x: textX, y: ty)
                n.addChild(t)
            }
        }
        let tag = ShopPage.priceTag(item, coins: fe.port.player.coins)
        let isCoins: Bool
        if case .coins = item.price { isCoins = true } else { isCoins = false }
        let price = PixelLabel((isCoins && !item.owned ? "© " : "") + tag, scale: big ? 2.5 : 1.5,
                               color: item.owned ? UI.mint : (ShopPage.canAfford(item, coins: fe.port.player.coins) ? UI.gold : UI.grey), align: align)
        price.position = CGPoint(x: textX, y: big ? -50 : -cs.height / 2 + 22)
        n.addChild(price)
        if case .realMoney = item.price {
            let na = PixelLabel("NOT AVAILABLE", scale: 1, color: UI.grey, align: align)
            na.position = CGPoint(x: textX, y: price.position.y - 14)
            n.addChild(na)
        }
        let tap = TapArea(size: cs) { fe.present(.preview(itemId: item.id)) }
        tap.pressTarget = n
        tap.name = "item-\(item.id)"
        n.addChild(tap)
        return n
    }
}

// MARK: - World Tour

/// A small pixel globe that spins with the finger and slowly by itself. Pins mark the tour's regions.
final class GlobeNode: SKNode, Draggable {
    let radius: Int
    private let sprite = SKSpriteNode()
    private var lon = -118.0
    private var spin = 6.0
    private var dirty = true
    var pins: [(lon: Double, lat: Double, current: Bool)] = []

    init(radius: Int, scale: CGFloat) {
        self.radius = radius
        super.init()
        sprite.size = CGSize(width: CGFloat(radius * 2 + 2) * scale, height: CGFloat(radius * 2 + 2) * scale)
        addChild(sprite)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func hitTest(_ p: CGPoint) -> Bool { hypot(p.x, p.y) <= sprite.size.width / 2 + 10 }
    func touchBegan() { spin = 0 }
    func touchEnded(inside: Bool) { spin = 6 }
    func drag(dx: CGFloat) { lon -= Double(dx) * 0.6; dirty = true }

    func focus(lon l: Double) { lon = l; dirty = true }

    func tick(_ dt: Double) {
        if spin != 0 { lon += spin * dt; dirty = true }
        if dirty { draw(); dirty = false }
    }

    /// Very rough continents as lon/lat boxes: enough to read as Earth at this size.
    private static let land: [(Double, Double, Double, Double)] = [
        (-168, -52, 15, 72), (-125, -60, 25, 50), (-82, -34, -56, 12), (-75, -35, -20, 5),    // the Americas
        (-10, 40, 36, 70), (-18, 51, -35, 37), (40, 150, 5, 75), (95, 140, -10, 25),           // Europe, Africa, Asia
        (113, 154, -39, -11), (166, 179, -47, -34), (-56, -20, 60, 83),                       // Australia, NZ, Greenland
    ]

    private func draw() {
        let r = radius, d = r * 2 + 2
        var m = Pixmap(d, d)
        let sea = SKColor(hex: 0x2F7FC0).rgba, seaDark = SKColor(hex: 0x1D4F8A).rgba
        let green = SKColor(hex: 0x6CC26A).rgba, greenDark = SKColor(hex: 0x3E8A4A).rgba, ink = SKColor(hex: 0x141A30).rgba
        let gold = UI.gold.rgba, coral = UI.coral.rgba
        let tilt = 12.0 * .pi / 180
        for y in 0..<d {
            for x in 0..<d {
                let nx = (Double(x) - Double(r)) / Double(r), ny = (Double(r) - Double(y)) / Double(r)
                let rr = nx * nx + ny * ny
                guard rr <= 1 else { continue }
                let nz = sqrt(1 - rr)
                // Undo the tilt, then find latitude and longitude.
                let y2 = ny * cos(tilt) + nz * sin(tilt), z2 = -ny * sin(tilt) + nz * cos(tilt)
                let lat = asin(max(-1, min(1, y2))) * 180 / .pi
                var lo = atan2(nx, z2) * 180 / .pi + lon
                lo = (lo + 540).truncatingRemainder(dividingBy: 360) - 180
                let isLand = Self.land.contains { lo >= $0.0 && lo <= $0.1 && lat >= $0.2 && lat <= $0.3 }
                let shadeSide = nx > 0.45
                m[x, y] = isLand ? (shadeSide ? greenDark : green) : (shadeSide ? seaDark : sea)
            }
        }
        // Pins on the near side.
        for p in pins {
            let la = p.lat * .pi / 180, lo = (p.lon - lon) * .pi / 180
            let x = cos(la) * sin(lo), y0 = sin(la), z = cos(la) * cos(lo)
            let y = y0 * cos(tilt) - z * sin(tilt), zz = y0 * sin(tilt) + z * cos(tilt)
            guard zz > 0.1 else { continue }
            let px = Int((Double(r) + x * Double(r)).rounded()), py = Int((Double(r) - y * Double(r)).rounded())
            let c = p.current ? coral : gold
            m.rect(px - 1, py - 1, 3, 3, c)
            m[px, py - 3] = c
        }
        m.outline(ink)
        sprite.texture = m.texture()
    }
}

final class CareerPage: Page {
    override var backdropShade: CGFloat { 0.6 }
    private var listScroller: Scroller?
    override var scroller: Scroller? { listScroller }
    private var globe: GlobeNode?

    static let regionLonLat: [String: (Double, Double)] = [
        "California": (-118, 34), "Hawaii": (-157, 21), "Australia": (153, -28), "South Africa": (25, -34),
        "Indonesia": (115, -8), "Tahiti": (-149, -17), "Mexico": (-97, 16), "Europe": (-9, 43), "Japan": (140, 35),
    ]

    override func build() {
        let fe = self.fe
        header("WORLD TOUR")
        let model = CareerModel(fe.port.career)
        let p = fe.port.player
        // Level and XP progress at the top.
        let lv = PixelLabel("LEVEL \(p.level)", scale: 2.5, color: .white, align: .left, shadow: UI.ink)
        lv.position = CGPoint(x: 16, y: top - 74)
        addChild(lv)
        let xp = PixelMeter(size: CGSize(width: size.width - 160, height: 10), color: UI.mint)
        xp.value = CGFloat(p.progress)
        xp.position = CGPoint(x: 140 + (size.width - 160) / 2, y: top - 74)
        addChild(xp)

        // The globe.
        let gr = Int(min(60, (size.height * 0.26) / 6))
        let g = GlobeNode(radius: gr, scale: 3)
        g.pins = model.regions.compactMap { reg in
            Self.regionLonLat[reg.name].map { (lon: $0.0, lat: $0.1, current: reg.stops.contains { $0.state == .current }) }
        }
        if let cur = model.current, let ll = Self.regionLonLat[cur.region] { g.focus(lon: ll.0) }
        g.position = CGPoint(x: midX, y: top - 100 - CGFloat(gr) * 3 - 6)
        g.name = "globe"
        addChild(g)
        globe = g

        // Regions as postcards; the current stop expanded with its challenges, contest, reward and a big Surf button.
        let listTop = g.position.y - CGFloat(gr) * 3 - 14
        let s = Scroller(size: CGSize(width: size.width, height: max(80, listTop - bottom - 4)))
        s.position = CGPoint(x: midX, y: bottom + 4 + s.size.height / 2)
        addChild(s)
        listScroller = s
        let w = size.width - 24
        var y: CGFloat = -6
        for reg in model.regions {
            let head = PixelLabel(reg.name.uppercased(), scale: 2, color: UI.gold, align: .left, shadow: UI.ink)
            head.position = CGPoint(x: -w / 2, y: y - 10)
            s.content.addChild(head)
            y -= 26
            for stop in reg.stops {
                let current = stop.state == .current
                let h: CGFloat = current ? 92 + CGFloat(stop.challenges.count) * 22 + 70 + (stop.blurb == nil ? 0 : 30) : 58
                let n = SKNode()
                let back = UI.panelNode(CGSize(width: w, height: h), fill: current ? SKColor(hex: 0x263463) : UI.night,
                                        border: current ? UI.gold : (stop.state == .cleared ? UI.mint : UI.grey))
                n.addChild(back)
                let name = PixelLabel(stop.name.uppercased(), scale: 2.5, color: .white, align: .left)
                name.position = CGPoint(x: -w / 2 + 14, y: h / 2 - 20)
                n.addChild(name)
                let tier = PixelLabel("TIER \(stop.tier)", scale: 1, color: UI.foam, align: .right)
                tier.position = CGPoint(x: w / 2 - 14, y: h / 2 - 20)
                n.addChild(tier)
                let st = PixelLabel(CareerModel.stateLine(stop), scale: 1.5, color: current ? UI.gold : UI.foam, align: .left)
                st.maxWidth = w - 28
                st.position = CGPoint(x: -w / 2 + 14, y: h / 2 - 42)
                n.addChild(st)
                if current {
                    var cy = h / 2 - 66
                    if let blurb = stop.blurb {
                        let l = PixelLabel(blurb.uppercased(), scale: 1, color: UI.foam, align: .left)
                        l.maxWidth = w - 28
                        l.position = CGPoint(x: -w / 2 + 14, y: cy + 4)
                        n.addChild(l)
                        cy -= 30
                    }
                    for c in stop.challenges {
                        let l = PixelLabel((c.done ? "✓ " : "· ") + c.text.uppercased(), scale: 1.5, color: c.done ? UI.mint : .white, align: .left)
                        l.maxWidth = w - 28
                        l.position = CGPoint(x: -w / 2 + 14, y: cy)
                        n.addChild(l)
                        cy -= 22
                    }
                    let contest = PixelLabel("CONTEST: FINISH TOP 2 TO CLEAR" + (stop.reward.map { " · WIN: " + $0.uppercased() } ?? ""),
                                             scale: 1, color: UI.foam, align: .left)
                    contest.maxWidth = w - 28
                    contest.position = CGPoint(x: -w / 2 + 14, y: cy - 2)
                    n.addChild(contest)
                    let surf = PixelButton("SURF " + stop.name.uppercased(), size: CGSize(width: w - 28, height: 52), style: .primary, scale: 3) {
                        fe.surf(.career(breakId: stop.breakId))
                    }
                    surf.position = CGPoint(x: 0, y: -h / 2 + 34)
                    surf.name = "careerSurf"
                    n.addChild(surf)
                }
                n.position = CGPoint(x: 0, y: y - h / 2)
                s.content.addChild(n)
                y -= h + 8
            }
            y -= 6
        }
        s.contentHeight = -y + 12
        if let h = fe.hint(.career) { (scene as? FrontEndScene)?.coach(h) }
    }

    override func tick(_ dt: Double) {
        super.tick(dt)
        globe?.tick(dt)
    }
}

// MARK: - Settings

final class SettingsPage: Page {
    override var backdropShade: CGFloat { 0.65 }
    private var listScroller: Scroller?
    override var scroller: Scroller? { listScroller }

    override func build() {
        let fe = self.fe
        header("SETTINGS")
        let s = Scroller(size: CGSize(width: size.width, height: max(80, top - 64 - bottom)))
        s.position = CGPoint(x: midX, y: bottom + s.size.height / 2)
        addChild(s)
        listScroller = s
        let w = size.width - 32
        var y: CGFloat = -10
        func row(_ title: String, _ value: String, name: String, _ action: @escaping () -> Void) {
            let b = PixelButton(title + "   " + value, size: CGSize(width: w, height: 48), style: .dark, scale: 2, action: action)
            b.position = CGPoint(x: 0, y: y - 24)
            b.name = name
            s.content.addChild(b)
            y -= 56
        }
        func heading(_ t: String) {
            let l = PixelLabel(t, scale: 2, color: UI.gold, align: .left, shadow: UI.ink)
            l.position = CGPoint(x: -w / 2, y: y - 12)
            s.content.addChild(l)
            y -= 30
        }
        func step(_ v: Int) -> Int { v >= 10 ? 0 : v + 2 }
        heading("SURFING")
        row("STANCE", fe.settings.stance == .regular ? "REGULAR" : "GOOFY", name: "stance") { [weak self] in
            fe.settings.stance = fe.settings.stance == .regular ? .goofy : .regular
            self?.rebuild()
        }
        row("TAKEOFF", fe.prefs.takeoff.label, name: "takeoff") { [weak self] in
            let all = TakeoffMode.allCases
            fe.setTakeoff(all[((all.firstIndex(of: fe.prefs.takeoff) ?? 0) + 1) % all.count])
            self?.rebuild()
        }
        heading("SOUND AND FEEL")
        row("MUSIC", "\(fe.prefs.music * 10)%", name: "music") { [weak self] in fe.prefs.music = step(fe.prefs.music); self?.rebuild() }
        row("SOUNDS", "\(fe.prefs.sounds * 10)%", name: "sounds") { [weak self] in fe.prefs.sounds = step(fe.prefs.sounds); self?.rebuild() }
        row("HAPTICS", fe.prefs.haptics ? "ON" : "OFF", name: "haptics") { [weak self] in fe.prefs.haptics.toggle(); self?.rebuild() }
        row("REDUCE MOTION", fe.prefs.reduceMotion ? "ON" : "OFF", name: "reduceMotion") { [weak self] in fe.prefs.reduceMotion.toggle(); self?.rebuild() }
        heading("HELP")
        row("HINTS", fe.prefs.showHints ? "ON" : "OFF", name: "hints") { [weak self] in fe.prefs.showHints.toggle(); self?.rebuild() }
        row("SHOW HINTS AGAIN", "", name: "resetHints") { [weak self] in
            fe.replayTips()
            (self?.scene as? FrontEndScene)?.toast("TIPS ON AGAIN", detail: "THE FIRST-WAVE LESSONS PLAY ON YOUR NEXT WAVES")
        }
        // App Store: the privacy policy and a way to reach us, from inside the app (launch review 2026-12-20).
        for (label, key, name) in [("PRIVACY POLICY", "privacy", "privacyPolicy"), ("SUPPORT AND FEEDBACK", "support", "support")] {
            if let url = AppLinks.url(key) { row(label, "OPEN", name: name) { UIApplication.shared.open(url) } }
        }
        heading(fe.scope.systems.currency ? "PURCHASES" : "ABOUT")
        let note = PixelLabel(fe.scope.systems.currency ? "COINS ARE EARNED BY SURFING. NOTHING IS SOLD."
                              : "EVERY BOARD, OUTFIT AND STYLE IS OPEN. NOTHING IS SOLD, NO ADS, NO ACCOUNT.", scale: 1.5, color: UI.foam, align: .left)
        note.maxWidth = w
        note.position = CGPoint(x: -w / 2, y: y - 10)
        s.content.addChild(note)
        y -= note.size.height + 26
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let credit = PixelLabel("SURF.EXE \(v) (\(b))\nA CREATED GOOD GAME", scale: 1.5, color: UI.grey)
        credit.position = CGPoint(x: 0, y: y - 10)
        s.content.addChild(credit)
        y -= 50
        s.contentHeight = -y + 10
    }
}

// MARK: - Profile (records and collection; replaces the v1 Logbook)

final class ProfilePage: Page {
    override var backdropShade: CGFloat { 0.6 }

    override func build() {
        let fe = self.fe
        header("PROFILE")
        let p = fe.port.player
        let av = SKSpriteNode(texture: HeroAvatar.texture(outfit: fe.port.outfit, look: fe.prefs.appearance))
        av.size = CGSize(width: CGFloat(HeroAvatar.w) * 3, height: CGFloat(HeroAvatar.h) * 3)
        av.position = CGPoint(x: 16 + av.size.width / 2, y: top - 80 - av.size.height / 2)
        addChild(av)
        var y = top - 90
        let x = 16 + av.size.width + 16
        let lv = PixelLabel(p.legendLevel > 0 ? "LEGEND \(p.legendLevel)" : "LEVEL \(p.level)", scale: 3.5, color: UI.gold, align: .left, shadow: UI.ink)
        lv.position = CGPoint(x: x, y: y)
        addChild(lv)
        y -= 30
        let meter = PixelMeter(size: CGSize(width: size.width - x - 16, height: 10), color: UI.mint)
        meter.value = CGFloat(p.progress)
        meter.position = CGPoint(x: x + meter.size.width / 2, y: y)
        addChild(meter)
        y -= 18
        let xpText = p.xpForLevel.map { "\(Format.grouped(p.xp)) / \(Format.grouped($0)) XP" } ?? "MAX LEVEL"
        let xl = PixelLabel(xpText, scale: 1.5, color: UI.foam, align: .left)
        xl.position = CGPoint(x: x, y: y)
        addChild(xl)

        // Collection: how much of each slot and class you own.
        var owned = 0, total = 0
        for slot in CosmeticSlot.allCases { let all = fe.port.cosmetics(in: slot); total += all.count; owned += all.filter(\.owned).count }
        let boards = fe.port.boardClasses.reduce(0) { $0 + fe.port.boards(ofClass: $1.id).count }
        let rows: [(String, String)] = [
            ("WAVES RIDDEN", Format.grouped(p.rides)),
            ("BEST WAVE", Format.score(p.bestWaveMilli)),
            ("COINS", Format.grouped(p.coins)),
            ("BOARDS", "\(boards)"),
            ("WARDROBE", total == 0 ? "-" : "\(owned)/\(total)  \(owned * 100 / max(1, total))%"),
            ("CAREER", CareerModel(fe.port.career).current.map { "TIER \($0.tier) · " + $0.name.uppercased() } ?? "-"),
        ]
        var ry = av.position.y - av.size.height / 2 - 30
        let w = size.width - 32
        for r in rows {
            let a = PixelLabel(r.0, scale: 2, color: UI.foam, align: .left)
            a.position = CGPoint(x: 16, y: ry)
            addChild(a)
            let b = PixelLabel(r.1, scale: 2, color: .white, align: .right)
            b.position = CGPoint(x: 16 + w, y: ry)
            addChild(b)
            ry -= 32
        }
    }
}
