// Founder feedback reports (internal builds only): everything needed to ride one wave again, tick for tick, plus what
// the player saw and said about it. The app writes a report when Jack shakes the phone after a ride
// (game/App/Feedback); tools/founder-report turns one into a regression fixture or a capture tape; the SurfCore test
// FounderReportTests replays every fixture in game/SurfCore/Tests/SurfCoreTests/Reports.
//
// The rules are fixed 60 Hz and integer-only, so the same rules data + the same WaveRecord + the same options + one
// input per tick give the same ride. A report therefore embeds the whole WaveRecord (not just a seed or a file name:
// composed and lineup waves have no file), every FreeOptions field, and every input the rules saw. Telemetry and camera
// samples are for people reading the report; the replay never reads them.
//
// Nothing here talks to a network. Reports leave the phone only through the share sheet, when Jack chooses to.
import Foundation

public struct PlaytestReport: Codable {
    public static let kind = "surfexe.ride-report"
    public static let currentFormat = 1
    /// Rules files whose bytes decide a ride. Their hash says whether a replay is exact or a re-ride on newer rules.
    public static let rulesFiles = ["sim.json", "section_types.json", "free.json", "trig_q10.json"]

    public var kind = PlaytestReport.kind
    public var format = PlaytestReport.currentFormat
    /// "2026-12-10T183005Z-a1b2": the time the ride started (UTC) and a short random suffix.
    public var id: String
    public var createdAt: String
    /// Jack's words, as typed on the phone.
    public var note: String = ""
    public var build: Build
    public var rules: Rules
    public var ride: Ride
    /// One row per rules tick, the capture-tape format: lean, steer (nil = none), tap, swipe, drag, hold, thumb, and brake when it is not 0.
    public var inputs: [[Int?]]
    /// Every rules event (tricks, pumps, barrel, wipeout ...), as the rules emitted them.
    public var events: [Event]
    /// About ten samples a second of what the rules and the camera were doing (for reading; not replayed).
    public var telemetry: [Sample]
    public var end: End
    /// File names of pictures shipped beside report.json in the export ("screen.png", "ride-end.png").
    public var pictures: [String] = []
    /// Filled in by whoever turns the report into a regression test (tools/founder-report/to-fixture.py).
    public var expect: Expect? = nil

    public struct Build: Codable {
        public var version: String, build: String, commit: String, configuration: String
        public var device: String, os: String
        /// Ride-affecting switches that are not FreeOptions (A/B switches, renderer, camera), name -> value.
        public var switches: [String: String]
        public init(version: String, build: String, commit: String, configuration: String, device: String, os: String, switches: [String: String] = [:]) {
            self.version = version; self.build = build; self.commit = commit; self.configuration = configuration
            self.device = device; self.os = os; self.switches = switches
        }
    }

    public struct Rules: Codable {
        /// FreeSim.rulesStamp: the game rules version, or the reference rules with the options that were off.
        public var stamp: String
        public var rulesVersion: String
        public var gameRulesVersion: String?
        /// FNV-1a 32 (hex) of each rules file's bytes, and of all of them in PlaytestReport.rulesFiles order.
        public var files: [String: String]
        public var dataHash: String
        /// FNV-1a 32 (hex) of the free-carve rules as this ride actually used them (after any board-class edit). Equal to
        /// the plain free.json's when the board class did not change the rules.
        public var effectiveFree: String
        public init(stamp: String, rulesVersion: String, gameRulesVersion: String?, files: [String: String], dataHash: String, effectiveFree: String) {
            self.stamp = stamp; self.rulesVersion = rulesVersion; self.gameRulesVersion = gameRulesVersion
            self.files = files; self.dataHash = dataHash; self.effectiveFree = effectiveFree
        }
    }

