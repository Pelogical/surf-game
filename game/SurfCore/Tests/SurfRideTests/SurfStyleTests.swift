// Surf Style (SurfStyle.swift, data/surf_style.json): the library's rules and the overlay's guarantees.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class SurfStyleTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()
    static func library() throws -> StyleLibrary { try StyleLibrary.load(repo.appendingPathComponent("data/surf_style.json")) }

    /// Writes looping preview frames for every move when RIDE_SNAPSHOTS names a folder (tools/surf-style/sheet.py
    /// turns them into clips and the collection sheet).
    func testPreviewFrames() throws {
        guard let d = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS"], !d.isEmpty else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let only = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS_ONLY"] ?? ""
        let dir = URL(fileURLWithPath: d).appendingPathComponent("surf_style")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let lib = try Self.library()
        for m in lib.moves where only.isEmpty || m.id.contains(only) || "surf_style".contains(only) {
            for fs in [true, false] {
                if (m.slot == .topTurnFS || m.slot == .barrelFS) && !fs { continue }
                if (m.slot == .topTurnBS || m.slot == .barrelBS) && fs { continue }
                var pv = StylePreview()
                pv.frontside = fs
                let n = max(12, Int((m.seconds * 20).rounded()))   // 20 fps, real time
                // one pass to settle the pose smoothing, then the frames
                for i in 0..<n { _ = pv.pose(m.slot, m, t: Double(i) * m.seconds / Double(n)) }
                for i in 0..<n {
                    let px = pv.frame(m.slot, m, t: Double(i) * m.seconds / Double(n))
                    let png = PNG.encode(rgba: px, w: StylePreview.size, h: StylePreview.size)
                    try png.write(to: dir.appendingPathComponent(String(format: "%@_%@_%02d.png", m.id, fs ? "fs" : "bs", i)))
                }
            }
        }
    }

    /// The same ride through the real rules, drawn twice: standard moves and a showcase loadout (frames for the
    /// before/after clip). Written only when RIDE_SNAPSHOTS is set.
    func testInWaveCompareFrames() throws {
        guard let d = ProcessInfo.processInfo.environment["RIDE_SNAPSHOTS"], !d.isEmpty else { throw XCTSkip("RIDE_SNAPSHOTS not set") }
        let dir = URL(fileURLWithPath: d).appendingPathComponent("surf_style_wave")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        let lib = try Self.library()
        let show: [String] = ["cruise_stalk", "pump_windmill", "bt_drag", "tt_fs_layback", "carve_rail_lay", "air_method"]
        for (tag, ids) in [("standard", [String]()), ("styled", show)] {
            var lo = SurfStyleLoadout()
            for s in StyleSlot.allCases { lo.moves[s] = lib.moves(in: s).first(where: \.isDefault) }
            for id in ids { if let m = lib.move(id) { lo.moves[m.slot] = m } }
            let sim = try FreeSim(content: content, wave: wave)
            let sc = RideScene(); sc.surfStyle = lo
            var ad = RideAdapter(); var flicked = false; var n = 0
            for t in 0..<520 where sim.st.mode != .done {
                var inp = FreeInput(steer: 0, thumb: 1)
                if t >= 60 && t < 300 { inp.steer = Int((16 * sin(Double.pi * Double(t - 60) / 18)).rounded()) }
                if t >= 300 && t < 330 { inp.steer = 90 }
                if t >= 330 { inp.steer = -70 }
                if t >= 330 && !flicked && sim.st.h >= 560 && normAng(sim.st.ang) >= 40 { inp.swipe = 2; flicked = true }
                _ = sim.step(inp)
                if t % 2 == 1 {
                    ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: false, barrelAhead: false, fell: false, fallT: 0, to: sc, dt: 2.0 / 60)
                    sc.frame(dt: 2.0 / 60, body: ad.body)
                    if t >= 40 {
                        n += 1
                        let png = PNG.encode(rgba: sc.world.buf, w: World.W, h: World.H)
                        try png.write(to: dir.appendingPathComponent(String(format: "%@_%04d.png", tag, n)))
                    }
                }
            }
        }
    }

    static let gameplayWords = ["speed", "grip", "turnRate", "boost", "baseMilli", "scoreMilli", "gravity", "drag", "pocket", "momentum", "timing"]

    /// The library's shape: every slot has one standard move (no keys, common, owned from the start) and at least two
    /// to earn; ids are unique; rarities, unlocks and statuses are known; nothing that reads like a gameplay number.
    func testLibraryRules() throws {
        let url = Self.repo.appendingPathComponent("data/surf_style.json")
        let lib = try Self.library()
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let rarities = Set((raw["rarities"] as! [[String: Any]]).map { $0["id"] as! String })
        let metrics = Set((raw["metrics"] as! [String: String]).keys)
        let slotStatus = Dictionary(uniqueKeysWithValues: (raw["slots"] as! [[String: Any]]).map { ($0["id"] as! String, $0["status"] as! String) })
        XCTAssertEqual(Set(slotStatus.keys), Set(StyleSlot.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(lib.moves.map(\.id)).count, lib.moves.count, "ids are unique")
        for slot in StyleSlot.allCases {
            let ms = lib.moves(in: slot)
            XCTAssertEqual(ms.filter(\.isDefault).count, 1, "\(slot) has one standard move")
            XCTAssertGreaterThanOrEqual(ms.count, 3, "\(slot) has at least two moves to earn")
        }
        for m in raw["moves"] as! [[String: Any]] {
            let id = m["id"] as! String
            XCTAssertTrue(rarities.contains(m["rarity"] as! String), id)
            XCTAssertEqual(m["status"] as? String, slotStatus[m["slot"] as! String], id)
            let u = m["unlock"] as! [String: Any], type = u["type"] as! String
            XCTAssertTrue(["start", "count", "feat"].contains(type), id)
            if type != "start" {
                let metric = u["metric"] as! String
                let known = metrics.contains(metric) || metrics.contains { $0.hasSuffix("<family>") || $0.hasSuffix("<class>") ? metric.hasPrefix($0.components(separatedBy: "<")[0]) : false }
                XCTAssertTrue(known, "\(id) unlock metric \(metric)")
                XCTAssertNotNil(u["label"] as? String, id)
            }
            if (m["keys"] as! [Any]).isEmpty && m["clip"] == nil { XCTAssertEqual(type, "start", "\(id): standard moves are owned from the start") }
            let text = String(data: try JSONSerialization.data(withJSONObject: m["keys"]!), encoding: .utf8)!
            for w in Self.gameplayWords { XCTAssertFalse(text.contains("\"\(w)"), "\(id) keys mention \(w)") }
        }
        // starting surfer: every slot's standard plus at least two expressive moves within the first rides
        let early = (raw["moves"] as! [[String: Any]]).filter {
            let u = $0["unlock"] as! [String: Any]
            return !($0["keys"] as! [Any]).isEmpty && (u["type"] as! String) == "count" && (u["count"] as! Int) <= 5
        }
        XCTAssertGreaterThanOrEqual(early.count, 3, "new players unlock something within their first few waves")
    }

    /// Body joints that make the silhouette (not the hands): hips, knees, chest, head.
    static func body(_ p: RigPose) -> [V3] {
        let j = Rig.skeleton(p)
        return [j.P, j.kF, j.kB, j.N, j.H, j.sF, j.sB]
    }

    func sides(_ m: StyleMove) -> [Bool] {
        switch m.slot {
        case .topTurnFS, .barrelFS: return [true]
        case .topTurnBS, .barrelBS: return [false]
        default: return [true, false]
        }
    }

    func track(_ m: StyleMove?, slot: StyleSlot, fs: Bool, seconds: Double) -> [RigPose] {
        var pv = StylePreview(); pv.frontside = fs
        let n = 24
        for i in 0..<n { _ = pv.pose(slot, m, t: Double(i) * seconds / Double(n)) }
        return (0..<n).map { pv.pose(slot, m, t: Double($0) * seconds / Double(n)).0 }
    }

    /// Owner rule: "Do not simply reuse one animation with minor arm-position changes and call it a new maneuver."
    /// Every move must move the body (hips, knees, chest, head) clearly away from its slot's standard somewhere in its
    /// pass, and away from every other move in the slot.
    func testEveryMoveIsItsOwnSilhouette() throws {
        let lib = try Self.library()
        func dist(_ a: [RigPose], _ b: [RigPose]) -> Double {
            var best = 0.0
            for (x, y) in zip(a, b) {
                let ja = Self.body(x), jb = Self.body(y)
                best = max(best, zip(ja, jb).map { len($0 - $1) }.reduce(0, +) / Double(ja.count))
            }
            return best
        }
        for slot in StyleSlot.allCases {
            let ms = lib.moves(in: slot)
            guard let std = ms.first(where: \.isDefault) else { continue }
            for fs in sides(std) {
                let base = track(std, slot: slot, fs: fs, seconds: std.seconds)
                var tracks: [(String, [RigPose])] = []
                for m in ms where !m.isDefault {
                    let t = track(m, slot: slot, fs: fs, seconds: std.seconds)
                    let d = dist(t, base)
                    XCTAssertGreaterThan(d, 0.05, "\(m.id) (\(fs ? "fs" : "bs")) is too close to \(std.id): \(d)")
                    tracks.append((m.id, t))
                }
                for i in tracks.indices { for j in tracks.indices where j > i {
                    let d = dist(tracks[i].1, tracks[j].1)
                    XCTAssertGreaterThan(d, 0.04, "\(tracks[i].0) vs \(tracks[j].0) (\(fs ? "fs" : "bs")): \(d)")
                } }
            }
        }
    }

    /// Valid board contact: in every frame of every move both ankles reach their feet on the deck (the IK never runs
    /// out of leg), and feet only move on longboard moves, and never off the deck.
    func testFeetStayOnTheDeck() throws {
        let lib = try Self.library()
        for m in lib.moves {
            for fs in sides(m) {
                for p in track(m, slot: m.slot, fs: fs, seconds: m.seconds) {
                    let j = Rig.skeleton(p)
                    let fa = p.fa ?? V3(0.23, 0, 0.035), ba = p.ba ?? V3(-0.27, 0, 0.035)
                    XCTAssertLessThan(len(j.aF - fa), 0.002, "\(m.id): front foot lifts off")
                    XCTAssertLessThan(len(j.aB - ba), 0.002, "\(m.id): back foot lifts off")
                    XCTAssertEqual(fa.z, 0.035, accuracy: 1e-9); XCTAssertEqual(ba.z, 0.035, accuracy: 1e-9)
                    if m.slot != .longboard {
                        XCTAssertEqual(fa.x, 0.23, accuracy: 0.05, m.id); XCTAssertEqual(ba.x, -0.27, accuracy: 0.05, m.id)
                    }
                    XCTAssertLessThan(abs(fa.x - ba.x), 0.8, m.id)
                    // feet never stand on each other: apart along the board, or side by side across the stringer (cross-step)
                    XCTAssertTrue(abs(fa.x - ba.x) > 0.08 || abs(fa.y - ba.y) > 0.07, "\(m.id): feet overlap")
                }
            }
        }
    }

    /// A ride through the real rules with every rare-or-better move equipped: the rules' state is identical tick for
    /// tick to the same ride with no Surf Style (style can't buy speed, line or score), the overlay plays in the slots
    /// the ride passes through, and an empty loadout or all-standard loadout draws exactly the old pixels.
    func testStyleNeverTouchesTheRules() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        let lib = try Self.library()
        var fancy = SurfStyleLoadout(), standard = SurfStyleLoadout()
        for s in StyleSlot.allCases {
            let ms = lib.moves(in: s)
            fancy.moves[s] = ms.last { $0.rarity == "rare" || $0.rarity == "epic" || $0.rarity == "legendary" } ?? ms.last
            standard.moves[s] = ms.first(where: \.isDefault)
        }
        func ride(_ lo: SurfStyleLoadout?) throws -> (states: [String], slots: Set<StyleSlot>, pixels: [UInt8], poses: [RigPose]) {
            let sim = try FreeSim(content: content, wave: wave)
            let sc = RideScene(); sc.surfStyle = lo
            var ad = RideAdapter()
            var states: [String] = [], slots = Set<StyleSlot>(), poses: [RigPose] = []
            var flicked = false
            for t in 0..<520 where sim.st.mode != .done {
                var inp = FreeInput(steer: 0, thumb: 1)
                if t >= 60 && t < 300 { inp.steer = Int((16 * sin(Double.pi * Double(t - 60) / 18)).rounded()) }
                if t >= 300 && t < 330 { inp.steer = 90 }
                if t >= 330 { inp.steer = -70 }
                if t >= 330 && !flicked && sim.st.h >= 560 && normAng(sim.st.ang) >= 40 { inp.swipe = 2; flicked = true }
                _ = sim.step(inp)
                states.append("\(sim.st.s) \(sim.st.hF) \(sim.st.v) \(sim.st.ang) \(sim.st.mode) \(sim.st.trName) \(sim.st.mom)")
                if t % 2 == 1 {
                    ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: false, barrelAhead: false, fell: false, fallT: 0, to: sc, dt: 2.0 / 60)
                    if let m = ad.body.style { slots.insert(m.slot) }
                    sc.frame(dt: 2.0 / 60, body: ad.body)
                    poses.append(sc.lastPose)
                }
            }
            return (states, slots, sc.world.buf, poses)
        }
        let plain = try ride(nil), styled = try ride(fancy), std = try ride(standard)
        XCTAssertEqual(plain.states, styled.states, "the rules ride the same with any Surf Style")
        XCTAssertTrue(plain.slots.isEmpty)
        for s in [StyleSlot.cruise, .pump] { XCTAssertTrue(styled.slots.contains(s), "the ride reaches \(s): \(styled.slots)") }
        XCTAssertTrue(styled.slots.contains(.topTurnFS) || styled.slots.contains(.carve) || styled.slots.contains(.bottomTurn), "\(styled.slots)")
        XCTAssertEqual(plain.pixels, std.pixels, "standard moves draw the old riding pose exactly")
        XCTAssertNotEqual(plain.poses, styled.poses, "equipped moves change the drawn body")
        for p in styled.poses {
            let j = Rig.skeleton(p)
            XCTAssertLessThan(len(j.aF - (p.fa ?? V3(0.23, 0, 0.035))), 0.002)
            XCTAssertLessThan(len(j.aB - (p.ba ?? V3(-0.27, 0, 0.035))), 0.002)
        }
    }
}
