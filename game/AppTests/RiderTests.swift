import XCTest
import SurfCore
@testable import SurfExe

/// The rider sprites: the sheet loads and recolours, settings pick the side, and the animator maps ride states to moves.
final class RiderTests: XCTestCase {
    private static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..").standardized

    private func sprites() throws -> RiderSprites {
        let look = try GameContent(bundle: .main).presentation.rider
        return try RiderSprites(directory: Bundle.main.resourceURL!, variant: look.variant, ramps: look.ramps)
    }

    private func animator(_ s: RiderSprites) throws -> RiderAnimator {
        let content = try GameContent(bundle: .main), free = content.surf.free
        var codes: [Int: String] = [:]
        for (name, t) in free.tricks { codes[t.code] = name == "turn" ? "snap" : name }
        return RiderAnimator(moves: s.manifest.moves, config: .init(
            timingMs: content.presentation.rider.timingMs, trickCodes: codes, boostTicks: free.animations.boostMs * 60 / 1000,
            floaterRideTicks: free.floater.rideTicks, floaterDropTicks: free.floater.dropTicks))
    }

    func testSheetLoadsFromTheManifestAndRecoloursByPalette() throws {
        let s = try sprites()
        XCTAssertEqual([s.cellW, s.cellH], [175, 160])
        XCTAssertEqual(s.manifest.pivot, [88, 112])
        XCTAssertEqual(s.manifest.columns.count, 67)  // 55 riding, then 12 lineup
        XCTAssertEqual(s.manifest.moves.count, 19)  // 15 riding, 4 lineup
        // Every frame of every move is a column on the sheet and has pixels in both rows.
        for (_, m) in s.manifest.moves {
            XCTAssertEqual(m.frames.count, m.kinds.count)
            for f in m.frames {
                XCTAssertTrue(s.manifest.columns.contains(f), f)
                for side in ["FS", "BS"] { XCTAssertNotNil(s.image(side: side, column: f), "\(side) \(f)") }
            }
        }
        // A cell has the board under the pivot, and its skin colour comes from the ramp.
        XCTAssertNotEqual(s.index(side: "BS", column: "trim", x: 88, y: 112), 0)
        let other = try RiderSprites(directory: Bundle.main.resourceURL!, variant: "mop_shorts-long", ramps: ["skin": ["#000010", "#000020", "#000030"]])
        XCTAssertEqual(other.palette[1], 0x0000_10FF)
        XCTAssertEqual(s.anchor.x, 88.5 / 175, accuracy: 1e-9)
    }

    func testStanceAndWaveGiveTheSideAndTheMirror() {
        var set = Settings()
        let cases: [(Settings.Stance, Settings.Direction, String, Bool)] =
            [(.goofy, .left, "FS", false), (.regular, .left, "BS", false), (.regular, .right, "FS", true), (.goofy, .right, "BS", true)]
        for (stance, wave, side, mirrored) in cases {
            set.stance = stance; set.wave = wave
            XCTAssertEqual(set.side, side); XCTAssertEqual(set.mirrored, mirrored)
        }
        let d = UserDefaults(suiteName: "rider-tests")!
        d.removePersistentDomain(forName: "rider-tests")
        XCTAssertEqual(Settings.load(d), Settings())
        set.practice = true
        set.save(d)
        XCTAssertEqual(Settings.load(d), set)
    }

    func testATrickPlaysWhipPauseDriveFromTheRulesCounters() throws {
        var a = try animator(try sprites())
        var s = RideSnapshot()
        s.mode = .move; s.trKind = 2; s.trSwing = 24; s.trDur = 36
        var seen: [String] = []
        for t in 0...36 {
            s.trT = t
            let f = a.update(s, events: [], dt: 1 / 60.0)
            if seen.last != f.column { seen.append(f.column) }
        }
        s.mode = .ride
        for d in stride(from: 18, through: 0, by: -1) {
            s.driveT = d
            let f = a.update(s, events: [], dt: 1 / 60.0)
            if seen.last != f.column { seen.append(f.column) }
        }
        for _ in 0..<30 { let f = a.update(s, events: [], dt: 1 / 60.0); if seen.last != f.column { seen.append(f.column) } }
        XCTAssertEqual(seen, ["snap_whip", "snap_whip__snap_pause", "snap_pause", "snap_pause__C", "C", "C__trim", "trim"])
    }

    func testHeldPosesBreatheAndWipeoutsFollowTheirProgress() throws {
        var a = try animator(try sprites())
        var s = RideSnapshot()
        s.inTube = true
        var cols = Set<String>()
        for _ in 0..<120 { cols.insert(a.update(s, events: [], dt: 1 / 60.0).column) }
        XCTAssertEqual(cols, ["tube", "tube__breathe"])
        s = RideSnapshot(); s.mode = .done; s.outcome = "foam"
        XCTAssertEqual(a.update(s, events: [], dt: 0, wipeProgress: 0).column, "wipe_ww_bucked")
        XCTAssertEqual(a.update(s, events: [], dt: 0, wipeProgress: 0.99).column, "wipe_ww_popout__after")
        s.outcome = "fall_lip"
        XCTAssertEqual(a.update(s, events: [], dt: 0, wipeProgress: 0.5).move, "wipeout_over_top")
    }

    /// Every recorded ride in tests/fixtures/free, through the rules and the animator: which moves something triggers.
    func testRecordedRidesTriggerTheMoves() throws {
        let s = try sprites()
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let index = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/index.json"))) as! [String: Any]
        var moves: [String: Int] = [:]
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        for name in index["cases"] as! [String] {
            let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
            let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
            var options = FreeOptions()
            if let l = (fx["opts"] as? [String: Any])?["loadout"] as? [String: Any] { options.turnLoadout = l["turn"] as? [String] }
            let sim = try FreeSim(content: content, wave: wave, options: options)
            var a = try animator(s)
            a.startRide(popUp: true)
            for rec in fx["inputs"] as! [[Any]] {
                let steer: Int? = rec[1] is NSNull ? nil : int(rec[1])
                let ev = sim.step(FreeInput(lean: int(rec[0]), steer: steer, tap: int(rec[2]), swipe: int(rec[3]), drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6])))
                moves[a.update(RideSnapshot(sim), events: ev, dt: 1 / 60.0).move, default: 0] += 1
                if sim.st.mode == .done {
                    for k in 0...10 { moves[a.update(RideSnapshot(sim), events: [], dt: 0.1, wipeProgress: Double(k) / 10).move, default: 0] += 1 }
                    break
                }
            }
        }
        print("RIDER MOVES TRIGGERED:", moves.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
        for m in ["trim", "snap", "held_wrap", "cutback", "carve", "air", "floater", "pump", "bottom_turn", "takeoff", "regather_drive", "tube", "hand_drag", "wipeout_over_top", "wipeout_whitewater"] {
            XCTAssertNotNil(moves[m], "nothing in the recorded rides triggers \(m)")
        }
    }
}