    public struct Ride: Codable {
        /// The whole WaveRecord the rules rode (its `seed` is the generator seed, when it was generated).
        public var wave: Wave
        /// Where the wave came from: "practice:newport_rep.json", "lineup:<id>", "curated:<id>", "stream", ...
        public var waveSource: String
        public var options: Options
        /// "regular"/"goofy", "left"/"right", "FS"/"BS". Presentation only: the rules ride one way.
        public var stance: String, direction: String, side: String
        public var boardClass: String
        public var boardDesign: String?
        /// "free", "career", "practice", "first-wave" ...
        public var mode: String
        /// Player settings that change what is drawn or heard (camera, haptics, ...), name -> value.
        public var settings: [String: String]
        public init(wave: Wave, waveSource: String, options: Options, stance: String, direction: String, side: String,
                    boardClass: String, boardDesign: String?, mode: String, settings: [String: String] = [:]) {
            self.wave = wave; self.waveSource = waveSource; self.options = options; self.stance = stance
            self.direction = direction; self.side = side; self.boardClass = boardClass; self.boardDesign = boardDesign
            self.mode = mode; self.settings = settings
        }
    }

    /// Every FreeOptions field, read by reflection so a new option is recorded without touching this file.
    public struct Options: Codable, Equatable {
        public var flags: [String: Bool] = [:]
        public var ints: [String: Int] = [:]
        public var surfer: [Int]? = nil
        public var turnLoadout: [String]? = nil
        /// Fields of a type this file does not know, as text (recorded, never applied).
        public var other: [String: String] = [:]
        public init() {}
    }

    public struct Event: Codable, Equatable {
        public var tick: Int, type: String
        public var name: String?, text: String?, tier: Int?, pointsMilli: Int?
        public var values: [String: Int]?
        public init(_ e: FreeEvent) {
            tick = e.tick; type = e.type
            name = e.name.isEmpty ? nil : e.name; text = e.text.isEmpty ? nil : e.text
            tier = e.tier < 0 ? nil : e.tier; pointsMilli = e.pointsMilli
            values = e.values.isEmpty ? nil : e.values
        }
    }

    /// The camera as drawn (SurfRide World.Camera, the barrel moment and slow motion). Presentation only.
    public struct CameraSample: Codable, Equatable {
        public var x: Double, y: Double, z: Double, yaw: Double, pitch: Double, focal: Double
        public var inHollow: Bool
        /// Barrel moment phase and how far the barrel view has swung in (0..1), slow-motion scale, zoom punch.
        public var barrel: String, barrelView: Double, slow: Double, zoom: Double
        public init(x: Double, y: Double, z: Double, yaw: Double, pitch: Double, focal: Double, inHollow: Bool,
                    barrel: String, barrelView: Double, slow: Double, zoom: Double) {
            self.x = x; self.y = y; self.z = z; self.yaw = yaw; self.pitch = pitch; self.focal = focal
            self.inHollow = inHollow; self.barrel = barrel; self.barrelView = barrelView; self.slow = slow; self.zoom = zoom
        }
    }

    public struct Sample: Codable, Equatable {
        public var tick: Int
        /// Board position down the line (mm), height on the face (Q10 of the face), air height (mm), heading.
        public var sMm: Int, hQ10: Int, zMm: Int, ang: Int
        /// Speed (mm/s), the rules' speed tier value, momentum reserve (0..65536), distance ahead of the foam (mm).
        public var vMmps: Int, speedQ: Int, mom: Int, aheadOfFoamMm: Int
        public var inTube: Int, mode: String, maneuver: String
        /// Pocket drive weight now (Q10), and the thumb this tick.
        public var assistW: Int, steer: Int?
        public var camera: CameraSample?
    }

    public struct End: Codable, Equatable {
        public var ticks: Int, outcome: String, scoreMilli: Int
        /// True when the ride had finished; false for a report taken mid-ride (the replay then stops at `ticks`).
        public var finished: Bool
        /// The wipeout as the player was told it ("OVER THE TOP", "CAUGHT INSIDE" ...), when there was one.
        public var wipeout: String?
        /// The rules' last state, every Int field by name.
        public var state: [String: Int]
    }

