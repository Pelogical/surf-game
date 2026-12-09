// The recorded rides in tests/fixtures/free, as the app tests replay them: each case's wave, options and per-tick inputs.
import Foundation
import SurfCore
@testable import SurfExe

enum RecordedRides {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..").standardized

    struct Ride {
        let name: String
        let wave: Wave
        let options: FreeOptions
        let inputs: [FreeInput]
    }

    static func content() throws -> SurfContent { try SurfContent(dataDir: repo.appendingPathComponent("data")) }

    static func all() throws -> [Ride] {
        let index = try JSONSerialization.jsonObject(with: Data(contentsOf: repo.appendingPathComponent("tests/fixtures/free/index.json"))) as! [String: Any]
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        return try (index["cases"] as! [String]).map { name in
            let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
            let wave = try SurfContent.loadWave(repo.appendingPathComponent(fx["wave"] as! String))
            var options = FreeOptions(rhythmPump: false, waveLife: false)   // recorded from the JS reference rules (flow pumping, no wave life)
            if let l = (fx["opts"] as? [String: Any])?["loadout"] as? [String: Any] { options.turnLoadout = l["turn"] as? [String] }
            let inputs = (fx["inputs"] as! [[Any]]).map { rec in
                FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                          drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
            }
            return Ride(name: name, wave: wave, options: options, inputs: inputs)
        }
    }
}

/// What the rider shows, tick by tick, when a recorded ride runs through the rules and the animator.
enum RiderTimeline {
    struct Shown { let tick: Int; let column: String; let move: String }

    static func sprites() throws -> RiderSprites {
        let look = try GameContent(bundle: .main).presentation.rider
        return try RiderSprites(directory: Bundle.main.resourceURL!, variant: look.variant, ramps: look.ramps)
    }

    static func animator(_ s: RiderSprites) throws -> RiderAnimator {
        let content = try GameContent(bundle: .main)
        return RiderAnimator(manifest: s.manifest, config: .init(content))
    }

    /// The ride, then the end of it: a wipeout for its whole length, or the finish hold.
    static func run(_ ride: RecordedRides.Ride, content: SurfContent, sprites s: RiderSprites) throws -> (shown: [Shown], outcome: String, moves: [String: Int]) {
        let presentation = try GameContent(bundle: .main).presentation
        let sim = try FreeSim(content: content, wave: ride.wave, options: ride.options)
        var a = try animator(s)
        a.startRide(popUp: true)
        // The barrel's moment runs alongside as in GameScene (sprint A): the rider is drawn from behind while the barrel
        // camera is up, and a fall in the barrel plays its own drawing before the white-water wipeout.
        var moment = BarrelMoment(look: presentation.barrel)
        var shown: [Shown] = [], moves: [String: Int] = [:]
        func show(_ f: RiderFrame) { shown.append(Shown(tick: shown.count, column: f.column, move: f.move)); moves[f.move, default: 0] += 1 }
        func feed(_ ev: [FreeEvent]) {
            for e in ev {
                switch e.type {
                case "tube_entered": moment.entered()
                case "tube_exited": moment.exited(points: e.pointsMilli ?? 0)
                case "tube_fall": moment.fell(reason: e.text, lost: e.values["lostMilli"] ?? 0)
                default: break
                }
            }
            _ = moment.advance(1 / 60.0)
            a.barrelView = moment.view > 0.5
        }
        for inp in ride.inputs {
            let ev = sim.step(inp)
            feed(ev)
            show(a.update(RideSnapshot(sim), events: ev, dt: 1 / 60.0))
            if sim.st.mode == .done { break }
        }
        if sim.st.mode == .done {
            while sim.outcome == "fall_tube" && !moment.fallOver {
                feed([])
                show(a.update(RideSnapshot(sim), events: [], dt: 1 / 60.0))
            }
            if let kind = Wipeout.kind(for: sim.outcome) {
                var w = Wipeout(kind: kind, tuning: presentation)
                while w.progress < 1 {
                    _ = w.advance(1 / 60.0)
                    show(a.update(RideSnapshot(sim), events: [], dt: 1 / 60.0, wipeProgress: w.progress))
                }
            } else {
                for _ in 0..<(presentation.finish.durationMs * 60 / 1000) { show(a.update(RideSnapshot(sim), events: [], dt: 1 / 60.0)) }
            }
        }
        return (shown, sim.outcome, moves)
    }
}

/// Brief 6.3: the definition of smooth. Every change of drawing must be one the rules below allow, and no drawing
/// shows for fewer than 3 ticks.
struct CutMeter {
    let manifest: SpriteManifest
    var cuts: [String: Int] = [:]           // "A > B" -> count
    var flickers: [String: Int] = [:]       // column shown < 3 ticks -> count
    var changes = 0

    init(manifest: SpriteManifest) { self.manifest = manifest }

    private func adjacent(_ a: String, _ b: String) -> Bool {
        for (_, m) in manifest.moves {
            for i in 0..<(m.frames.count - 1) where (m.frames[i] == a && m.frames[i + 1] == b) || (m.frames[i] == b && m.frames[i + 1] == a) { return true }
            if let h = m.held, h.loop.contains(a), h.loop.contains(b) { return true }
        }
        return false
    }
    private func inbetween(_ x: String, _ y: String) -> Bool {
        let p = x.components(separatedBy: "__")
        return p.count == 2 && (p[0] == y || p[1] == y)
    }
    private func steering(_ c: String) -> Bool {
        ["trim", "steer_up", "steer_down", "trim__steer_up", "trim__steer_down", "steer_up__breathe", "steer_down__breathe"].contains(c)
    }

    func allowed(_ a: String, _ b: String, next c: String?) -> Bool {
        if adjacent(a, b) { return true }                                                   // 1
        if inbetween(a, b) || inbetween(b, a) { return true }                               // 2
        let bridges = manifest.bridges ?? [:]
        if let c = c, bridges[c] == b { return true }                                       // 3
        if bridges[b] == a { return true }
        if manifest.moves.filter({ $0.key.hasPrefix("wipeout") }).contains(where: { $0.value.frames.first == b }) { return true } // 4
        if manifest.moves.values.contains(where: { $0.frames.last == a }) && steering(b) { return true }   // 5
        return false
    }

    mutating func measure(_ shown: [RiderTimeline.Shown]) {
        var runs: [(column: String, length: Int)] = []
        for s in shown {
            if runs.last?.column == s.column { runs[runs.count - 1].length += 1 } else { runs.append((s.column, 1)) }
        }
        for i in 0..<runs.count {
            if i < runs.count - 1 && runs[i].length < 3 { flickers[runs[i].column, default: 0] += 1 }
            guard i > 0 else { continue }
            changes += 1
            let a = runs[i - 1].column, b = runs[i].column, c = i + 1 < runs.count ? runs[i + 1].column : nil
            if !allowed(a, b, next: c) { cuts["\(a) > \(b)", default: 0] += 1 }
        }
    }

    var report: String {
        let rows = cuts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { "  \($0.value)\t\($0.key)" }
        let fl = flickers.sorted { $0.value > $1.value }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        return "changes \(changes), hard cuts \(cuts.values.reduce(0, +)), flickers \(flickers.values.reduce(0, +))\n" + rows.joined(separator: "\n") + "\n  flickers: " + fl
    }
}
