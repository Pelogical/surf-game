import XCTest
@testable import SurfFrontEnd

/// The first five minutes, as personas (brief 3.10): the same engine the app runs, fed what each kind of player does.
final class OnboardingTests: XCTestCase {
    private let clean = RideOutcome(clean: true, scoreMilli: 3_200)
    private let wiped = RideOutcome(clean: false, scoreMilli: 800)

    /// Rides one wave: takeoff, control, `seconds` of surfing with `during` happening part way, then the end.
    private func ride(_ o: inout Onboarding, seconds: Double = 20, _ during: [OnboardingSignal] = [], end: RideOutcome? = nil) {
        o.handle(.rideStarted)
        o.advance(2.5)                      // the takeoff cutscene
        o.handle(.controlGiven)
        o.advance(seconds / 2)
        for s in during { o.handle(s) }
        o.advance(seconds / 2)
        o.handle(.rideEnded(end ?? clean))
    }

    func testANewPlayerGoesStraightIntoTheWaterAndLearnsOneThingPerRide() {
        var o = Onboarding()
        XCTAssertTrue(o.firstTime)
        XCTAssertTrue(o.active)
        XCTAssertEqual(o.curatedWave, "first_wave")
        XCTAssertEqual(o.assistQ10, 1536)
        XCTAssertFalse(o.takeoffSkippable, "the very first drop plays whole")
        o.handle(.launched); o.advance(4); o.handle(.titleTapped)

        // Ride 1: MOVE. The line shows once the delay has passed, goes when the player swings both ways.
        o.handle(.rideStarted)
        XCTAssertEqual(o.lessonForRide, .move)
        o.advance(2.5); o.handle(.controlGiven)
        XCTAssertNil(o.prompt, "not before its delay")
        o.advance(1.5)
        XCTAssertEqual(o.prompt?.lesson, .move)
        XCTAssertEqual(o.prompt?.demo, "swing")
        o.handle(.thumbDown)
        o.handle(.thumbSwing(up: true))
        XCTAssertNotNil(o.prompt, "one way is not a line yet")
        o.handle(.thumbSwing(up: false))
        XCTAssertNil(o.prompt)
        XCTAssertEqual(o.takeNotes().map(\.title), ["THAT'S YOUR LINE"])
        o.advance(15)
        o.handle(.rideEnded(clean))
        XCTAssertTrue(o.isRevealed(.waveScore))
        XCTAssertFalse(o.isRevealed(.payout), "coins and XP wait one more wave")
        XCTAssertFalse(o.firstTime)
        XCTAssertTrue(o.takeoffSkippable)

        // Ride 2: TURN.
        XCTAssertEqual(o.curatedWave, "second_wave_turns")
        o.handle(.rideStarted); o.advance(2.5); o.handle(.controlGiven); o.advance(3)
        XCTAssertEqual(o.prompt?.lesson, .turn)
        o.handle(.maneuver("snap", tier: 1))
        XCTAssertNil(o.prompt)
        XCTAssertEqual(o.takeNotes().first?.title, "FIRST TURN!")
        o.handle(.rideEnded(clean))
        XCTAssertTrue(o.isRevealed(.payout))

        // Ride 3: BUILD ENERGY, then the beach opens.
        XCTAssertEqual(o.curatedWave, "third_wave_pump")
        ride(&o, [.pumpOn])
        XCTAssertTrue(o.isRevealed(.menu))
        XCTAssertTrue(o.isRevealed(.career))
        XCTAssertFalse(o.isRevealed(.shop), "the shop waits for a few more waves")
        XCTAssertTrue(o.takeNotes().contains { $0.title == "THE BEACH IS OPEN" })
        XCTAssertNil(o.curatedWave)

        // Ride 4+: EXPRESS until something big lands.
        XCTAssertEqual(o.lessonForRide, .express)
        ride(&o, [.airLanded])
        XCTAssertFalse(o.active)
        XCTAssertNotNil(o.state.metrics.tutorialDone)
        let m = o.state.metrics
        XCTAssertEqual(m.titleTap, 4)
        XCTAssertNotNil(m.firstInput)
        XCTAssertNotNil(m.firstManeuver)
        XCTAssertNotNil(m.firstCleanWave)
        XCTAssertEqual(m.rides, 4)
    }