    /// What a regression test checks after replaying the inputs on the current rules. Every field is optional; an
    /// empty Expect only checks the ride replays. Written by hand when a report becomes a fixture.
    public struct Expect: Codable, Equatable {
        /// The ride must end exactly as reported (same rules data): proves the report reproduces the problem.
        public var sameAsReported: Bool?
        public var outcome: String?
        public var outcomeNot: [String]?
        public var minTicks: Int?
        public var maxTicks: Int?
        public var minScoreMilli: Int?
        /// Event types that must appear / must not appear, e.g. ["trick_scored"], ["fall"].
        public var events: [String]?
        public var noEvents: [String]?
        public var why: String?
        public init() {}
    }

    public init(id: String, createdAt: String, build: Build, rules: Rules, ride: Ride) {
        self.id = id; self.createdAt = createdAt; self.build = build; self.rules = rules; self.ride = ride
        inputs = []; events = []; telemetry = []
        end = End(ticks: 0, outcome: "riding", scoreMilli: 0, finished: false, wipeout: nil, state: [:])
    }
}

// MARK: options by reflection

extension PlaytestReport.Options {
    public init(_ o: FreeOptions) {
        self.init()
        for child in Mirror(reflecting: o).children {
            guard let key = child.label else { continue }
            switch child.value {
            case let b as Bool: flags[key] = b
            case let i as Int: ints[key] = i
            case let i as Int?: if let i { ints[key] = i } else { other[key] = "nil" }   // unset optional: recorded as unset
            case let s as SurferStats?: surfer = s.map { [$0.skill, $0.speed, $0.style] }
            case let l as [String]?: turnLoadout = l
            default: other[key] = String(describing: child.value)
            }
        }
    }

    /// The FreeOptions to replay with, and the recorded fields this build cannot set (they would make the replay
    /// differ: the fixture test fails on them rather than guess).
    public func freeOptions() -> (options: FreeOptions, unapplied: [String]) {
        var o = FreeOptions()
        var unapplied: [String] = []
        let defaults = PlaytestReport.Options(FreeOptions())
        // Reports recorded before free movement existed played without it.
        if flags["freeMovement"] == nil { o.freeMovement = false }
        for (k, v) in flags {
            switch k {
            case "rhythmPump": o.rhythmPump = v
            case "waveLife": o.waveLife = v
            case "pocketDrive": o.pocketDrive = v
            case "assistedTurns": o.assistedTurns = v
            case "stall": o.stall = v
            case "ridingZone": o.ridingZone = v
            case "assistedBarrel": o.assistedBarrel = v
            case "freeMovement": o.freeMovement = v
            default: if defaults.flags[k] != v { unapplied.append(k) }
            }
        }
        for (k, v) in ints {
            switch k {
            case "assistQ10": o.assistQ10 = v
            case "startMmps": o.startMmps = v
            case "faceTravelQ10": o.faceTravelQ10 = v
            default: if defaults.ints[k] != v { unapplied.append(k) }
            }
        }
        if let s = surfer, s.count == 3 { o.surfer = SurferStats(skill: s[0], speed: s[1], style: s[2]) }
        o.turnLoadout = turnLoadout
        unapplied += other.keys.filter { defaults.other[$0] != other[$0] }
        // A field this build knows but the report lacks (an older report) keeps its default.
        return (o, unapplied.sorted())
    }
}

// MARK: hashing the rules data

extension PlaytestReport {
    public static func fnv1a(_ data: Data) -> UInt32 {
        var h = hashInit()
        for b in data { h = (h ^ UInt32(b)) &* 16_777_619 }
        return h
    }

    static func hex(_ h: UInt32) -> String { String(format: "%08x", h) }

    /// The rules block for a ride on `sim`, hashing the rules files in `dataDir` (the app bundle or the repo's /data).
    public static func rules(for sim: FreeSim, dataDir: URL) -> Rules {
        var files: [String: String] = [:]
        var all = hashInit()
        for f in rulesFiles {
            let d = (try? Data(contentsOf: dataDir.appendingPathComponent(f))) ?? Data()
            let h = fnv1a(d)
            files[f] = hex(h)
            all = hashInt(all, Int(h))
        }
        return Rules(stamp: sim.rulesStamp, rulesVersion: sim.F.rulesVersion, gameRulesVersion: sim.F.gameRulesVersion,
                     files: files, dataHash: hex(all), effectiveFree: effectiveHash(sim.F))
    }

