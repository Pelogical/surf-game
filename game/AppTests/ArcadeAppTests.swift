import XCTest
import SurfCore
import SurfFrontEnd
@testable import SurfExe

/// The arcade run in the app (owner 2026-12-20, game/App/Arcade): the ride's own SurfCore events drive the HUD's
/// numbers, the clock is the rules' ticks, and what lasts between runs is saved. Automated (simulator unit tests).
final class ArcadeAppTests: XCTestCase {
    private func ev(_ type: String, name: String = "", points: Int? = nil, text: String = "", values: [String: Int] = [:]) -> FreeEvent {
        FreeEvent(type: type, tick: 0, name: name, pointsMilli: points, text: text, values: values)
    }

    /// The standard run, with goals the script cannot finish, so its events are only points, multipliers and drops.
    private static var quietConfig: ArcadeConfig {
        var c = ArcadeConfig.standard
        c.goals = ["score_4000", "mult_5", "clean_15"].compactMap { id in c.goals.first { $0.id == id } }.map { g in
            var g = g; g.minStars = nil; return g
        }
        return c
    }

    private func newRide(seed: UInt64 = 7) -> ArcadeRide {
        ArcadeRide(setup: ArcadeSetup(runId: 1, seed: seed, totalStars: 0, done: []), config: Self.quietConfig, hz: 60)
    }

    /// A scripted ride: idle, two moves (the second steps to x2), the combo timing out, a barrel, a wipeout, the end.
    private func script(_ ride: inout ArcadeRide) -> [[ArcadeEvent]] {
        var out: [[ArcadeEvent]] = []
        for _ in 0..<60 { out.append(ride.tick([])) }
        out.append(ride.tick([ev("trick_scored", name: "snap", points: 900)]))
        out.append(ride.tick([ev("trick_scored", name: "cutback", points: 1200)]))
        for _ in 0..<220 { out.append(ride.tick([])) }
        out.append(ride.tick([ev("tube_exited", points: 4000, values: ["clean": 1, "ticks": 120])]))
        out.append(ride.tick([ev("wave_finished", text: "fall_lip", values: ["scoreMilli": 0])]))
        return out
    }

    func testAScriptedRideDrivesTheHUDNumbers() {
        var ride = newRide()
        XCTAssertEqual(ride.run.goals.map(\.id).sorted(), ["clean_15", "mult_5", "score_4000"])
        XCTAssertEqual(ride.hud.timeLeftMs, 60_000)
        XCTAssertEqual(ride.hud.clock, "1:00")
        for _ in 0..<60 { ride.tick([]) }
        XCTAssertEqual(ride.nowMs, 1_000, "the clock is the rules' ticks: 60 ticks are one second")
        XCTAssertEqual(ride.hud.timeLeftMs, 59_000)
        XCTAssertEqual(ride.hud.clock, "0:59")
        XCTAssertEqual(ride.hud.score, 0)
        XCTAssertEqual(ride.hud.multiplier, 1)

        let snap = ride.tick([ev("trick_scored", name: "snap", points: 900)])
        XCTAssertEqual(snap, [.points(90, multiplier: 1, trick: "snap", combo: 1)], "900 rules milli pay 90 at x1")
        let cut = ride.tick([ev("trick_scored", name: "cutback", points: 1200)])
        XCTAssertEqual(cut, [.multiplierUp(2), .points(240, multiplier: 2, trick: "cutback", combo: 2)])
        XCTAssertEqual(ride.hud.score, 330)
        XCTAssertEqual(ride.hud.multiplier, 2)
        XCTAssertGreaterThan(ride.hud.comboMeter, 0.95, "the combo meter is full just after a move")

        var dropped: [ArcadeEvent] = []
        for _ in 0..<220 { dropped += ride.tick([]) }
        XCTAssertEqual(dropped, [.comboDropped(.timeout, moves: 2)], "3.5 s without a move drops the combo")
        XCTAssertEqual(ride.hud.multiplier, 1)
        XCTAssertEqual(ride.hud.comboMeter, 0)

        // A barrel ridden out for 2 s: 150 + 2 x 100, counted as two moves, so x2. A passive barrel pays nothing.
        XCTAssertEqual(ride.tick([ev("tube_exited", points: 0, values: ["clean": 1, "ticks": 300, "passive": 1])]), [])
        let barrel = ride.tick([ev("tube_exited", points: 4000, values: ["clean": 1, "ticks": 120])])
        XCTAssertEqual(barrel, [.multiplierUp(2), .points(700, multiplier: 2, trick: "barrel", combo: 2)])
        XCTAssertEqual(ride.hud.score, 1_030)

        // A wave that ends clean costs nothing; one that ends in a fall drops the combo and takes 3 s off the clock.
        let before = ride.hud.timeLeftMs
        XCTAssertEqual(ride.tick([ev("wave_finished", text: "completed")]), [])
        let wipe = ride.tick([ev("wave_finished", text: "fall_lip")])
        XCTAssertEqual(wipe, [.comboDropped(.wipeout, moves: 2)])
        XCTAssertEqual(ride.hud.timeLeftMs, 60_000 - 3_000 - ride.nowMs)
        XCTAssertLessThan(ride.hud.timeLeftMs, before - 3_000 + 1)
        XCTAssertEqual(ride.run.score, 1_030, "a wipeout never takes points away")

        // Ride on until the time is up: one runOver, then nothing more.
        var last: [ArcadeEvent] = []
        while !ride.over { last = ride.tick([]) }
        XCTAssertEqual(last.last, .runOver(finalScore: 1_030))
        XCTAssertEqual(ride.nowMs, 57_000)
        XCTAssertEqual(ride.hud.timeLeftMs, 0)
        XCTAssertEqual(ride.hud.clock, "0:00")
        XCTAssertTrue(ride.hud.over)
        XCTAssertEqual(ride.tick([ev("trick_scored", name: "snap", points: 900)]), [], "nothing counts once the run is over")
        XCTAssertEqual(ride.hud.score, 1_030)
    }

