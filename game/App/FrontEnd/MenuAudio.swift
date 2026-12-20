// Menu sound, music and haptics from the art workstream's production set (art/production/audio, art/production/haptics).
// Levels come from the front end's settings (sounds 0...10, music 0...10, haptics on/off) times the bus gains in
// audio/audio.json. Anything missing from the bundle is skipped silently: the menus never wait on audio.
import AVFoundation
import CoreHaptics
import Foundation
import UIKit

/// Gameplay uses the same service (WS05: one shared audio and haptics service, keyed off audio.json / haptics.json).
typealias SurfAudio = MenuAudio

final class MenuAudio {
    /// Loops the ride turned on (setLoops), so leaving the water can stop them.
    fileprivate var rideLoops = Set<String>()
    static let shared = MenuAudio()

    enum Cue: String {
        case tap = "ui_tap", back = "ui_back", confirm = "ui_confirm", error = "ui_error", toggle = "ui_toggle", swipe = "ui_swipe"
        case coins = "coin_pickup", purchase, levelUp = "level_up", medal, unlock
        case streakUp = "streak_up", streakBreak = "streak_break", scorePop = "score_pop"
        case packShake = "pack_shake", packTear = "pack_tear", trophy = "trophy_fanfare"
        case revealCommon = "reveal_common", revealUncommon = "reveal_uncommon", revealRare = "reveal_rare"
        case revealEpic = "reveal_epic", revealLegendary = "reveal_legendary"

        /// The matching haptic pattern in haptics/, if there is one.
        var haptic: String? {
            switch self {
            case .tap: return "ui_tap"
            case .confirm, .purchase: return "ui_confirm"
            case .error: return "ui_error"
            case .coins: return "coin"
            case .levelUp: return "level_up"
            case .medal, .unlock: return "medal"
            case .streakUp: return "streak_up"
            case .streakBreak: return "streak_break"
            case .packShake: return "pack_shake"
            case .packTear: return "pack_tear"
            case .trophy: return "trophy"
            case .revealCommon, .revealUncommon, .revealRare, .revealEpic, .revealLegendary: return rawValue
            default: return nil
            }
        }
    }

    enum Track: String { case title = "music_title", menu = "music_menu", session = "music_session", contest = "music_contest" }

    /// 0...1 from the settings sliders.
    var soundLevel: Float = 1
    var musicLevel: Float = 0.8
    var hapticsOn = true

