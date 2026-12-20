// The interface between the front end (WS02, game/App/FrontEnd) and the ride (WS01, GameScene).
// Written by WS02 as a shim on 2026-12-08; WS01 owns this file from here and fills in the real behaviour behind it.
// Names here are not changed without telling WS02.
import Foundation
import SurfFrontEnd

/// How waves are caught in a session.
enum SessionMode: Equatable {
    /// Free Surf default: auto-paddle, hold to pop up, next wave arrives by itself.
    case arcade
    /// Start already riding.
    case practice
    /// A Career challenge or contest at a break.
    case career(breakId: String)
}

/// Everything a session starts from. The front end fills it from the saved picks.
struct SessionConfig: Equatable {
    var breakId: String
    var boardClass: String
    /// The equipped design's owned-item id, for the board art (looks only).
    var boardDesignId: String?
    /// "regular" or "goofy".
    var stance: String
    /// "left" or "right".
    var waveDirection: String
    var mode: SessionMode
    /// Conditions picked in the break sheet: "dawn" / "midday" / "golden", "offshore" / "bumpy". Looks only for now.
    var timeOfDay: String = "midday"
    var wind: String = "offshore"
    /// First five minutes (new-player lead): a curated wave for this ride (wave-design id, e.g. "first_wave"), the
    /// forward-drive assist for it (FreeOptions.assistQ10, 1024 = normal; nil = normal), and whether a tap may skip
    /// the takeoff cutscene (the very first one plays whole).
    var curatedWave: String? = nil
    var assistQ10: Int? = nil
    var takeoffSkippable = true
    /// Career stop waves (data/campaign.json): a wave_design.json condition held for the session and a face height
    /// band in mm, for the wave director to honour (nil: the director's own picks).
    var waveCondition: String? = nil
    var waveMm: [Int]? = nil
    /// Whether the in-ride momentum bar shows (GameScene.hudReveal.momentumBar); hidden in the first lessons.
    var momentumBar = true
    /// Whether the in-ride score shows (GameScene.hudReveal.score); hidden until the first wave has been scored.
    var scoreHUD = true
    /// An arcade run (game/App/Arcade, owner 2026-12-20): set, the ride feeds this run and draws its HUD; the same
    /// run id carries the run on through the next wave, a new id starts a new run. nil: no run (the plain loop).
    var arcade: ArcadeSetup? = nil
}

/// What happens during a ride that the front end teaches from (lessons, first-session metrics). Read-only.
enum RideEvent: Equatable {
    /// The takeoff handed the wave to the player (cutscene over or skipped).
    case controlGiven
    /// A scored maneuver: judge/rules name and tier (0 small ... 3 huge). Airs come as `airLanded`.
    case maneuver(String, tier: Int)
    /// Rhythm pumping recognised (SurfCore `pump_on`).
    case pumpOn
    case airLanded
    case barrel
    /// A hollow section is close enough to ride (once a ride): the first-time slow-down tip.
    case barrelAhead
}

/// One finished wave, as the ride reports it.
struct RideSummary: Equatable {
    enum Outcome: String, Equatable { case kickedOut, wipeout, caughtInside, closeout }
    var scoreMilli: Int
    var outcome: Outcome
    /// Trick names in the order they landed.
    var tricks: [String]
    var barrel: Bool
    var barrelSeconds: Double
    /// Why the surfer fell, if they did (the ride's own outcome id).
    var wipeoutReason: String?
    var boardClass: String
}

/// What a finished wave paid (filled by the meta game: PlayerProgress today, WS03's FreeSurfSession later).
struct RidePayout: Equatable {
    var xp: Int
    var coins: Int
    var levelsGained: Int
    var newLevel: Int
    /// Streak after this wave (1 = none) and its multiplier in permille.
    var streak: Int = 1
    var multiplierPermille: Int = 1000
    var perfectTen = false
}

protocol GameHost: AnyObject {
    /// Starts a session, or, when one is running, the next wave of it.
    func start(_ config: SessionConfig)
    func pause()
    func resume()
    /// Stops riding and parks the scene behind the menus.
    func end()
    /// Once per wave, after the payout.
    var onRideFinished: ((RideSummary, RidePayout?) -> Void)? { get set }
    /// Live ride events for the front end's lessons (additive, read-only; agreed with the core gameplay lead).
    var onRideEvent: ((RideEvent) -> Void)? { get set }
    /// True while the front end drives the flow: the old title/results overlay stays hidden and ignores taps.
    var frontEndDriven: Bool { get set }
    /// An arcade run's time is up (additive, 2026-12-20): the ride holds still until the next run or the menu.
    var onArcadeOver: ((ArcadeRun) -> Void)? { get set }
}