    /// The same ride gives the same run: score, clock, events and goals (the arcade layer replays with the ride).
    func testTheSameRideGivesTheSameRun() {
        var a = newRide(seed: 42), b = newRide(seed: 42)
        XCTAssertEqual(script(&a), script(&b))
        XCTAssertEqual(a.hud, b.hud)
        XCTAssertEqual(a.run, b.run)
    }

    func testTheProfileKeepsBestStarsGoalsAndBoards() throws {
        let c = ArcadeConfig.standard
        let pick = ["score_800", "mult_2", "snap_3"].compactMap { id in c.goals.first { $0.id == id } }
        XCTAssertEqual(pick.count, 3)
        var run = ArcadeRun(goals: pick, config: c)
        for (i, t) in ["snap", "cutback", "snap", "carve", "snap"].enumerated() {
            run.landed(trick: t, pointsMilli: 3_000, atMs: 1_000 * (i + 1))
        }
        run.advance(toMs: 60_000)
        XCTAssertTrue(run.isOver)
        XCTAssertEqual(Set(run.completedGoals), ["score_800", "mult_2", "snap_3"])

        let store = MemoryStore()
        var p = ArcadeProfile.load(store)
        XCTAssertEqual(p, ArcadeProfile())
        let r = p.record(run)
        XCTAssertEqual(r.score, run.score)
        XCTAssertTrue(r.newBest)
        XCTAssertEqual(r.starsEarned, 3)
        XCTAssertEqual(r.totalStars, 3)
        XCTAssertEqual(r.newBoards, ["fish"], "3 stars open the fish; the starter shortboard is never news")
        XCTAssertEqual(r.nextUnlock, ArcadeConfig.Unlock(board: "longboard", stars: 7))
        p.save(store)

        // A worse run keeps the best; its setup skips goals already done.
        var q = ArcadeProfile.load(store)
        XCTAssertEqual(q, p)
        var small = ArcadeRun(goals: [pick[0]], config: c)
        small.landed(trick: "snap", pointsMilli: 900, atMs: 100)
        small.advance(toMs: 60_000)
        let r2 = q.record(small)
        XCTAssertFalse(r2.newBest)
        XCTAssertEqual(r2.best, run.score)
        XCTAssertEqual(r2.newBoards, [])
        XCTAssertEqual(q.runs, 2)
        let setup = q.setup(runId: 9, seed: 1)
        XCTAssertEqual(setup.totalStars, 3)
        XCTAssertEqual(setup.done, ["score_800", "mult_2", "snap_3"])

        // An older save without later fields still loads.
        store.set(#"{"best": 500}"#.data(using: .utf8), for: ArcadeProfile.key)
        let old = ArcadeProfile.load(store)
        XCTAssertEqual(old.best, 500)
        XCTAssertEqual(old.totalStars, 0)
        XCTAssertEqual(old.done, [])
    }

    func testTheBundledConfigIsTheStandardAndArcadeSecondsShortensIt() throws {
        let suite = "ArcadeAppTests.defaults"
        let d = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        XCTAssertEqual(ArcadeConfig.bundled(.main, defaults: d), ArcadeConfig.standard, "data/arcade.json is in the app bundle")
        d.set(8, forKey: "arcadeSeconds")
        XCTAssertEqual(ArcadeConfig.bundled(.main, defaults: d).runSeconds, 8)
        // On with the side view, off with `-arcade NO` or the behind view.
        XCTAssertTrue(ArcadeConfig.wanted(sideView: true, defaults: d))
        XCTAssertFalse(ArcadeConfig.wanted(sideView: false, defaults: d))
        d.set(false, forKey: "arcade")
        XCTAssertFalse(ArcadeConfig.wanted(sideView: true, defaults: d))
    }

    /// The punch is presentation only and settles to exactly nothing, so the ride's pixels go back on their grid.
    func testThePunchSettlesToNothing() {
        var p = ArcadePunch()
        XCTAssertEqual(p.offset, .zero)
        p.hit(points: 400, big: true)
        p.advance(1 / 60)
        XCTAssertGreaterThan(p.zoom, 0)
        XCTAssertGreaterThan(p.shake, 0)
        for _ in 0..<60 { p.advance(1 / 60) }
        XCTAssertEqual(p.offset, .zero)
        XCTAssertEqual(p.zoom, 0)
        XCTAssertEqual(p.shake, 0)
    }

    /// The HUD node takes a run's numbers without touching the run.
    func testTheHUDDrawsARunWithoutChangingIt() {
        var ride = newRide()
        _ = script(&ride)
        let before = ride.run
        let hud = ArcadeHUD()
        hud.layout(size: CGSize(width: 844, height: 390), safe: .zero)
        for _ in 0..<5 { hud.update(ride.hud, dt: 1 / 60) }
        hud.pop("SNAP +90", at: CGPoint(x: 400, y: 200), color: .white, scale: 2)
        hud.shout("x2!", color: .yellow)
        hud.flashWhite()
        XCTAssertEqual(ride.run, before)
    }

    // MARK: board unlocks (stars open board classes for arcade runs)

    func testStarsOpenBoardsInUnlockOrderAndNeverTakeThemBack() {
        let c = ArcadeConfig.standard
        var p = ArcadeProfile()
        XCTAssertEqual(p.rideable(c), ["shortboard"], "a new player rides the starter only")
        XCTAssertEqual(p.rideClass("longboard", config: c), "shortboard", "a class the stars have not opened falls back to the starter")
        XCTAssertEqual(p.rideClass("shortboard", config: c), "shortboard")
        p.totalStars = 3
        XCTAssertEqual(p.rideable(c), ["shortboard", "fish"])
        XCTAssertEqual(p.rideClass("fish", config: c), "fish")
        XCTAssertEqual(p.rideClass("longboard", config: c), "shortboard")
        XCTAssertEqual(p.rideClass("fish", config: c, allowed: ["shortboard"]), "shortboard", "no board of that class: the starter")
        p.totalStars = 18
        XCTAssertEqual(p.rideable(c), ["shortboard", "fish", "longboard", "midlength", "gun"])
        // A board opened before stays the player's even if the stars asked for later rise past what they hold.
        var q = ArcadeProfile()
        q.boards = ["shortboard", "fish", "longboard"]
        q.totalStars = 4
        XCTAssertEqual(q.rideable(c), ["shortboard", "fish", "longboard"])
        XCTAssertEqual(q.rideClass("longboard", config: c), "longboard")
    }

    private func frontEnd(stars: Int) -> (FrontEnd, SamplePort) {
        let store = MemoryStore()
        var p = ArcadeProfile()
        p.totalStars = stars
        p.boards = ArcadeConfig.standard.unlockedBoards(stars: stars)
        p.save(store)
        let port = SamplePort()
        let fe = FrontEnd(port: port, store: store, settings: Settings())
        return (fe, port)
    }

    func testAnArcadeRunRidesOnlyWhatTheStarsOpened() {
        // SamplePort's meta game has every class but the midlength and the gun.
        let (fe, port) = frontEnd(stars: 0)
        fe.arcadeOn = true
        port.setRideClass("longboard")
        XCTAssertEqual(port.rideClass, "longboard")
        XCTAssertEqual(fe.arcadeOpenClasses, ["shortboard"])
        XCTAssertEqual(fe.arcadeRideClass, "shortboard", "a class the arcade has not opened falls back to the shortboard")
        XCTAssertEqual(fe.config(for: .freeSurf).boardClass, "shortboard", "the run is set up on the shortboard")
        XCTAssertEqual(port.rideClass, "longboard", "the meta game's own pick is not changed by asking")
        fe.arcadePickBoard("longboard")
        XCTAssertEqual(port.rideClass, "longboard")
        XCTAssertEqual(fe.arcadeRideClass, "shortboard", "a locked chip changes nothing")
        // The meta game keeps every board it had: the arcade only gates what it offers.
        XCTAssertEqual(port.boardClasses.filter(\.unlocked).map(\.id), ["shortboard", "fish", "longboard"])
        // Off the arcade, the saved pick is used as before.
        fe.arcadeOn = false
        XCTAssertEqual(fe.config(for: .freeSurf).boardClass, "longboard")
    }

    func testTheBoardRowOffersOpenClassesAndAPickCarriesToTheNextRun() {
        let (fe, port) = frontEnd(stars: 18)
        fe.arcadeOn = true
        // Stars open all five; the meta game has no midlength or gun board, so those stay shut here.
        XCTAssertEqual(fe.arcadeOpenClasses, ["shortboard", "fish", "longboard"])
        let row = fe.arcadeBoardChoices
        XCTAssertEqual(row.map(\.id), ["shortboard", "fish", "longboard", "midlength", "gun"], "unlock order")
        XCTAssertEqual(row.map(\.stars), [0, 3, 7, 12, 18])
        XCTAssertEqual(row.map(\.open), [true, true, true, false, false])
        XCTAssertEqual(row.filter(\.selected).map(\.id), ["shortboard"])
        fe.arcadePickBoard("fish")
        XCTAssertEqual(port.rideClass, "fish")
        XCTAssertEqual(fe.arcadeRideClass, "fish")
        XCTAssertEqual(fe.arcadeBoardChoices.filter(\.selected).map(\.id), ["fish"])
        XCTAssertEqual(fe.config(for: .freeSurf).boardClass, "fish", "the next run rides the pick")
        fe.arcadePickBoard("gun")
        XCTAssertEqual(fe.arcadeRideClass, "fish", "a class without a board is not offered")
        XCTAssertTrue(fe.stateString.contains("arcadeRide=fish;arcadeBoards=shortboard,fish,longboard;"))
    }

    func testThreeStarsOpenTheFishForTheNextRun() {
        let (fe, _) = frontEnd(stars: 3)
        fe.arcadeOn = true
        XCTAssertEqual(fe.arcadeOpenClasses, ["shortboard", "fish"])
        XCTAssertEqual(fe.arcadeBoardChoices.map(\.open), [true, true, false, false, false])
        fe.arcadePickBoard("longboard")
        XCTAssertEqual(fe.arcadeRideClass, "shortboard", "the longboard needs 7 stars")
        fe.arcadePickBoard("fish")
        XCTAssertEqual(fe.arcadeRideClass, "fish")
    }
}
