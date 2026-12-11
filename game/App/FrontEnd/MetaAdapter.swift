// The front end's view of the meta game, over PlayerProgress (SurfMeta) and the bundled data.
//
// Everything is saved in the SurfMeta profile: the shop (WS04 StoreRules), outfit and look (wear / setAppearance),
// riding styles (buyStyle / equipStyle), packs (buyPack, earned pack credits), Career (WS03 careerStep).
// Board classes: the five decided ids; a class shows as unlocked when the player owns a board of it.
import Foundation
import SurfFrontEnd
import SurfMeta

final class MetaAdapter: GameDataPort {
    let progress: PlayerProgress
    private let defaults: UserDefaults
    private let stylesData: [StyleRecord]

    struct StyleRecord {
        let id: String, name: String, archetype: String, level: Int, coins: Int, skill: String?
    }

    init(progress: PlayerProgress, bundle: Bundle = .main, defaults: UserDefaults = .standard) {
        self.progress = progress
        self.defaults = defaults
        stylesData = Self.loadStyles(bundle)
    }

    private var profile: PlayerProfile { progress.profile }

    // MARK: player

    var player: PlayerSummary {
        PlayerSummary(level: profile.level, xp: profile.xp, xpForLevel: profile.xpToNextLevel(progress.rules), coins: profile.coins,
                      tokens: profile.unspentTokens, rides: profile.rides, bestWaveMilli: profile.bestScoreMilli)
    }

    // MARK: quiver

    /// The decided classes and ids (INTEGRATION.md), with plain-words descriptions (per class, never per design).
    static let classes: [(id: String, label: String, blurb: String, hint: String)] = [
        ("shortboard", "SHORTBOARD", "FAST, LOOSE AND SHARP. BEST IN GOOD WAVES, CHEST HIGH AND UP", "A STARTER BOARD"),
        ("fish", "FISH", "QUICK SPEED IN SMALL, SOFT WAVES. WIDE AND FORGIVING", "ARRIVES WITH THE BOARD UPDATE"),
        ("midlength", "MIDLENGTH", "EASY PADDLING, SMOOTH RAIL, STEADY. GOOD IN MOST WAVES", "CLEAR TIER 1 IN CAREER"),
        ("longboard", "LONGBOARD", "CATCHES EVERYTHING AND GLIDES. SLOW TO TURN", "A STARTER BOARD"),
        ("gun", "GUN", "HOLDS A LINE IN THE BIGGEST WAVES. STIFF IN SMALL ONES", "REACH LEVEL 13"),
    ]

    var boardClasses: [BoardClassInfo] {
        Self.classes.map { c in
            let open = progress.rules.boardClasses.contains(c.id) && !profile.boards(of: c.id).isEmpty
            return BoardClassInfo(id: c.id, label: c.label, blurb: c.blurb, unlocked: open, unlockHint: open ? nil : c.hint)
        }
    }

    func boards(ofClass cls: String) -> [BoardInfo] {
        let on = profile.quiver[cls]
        return profile.boards(of: cls).compactMap { i in
            guard let b = i.board else { return nil }
            return BoardInfo(id: i.id, cls: b.cls, name: Format.label(b.graphic) + " " + Format.label(b.tail),
                             rarity: ItemRarity(rawValue: i.rarity.rawValue) ?? .common, nose: b.nose, tail: b.tail, graphic: b.graphic,
                             scheme: b.scheme, source: i.source, acquiredAt: i.acquiredAt, equipped: i.id == on)
        }
    }

    var rideClass: String { profile.rideClass }

    func setRideClass(_ cls: String) {
        guard boardClasses.contains(where: { $0.id == cls && $0.unlocked }) else { return }
        progress.setRideClass(cls)
    }

    func equipBoard(_ id: String) -> Bool {
        guard profile.item(id)?.kind == .board else { return false }
        progress.equip(id)
        if let cls = profile.item(id)?.board?.cls { progress.setRideClass(cls) }
        return true
    }

    // MARK: character (WS04 collection: data/collection.json, worn outfit in the save)

    /// Front-end slots over the catalog's slots. EXTRA collects the necklace, wrist and face slots.
    static let slotMap: [CosmeticSlot: [String]] = [
        .head: ["head"], .top: ["water_top"], .trunks: ["water_bottom"], .wetsuit: ["water_full"], .accessory: ["neck", "wrist", "face"],
    ]

