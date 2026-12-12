// What the ride sounds and feels like: maps rules events, lineup events and the rider's state to the production
// sound ids (art/production/audio/audio.json) and haptic patterns (art/production/haptics/haptics.json `events`).
// Pure mapping, no audio code, so it is unit-tested; the front end's shared audio service plays it through CueSink.
import Foundation
import SurfCore

enum RideCue: Equatable {
    /// A sound at `gain`, played at `rate` (a small wobble so repeats are not identical).
    case sfx(String, gain: Double, rate: Double = 1)
    /// A haptic pattern, its intensity scaled 0...1 (HapticIntensityControl).
    case haptic(String, intensity: Double = 1)
}

/// Plays cues. WS02's SurfAudio (FrontEnd/MenuAudio.swift) conforms where it lives.
protocol CueSink: AnyObject {
    func play(_ cue: RideCue)
    /// Loops that follow the rider's state (ambience, white water, barrel roar, rail hiss), each 0...1.
    func setLoops(_ levels: [String: Double])
    /// How covered the rider is by the barrel, 0...1 (the music closes in with the ambience).
    func setCover(_ covered: Double)
    /// The player's haptics setting.
    var hapticsOn: Bool { get }
}

enum RideCues {
    static let strokes = ["paddle_stroke_1", "paddle_stroke_2", "paddle_stroke_3"]

    /// One rules event. `air` says the scored trick was an air (the trick_scored event looks the same).
    static func cues(for e: FreeEvent, air: Bool) -> [RideCue] {
        switch e.type {
        case "trick_scored":
            if air { return [.sfx("landing", gain: 0.9), .haptic("air_land_clean")] }
            if e.name == "floater" { return [] }
            let tier = max(0, min(3, e.tier))
            if e.name.contains("carve") { return [.sfx(tier >= 2 ? "carve_spray_large" : "carve_spray_medium", gain: 0.8), .haptic("power_carve")] }
            if e.name == "snap" { return [.sfx("snap", gain: 1), .haptic("snap_hit")] }
            let spray = ["carve_spray_small", "carve_spray_medium", "carve_spray_large", "carve_spray_large"][tier]
            return [.sfx(spray, gain: 0.7 + 0.1 * Double(tier)), .haptic("turn_end_t\(tier)")]
        case "trick_started" where e.name == "floater":
            return [.sfx("floater_slide", gain: 0.8), .haptic("floater")]
        case "air_started": return [.sfx("air_whoosh", gain: 0.9), .haptic("air_takeoff")]
        case "pump": return [.sfx("pump", gain: 0.5), .haptic("pump")]
        // Rhythm pumping: one soft cue per cycle, on the down-pump's drive, only once pumping is recognised.
        case "pump_stroke" where e.values["on"] == 1 && e.values["bottom"] == 1: return [.sfx("pump", gain: 0.3), .haptic("pump")]
        case "tube_entered": return [.haptic("barrel_pull_in")]
        case "tube_exited": return [.sfx("barrel_exit_spit", gain: 1), .haptic("barrel_exit_spit")]
        case "tube_fall": return [.sfx("wave_crash_large", gain: 1), .haptic("barrel_lip_hit")]
        case "fell": return [.sfx("wipeout", gain: 1), .haptic(e.text.contains("foam") ? "wipeout_whitewater" : "wipeout_over_top")]
        default: return []
        }
    }

    /// One lineup event; `stroke` counts strokes so the three stroke sounds alternate.
    static func cues(for e: CatchLineup.Event, stroke: Int) -> [RideCue] {
        switch e {
        case .stroke, .committed: return [.sfx(strokes[stroke % strokes.count], gain: 0.7), .haptic("paddle_stroke")]
        case .caught: return [.haptic("wave_catch")]
        case .popped: return [.sfx("popup", gain: 0.9), .haptic("popup")]
        case .overTheFalls: return [.sfx("wave_crash_large", gain: 1), .haptic("wipeout_over_top")]
        case .missed, .early: return [.sfx("wave_crash_small", gain: 0.6)]
        default: return []
        }
    }

    /// Loop levels from the ride: the ocean always, white water as the foam closes in, the barrel roar while covered,
    /// rail hiss with speed on the face.
    /// Inside the barrel (`covered` 0...1, eased by the caller) the open ocean and white water drop away and a muffled
    /// ocean and the roar take over; coming out, the open sound returns. Rail hiss follows speed, louder through a
    /// committed turn and with the momentum reserve, so trimming, building speed and hitting a section sound different.
    /// `depth` 0...1 (FreeSim.tubeView depthQ10, eased): deeper, the roar builds and the open ocean is further away.
    static func loops(_ st: FreeState, riding: Bool, vCapMmps: Int, covered: Double = -1, depth: Double = 0) -> [String: Double] {
        var l: [String: Double] = ["ocean_ambience_loop": 0.6]
        guard riding else { l["ocean_muffled_loop"] = 0; return l }
        let c = covered >= 0 ? max(0, min(1, covered)) : (st.inTube != 0 ? 1 : 0)
        let foamM = Double(unitsToMm(st.s - st.foam)) / 1000
        let d = max(0, min(1, depth))
        l["ocean_ambience_loop"] = 0.6 * (1 - (0.75 + 0.2 * d) * c)
        l["ocean_muffled_loop"] = (0.6 + 0.25 * d) * c
        l["whitewater_loop"] = max(0, min(1, 1 - (foamM - 1.5) / 8)) * 0.8 * (1 - 0.6 * c)
        l["barrel_roar_loop"] = (0.75 + 0.25 * d) * c
        let speed = max(0, min(1, Double(st.v) / Double(max(1, vCapMmps))))
        let turning: Double = st.mode == .move ? 1 : 0, mom = Double(max(0, min(65536, st.mom))) / 65536
        l["rail_hiss_loop"] = st.mode == .air ? 0 : speed * (0.45 + 0.2 * turning + 0.15 * mom) * (1 - c)
        return l
    }

    /// Every sound and pattern id the cues can name, checked against the production manifests by a test.
    static var allSfx: Set<String> {
        Set<String>(["landing", "carve_spray_small", "carve_spray_medium", "carve_spray_large", "snap", "floater_slide", "air_whoosh", "pump",
         "barrel_exit_spit", "wave_crash_large", "wave_crash_small", "wipeout", "popup", "ocean_ambience_loop", "whitewater_loop",
         "barrel_roar_loop", "rail_hiss_loop", "ocean_muffled_loop"]).union(strokes)
    }
    static var allHaptics: Set<String> {
        ["air_land_clean", "power_carve", "snap_hit", "turn_end_t0", "turn_end_t1", "turn_end_t2", "turn_end_t3", "floater", "air_takeoff",
         "pump", "barrel_pull_in", "barrel_exit_spit", "barrel_lip_hit", "wipeout_whitewater", "wipeout_over_top", "paddle_stroke",
         "wave_catch", "popup"]
    }
}
