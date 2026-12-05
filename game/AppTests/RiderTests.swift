import XCTest
import SurfCore
@testable import SurfExe

/// The rider sprites: the sheet loads and recolours, settings pick the side, and the animator maps ride states to moves.
final class RiderTests: XCTestCase {
    private func sprites() throws -> RiderSprites { try RiderTimeline.sprites() }
    private func animator(_ s: RiderSprites) throws -> RiderAnimator { try RiderTimeline.animator(s) }

    func testSheetLoadsFromTheManifestAndRecoloursByPalette() throws {
        let s = try sprites()
        XCTAssertEqual([s.cellW, s.cellH], [175, 160])
        XCTAssertEqual(s.manifest.pivot, [88, 112])
        XCTAssertEqual(s.manifest.columns.count, 94)  // 55 riding, 12 lineup, then 27 for the camera pull-in
        XCTAssertEqual(s.manifest.moves.count, 22)  // 15 riding, 4 lineup, steer, air spin, finish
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
    /// With WRITE_TIMELINES=1 it also writes art/sprites/review/timelines.js for the viewer's ride reel.
    func testRecordedRidesTriggerTheMoves() throws {
        let s = try sprites(), content = try RecordedRides.content()
        var moves: [String: Int] = [:], reel: [String: [[String: Any]]] = [:]
        for ride in try RecordedRides.all() {
            let run = try RiderTimeline.run(ride, content: content, sprites: s)
            moves.merge(run.moves, uniquingKeysWith: +)
            reel[ride.name] = run.shown.map { ["tick": $0.tick, "column": $0.column, "move": $0.move] }
        }
        print("RIDER MOVES TRIGGERED:", moves.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
        for m in ["trim", "snap", "held_wrap", "cutback", "carve", "air", "floater", "pump", "bottom_turn", "takeoff", "regather_drive", "tube", "hand_drag", "wipeout_over_top", "wipeout_whitewater"] {
            XCTAssertNotNil(moves[m], "nothing in the recorded rides triggers \(m)")
        }
        if ProcessInfo.processInfo.environment["WRITE_TIMELINES"] == "1" {
            // The animator is side-blind (the drawings differ, the choice does not): one timeline serves both rows.
            let json = try JSONSerialization.data(withJSONObject: reel, options: [.sortedKeys])
            let out = RecordedRides.repo.appendingPathComponent("art/sprites/review/timelines.js")
            try ("// Written by RiderTests.testRecordedRidesTriggerTheMoves with WRITE_TIMELINES=1. Do not edit.\nwindow.TIMELINES = "
                 + String(decoding: json, as: UTF8.self) + ";\n").write(to: out, atomically: true, encoding: .utf8)
        }
    }
}