    static func frontSlot(_ catalogSlot: String) -> CosmeticSlot? { slotMap.first { $0.value.contains(catalogSlot) }?.key }

    private var catalog: CollectionCatalog? { progress.catalog }

    static func itemName(_ id: String, slot: CosmeticSlot) -> String {
        var parts = id.split(separator: "-").map(String.init)
        if parts.count > 1 { parts.removeFirst() }
        return parts.joined(separator: " ").uppercased()
    }

    private func name(of c: CollectionCatalog.Cosmetic) -> String { c.name.uppercased() }

    func cosmetics(in slot: CosmeticSlot) -> [CosmeticInfo] {
        guard let cat = catalog, let slots = Self.slotMap[slot] else { return [] }
        let worn = Set(profile.econ.outfit.slots.values)
        return cat.cosmetics.filter { slots.contains($0.slot) }.map { c in
            let owned = profile.ownsCosmetic(c.id) || c.sources.contains("starter")
            let source: String? = owned ? nil : c.sources.contains("career") ? "A CAREER REWARD"
                : c.sources.contains("store") ? "PACKS OR THE SHOP" : c.sources.contains("pack") ? "PACKS" : "A REWARD"
            return CosmeticInfo(id: c.id, slot: slot, name: name(of: c), rarity: ItemRarity(rawValue: c.rarity.rawValue) ?? .common,
                                owned: owned, equipped: worn.contains(c.id), source: source)
        }.sorted { ($0.owned ? 0 : 1, $0.rarity) < ($1.owned ? 0 : 1, $1.rarity) }
    }

    var outfit: [CosmeticSlot: String] {
        var out: [CosmeticSlot: String] = [:]
        for (catalogSlot, id) in profile.econ.outfit.slots.sorted(by: { $0.key < $1.key }) {
            if let s = Self.frontSlot(catalogSlot), out[s] == nil { out[s] = id }
        }
        // Nobody surfs without trunks or a suit: the first owned trunks by default.
        if out[.trunks] == nil && out[.wetsuit] == nil,
           let first = catalog?.cosmetics.first(where: { $0.slot == "water_bottom" && profile.ownsCosmetic($0.id) }) { out[.trunks] = first.id }
        return out
    }

    func equipCosmetic(_ id: String?, in slot: CosmeticSlot) -> Bool {
        guard let cat = catalog else { return false }
        guard let id = id else {
            for s in Self.slotMap[slot] ?? [] { progress.update { $0.takeOff(slot: s) } }
            return true
        }
        do { try progress.update { try $0.wear(id, catalog: cat) }; return true } catch { return false }
    }

    /// Hair, hair colour and skin are free and saved with the outfit. Ids the catalog does not know stay front-end only.
    func setLook(_ look: SurferLook) {
        guard let cat = catalog else { return }
        let a = cat.appearance
        try? progress.update {
            try $0.setAppearance(hair: a.hair.contains(look.hair) ? look.hair : nil,
                                 hairColour: a.hairColours.contains(look.hairColour) ? look.hairColour : nil,
                                 skin: a.skins.contains(look.skin) ? look.skin : nil, catalog: cat)
        }
    }

    var savedLook: SurferLook? {
        let o = profile.econ.outfit
        guard o.hair != nil || o.hairColour != nil || o.skin != nil else { return nil }
        var l = SurferLook()
        if let h = o.hair, SurferLook.hairStyles.contains(h) { l.hair = h }
        if let h = o.hairColour { l.hairColour = h }
        if let s = o.skin { l.skin = s }
        return l
    }

    // MARK: Free Surf session (WS03 FreeSurfSession)

    func beginSession(breakId: String, practice: Bool) { progress.startSession(at: breakId, practice: practice) }
    func finishSession() { progress.endSession() }
    var streakLabel: String? { progress.session?.practice == false ? progress.streakLabel : nil }
    var waveRewards: [String] {
        (progress.lastWave?.payout.grants ?? []).filter { if case .level = $0 { return false }; return true }.compactMap(grantLine)
    }

    // MARK: Career heats (WS03)

    func beginHeat(breakId: String) -> Bool { progress.startHeat(at: breakId) }

    func advanceHeat(seconds: Double) -> [String] {
        guard let h = progress.heat else { return [] }
        return progress.advanceHeat(seconds).map { e in
            switch e {
            case .rivalRode(let i, let milli): return "\(h.competitors[i].name.uppercased())  \(Format.score(milli))"
            case .horn: return "HORN! HEAT OVER"
            }
        }
    }