    private var buses: [String: Float] = ["music": 0.55, "ui": 0.7, "sfx": 1, "ambience": 0.6]
    /// Each sfx id's bus and file, from audio.json.
    private var sfx: [String: (file: String, bus: String)] = [:]
    private var loops: [String: AVAudioPlayer] = [:]
    private var players: [String: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?
    private var playing: Track?
    private var engine: CHHapticEngine?
    private var patterns: [String: CHHapticPattern] = [:]
    private var lastPlayed: [String: TimeInterval] = [:]

    private init() {
        if let url = Bundle.main.url(forResource: "audio", withExtension: "json", subdirectory: "audio"),
           let data = try? Data(contentsOf: url),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let b = root["buses"] as? [String: Double] {
            for (k, v) in b { buses[k] = Float(v) }
            for (id, v) in (root["sfx"] as? [String: [String: Any]]) ?? [:] {
                if let f = v["file"] as? String { sfx[id] = (f, v["bus"] as? String ?? "sfx") }
            }
        }
        // Menu sounds mix with other audio and respect the silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        // A call, Siri or another app's audio stops our players; bring the music and the beds back afterwards
        // (launch review 2026-12-20: they used to stay silent until the next screen change).
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let type = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            if type == .ended { self?.resumeAfterInterruption() }
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.resumeAfterInterruption()
        }
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
        }
    }

    func apply(sounds: Int, music level: Int, haptics: Bool) {
        soundLevel = Float(max(0, min(10, sounds))) / 10
        musicLevel = Float(max(0, min(10, level))) / 10
        hapticsOn = haptics
        music?.volume = musicLevel * (buses["music"] ?? 0.55) * (playing == .session ? 0.5 : 1)
        if musicLevel == 0 { music?.stop(); music = nil; playing = nil }
    }

    // MARK: sound

    func play(_ cue: Cue) {
        play(named: cue.rawValue, gain: 1)
        if let h = cue.haptic { haptic(h) }
        // Music ducks under the biggest moments.
        if cue == .revealLegendary || cue == .trophy { duck(seconds: 2.5) }
    }

    /// Any sfx id from audio.json, on its bus. A sound can't stack on itself faster than 20 a second. Each id has a
    /// few voices, so a second spray or landing rings over the tail of the first instead of cutting it off, and `rate`
    /// (0.5...2) shifts pitch a little so repeats are not identical.
    func play(named id: String, gain: Float = 1, rate: Float = 1) {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastPlayed[id], now - last < 0.05 { return }
        lastPlayed[id] = now
        guard soundLevel > 0, let p = voice(id) else { return }
        p.volume = soundLevel * (buses[sfx[id]?.bus ?? "ui"] ?? 1) * gain
        p.rate = max(0.5, min(2, rate))
        p.currentTime = 0
        p.play()
    }

    /// A looping bed (ocean, rail hiss, barrel roar). Loops are seamless by wraparound.
    func startLoop(_ id: String, gain: Float = 1) {
        if let p = loops[id] { p.volume = soundLevel * (buses[sfx[id]?.bus ?? "ambience"] ?? 0.6) * gain; return }
        guard soundLevel > 0, let u = fileURL(id), let p = try? AVAudioPlayer(contentsOf: u) else { return }
        p.numberOfLoops = -1
        p.volume = soundLevel * (buses[sfx[id]?.bus ?? "ambience"] ?? 0.6) * gain
        if !heldForIntro { p.play() }
        loops[id] = p
    }

    func stopLoop(_ id: String, fade: TimeInterval = 0.3) {
        guard let p = loops.removeValue(forKey: id) else { return }
        p.setVolume(0, fadeDuration: fade)
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.05) { p.stop() }
    }

    private func fileURL(_ id: String) -> URL? {
        if let f = sfx[id]?.file {
            let parts = f.split(separator: "/").map(String.init)
            let name = (parts.last ?? id) as NSString
            let dir = (["audio"] + parts.dropLast()).joined(separator: "/")
            if let u = Bundle.main.url(forResource: name.deletingPathExtension, withExtension: name.pathExtension, subdirectory: dir) { return u }
        }
        return Bundle.main.url(forResource: id, withExtension: "caf", subdirectory: "audio/sfx")
    }

    private func player(_ id: String) -> AVAudioPlayer? {
        if let p = players[id] { return p }
        guard let u = fileURL(id), let p = try? AVAudioPlayer(contentsOf: u) else { return nil }
        p.enableRate = true
        p.prepareToPlay()
        players[id] = p
        return p
    }

    /// Voices per sound id: the first is `player(id)`, the rest are made on demand.
    private static let voicesPerSound = 3
    private var extraVoices: [String: [AVAudioPlayer]] = [:]
    /// A free voice for `id`, else the one that started longest ago.
    private func voice(_ id: String) -> AVAudioPlayer? {
        guard let first = player(id) else { return nil }
        var all = [first] + (extraVoices[id] ?? [])
        if let free = all.first(where: { !$0.isPlaying }) { return free }
        if all.count < Self.voicesPerSound, let u = fileURL(id), let p = try? AVAudioPlayer(contentsOf: u) {
            p.enableRate = true
            p.prepareToPlay()
            extraVoices[id, default: []].append(p)
            return p
        }
        all.sort { $0.currentTime > $1.currentTime }
        return all.first
    }

    private func duck(seconds: TimeInterval) {
        guard let m = music else { return }
        let full = m.volume
        m.setVolume(full * 0.5, fadeDuration: 0.15)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, self.music === m else { return }
            m.setVolume(full, fadeDuration: 0.5)
        }
    }

    // MARK: music

    func stopMusic(fade: TimeInterval = 0.4) { playMusic(nil) }

    func playMusic(_ track: Track?) {
        guard track != playing else { return }
        music?.setVolume(0, fadeDuration: 0.4)
        let old = music
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { old?.stop() }
        music = nil
        playing = track
        guard let t = track, musicLevel > 0,
              let url = Bundle.main.url(forResource: t.rawValue, withExtension: "m4a", subdirectory: "audio/music"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.numberOfLoops = -1
        p.volume = 0
        if !heldForIntro { p.play() }
        // Free Surf music sits low under the ocean (audio.json: "optional, default low").
        p.setVolume(musicLevel * (buses["music"] ?? 0.55) * (t == .session ? 0.5 : 1), fadeDuration: 0.6)
        music = p
    }

    /// Plays again whatever was playing before an interruption or a trip to the background, unless the intro holds it.
    func resumeAfterInterruption() {
        try? AVAudioSession.sharedInstance().setActive(true)
        guard !heldForIntro else { return }
        if let m = music, !m.isPlaying { m.play() }
        for p in loops.values where !p.isPlaying { p.play() }
    }

    /// The studio intro has its own soundtrack: menu music and beds wait, silent, until it ends.
    private(set) var heldForIntro = false
    func holdForIntro(_ hold: Bool) {
        heldForIntro = hold
        if hold { music?.pause(); loops.values.forEach { $0.pause() } }
        else { resumeAfterInterruption() }
    }

    /// A one-shot over the music (contest win).
    func stinger() {
        guard musicLevel > 0, let url = Bundle.main.url(forResource: "stinger_victory", withExtension: "m4a", subdirectory: "audio/music"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.volume = musicLevel * (buses["music"] ?? 0.55)
        p.play()
        players["stinger_victory"] = p
    }

    // MARK: haptics

    /// A haptic pattern from haptics/, its strength scaled by `intensity` (0...1, HapticIntensityControl) so one
    /// pattern serves a small turn and a big one.
    func haptic(_ name: String, intensity: Float = 1) {
        guard hapticsOn, let engine = engine else { return }
        let pattern: CHHapticPattern
        if let p = patterns[name] { pattern = p }
        else {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ahap", subdirectory: "haptics"),
                  let p = try? CHHapticPattern(contentsOf: url) else { return }
            patterns[name] = p
            pattern = p
        }
        do {
            try engine.start()
            let player = try engine.makePlayer(with: pattern)
            if intensity < 0.999 {
                try player.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: max(0, min(1, intensity)), relativeTime: 0)],
                                          atTime: CHHapticTimeImmediate)
            }
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {}
    }
}