    /// Hash of the rules a FreeSim was built with (canonical JSON of FreeData).
    public static func effectiveHash(_ F: FreeData) -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return hex(fnv1a((try? e.encode(F)) ?? Data()))
    }

    /// Every Int field of the rules' state, by name.
    public static func stateDump(_ st: FreeState) -> [String: Int] {
        var out: [String: Int] = [:]
        for c in Mirror(reflecting: st).children { if let k = c.label, let v = c.value as? Int { out[k] = v } }
        return out
    }
}

// MARK: recording

/// Builds a report while a ride runs: the app (or a test) calls `observe` once per rules tick with the input the rules
/// saw, and `sample` once per drawn frame with the camera. Cheap enough to leave on in internal builds: one small row
/// per tick, one sample every `sampleEvery` ticks.
public final class PlaytestRecorder {
    public private(set) var report: PlaytestReport
    public var sampleEvery = 6
    private var lastSampled = -1
    private var pendingCamera: PlaytestReport.CameraSample?
    private var lastSteer: Int?

    public init(report: PlaytestReport) { self.report = report }

    /// One rules tick: the input it read and the events it emitted, with the state after it.
    public func observe(_ input: FreeInput, _ events: [FreeEvent], sim: FreeSim) {
        report.inputs.append(input.brake != 0 ? [input.lean, input.steer, input.tap, input.swipe, input.drag, input.hold, input.thumb, input.brake]
                             : [input.lean, input.steer, input.tap, input.swipe, input.drag, input.hold, input.thumb])   // brake only when used, as CaptureTape
        for e in events { report.events.append(PlaytestReport.Event(e)) }
        lastSteer = input.steer
        let st = sim.st
        if st.tick - lastSampled >= sampleEvery || st.mode == .done {
            lastSampled = st.tick
            report.telemetry.append(PlaytestReport.Sample(
                tick: st.tick, sMm: unitsToMm(st.s), hQ10: st.h, zMm: unitsToMm(st.z), ang: normAng(st.ang),
                vMmps: unitsToMm(st.v) * sim.hz, speedQ: st.speedQ, mom: st.mom, aheadOfFoamMm: unitsToMm(st.s - st.foam),
                inTube: st.inTube, mode: "\(st.mode)", maneuver: st.trName, assistW: st.assistW, steer: lastSteer,
                camera: pendingCamera))
        }
    }

    /// The camera as last drawn; attached to the next telemetry sample.
    public func camera(_ c: PlaytestReport.CameraSample) { pendingCamera = c }

    /// Closes the report with the rules' state now (finished or not).
    public func close(sim: FreeSim, wipeout: String?) -> PlaytestReport {
        report.end = PlaytestReport.End(ticks: sim.st.tick, outcome: sim.st.mode == .done ? sim.outcome : "riding",
                                    scoreMilli: sim.st.score, finished: sim.st.mode == .done, wipeout: wipeout,
                                    state: PlaytestReport.stateDump(sim.st))
        return report
    }
}

// MARK: replaying

extension PlaytestReport {
    public struct Replay {
        public let sim: FreeSim
        public let events: [Event]
        /// The recorded options this build could not apply (the replay is then not the reported ride).
        public let unapplied: [String]
        /// The rules data is byte-for-byte the data the ride was played on.
        public let sameData: Bool
        /// Same ticks, outcome, score and events as reported.
        public let matches: Bool
        /// Where the replay first parted from the report (an event that differs), or nil.
        public let firstDifference: String?
    }