    private func rows(_ h: Heat) -> [HeatStatus.Row] {
        h.standings.map { HeatStatus.Row(name: $0.name.uppercased(), totalMilli: $0.totalMilli, place: $0.place, isPlayer: $0.competitor == 0) }
    }

    var heat: HeatStatus? {
        guard let h = progress.heat else { return nil }
        let clear = progress.campaign?.clearPlace ?? 2
        return HeatStatus(secondsLeft: h.secondsLeft, wavesLeft: h.playerWavesLeft, place: h.playerPlace, field: h.competitors.count,
                          needsMilli: h.playerNeeds(place: clear), hasPriority: h.playerHasPriority, rows: rows(h))
    }

    func finishHeat() -> HeatResult? {
        guard let out = progress.endHeat(), let h = progress.heat else { progress.clearHeat(); return nil }
        progress.clearHeat()
        let name = progress.campaign?.breakInfo(out.breakId)?.eventName ?? Format.label(out.breakId)
        return HeatResult(breakName: name, place: out.place, cleared: out.cleared, firstClear: out.firstClear, rows: rows(h),
                          xp: out.payout.xp, coins: out.payout.coins, rewards: out.payout.grants.compactMap { grantLine($0) })
    }

    /// A reward in plain words, or nil for ones shown elsewhere (XP, coins).
    func grantXP(_ amount: Int) -> [String] {
        guard scope.systems.xp else { return [] }
        return progress.grantXP(amount).grants.compactMap(grantLine)
    }

    func grantLine(_ g: Grant) -> String? {
        switch g {
        case .level(let n): return "LEVEL \(n)"
        case .legendLevel(let n): return "LEGEND LEVEL \(n)"
        case .cosmetic(let id, _): return (catalog?.cosmetic(id)?.name ?? Format.label(id)).uppercased()
        case .board(_, let label): return label.uppercased()
        case .packCredit(let id, let n): return "\(n > 1 ? "\(n) " : "")\(packLabel(id).uppercased())"
        case .styleTrial(let id, let n): return "\(Format.label(id)) STYLE FOR \(n) SESSION\(n == 1 ? "" : "S")"
        case .title(let t): return "TITLE: \(t.uppercased())"
        case .milestone(let m): return m.uppercased()
        case .challenge(let id): return "CHALLENGE DONE: " + (challengeLabel(id) ?? Format.label(id))
        case .dailyGoal(let id): return "DAILY GOAL: " + Format.label(id)
        case .contestClear(_, let place): return place == 1 ? "1ST PLACE" : "STOP CLEARED, \(Format.ordinal(place))"
        case .contestPrize(let id): return "PRIZE: " + (catalog?.cosmetic(id)?.name.uppercased()
            ?? progress.campaign?.breakInfo(id).flatMap { Self.prizeText($0) }?.uppercased() ?? Format.label(id))
        case .perfect10(let b): return "PERFECT 10 AT " + Format.label(b)
        case .breakOpened(let b): return (progress.campaign?.breakInfo(b)?.eventName.uppercased() ?? Format.label(b)) + " OPENED"
        case .badge(let n): return "BADGE \(n)"
        case .mastery(let track, let rank): return "\(Format.label(track.replacingOccurrences(of: ":", with: " "))) MASTERY \(rank)"
        case .coins, .xp: return nil
        }
    }

    private func challengeLabel(_ id: String) -> String? {
        progress.career?.contests.challenges.breaks.values.joined().first { $0.id == id }?.label.uppercased()
    }

    // MARK: riding styles (looks only; WS04 packages in data/store.json)