    /// The momentum bar means nothing before pumping is taught: hidden on the MOVE and TURN waves, shown from the
    /// BUILD ENERGY wave on, and always for veterans and skippers.
    func testTheMomentumBarWaitsForTheEnergyLesson() {
        var o = Onboarding()
        XCTAssertFalse(o.showsMomentumBar)
        ride(&o, [.thumbDown, .thumbSwing(up: true), .thumbSwing(up: false)])
        XCTAssertFalse(o.showsMomentumBar, "the TURN wave is next")
        ride(&o, [.maneuver("snap", tier: 1)])
        XCTAssertEqual(o.lessonForRide, .energy)
        XCTAssertTrue(o.showsMomentumBar)
        XCTAssertTrue(Onboarding.load(MemoryStore(), existingRides: 30).showsMomentumBar)
        var s = Onboarding(); s.skip()
        XCTAssertTrue(s.showsMomentumBar)
    }

    /// Learning pays (QA economy pass): each lesson's XP once, ever, so the tips alone make level 2 (240 XP).
    /// Nothing for veterans, skippers, idling, or replaying the tips.
    func testEachLessonPaysItsXPOnceAndTheTipsReachLevelTwo() {
        XCTAssertEqual(OnboardingConfig.standard.lessons.compactMap(\.xp).reduce(0, +), 240, "level 2 needs 240 XP")
        var o = Onboarding()
        ride(&o)                                                     // hands off: nothing learned, nothing paid
        XCTAssertEqual(o.takeXP(), 0)
        ride(&o, [.thumbDown, .thumbSwing(up: true), .thumbSwing(up: false)])
        XCTAssertEqual(o.takeXP(), 60)
        XCTAssertEqual(o.takeXP(), 0, "taken once")
        ride(&o, [.thumbSwing(up: true), .thumbSwing(up: false), .maneuver("snap", tier: 1)])
        XCTAssertEqual(o.takeXP(), 60, "MOVE again pays nothing; TURN pays")
        o.replayLessons()
        ride(&o, [.thumbDown, .thumbSwing(up: true), .thumbSwing(up: false)])
        XCTAssertEqual(o.takeXP(), 0, "replayed tips never pay again")
        let back = try! JSONDecoder().decode(OnboardingState.self, from: JSONEncoder().encode(o.state))
        XCTAssertEqual(back.paid, [.move, .turn], "what was paid survives a relaunch")

        var v = Onboarding.load(MemoryStore(), existingRides: 30)
        ride(&v, [.maneuver("snap", tier: 1)])
        XCTAssertEqual(v.takeXP(), 0, "veterans are not paid for the tips")
        var s = Onboarding(); s.skip()
        ride(&s, [.thumbDown, .thumbSwing(up: true), .thumbSwing(up: false)])
        XCTAssertEqual(s.takeXP(), 0, "skippers are not paid for the tips")
    }

    func testAPlayerWhoIgnoresTheTipsIsNotNaggedForever() {
        var o = Onboarding()
        for _ in 0..<3 { ride(&o) }                     // never touches the screen
        XCTAssertTrue(o.state.givenUp.contains(.move), "three offers, then MOVE stops")
        XCTAssertEqual(o.lessonForRide, .turn, "TURN moves on, the game does not stall on ride 1")
        for _ in 0..<12 { ride(&o) }
        XCTAssertFalse(o.active, "every lesson stops in the end")
        XCTAssertTrue(o.isRevealed(.menu))
        XCTAssertTrue(o.isRevealed(.shop))
    }

    func testSmallInputsThatNeverSwingFarDoNotCountAsALine() {
        var o = Onboarding()
        ride(&o, [.thumbDown, .thumbSwing(up: true)])
        XCTAssertFalse(o.state.done.contains(.move))
        XCTAssertEqual(o.lessonForRide, .move, "offered again next wave")
    }

    func testAnOversteererWhoTurnsEarlyIsPraisedOnceAndNotTaughtWhatTheyFound() {
        var o = Onboarding()
        // Ride 1: big swings both ways and a turn straight away.
        ride(&o, [.thumbDown, .thumbSwing(up: true), .thumbSwing(up: false), .maneuver("cutback", tier: 1)])
        XCTAssertTrue(o.state.done.contains(.turn), "a turn found on ride 1 is learned")
        let notes = o.takeNotes().map(\.title)
        XCTAssertTrue(notes.contains("THAT'S YOUR LINE"))
        XCTAssertFalse(notes.contains("FIRST TURN!"), "a lesson never offered is not taught or praised")
        XCTAssertEqual(o.lessonForRide, nil, "ride 2: TURN is done and ENERGY's ride has not come")
        ride(&o)
        XCTAssertEqual(o.lessonForRide, .energy)
    }

    func testBottomTurnsAreNotTheTurnLesson() {
        var o = Onboarding()
        ride(&o)
        ride(&o, [.maneuver("bottom_turn", tier: 2), .maneuver("bottom turn", tier: 3)])
        XCTAssertFalse(o.state.done.contains(.turn))
    }

