// A capture tape: one ride the app can play again frame for frame, for marketing footage and visual QA.
// The rules (SurfCore FreeSim) are fixed 60 Hz and integer-only, so the same wave + surfer + one input per tick gives the
// same ride every time. The drawing reads the rules' state, so with a fixed 1/60 s frame step the picture repeats too.
// Tapes come from the recorded rides (tools/capture/make-tapes.mjs) or from the player (`-recordTape YES`).
import Foundation
import SurfCore

struct CaptureTape: Codable {
    static let currentFormat = 1

    struct Expect: Codable, Equatable {
        var ticks: Int
        var outcome: String
        var scoreMilli: Int
    }

    var format = CaptureTape.currentFormat
    var name: String
    var note: String?
    /// Where the inputs came from (a fixture path, or "player" for a recording).
    var source: String?
    /// The rules version the tape was made with. A different one may ride differently.
    var rulesVersion: String
    /// The rule set a recording was played with (FreeSim.rulesStamp: the game rules version, or the reference rules
    /// with the options that were off). Absent on older tapes.
    var gameRules: String? = nil
    /// A bundled practice wave file (GameContent.practiceWaves) ...
    var waveFile: String?
    /// ... or the id of a lineup wave the player caught ...
    var waveId: String?
    /// ... or a curated composed wave (data/wave_design.json curated id), for before/after films of the wave design.
    var designWave: String? = nil
    /// "regular" or "goofy", and the way the wave runs, "left" or "right". Presentation only.
    var stance: String
    var direction: String
    /// Skill, speed, style for the rules (nil: the rules' default surfer).
    var surfer: [Int]?
    var turnLoadout: [String]?
    /// Seconds to keep filming after the ride ends.
    var tailSeconds: Double?
    var expect: Expect?
    /// "flow" for tapes made from the JavaScript-recorded rides (the older pumping); nil or "rhythm" for rhythm pumping.
    var pumping: String?
    /// One entry per tick: lean, steer (nil = no steer), tap, swipe, drag, hold, thumb (the fixture format).
    var inputs: [[Int?]]
    /// A QA scenario (SurfCore/Scenarios.swift) that makes the inputs tick by tick instead of `inputs`. Scenario tapes
    /// carry no `expect` and ride whatever the current rules do, so the same tape films a before and an after build.
    var script: ScenarioScript? = nil
    /// A founder report made into a tape (tools/founder-report/to-tape.py): the whole WaveRecord ridden and every
    /// FreeOptions field, so the film rides the reported wave on the reported rules, not a bundled wave on the reference rules.
    var waveRecord: Wave? = nil
    var rideOptions: PlaytestReport.Options? = nil

    var options: FreeOptions {
        if let o = rideOptions { return o.freeOptions().options }
        return FreeOptions(surfer: surfer.flatMap { $0.count == 3 ? SurferStats(skill: $0[0], speed: $0[1], style: $0[2]) : nil },
                    turnLoadout: turnLoadout, rhythmPump: pumping != "flow", waveLife: false)   // tapes are recorded from the reference rules
    }

    static func input(_ r: [Int?]) -> FreeInput {
        func at(_ i: Int) -> Int { i < r.count ? (r[i] ?? 0) : 0 }
        return FreeInput(lean: at(0), steer: r.count > 1 ? r[1] : nil, tap: at(2), swipe: at(3), drag: at(4), hold: at(5), thumb: at(6), brake: at(7))
    }

    static func row(_ i: FreeInput) -> [Int?] { i.brake != 0 ? [i.lean, i.steer, i.tap, i.swipe, i.drag, i.hold, i.thumb, i.brake] : [i.lean, i.steer, i.tap, i.swipe, i.drag, i.hold, i.thumb] }

    func input(at tick: Int) -> FreeInput {
        if let script, inputs.isEmpty { return script.input(at: tick) }
        return tick < inputs.count ? Self.input(inputs[tick]) : FreeInput()
    }

    // MARK: files

    /// The tapes bundled with the app (folder "tapes", from game/capture/tapes).
    static func bundled(_ name: String, bundle: Bundle = .main) -> CaptureTape? {
        let url = bundle.resourceURL?.appendingPathComponent("tapes/\(name).json")
        return url.flatMap { try? load($0) }
    }

    static func bundledNames(bundle: Bundle = .main) -> [String] {
        guard let dir = bundle.resourceURL?.appendingPathComponent("tapes"),
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return files.filter { $0.hasSuffix(".json") && $0 != "index.json" }.map { String($0.dropLast(5)) }.sorted()
    }

    static func load(_ url: URL) throws -> CaptureTape { try JSONDecoder().decode(CaptureTape.self, from: Data(contentsOf: url)) }

    func write(to url: URL) throws {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try e.encode(self).write(to: url, options: .atomic)
    }

    /// Documents/captures: recorded tapes and the replay marks the capture script reads (game/ci/capture.sh).
    static var folder: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("captures", isDirectory: true)
    }
}

extension GameContent {
    /// This content riding the tape's wave, or nil if the app does not carry it.
    func riding(tape: CaptureTape) -> GameContent? {
        if let w = tape.waveRecord { return riding(wave: w) }
        if let id = tape.designWave {
            guard let D = RideView.waveDesign, let w = WaveDesign.curated(D, id) else { return nil }
            return riding(wave: w)
        }
        if let f = tape.waveFile, practiceWaves[f] != nil { return riding(practice: f) }
        if let id = tape.waveId {
            if let f = practiceWaves.first(where: { $0.value.id == id })?.key { return riding(practice: f) }
            if let i = lineupWaves.firstIndex(where: { $0.id == id }) { return riding(lineupWave: i) }
        }
        return nil
    }

    /// The tape fields that name the wave being ridden now.
    var captureWave: (file: String?, id: String) {
        (practiceWaves.first { $0.value.id == waveId }?.key, waveId)
    }
}