    private static func loadStyles(_ bundle: Bundle) -> [StyleRecord] {
        guard let url = bundle.url(forResource: "riding_styles", withExtension: "json"), let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let list = root["styles"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { s in
            guard let id = s["id"] as? String, let name = s["name"] as? String else { return nil }
            return StyleRecord(id: id, name: name, archetype: s["archetype"] as? String ?? "", level: 1, coins: 0, skill: nil)
        }
    }

    /// Plain-words looks for each package until data/riding_styles.json is bundled.
    static let styleBlurbs: [String: String] = [
        "fundamentals": "BALANCED, CLEAN BASICS", "groundswell": "SMOOTH AND LOW", "low_pro": "COMPACT AND QUICK",
        "drift": "LOOSE, SLIDING FINISHES", "long_line": "LONG, DRAWN-OUT LINES", "heavy_rail": "BURIED RAILS, BIG SPRAY",
        "pit_rat": "TUCKED DEEP IN THE BARREL", "fly_line": "ABOVE THE LIP", "heat_mode": "SHARP, JUDGE-FRIENDLY",
    ]

    var styles: [StyleInfo] {
        guard let rules = progress.storeRules else { return [] }
        let ids = [rules.ridingStyles.default] + rules.ridingStyles.packages.map(\.id)
        return ids.map { id in
            let rec = stylesData.first { $0.id == id }
            let label = (rec?.name ?? Format.label(id)).uppercased()
            let blurb = (rec?.archetype.uppercased()).flatMap { $0.isEmpty ? nil : $0 } ?? Self.styleBlurbs[id] ?? ""
            switch profile.styleStatus(id, rules: rules) {
            case .equipped: return StyleInfo(id: id, name: label, archetype: blurb, owned: true, equipped: true)
            case .owned: return StyleInfo(id: id, name: label, archetype: blurb, owned: true, equipped: false)
            case .trial(let n): return StyleInfo(id: id, name: label, archetype: blurb + "\nTRIAL, \(n) SESSION\(n == 1 ? "" : "S") LEFT", owned: true, equipped: true)
            // Trial sessions earned (level track) and not started: EQUIP starts trying it (equipStyle).
            case .trialAvailable(let n): return StyleInfo(id: id, name: label, archetype: blurb + "\nFREE TRIAL, \(n) SESSION\(n == 1 ? "" : "S")", owned: true, equipped: false)
            case .buyable(let c): return StyleInfo(id: id, name: label, archetype: blurb, owned: false, equipped: false, priceCoins: c)
            case .locked(let r): return StyleInfo(id: id, name: label, archetype: blurb, owned: false, equipped: false, lockedReason: "STYLE RANK \(r)")
            case .unknown: return StyleInfo(id: id, name: label, archetype: blurb, owned: false, equipped: false, lockedReason: "COMING LATER")
            }
        }
    }

    func equipStyle(_ id: String) -> Bool {
        guard let rules = progress.storeRules else { return false }
        do { try progress.update { try $0.equipStyle(id, rules: rules) }; return true } catch { return false }
    }

    // MARK: attributes

    /// Perks Jack decided (progression_proposal_v2.json, attributes.perks), shown behind Details until WS03 ships them.
    private static let perks: [String: [AttributeInfo.Perk]] = [
        "technique": [.init(rank: 5, text: "QUICK RECOVERY"), .init(rank: 10, text: "COMBO LINK")],
        "stoke": [.init(rank: 5, text: "WAVE SENSE"), .init(rank: 10, text: "CHARGER")],
        "style": [.init(rank: 5, text: "GOUGE-TIER TURNS"), .init(rank: 10, text: "MASSIVE-TIER TURNS")],
    ]

    var attributes: [AttributeInfo] {
        progress.rules.stats.map { s in
            AttributeInfo(id: s.id, label: s.label.uppercased(), blurb: s.blurb.uppercased(), rank: profile.rank(s.id),
                          maxRank: progress.rules.maxRank, perks: Self.perks[s.id] ?? [])
        }
    }

    func spendToken(on id: String) -> Bool {
        let before = profile.rank(id)
        progress.spendToken(on: id)
        return profile.rank(id) > before
    }

    // MARK: shop (WS04 store: data/store.json shelves, prices, rotation)

    private func shopName(_ o: StoreOffer) -> String {
        if let b = o.board { return Format.label(b.graphic) + " " + Format.label(b.cls) }
        return catalog?.cosmetic(o.itemId).map(name(of:)) ?? Format.label(o.itemId)
    }

    func shopItems(now: Date) -> [ShopItem] {
        var items: [ShopItem] = []
        if let rules = progress.storeRules, let cat = catalog {
            let offers = progress.update { $0.refreshStore(rules, catalog: cat, now: now) }
            for o in offers {
                let section: ShopSection = o.section == .daily ? .daily : .weekly
                var detail = ""
                switch o.section {
                case .featured: detail = "THE WEEKLY DROP"
                case .vault: detail = "LEGEND VAULT. BUY FROM LEVEL \(rules.vault.minLevel)"
                default: break
                }
                let preview: PreviewKind
                if let b = o.board { preview = .board(cls: b.cls) }
                else { preview = .cosmetic(catalog?.cosmetic(o.itemId).flatMap { Self.frontSlot($0.slot) } ?? .accessory) }
                items.append(ShopItem(id: "offer:" + o.key, section: section, name: shopName(o), detail: detail,
                                      rarity: ItemRarity(rawValue: o.rarity.rawValue), price: .coins(o.price),
                                      owned: profile.owns(o) || profile.bought(o), preview: preview, endsAt: o.endsAt))
            }
        }
        for p in progress.packRules?.packs ?? [] where p.forSale {
            items.append(ShopItem(id: "pack:" + p.id, section: .packs, name: p.label, detail: "\(p.items) ITEM\(p.items == 1 ? "" : "S"). ODDS SHOWN BEFORE YOU BUY",
                                  rarity: nil, price: .coins(p.priceCoins), owned: false, preview: .pack))
        }
        for s in styles where !s.owned && s.priceCoins != nil {
            items.append(ShopItem(id: "style:" + s.id, section: .styles, name: s.name, detail: s.archetype + ". LOOKS ONLY", rarity: nil,
                                  price: .coins(s.priceCoins!), owned: false, preview: .style))
        }
        // Real money is dormant in this build (data/monetization.json, no StoreKit): shown, clearly unavailable.
        items.append(ShopItem(id: "coins:pouch", section: .coins, name: "COIN POUCH", detail: "", rarity: nil, price: .realMoney("$0.99"), owned: false, preview: .coins))
        items.append(ShopItem(id: "coins:chest", section: .coins, name: "COIN CHEST", detail: "", rarity: nil, price: .realMoney("$4.99"), owned: false, preview: .coins))
        for p in progress.storeRules?.passes ?? [] {
            items.append(ShopItem(id: "pass:" + p.id, section: .passes, name: p.label.uppercased(),
                                  detail: "OPENS BREAKS IN FREE SURF ONCE MORE THAN NEWPORT IS BUILT. CAREER STOPS AND REWARDS STILL UNLOCK BY SURFING THEM.",
                                  rarity: nil, price: .realMoney("SOON"), owned: profile.ownsPass(p.id), preview: .pass))
        }
        return items
    }

    func buy(_ id: String, now: Date) -> PurchaseResult {
        guard let item = shopItems(now: now).first(where: { $0.id == id }) else { return .unavailable("NO LONGER IN THE SHOP") }
        if item.owned { return .alreadyOwned }
        guard case .coins(let price) = item.price else { return .unavailable("NOT AVAILABLE IN THE BETA") }
        guard profile.coins >= price else { return .notEnoughCoins(short: price - profile.coins) }
        if id.hasPrefix("offer:"), let rules = progress.storeRules, let cat = catalog {
            let key = String(id.dropFirst("offer:".count))
            do {
                let owned = try progress.update { try $0.buy(key, rules: rules, catalog: cat, now: now) }
                if let b = owned.board { _ = equipBoard(owned.id); _ = b }
                else if let c = owned.cosmeticId { _ = try? progress.update { try $0.wear(c, catalog: cat) } }
                return .bought(equipped: true)
            } catch StoreError.notEnoughCoins { return .notEnoughCoins(short: max(1, price - profile.coins)) }
            catch StoreError.levelTooLow { return .unavailable("REACH LEVEL \(rules.vault.minLevel)") }
            catch StoreError.alreadyOwned, StoreError.alreadyBought { return .alreadyOwned }
            catch { return .unavailable("NO LONGER IN THE SHOP") }
        }
        if id.hasPrefix("style:"), let rules = progress.storeRules {
            let sid = String(id.dropFirst("style:".count))
            do { try progress.update { try $0.buyStyle(sid, rules: rules, now: now) }; return .bought(equipped: true) }
            catch StoreError.notEnoughCoins { return .notEnoughCoins(short: max(1, price - profile.coins)) }
            catch StoreError.locked(let r) { return .unavailable("STYLE RANK \(r) NEEDED") }
            catch { return .unavailable("NOT AVAILABLE") }
        }
        return .unavailable("OPEN PACKS FROM THEIR PREVIEW")
    }

    // MARK: packs

    /// Packs earned and not opened yet (level track, Legend levels, Perfect 10s, Free Surf drops), one entry per pack.
    var packStack: [String] {
        profile.packCredits.sorted { $0.key < $1.key }.flatMap { Array(repeating: $0.key, count: max(0, $0.value)) }
    }

    func packLabel(_ id: String) -> String { progress.packRules?.pack(id)?.label ?? Format.label(id) + " PACK" }

    /// The odds page: per-item odds, every guarantee, and how close this player is to the next one.
    func packOdds(_ id: String) -> [String] {
        progress.packRules?.disclosure(id, for: profile) ?? []
    }

    /// Opens a pack from the stack (fromStack) or buys one. The items are owned and the reveal is saved before this
    /// returns, so a kill mid-opening loses nothing: `resumeReveal()` shows the same cards at the next launch. Call
    /// `finishPackReveal()` when the opening screen closes.
    func openPack(_ id: String, fromStack: Bool) -> [PackCard]? {
        guard let rules = progress.packRules else { return nil }
        let requestId = UUID().uuidString
        guard let reveal = try? progress.update({ p -> PackReveal in
            p.finishReveal() // a new opening replaces an old unfinished one (its items are already owned)
            return fromStack ? try p.openCredit(id, requestId: requestId, rules: rules)
                             : try p.buyPack(id, requestId: requestId, rules: rules)
        }) else { return nil }
        return reveal.drops.map(card)
    }

    /// An opening that was interrupted (app closed or killed): present .packOpening with these cards at launch.
    var pendingReveal: PackReveal? { profile.econ.pendingReveal }

    func resumeReveal() -> [PackCard]? { pendingReveal.map { $0.drops.map(card) } }

    func packRevealLabel() -> String? { pendingReveal.map { packLabel($0.packId) } }

    /// The player has seen every card: nothing to resume at the next launch.
    func finishPackReveal() {
        guard pendingReveal != nil else { return }
        _ = try? progress.update { p in p.finishReveal() }
    }

    private func card(_ d: PackReveal.Drop) -> PackCard {
        let r = ItemRarity(rawValue: d.rarity.rawValue) ?? .common
        switch d.kind {
        case "item":
            if let item = d.itemId.flatMap({ profile.item($0) }), let b = item.board {
                return PackCard(kind: .board, name: Format.label(b.graphic) + " " + Format.label(b.cls), rarity: r)
            }
            let cid = d.itemId.flatMap { profile.item($0)?.cosmeticId } ?? d.designId ?? ""
            return PackCard(kind: .cosmetic, name: catalog?.cosmetic(cid).map(name(of:)) ?? Format.label(cid), rarity: r)
        case "duplicate": return PackCard(kind: .duplicate, name: "DUPLICATE", rarity: r, coins: d.coins)
        default: return PackCard(kind: .coins, name: "COINS", rarity: r, coins: d.coins)
        }
    }

    // MARK: breaks and career

    static let regions: [String: String] = [
        "newport": "California", "malibu": "California", "lower_trestles": "California", "mavericks": "California",
        "snapper_rocks": "Australia", "jeffreys_bay": "South Africa", "uluwatu": "Indonesia", "pipeline": "Hawaii",
        "waimea_bay": "Hawaii", "jaws": "Hawaii", "teahupoo": "Tahiti",
    ]

    /// Breaks with wave data in this build (data/breaks.json status "playable").
    static let playableBreakIds: Set<String> = {
        guard let url = Bundle.main.url(forResource: "breaks", withExtension: "json"), let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["breaks"] as? [[String: Any]] else { return [] }
        return Set(list.compactMap { $0["status"] as? String == "playable" ? $0["id"] as? String : nil })
    }()

    var scope: ProductScope { progress.scope }

    /// The one break the free-surf product offers: the play break once it has waves, else the stand-in, by its own name.
    var surfBreak: BreakInfo {
        let id = scope.surfBreak(playable: Self.playableBreakIds)
        let name = id == scope.playBreak ? scope.playBreakName : (progress.campaign?.venues.first { $0.id == id }?.name ?? Format.label(id).capitalized)
        return BreakInfo(id: id, name: name, region: Self.regions[id] ?? "California", playable: true, unlocked: true, suggestedLevel: 1)
    }

    var breaks: [BreakInfo] {
        // Extra breaks paused (product scope 2026-12-11): Play Now surfs one break; hidden breaks are never listed.
        if !scope.systems.extraBreaks { return [surfBreak] }
        guard let c = progress.campaign else {
            return [BreakInfo(id: "newport", name: "Newport", region: "California", playable: true, unlocked: true, suggestedLevel: 1)]
        }
        // Free Surf lists real breaks only; extra Career stops held at a break (Newport Tour) are not breaks.
        return c.venues.map { b in
            BreakInfo(id: b.id, name: b.name, region: Self.regions[b.id] ?? "World", playable: b.playable,
                      unlocked: profile.isUnlocked(b.id, campaign: c), suggestedLevel: b.level,
                      lockedReason: b.playable ? nil : "Coming in a later build")
        }
    }

    /// The first-clear prize of a stop, in words.
    static func prizeText(_ b: CampaignRules.Break) -> String? {
        guard let p = b.prize else { return "Contest shirt" }
        switch p.kind {
        case "pack": return (p.count ?? 1) > 1 ? "\(p.count!) \(p.pack ?? "standard") packs" : "\(p.pack ?? "standard") pack"
        case "title": return p.label ?? p.id
        default: return p.label
        }
    }

    func careerSetup(stopId: String) -> CareerSetup? {
        guard let b = progress.campaign?.breakInfo(stopId) else { return nil }
        return CareerSetup(venueId: b.venueId, timeOfDay: b.conditions?.time, wind: b.conditions?.wind,
                           waveCondition: b.waveCondition, waveMm: b.waveMm)
    }

    var career: CareerSnapshot {
        guard let k = progress.career else {
            let stops = breaks.map { CareerStop(breakId: $0.id, name: $0.name, region: $0.region, tier: 1, state: $0.playable ? .current : .comingLater) }
            return CareerSnapshot(stops: stops, next: .waiting("CAREER DATA MISSING"))
        }
        let c = k.campaign
        let step = profile.careerStep(k)
        var currentId: String? = nil
        if case .stop(let b, _, _) = step { currentId = b.id }
        let stops = c.breaks.map { b -> CareerStop in
            let chal = (k.contests.challenges.breaks[b.id] ?? []).map { ChallengeInfo(id: $0.id, text: $0.label.uppercased(), done: profile.isChallengeDone($0.id)) }
            let state: CareerStop.State
            if !b.playable { state = .comingLater }
            else if profile.isCleared(b.id) { state = b.id == currentId ? .current : .cleared }
            else if profile.isUnlocked(b.id, campaign: c) { state = b.id == currentId ? .current : .open }
            else { state = .locked(profile.level < b.level ? "LEVEL \(b.level)" : "CLEAR TIER \(max(1, b.tier - 1))") }
            return CareerStop(breakId: b.id, name: b.eventName, region: Self.regions[b.venueId] ?? Self.regions[b.id] ?? "World",
                              tier: b.tier, state: state, challenges: chal, bestPlace: profile.isWon(b.id) ? 1 : (profile.isCleared(b.id) ? 2 : nil),
                              reward: Self.prizeText(b), blurb: b.contest?.headline)
        }
        let next: CareerNext
        switch step {
        case .stop(let b, let ch, let cleared):
            if let ch = ch, let i = (k.contests.challenges.breaks[b.id] ?? []).firstIndex(of: ch) {
                next = .challenge(breakId: b.id, index: i, text: ch.label.uppercased())
            } else if !cleared {
                next = .contest(breakId: b.id, text: "\(b.eventName.uppercased()). FINISH TOP \(c.clearPlace) TO CLEAR")
            } else {
                next = .waiting("EVERYTHING AT \(b.eventName.uppercased()) IS DONE")
            }
        case .locked(let b, let lvl, let clears, _):
            if !b.playable { next = .waiting("\(b.name.uppercased()) ARRIVES IN A LATER BUILD") }
            else if let l = lvl { next = .waiting("\(b.eventName.uppercased()) OPENS AT LEVEL \(l)") }
            else if let n = clears { next = .waiting("CLEAR \(n) MORE STOP\(n == 1 ? "" : "S") TO OPEN \(b.eventName.uppercased())") }
            else { next = .waiting("\(b.eventName.uppercased()) IS NEXT") }
        case .tourComplete:
            next = .waiting("TOUR COMPLETE")
        }
        return CareerSnapshot(stops: stops, next: next)
    }
}