// The ride's sounds and haptics (App/Ride/RideCues.swift) play through the same buses and settings as the menus.
extension MenuAudio: CueSink {
    func play(_ cue: RideCue) {
        switch cue {
        case .sfx(let id, let gain, let rate): play(named: id, gain: Float(gain), rate: Float(rate))
        case .haptic(let name, let intensity): haptic(name, intensity: Float(intensity))
        }
    }

    /// Called every frame while riding: each loop follows its level, and goes quiet below a whisper.
    func setLoops(_ levels: [String: Double]) {
        for (id, level) in levels {
            if level > 0.02 { startLoop(id, gain: Float(level)); rideLoops.insert(id) }
            else if rideLoops.contains(id) { stopLoop(id, fade: 0.25); rideLoops.remove(id) }
        }
    }

    /// The barrel muffles the music too (0 open ... 1 covered); 1 is the full session level.
    func setCover(_ covered: Double) {
        guard let m = music, playing == .session || playing == .contest else { return }
        let full = musicLevel * (buses["music"] ?? 0.55) * (playing == .session ? 0.5 : 1)
        m.volume = full * Float(1 - 0.65 * max(0, min(1, covered)))
    }

    /// Out of the water: the ride's beds stop (the menu keeps its own ocean).
    func stopRideLoops() {
        for id in rideLoops where id != "ocean_ambience_loop" { stopLoop(id, fade: 0.4) }
        rideLoops = []
    }
}