    /// Rides the report's inputs on `content` (the current rules), to the reported end tick for an unfinished report
    /// or until the ride ends (plus a safety cap) for a finished one. With `boards`, a ride whose rules were edited for
    /// its board class (the recorded effective hash differs from the plain rules') is replayed on that class's rules.
    public func replay(content plain: SurfContent, dataDir: URL, boards: BoardClasses? = nil) throws -> Replay {
        let (opts, unapplied) = ride.options.freeOptions()
        var content = plain
        if PlaytestReport.effectiveHash(plain.free) != rules.effectiveFree,
           let b = boards?.classes.first(where: { $0.id == ride.boardClass }) {
            let edited = try plain.riding(b, wave: ride.wave)
            if PlaytestReport.effectiveHash(edited.free) == rules.effectiveFree { content = edited }
        }
        let sim = try FreeSim(content: content, wave: ride.wave, options: opts)
        var evs: [Event] = []
        var t = 0
        let cap = end.finished ? max(inputs.count, end.ticks) + 60 * 120 : end.ticks
        while sim.st.mode != .done && t < cap {
            let r = t < inputs.count ? inputs[t] : []
            func at(_ i: Int) -> Int { i < r.count ? (r[i] ?? 0) : 0 }
            let input = FreeInput(lean: at(0), steer: r.count > 1 ? r[1] : nil, tap: at(2), swipe: at(3), drag: at(4), hold: at(5), thumb: at(6), brake: at(7))
            evs += sim.step(input).map(Event.init)
            t += 1
        }
        let same = PlaytestReport.rules(for: sim, dataDir: dataDir).dataHash == rules.dataHash
        var diff: String? = nil
        for i in 0..<max(evs.count, events.count) where diff == nil {
            let a = i < events.count ? events[i] : nil, b = i < evs.count ? evs[i] : nil
            if a != b { diff = "event \(i): reported \(a.map { "\($0.type)(\($0.name ?? ""))@\($0.tick)" } ?? "none"), replay \(b.map { "\($0.type)(\($0.name ?? ""))@\($0.tick)" } ?? "none")" }
        }
        let endOutcome = sim.st.mode == .done ? sim.outcome : "riding"
        if diff == nil && (sim.st.tick != end.ticks || endOutcome != end.outcome || sim.st.score != end.scoreMilli) {
            diff = "end: reported \(end.ticks)/\(end.outcome)/\(end.scoreMilli), replay \(sim.st.tick)/\(endOutcome)/\(sim.st.score)"
        }
        return Replay(sim: sim, events: evs, unapplied: unapplied, sameData: same, matches: diff == nil, firstDifference: diff)
    }

    /// The failures of `expect` against a replay (empty: passes).
    public func check(_ r: Replay) -> [String] {
        guard let e = expect else { return [] }
        var bad: [String] = []
        let outcome = r.sim.st.mode == .done ? r.sim.outcome : "riding"
        if e.sameAsReported == true && !r.matches { bad.append("does not replay as reported: \(r.firstDifference ?? "?")") }
        if let o = e.outcome, o != outcome { bad.append("outcome \(outcome), expected \(o)") }
        if let no = e.outcomeNot, no.contains(outcome) { bad.append("outcome \(outcome) is one of \(no)") }
        if let m = e.minTicks, r.sim.st.tick < m { bad.append("ended at tick \(r.sim.st.tick) < \(m)") }
        if let m = e.maxTicks, r.sim.st.tick > m { bad.append("ended at tick \(r.sim.st.tick) > \(m)") }
        if let m = e.minScoreMilli, r.sim.st.score < m { bad.append("score \(r.sim.st.score) < \(m)") }
        let types = Set(r.events.map(\.type))
        for t in e.events ?? [] where !types.contains(t) { bad.append("no \(t) event") }
        for t in e.noEvents ?? [] where types.contains(t) { bad.append("has a \(t) event") }
        return bad
    }

    // MARK: files

    public static func load(_ url: URL) throws -> PlaytestReport { try JSONDecoder().decode(PlaytestReport.self, from: Data(contentsOf: url)) }

    public func encoded(pretty: Bool = false) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted] : [.sortedKeys]
        return try e.encode(self)
    }
}
