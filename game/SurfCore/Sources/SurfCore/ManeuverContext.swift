// Contextual maneuver selection (Jack 2026-12-14). The same thumb gesture picks a category from where the
// board is. Deterministic: no random choice. Reference rides leave this off (FreeOptions.contextManeuvers).
//
// hQ is height on the face, 0 at the trough and about 1024 at the lip (hF / 64).
// swipe: 2 = right trick, 4 = left trick. 1 is an air and is not chosen here.
// steer < 0 heads up the face, toward the curl.
import Foundation

public enum ManeuverCategory: String, Codable, CaseIterable {
    case bottomTurn, powerCarve, upperCarve, cutback, lipAttack, aerial, barrelStance
}

public struct ManeuverPick: Equatable {
    /// Trick code in data/free.json: 2 top turn, 3 cutback, 4 carve.
    public var code: Int
    /// Empty: keep the trick's own tier name (snap, layback hack, …).
    public var name: String
    /// Started in the lower third, so a held drag may become a power carve.
    public var lowFace: Bool
    public var category: ManeuverCategory
    public init(code: Int, name: String, lowFace: Bool, category: ManeuverCategory) {
        self.code = code; self.name = name; self.lowFace = lowFace; self.category = category
    }
}

public enum ManeuverContext {
    /// Lower third of the face. A hard swipe here is a bottom turn; holding it becomes a power carve.
    public static let lowerHQ = 360
    /// Near the lip. A hard swipe here is a lip attack (the loadout's snap / hack / layback).
    public static let lipHQ = 700
    /// Shoulder: a swipe back down the face, not while climbing, is a cutback.
    public static let shoulderHQ = 450
    /// Above the trough but not a lip attack: a left carve that is not the low power carve.
    public static let upperCarveHQ = 520
    /// Power-carve height aim and cap, in the same HQ units. The move drives up off the trough and finishes
    /// below the lip (the lip attack owns the top of the face).
    public static let carveAimHQ = 480
    public static let carveCapHQ = 620

    /// Horizontal trick selection. Nil: the caller keeps the pre-2026-12-14 rule.
    public static func pick(hQ: Int, climbing: Bool, swipe: Int) -> ManeuverPick? {
        guard swipe == 2 || swipe == 4 else { return nil }
        if hQ < lowerHQ {
            return ManeuverPick(code: 4, name: "bottom turn", lowFace: true, category: .bottomTurn)
        }
        if hQ >= lipHQ {
            return ManeuverPick(code: 2, name: "", lowFace: false, category: .lipAttack)
        }
        if !climbing && hQ >= shoulderHQ && swipe == 2 {
            return ManeuverPick(code: 3, name: "cutback", lowFace: false, category: .cutback)
        }
        if swipe == 4 && hQ >= upperCarveHQ {
            return ManeuverPick(code: 4, name: "upper carve", lowFace: false, category: .upperCarve)
        }
        return nil
    }

    /// Extra swing ticks while the thumb stays in the turn. Capped so a hold cannot become a new gesture.
    public static let sustainCap = 16
    /// Steer inside this (out of 127) is trim noise, not a held rail.
    public static let sustainSteer = 28

    public static func sustain(extra: Int, thumb: Bool, steer: Int?) -> Bool {
        guard extra < sustainCap, thumb, let s = steer, abs(s) >= sustainSteer else { return false }
        return true
    }

    /// Airborne horizontal drag. Below the dead band it does nothing, so a casual wobble does not spin the board.
    /// Units are added to the visual spin only; launch angle and the landing level are untouched.
    public static let airDeadband = 20
    public static func airSpin(steer: Int?) -> Int {
        guard let s = steer, abs(s) >= airDeadband else { return 0 }
        return clampi(s / 8, -8, 8)
    }

    /// In the barrel, drag toward the curl (steer up the face) deepens; drag away lets the exit drift work.
    /// Small corrections do nothing. Returns the new brake weight, 0...1024.
    public static func barrelBrake(_ brakeW: Int, steer: Int?) -> Int {
        guard let s = steer else { return brakeW }
        if s <= -30 { return min(1024, brakeW + 48) }
        if s >= 30 { return max(0, brakeW - 64) }
        return brakeW
    }
}
