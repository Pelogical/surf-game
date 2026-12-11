// Beta access (owner, 2026-12-11, "Simplified product direction: Lower Trestles"): every board class, board design,
// wearable and riding style is free to use during development and beta testing, with no progression in the way.
//
// Granting is additive and labelled: every item it adds has `source == "beta"` and every style it opens is listed in
// `econ.betaStyles`. Nothing the player earned, bought or wore is changed, and nothing is logged in the collection log
// (so set rewards cannot pay out for beta items). `revokeBetaAccess()` takes exactly those grants back, for the day
// progression returns.
import Foundation

extension PlayerProfile {
    public static let betaSource = "beta"

    /// Items this profile holds through beta access.
    public var betaItems: [OwnedItem] { inventory.filter { $0.source == Self.betaSource } }

    /// Adds every fixed board design and every wearable the player does not own yet, and opens every riding style.
    /// A class with nothing equipped gets its first design equipped. Returns how many items and styles it added.
    @discardableResult
    public mutating func grantBetaAccess(catalog: CollectionCatalog, styles: StoreRules?, now: Date = Date(),
                                         makeID: () -> String = { UUID().uuidString }) -> Int {
        var added = 0
        let ownedDesigns = Set(inventory.compactMap { $0.board.map(Self.designKey) })
        for f in catalog.boards.fixed where !ownedDesigns.contains(Self.designKey(f.board)) {
            let item = add(board: f.board, rarity: f.rarity, source: Self.betaSource, now: now, id: makeID())
            if quiver[f.board.cls] == nil { quiver[f.board.cls] = item.id }
            added += 1
        }
        for c in catalog.cosmetics where !ownsCosmetic(c.id) && !c.sources.contains("starter") {
            add(cosmetic: c.id, rarity: c.rarity, source: Self.betaSource, now: now, id: makeID())
            added += 1
        }
        if let rules = styles {
            var e = econ
            for p in rules.ridingStyles.packages where !ownsStyle(p.id, rules) {
                e.ownedStyles.append(p.id)
                e.betaStyles.append(p.id)
                added += 1
            }
            economy = e
        }
        return added
    }

    /// Takes back everything `grantBetaAccess` added. Equipped beta boards fall back to the class's earliest other
    /// board (or leave the slot empty), worn beta wearables come off, a beta style goes back to the default, and the
    /// class ridden next moves to one the player still owns. Returns how many items and styles it removed.
    @discardableResult
    public mutating func revokeBetaAccess() -> Int {
        let gone = Set(betaItems.map(\.id))
        let goneCosmetics = Set(betaItems.compactMap(\.cosmeticId))
        inventory.removeAll { gone.contains($0.id) }
        for (cls, id) in quiver where gone.contains(id) {
            quiver[cls] = boards(of: cls).sorted { $0.acquiredAt < $1.acquiredAt }.first?.id
        }
        var e = econ
        for (slot, id) in e.outfit.slots where goneCosmetics.contains(id) { e.outfit.slots[slot] = nil }
        let styles = Set(e.betaStyles)
        e.ownedStyles.removeAll { styles.contains($0) }
        if let s = e.equippedStyle, styles.contains(s) { e.equippedStyle = nil }
        e.betaStyles = []
        economy = e
        if quiver[rideClass] == nil, let first = quiver.keys.sorted().first { rideClass = first }
        return gone.count + styles.count
    }

    static func designKey(_ b: BoardDesign) -> String { "\(b.cls)|\(b.nose)|\(b.tail)|\(b.graphic)|\(b.scheme)" }
}
