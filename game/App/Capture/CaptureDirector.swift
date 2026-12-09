// Capture mode: plays a tape back through the real game (rules, drawing, camera, audio) at a fixed 1/60 s step, or
// records the player's rides as tapes. GameScene asks it a few questions each frame; everything else lives here.
//
// Launch arguments (Xcode scheme or `simctl launch`):
//   -captureTape NAME      play the bundled tape NAME (game/capture/tapes) straight away, skipping the menus
//   -captureTape all       play every bundled tape in turn
//   -captureLoop YES       start the tape again when it ends (an attract loop on a phone stand)
//   -recordTape YES        save each ride the player surfs as a tape in Documents/captures
//   -captureWaveLife YES   replay with wave life on (data/free.json waveLife): same inputs, today's physics. Tapes were
//                          recorded on the reference rules, so they ride differently by design (a before/after pair).
// During a replay the thumb does nothing. Replays write Documents/captures/NAME.marks.json with the wall-clock time the
// first tick was drawn and the time the tail ended, so game/ci/capture.sh can cut the screen recording to the ride.
import Foundation
import SurfCore

final class CaptureDirector {
    enum Mode: Equatable { case off, replay, record }

    let mode: Mode
    let loop: Bool
    /// Replays use the reference rules the tapes were recorded on, unless -captureWaveLife YES.
    var waveLife = false
    private var queue: [CaptureTape]
    private(set) var tape: CaptureTape?
    /// Ticks fed from the tape so far, and frames since the ride ended.
    private(set) var cursor = 0
    private var tail = 0.0
    private(set) var phase = "idle"        // idle, waiting, riding, tail, done
    private(set) var finished: [String] = []
    private var started: Date?
    private var warnings: [String] = []
    /// Tapes that did not ride as promised (rules version or end state differ), across the whole run.
    private(set) var warned: [String] = []
    /// What the player's current ride is doing, for -recordTape.
    private var recording: CaptureTape?

    init(mode: Mode, tapes: [CaptureTape], loop: Bool = false) {
        self.mode = mode
        self.loop = loop
        queue = tapes
        if mode == .replay { next() }
    }

    static func fromLaunch(_ d: UserDefaults = .standard, bundle: Bundle = .main) -> CaptureDirector {
        let loop = d.bool(forKey: "captureLoop")
        if let name = d.string(forKey: "captureTape"), !name.isEmpty {
            let names = name == "all" ? CaptureTape.bundledNames(bundle: bundle) : name.split(separator: ",").map(String.init)
            let tapes = names.compactMap { CaptureTape.bundled($0, bundle: bundle) }
            let director = CaptureDirector(mode: tapes.isEmpty ? .off : .replay, tapes: tapes, loop: loop)
            director.waveLife = d.bool(forKey: "captureWaveLife")
            return director
        }
        return CaptureDirector(mode: d.bool(forKey: "recordTape") ? .record : .off, tapes: [])
    }

    var replaying: Bool { mode == .replay && tape != nil && phase != "done" }

    private func next() {
        cursor = 0; tail = 0; started = nil
        if queue.isEmpty { tape = nil; phase = "done"; return }
        tape = queue.removeFirst()
        phase = "waiting"
    }

    // MARK: questions from the scene

    /// The frame step to run: exactly one rules tick per frame while replaying, so the footage never depends on the
    /// device's frame timing. Unchanged otherwise.
    func frameStep(_ real: Double) -> Double { replaying ? 1.0 / 60.0 : real }

    /// Whether the scene should start the tape's ride now (the menus are up and a tape is waiting).
    var wantsRide: Bool { replaying && phase == "waiting" }

    /// The scene started the ride: what to ride and how to film it. Checks the rules version.
    func rideStarting(rulesVersion: String) -> CaptureTape? {
        guard replaying, let t = tape else { return nil }
        if t.script == nil && t.rulesVersion != rulesVersion { warnings.append("rules \(t.rulesVersion) != \(rulesVersion)") }
        phase = "riding"
        return t
    }

    /// The tape's input for the next rules tick (nil when not replaying: the thumb decides).
    func nextInput() -> FreeInput? {
        guard replaying, phase == "riding" || phase == "tail", let t = tape else { return nil }
        if started == nil { started = Date() }
        defer { cursor += 1 }
        return t.input(at: cursor)
    }

    /// Once per frame after the rules ran.
    func frame(_ dt: Double, rideFinished: Bool, sim: FreeSim) {
        guard replaying, let t = tape else { return }
        if phase == "riding" && rideFinished {
            phase = "tail"
            if !waveLife, let e = t.expect, e.ticks != sim.st.tick || e.outcome != sim.outcome || e.scoreMilli != sim.st.score {
                warnings.append("expected \(e.ticks)/\(e.outcome)/\(e.scoreMilli), rode \(sim.st.tick)/\(sim.outcome)/\(sim.st.score)")
            }
        }
        if phase == "tail" {
            tail += dt
            if tail >= (t.tailSeconds ?? 1.0) { endTape(sim) }
        }
    }

    private func endTape(_ sim: FreeSim) {
        guard let t = tape else { return }
        let marks: [String: Any] = [
            "name": t.name, "start": started?.timeIntervalSince1970 ?? 0, "end": Date().timeIntervalSince1970,
            "ticks": sim.st.tick, "outcome": sim.outcome, "scoreMilli": sim.st.score, "warnings": warnings,
        ]
        if let dir = CaptureTape.folder, let data = try? JSONSerialization.data(withJSONObject: marks, options: [.sortedKeys]) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: dir.appendingPathComponent("\(t.name).marks.json"), options: .atomic)
        }
        finished.append(t.name)
        if !warnings.isEmpty { warned.append(t.name) }
        if loop { queue.append(t) }
        warnings = []
        next()
        // A finished queue stays on its last frame; the scene keeps drawing it until the script stops recording.
    }

    // MARK: recording the player

    func playerRideStarted(content: GameContent, settings: Settings, options: FreeOptions) {
        guard mode == .record else { return }
        let w = content.captureWave
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "")
        recording = CaptureTape(name: "ride-\(stamp)", note: nil, source: "player", rulesVersion: content.surf.free.rulesVersion,
                                waveFile: w.file, waveId: w.id, stance: settings.stance.rawValue, direction: settings.wave.rawValue,
                                surfer: options.surfer.map { [$0.skill, $0.speed, $0.style] }, turnLoadout: options.turnLoadout,
                                tailSeconds: 1.0, expect: nil, inputs: [])
        recording?.gameRules = (try? FreeSim(content: content.surf, wave: content.wave, options: options))?.rulesStamp
    }

    /// Every rules tick, with the input the rules saw.
    func observe(_ sample: FreeInput) {
        guard mode == .record, recording != nil else { return }
        recording!.inputs.append(CaptureTape.row(sample))
    }

    func playerRideEnded(sim: FreeSim) {
        guard mode == .record, var r = recording else { return }
        recording = nil
        r.expect = .init(ticks: sim.st.tick, outcome: sim.outcome, scoreMilli: sim.st.score)
        if let dir = CaptureTape.folder { try? r.write(to: dir.appendingPathComponent(r.name + ".json")) }
        finished.append(r.name)
    }

    /// For the UI tests and the capture script: capture=MODE;ctape=NAME;cphase=...;ctick=N;cdone=a,b;cwarn=N.
    var state: String {
        "capture=\(mode);ctape=\(tape?.name ?? "");cphase=\(phase);ctick=\(cursor);cdone=\(finished.joined(separator: ","));cwarn=\(warned.count + (warnings.isEmpty ? 0 : 1))"
    }
}
