// Founder playtest A/B switches (2026-12-10), kept between launches. Set in the Graphics Lab (three-finger long press)
// or with launch arguments (-assistedTurns NO, -thumbBrake NO, -maneuverCam NO, -pocketFraming NO, -ridingZone NO,
// -mouthBarrelCam NO, -assistedBarrel NO, -freeMovement NO, -boardMechanics NO). All default on, except the
// development overlay (-mechOverlay YES).
import Foundation

enum PlaytestSwitches {
    /// Unset = on. A launch argument (-assistedBarrel NO) arrives as the string "NO", which only bool(forKey:) reads.
    private static func get(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) == nil ? true : UserDefaults.standard.bool(forKey: key) }
    private static func set(_ key: String, _ v: Bool) { UserDefaults.standard.set(v, forKey: key) }

    /// The assisted top turn (FreeOptions.assistedTurns). Off plays build 5's manual turns.
    static var assistedTurns: Bool { get { get("assistedTurns") } set { set("assistedTurns", newValue) } }
    /// Pulling the thumb down brakes (FreeOptions.stall).
    static var thumbBrake: Bool { get { get("thumbBrake") } set { set("thumbBrake", newValue) } }
    /// The top-turn camera move and its short slowdown (presentation only).
    static var maneuverCam: Bool { get { get("maneuverCam") } set { set("maneuverCam", newValue) } }
    /// The camera eases back when the board is far ahead of the white water, so the breaking section stays in frame.
    static var pocketFraming: Bool { get { get("pocketFraming") } set { set("pocketFraming", newValue) } }
    /// The riding zone (FreeOptions.ridingZone): neutral position near the pocket, fading shoulder, pumping banks energy.
    /// Off rides build 5's spacing, 8 to 10 m ahead of the white water.
    static var ridingZone: Bool { get { get("ridingZone") } set { set("ridingZone", newValue) } }
    /// The new barrel camera (RideScene.BarrelShot.behind: in the tube behind the surfer, looking to the opening) with the
    /// lip thrown over the rules' tube. Key name kept from the first version (the mouth shot).
    /// Off plays build 5's barrel camera (.inside search, no extra lip throw).
    static var mouthBarrelCam: Bool { get { get("mouthBarrelCam") } set { set("mouthBarrelCam", newValue) } }
    /// The assisted barrel (FreeOptions.assistedBarrel): neutral thumb holds the line, brake = deeper, low line = exit.
    static var assistedBarrel: Bool { get { get("assistedBarrel") } set { set("assistedBarrel", newValue) } }
    /// Free movement (Jack 2026-12-11, FreeOptions.freeMovement): fast face traversal decoupled from forward drive, the
    /// open-face look, Lower Trestles waves 8-12 ft (rights and lefts follow the wave setting). Off = build 7 exactly.
    static var freeMovement: Bool { get { get("freeMovement") } set { set("freeMovement", newValue) } }
    /// Height and heading pick the maneuver (2026-12-14). Off = the previous swipe mapping.
    static var contextManeuvers: Bool { get { get("contextManeuvers") } set { set("contextManeuvers", newValue) } }
    /// Holding the drag after a low-face swipe lengthens it into a power carve. Off = the swipe's compact turn only.
    static var sustainedTurn: Bool { get { get("sustainedTurn") } set { set("sustainedTurn", newValue) } }
    /// Performance clips (art/production/anim/maneuvers.json). Off draws the procedural body only. `-maneuverClips NO`.
    static var maneuverClips: Bool { get { get("maneuverClips") } set { set("maneuverClips", newValue) } }
    /// Airborne horizontal drag biases spin. Default off until a casual-profile run says accidental spins stay rare.
    static var airRotate: Bool {
        get { UserDefaults.standard.object(forKey: "airRotate") == nil ? false : UserDefaults.standard.bool(forKey: "airRotate") }
        set { set("airRotate", newValue) }
    }
    /// In the barrel, drag toward the curl deepens and drag away releases. Default off until completion versus wipeouts is measured.
    static var barrelDrag: Bool {
        get { UserDefaults.standard.object(forKey: "barrelDrag") == nil ? false : UserDefaults.standard.bool(forKey: "barrelDrag") }
        set { set("barrelDrag", newValue) }
    }
    /// Board-to-wave mechanics (Jack 2026-12-12, RideScene.boardMechanics): board laid on the face it rides, continuous
    /// rail engagement per board class, body leaning along the force, spray from the engaged rail. Off = build 8's board.
    static var boardMechanics: Bool { get { get("boardMechanics") } set { set("boardMechanics", newValue) } }
    /// Development overlay of slope, board axes, rail engagement, feet, centre of mass and spray origins. Default off.
    static var mechOverlay: Bool {
        get { UserDefaults.standard.object(forKey: "mechOverlay") == nil ? false : UserDefaults.standard.bool(forKey: "mechOverlay") }
        set { set("mechOverlay", newValue) }
    }
}
