// The player's settings, kept between launches: stance, which way the wave runs, practice and the practice spot.
// Presentation only.
import Foundation

struct Settings: Equatable {
    enum Stance: String { case regular, goofy }
    enum Direction: String { case left, right }
    /// Practice only (sprint A): which wave to ride. The barrel's tuning scene and a 1.7 m Newport wave that throws.
    enum Spot: String, CaseIterable {
        case newport, newportBig = "newport_big", tubeLab = "tube_lab"
        var file: String { switch self { case .newport: return "newport_rep.json"; case .newportBig: return "newport-s34.json"; case .tubeLab: return "tube_lab.json" } }
        var label: String { switch self { case .newport: return "NEWPORT"; case .newportBig: return "NEWPORT BIG"; case .tubeLab: return "TUBE LAB" } }
        var next: Spot { let all = Self.allCases; return all[(all.firstIndex(of: self)! + 1) % all.count] }
    }

    var stance = Stance.regular
    var wave = Direction.left
    var practice = false
    var spot = Spot.newport

    /// Frontside or backside, and whether the drawing (and the whole scene) is mirrored. Rider drawings are made
    /// for a left: frontside is goofy on a left, backside regular on a left. Rights are the lefts mirrored.
    var side: String { (stance == .goofy) == (wave == .left) ? "FS" : "BS" }
    var mirrored: Bool { wave == .right }

    private static let keys = (stance: "stance", wave: "wave", practice: "practice", spot: "spot")

    static func load(_ d: UserDefaults = .standard) -> Settings {
        var s = Settings()
        s.stance = d.string(forKey: keys.stance).flatMap(Stance.init) ?? .regular
        s.wave = d.string(forKey: keys.wave).flatMap(Direction.init) ?? .left
        s.practice = d.bool(forKey: keys.practice)
        s.spot = d.string(forKey: keys.spot).flatMap(Spot.init) ?? .newport
        return s
    }

    func save(_ d: UserDefaults = .standard) {
        d.set(stance.rawValue, forKey: Self.keys.stance)
        d.set(wave.rawValue, forKey: Self.keys.wave)
        d.set(practice, forKey: Self.keys.practice)
        d.set(spot.rawValue, forKey: Self.keys.spot)
    }
}