    func testAWipeoutOnTheFirstWaveCountsAndTheNextWaveIsARetry() {
        var o = Onboarding()
        ride(&o, end: wiped)
        XCTAssertEqual(o.state.metrics.wipeouts, 1)
        XCTAssertNil(o.state.metrics.firstCleanWave)
        XCTAssertEqual(o.curatedWave, "second_wave_turns")
        ride(&o)
        XCTAssertEqual(o.state.metrics.retries, 1)
        XCTAssertNotNil(o.state.metrics.firstCleanWave)
    }

    func testRelaunchingMidOnboardingCarriesOn() {
        let store = MemoryStore()
        var o = Onboarding.load(store, existingRides: 0)
        o.handle(.launched); o.handle(.titleTapped)
        ride(&o, [.thumbDown, .thumbSwing(up: true), .thumbSwing(up: false)])
        o.save(store)
        // The app is killed and opened again.
        var again = Onboarding.load(store, existingRides: 1)
        again.handle(.launched)
        XCTAssertFalse(again.state.veteran, "our own save wins over the ride count")
        XCTAssertTrue(again.state.done.contains(.move))
        XCTAssertEqual(again.rideNumber, 2)
        XCTAssertEqual(again.lessonForRide, .turn)
        XCTAssertEqual(again.state.metrics.relaunches, 1)
        XCTAssertTrue(again.isRevealed(.waveScore))
    }

    func testAnOldSaveWithRidesIsAVeteran() {
        let o = Onboarding.load(MemoryStore(), existingRides: 30)
        XCTAssertFalse(o.active)
        XCTAssertFalse(o.firstTime)
        XCTAssertNil(o.curatedWave)
        for r in Reveal.allCases { XCTAssertTrue(o.isRevealed(r)) }
    }

    func testSkippingOpensEverythingAndStopsTeaching() {
        var o = Onboarding()
        o.handle(.rideStarted); o.advance(5); o.handle(.controlGiven); o.advance(5)
        XCTAssertNotNil(o.prompt)
        o.handle(.skipped)
        XCTAssertNil(o.prompt)
        XCTAssertFalse(o.active)
        XCTAssertTrue(o.isRevealed(.shop))
        XCTAssertTrue(o.state.metrics.skipped)
        XCTAssertNil(o.curatedWave)
        o.replayLessons()
        XCTAssertTrue(o.active)
        XCTAssertEqual(o.lessonForRide, .move)
        XCTAssertTrue(o.isRevealed(.shop), "replaying the tips closes nothing")
    }

    func testStreakAndLevelOpenTheirSystemsTheFirstTimeTheyHappen() {
        var o = Onboarding()
        ride(&o)
        XCTAssertFalse(o.isRevealed(.streak))
        _ = o.takeNotes()
        ride(&o, end: RideOutcome(clean: true, scoreMilli: 5_400, streak: 2, levelsGained: 1))
        XCTAssertTrue(o.isRevealed(.streak))
        XCTAssertTrue(o.isRevealed(.attributes))
        let titles = o.takeNotes().map(\.title)
        XCTAssertTrue(titles.contains("STREAK X1.5"))
        XCTAssertTrue(titles.contains("MY SURFER IS OPEN"))
        XCTAssertNotNil(o.state.metrics.firstReward)
    }

    func testNavigationDuringTheTipsIsCountedAsAnInterruption() {
        var o = Onboarding()
        o.handle(.navigated)
        o.skip()
        o.handle(.navigated)
        XCTAssertEqual(o.state.metrics.interruptions, 1)
    }

    func testStateSurvivesEncoding() throws {
        var o = Onboarding()
        ride(&o, [.thumbSwing(up: true), .thumbSwing(up: false)])
        let d = try JSONEncoder().encode(o.state)
        let back = try JSONDecoder().decode(OnboardingState.self, from: d)
        XCTAssertEqual(back, o.state)
        // A save from a later version with unknown lessons or keys still loads.
        let odd = #"{"done":["move","somethingNew"],"rides":3,"future":1}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(OnboardingState.self, from: odd)
        XCTAssertEqual(s.done, [.move])
        XCTAssertEqual(s.rides, 3)
    }

    func testTheBundledConfigMatchesTheBuiltInStandard() throws {
        // data/onboarding.json is the tuning surface; it must decode, and a broken file falls back to the standard.
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let file = url.appendingPathComponent("data/onboarding.json")
        let data = try Data(contentsOf: file)
        let c = try JSONDecoder().decode(OnboardingConfig.self, from: data)
        XCTAssertEqual(c.lessons.map(\.lesson), Lesson.allCases)
        XCTAssertEqual(OnboardingConfig.load("not json".data(using: .utf8)), .standard)
    }
}
