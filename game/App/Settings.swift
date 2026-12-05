// The player's settings, kept between launches: stance, which way the wave runs, practice. Presentation only.
import Foundation

struct Settings: Equatable {
    enum Stance: String { case regular, goofy }
    enum Direction: String { case left, right }

    var stance = Stance.regular
    var wave = Direction.left
    var practice = false

    /// Frontside or backside, and whether the drawing (and the whole scene) is mirrored. Rider drawings are made
    /// for a left: frontside is goofy on a left, backside regular on a left. Rights are the lefts mirrored.
    var side: String { (stance == .goofy) == (wave == .left) ? "FS" : "BS" }
    var mirrored: Bool { wave == .right }

    private static let keys = (stance: "stance", wave: "wave", practice: "practice")

    static func load(_ d: UserDefaults = .standard) -> Settings {
        var s = Settings()
        s.stance = d.string(forKey: keys.stance).flatMap(Stance.init) ?? .regular
        s.wave = d.string(forKey: keys.wave).flatMap(Direction.init) ?? .left
        s.practice = d.bool(forKey: keys.practice)
        return s
    }

    func save(_ d: UserDefaults = .standard) {
        d.set(stance.rawValue, forKey: Self.keys.stance)
        d.set(wave.rawValue, forKey: Self.keys.wave)
        d.set(practice, forKey: Self.keys.practice)
    }
}
