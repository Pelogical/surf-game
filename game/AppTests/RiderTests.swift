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
        XCTAssertEqual(s.manifest.columns.count, 114)  // 55 riding, 12 lineup, 27 for the camera pull-in, 20 barrel camera
        XCTAssertEqual(s.manifest.moves.count, 29)  // 15 riding, 4 lineup, steer, air spin, finish, 4 barrel camera, 3 barrel falls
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
        // From trim the trick enters through its bridge, then whip, pause, drive and back to trim.
        XCTAssertEqual(seen, ["trim", "trim__snap_whip", "snap_whip", "snap_whip__snap_pause", "snap_pause", "snap_pause__C", "C", "C__trim", "trim"])
    }

    func testHeldPosesBreatheAndWipeoutsFollowTheirProgress() throws {
        var a = try animator(try sprites())
        var s = RideSnapshot()
        s.inTube = true
        var cols = Set<String>()
        for t in 0..<120 { s.tubeT = t; cols.insert(a.update(s, events: [], dt: 1 / 60.0).column) }
        XCTAssertEqual(cols, ["trim", "trim__tubecam_enter", "tubecam_enter", "tubecam_enter__tubecam_hold", "tubecam_hold", "tubecam_hold__breathe"],
                       "from trim into the barrel crouch through its bridge, then the held loop (seen from behind)")
        // High and low off the sweet line, with hysteresis; back through the hold in between.
        var line: [String] = []
        for (k, off) in [0.6, 0.6, 0.3, 0.1, -0.6, -0.6, 0.0].enumerated() {
            s.tubeOffset = off
            for t in 0..<30 { s.tubeT = 200 + k * 30 + t; let c = a.update(s, events: [], dt: 1 / 60.0).column; if line.last != c { line.append(c) } }
        }
        XCTAssertTrue(line.contains("tubecam_high") && line.contains("tubecam_low"), "\(line)")
        XCTAssertFalse(zip(line, line.dropFirst()).contains { ($0.hasPrefix("tubecam_high") && $1.hasPrefix("tubecam_low")) || ($0.hasPrefix("tubecam_low") && $1.hasPrefix("tubecam_high")) },
                       "high to low passes the hold: \(line)")
        // A fall in the barrel: its own drawing while the scene holds the wipeout back, then the white water.
        var c = try animator(try sprites())
        s = RideSnapshot(); s.mode = .done; s.outcome = "fall_tube"
        var g = c.update(s, events: [FreeEvent(type: "tube_fall", tick: 0, text: "high")], dt: 1 / 60.0)
        for _ in 0..<6 { g = c.update(s, events: [], dt: 1 / 60.0) }
        XCTAssertEqual(g.move, "wipeout_tube_high")
        for _ in 0..<30 { g = c.update(s, events: [], dt: 1 / 60.0) }
        XCTAssertEqual(g.column, "tubecam_fall_high__after")
        for _ in 0..<4 { g = c.update(s, events: [], dt: 1 / 60.0, wipeProgress: 0.1) }
        XCTAssertEqual(g.move, "wipeout_whitewater")
        s = RideSnapshot(); s.mode = .done; s.outcome = "foam"
        var f = a.update(s, events: [], dt: 1 / 60.0, wipeProgress: 0)
        for _ in 0..<3 { f = a.update(s, events: [], dt: 1 / 60.0, wipeProgress: 0) }
        XCTAssertEqual(f.column, "wipe_ww_bucked")
        for _ in 0..<30 { f = a.update(s, events: [], dt: 1 / 60.0, wipeProgress: 0.99) }
        XCTAssertEqual(f.column, "wipe_ww_popout__after")
        var b = try animator(try sprites())
        s.outcome = "fall_lip"
        for _ in 0..<4 { f = b.update(s, events: [], dt: 1 / 60.0, wipeProgress: 0.5) }
        XCTAssertEqual(f.move, "wipeout_over_top")
    }

    /// Every recorded ride in tests/fixtures/free, through the rules and the animator: which moves something triggers.
    /// With WRITE_TIMELINES=1 it also writes art/sprites/review/timelines.js for the viewer's ride reel.
    func testRecordedRidesTriggerTheMoves() throws {
        let s = try sprites(), content = try RecordedRides.content()
        var moves: [String: Int] = [:], reel: [String: [[Any]]] = [:]
        for ride in try RecordedRides.all() {
            let run = try RiderTimeline.run(ride, content: content, sprites: s)
            moves.merge(run.moves, uniquingKeysWith: +)
            // Runs, not ticks: [column, move, ticks shown].
            var runs: [[Any]] = []
            for s in run.shown {
                if let last = runs.last, last[0] as? String == s.column, last[1] as? String == s.move { runs[runs.count - 1][2] = (last[2] as! Int) + 1 }
                else { runs.append([s.column, s.move, 1]) }
            }
            reel[ride.name] = runs
        }
        print("RIDER MOVES TRIGGERED:", moves.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
        // Brief 6.2: the 15 riding moves, steering and the finish. No recorded ride shows a spin (spins are not wired:
        // brief 5.4), so air_spin is not in the list.
        // Sprint A: in the barrel the rider is drawn from behind (tube_cam...), and each barrel fall has its own drawing.
        for m in ["trim", "snap", "held_wrap", "cutback", "carve", "air", "floater", "pump", "bottom_turn", "takeoff", "regather_drive", "hand_drag", "wipeout_over_top", "wipeout_whitewater", "steer", "finish",
                  "tube_cam", "tube_cam_exit", "wipeout_tube_high", "wipeout_tube_low", "wipeout_tube_foam"] {
            XCTAssertNotNil(moves[m], "nothing in the recorded rides triggers \(m)")
        }
        if ProcessInfo.processInfo.environment["WRITE_TIMELINES"] == "1" {
            // The animator is side-blind (the drawings differ, the choice does not): one timeline serves both rows.
            // Each ride is a list of runs: [column, move, ticks].
            let json = try JSONSerialization.data(withJSONObject: reel, options: [.sortedKeys])
            let out = RecordedRides.repo.appendingPathComponent("art/sprites/review/timelines.js")
            try ("// Written by RiderTests.testRecordedRidesTriggerTheMoves with WRITE_TIMELINES=1. Do not edit.\nwindow.TIMELINES = "
                 + String(decoding: json, as: UTF8.self) + ";\n").write(to: out, atomically: true, encoding: .utf8)
        }
    }

    /// Brief 6.3: no hard cuts and no flicker in any recorded ride, on either side.
    func testNoHardCutsInRecordedRides() throws {
        let s = try sprites(), content = try RecordedRides.content()
        var meter = CutMeter(manifest: s.manifest)
        for ride in try RecordedRides.all() {
            let run = try RiderTimeline.run(ride, content: content, sprites: s)
            // The animator never sees the side (FS and BS share column names and choices), so one run is both sides.
            meter.measure(run.shown)
        }
        print("CUT METER:", meter.report)
        XCTAssertEqual(meter.cuts.values.reduce(0, +), 0, "hard cuts")
        XCTAssertEqual(meter.flickers.values.reduce(0, +), 0, "flickers")
    }
}
