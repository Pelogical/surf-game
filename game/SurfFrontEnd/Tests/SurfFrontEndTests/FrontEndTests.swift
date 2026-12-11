import XCTest
@testable import SurfFrontEnd

final class NavigationTests: XCTestCase {
    func testReturningPlayerSurfsInTwoTaps() {
        var nav = Navigator()
        XCTAssertEqual(nav.screen, .title)
        nav.open(.menu)                                   // tap 1: title, tap anywhere
        XCTAssertEqual(nav.surf(.freeSurf), .start(.freeSurf))   // tap 2: Free Surf
        XCTAssertEqual(nav.screen, .surfing(.freeSurf))
    }

    func testBackPopsToMenuAndNeverPastIt() {
        var nav = Navigator(screen: .menu)
        nav.open(.mySurfer(.character))
        nav.replace(.mySurfer(.quiver))                   // tabs do not add Back steps
        nav.open(.shop(.weekly))
        nav.back()
        XCTAssertEqual(nav.screen, .mySurfer(.quiver))
        nav.back()
        XCTAssertEqual(nav.screen, .menu)
        nav.back()
        XCTAssertEqual(nav.screen, .menu)
    }

    func testSheetClosesBeforeScreen() {
        var nav = Navigator(screen: .menu)
        nav.open(.shop(.weekly))
        nav.present(.preview(itemId: "x"))
        nav.back()
        XCTAssertNil(nav.sheet)
        XCTAssertEqual(nav.screen, .shop(.weekly))
    }

    func testPauseResumeAndBackInTheWater() {
        var nav = Navigator(screen: .menu)
        _ = nav.surf(.freeSurf)
        XCTAssertEqual(nav.back(), .pause)
        XCTAssertEqual(nav.sheet, .pause)
        XCTAssertEqual(nav.back(), .resume)
        XCTAssertNil(nav.sheet)
        XCTAssertEqual(nav.pause(), .pause)
        XCTAssertEqual(nav.pause(), .none)                // already paused
        XCTAssertEqual(nav.resume(), .resume)
    }

    func testSurfButtonResumesAPausedSession() {
        var nav = Navigator(screen: .menu)
        _ = nav.surf(.freeSurf)
        _ = nav.pause()
        nav.leavePaused(to: .mySurfer(.quiver))
        XCTAssertEqual(nav.pausedSession, .freeSurf)
        XCTAssertEqual(nav.returnToWater(), .resume)
        XCTAssertEqual(nav.screen, .surfing(.freeSurf))
        XCTAssertNil(nav.pausedSession)
    }

    func testSurfButtonStartsFreeSurfWhenNothingIsPaused() {
        var nav = Navigator(screen: .menu)
        nav.open(.mySurfer(.character))
        XCTAssertEqual(nav.returnToWater(), .start(.freeSurf))
    }

    func testBackFromAPausedDetourGoesBackToTheWater() {
        var nav = Navigator(screen: .menu)
        _ = nav.surf(.freeSurf)
        _ = nav.pause()
        nav.leavePaused(to: .settings)
        XCTAssertEqual(nav.back(), .resume)
        XCTAssertEqual(nav.screen, .surfing(.freeSurf))
    }

    func testEndSessionShowsSummaryThenMenu() {
        var nav = Navigator(screen: .menu)
        _ = nav.surf(.freeSurf)
        _ = nav.pause()
        XCTAssertEqual(nav.endSession(), .end)
        XCTAssertEqual(nav.screen, .sessionEnd(.freeSurf))
        nav.back()
        XCTAssertEqual(nav.screen, .menu)
    }
}

final class PrefsTests: XCTestCase {
    func testPicksSurviveARelaunch() {
        let store = MemoryStore()
        var p = FrontEndPrefs.load(store)
        XCTAssertEqual(p.takeoff, .arcade)                // decided default
        p.breakId = "newport"
        p.conditions = Conditions(time: .golden, wind: .bumpy)
        p.surferTab = .quiver
        p.save(store)
        let q = FrontEndPrefs.load(store)
        XCTAssertEqual(q, p)
    }

    func testOlderSavesKeepWhatTheyHave() throws {
        let store = MemoryStore()
        store.set(#"{"breakId":"newport","music":3}"#.data(using: .utf8), for: FrontEndPrefs.key)
        let p = FrontEndPrefs.load(store)
        XCTAssertEqual(p.music, 3)
        XCTAssertEqual(p.sounds, 10)
        XCTAssertTrue(p.haptics)
    }

    func testAppearanceIsFreeAndCycles() {
        var a = SurferLook()
        XCTAssertEqual(a.hair, "mop")
        for _ in SurferLook.hairStyles { a.next(.hair) }
        XCTAssertEqual(a.hair, "mop")
        a.set(.skin, "skinDeep")
        XCTAssertEqual(a.skin, "skinDeep")
        a.set(.skin, "not-a-skin")
        XCTAssertEqual(a.skin, "skinDeep")
    }

    func testHintsShowOnceAndNotWhenOff() {
        var p = FrontEndPrefs()
        XCTAssertTrue(p.firstTime(.popUp))
        XCTAssertFalse(p.firstTime(.popUp))
        p.showHints = false
        XCTAssertFalse(p.firstTime(.pause))
        p.showHints = true
        p.resetHints()
        XCTAssertTrue(p.firstTime(.popUp))
    }
}

final class RewardTests: XCTestCase {
    func testOnlyTickersAndToastsShowWhileRiding() {
        var feed = RewardFeed()
        feed.post(.card, "NEW BOARD")
        feed.post(.celebration, "LEGENDARY PULL")
        feed.post(.toast, "LEVEL 5")
        XCTAssertNil(feed.take(.card, phase: .riding))
        XCTAssertNil(feed.take(.celebration, phase: .riding))
        XCTAssertEqual(feed.take(.toast, phase: .riding)?.title, "LEVEL 5")
        XCTAssertTrue(feed.celebrationWaiting)
        XCTAssertEqual(feed.take(.card, phase: .betweenWaves)?.title, "NEW BOARD")
        XCTAssertEqual(feed.take(.celebration, phase: .menu)?.title, "LEGENDARY PULL")
        XCTAssertTrue(feed.isEmpty)
    }

    func testOnlyCelebrationsWaitForATap() {
        XCTAssertNil(RewardTier.celebration.duration)
        XCTAssertEqual(RewardTier.toast.duration, 2)
        XCTAssertEqual(RewardTier.card.duration, 4)
    }
}

final class SessionTests: XCTestCase {
    func testTotals() {
        var s = SessionLedger()
        s.record(WaveReport(scoreMilli: 6200, xp: 100, coins: 10, streak: 2, multiplierPermille: 1500, outcome: .kickedOut, tricks: ["snap", "carve"]))
        s.record(WaveReport(scoreMilli: 8100, xp: 140, coins: 14, streak: 3, multiplierPermille: 2000, outcome: .kickedOut, tricks: ["snap"]))
        s.record(WaveReport(scoreMilli: 1200, xp: 20, coins: 1, streak: 1, outcome: .wipedOut))
        XCTAssertEqual(s.count, 3)
        XCTAssertEqual(s.sessionScoreMilli, 9300 + 16200 + 1200)
        XCTAssertEqual(s.bestWaveMilli, 8100)
        XCTAssertEqual(s.bestTwoMilli, 14300)
        XCTAssertEqual(s.longestStreak, 3)
        XCTAssertEqual(s.currentStreak, 1)
        XCTAssertEqual(s.wipeouts, 1)
        XCTAssertEqual(s.xp, 260)
        XCTAssertEqual(s.signatureTrick, "snap")
    }

    func testFormats() {
        XCTAssertEqual(Format.score(7350), "7.3")
        XCTAssertEqual(Format.score(10000), "10.0")
        XCTAssertEqual(Format.grouped(1234567), "1,234,567")
        XCTAssertEqual(Format.grouped(999), "999")
        XCTAssertEqual(Format.multiplier(1500), "X1.5")
        XCTAssertEqual(Format.multiplier(2000), "X2")
        XCTAssertEqual(Format.label("lower_trestles"), "LOWER TRESTLES")
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(Format.timeLeft(until: now.addingTimeInterval(3 * 86_400 + 4 * 3600 + 5), now: now), "3D 4H")
        XCTAssertEqual(Format.timeLeft(until: now.addingTimeInterval(30), now: now), "1M")
    }

    func testHoldToBuyNeedsTheWholeHold() {
        var h = HoldToBuy()
        h.press()
        XCTAssertFalse(h.advance(0.3))
        h.release()
        XCTAssertEqual(h.progress, 0)
        h.press()
        XCTAssertFalse(h.advance(0.4))
        XCTAssertTrue(h.advance(0.3))
        XCTAssertFalse(h.advance(0.3))                   // fires once
    }
}

final class MenuModelTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_796_745_600)

    func testMainMenuSaysWhatYouWillSurf() {
        let port = SamplePort()
        var prefs = FrontEndPrefs()
        let m = MainMenuModel(port: port, prefs: prefs, now: now)
        XCTAssertEqual(m.freeSurfSubtitle, "NEWPORT · SHORTBOARD · MIDDAY")
        XCTAssertEqual(m.careerHeadline, "CONTINUE CAREER")
        XCTAssertTrue(m.careerDetail.hasPrefix("NEWPORT 2/3"))
        XCTAssertTrue(m.surferDot)                          // a token is waiting
        XCTAssertTrue(m.shopNew)
        XCTAssertEqual(m.packsWaiting, 1)
        prefs.seenDrop = WeeklyClock.dropId(now)
        prefs.takeoff = .practice
        let n = MainMenuModel(port: port, prefs: prefs, now: now)
        XCTAssertFalse(n.shopNew)
        XCTAssertTrue(n.freeSurfSubtitle.hasSuffix("PRACTICE"))
        XCTAssertFalse(TakeoffMode.allCases.map(\.label).contains("FULL SESSION"), "the lineup is gone, so is its takeoff")
    }

    func testASaveFromBeforeTheLineupWasRemovedReadsAsArcade() throws {
        var old = String(decoding: try JSONEncoder().encode(FrontEndPrefs()), as: UTF8.self)
        XCTAssertTrue(old.contains("\"takeoff\":\"arcade\""))
        old = old.replacingOccurrences(of: "\"takeoff\":\"arcade\"", with: "\"takeoff\":\"fullSession\"")
        let p = try JSONDecoder().decode(FrontEndPrefs.self, from: Data(old.utf8))
        XCTAssertEqual(p.takeoff, .arcade)
    }

    func testALockedSavedBreakFallsBackToOneYouCanSurf() {
        var prefs = FrontEndPrefs()
        prefs.breakId = "pipeline"
        XCTAssertTrue(MainMenuModel(port: SamplePort(), prefs: prefs, now: now).freeSurfSubtitle.hasPrefix("NEWPORT"))
    }

    func testWeeklyClockTurnsOverOnMonday() {
        // 2026-12-07 was a Monday.
        let monday = Date(timeIntervalSince1970: 1_796_601_600)
        XCTAssertEqual(WeeklyClock.week(monday), WeeklyClock.week(monday.addingTimeInterval(6 * 86_400 + 86_399)))
        XCTAssertEqual(WeeklyClock.week(monday) + 1, WeeklyClock.week(monday.addingTimeInterval(7 * 86_400)))
        XCTAssertEqual(WeeklyClock.weekEnds(monday), monday.addingTimeInterval(7 * 86_400))
    }

    func testShopPageOrderAndRealMoneyIsNeverBuyable() {
        let port = SamplePort()
        let page = ShopPage(items: port.shopItems(now: now), now: now)
        XCTAssertEqual(page.chips, [.weekly, .daily, .packs, .styles, .coins, .passes])
        let coins = page.sections.first { $0.section == .coins }!
        XCTAssertFalse(ShopPage.canAfford(coins.items[0], coins: 1_000_000))
        XCTAssertEqual(port.buy("coins:small", now: now), .unavailable("NOT AVAILABLE IN THE BETA"))
        XCTAssertEqual(port.buy("beanie-camo", now: now), .bought(equipped: true))
        XCTAssertEqual(port.outfit[.head], "beanie-camo")
        XCTAssertEqual(port.buy("beanie-camo", now: now), .alreadyOwned)
    }

    func testCareerGroupsByRegion() {
        let m = CareerModel(SamplePort().career)
        XCTAssertEqual(m.regions.map(\.name), ["California", "Hawaii"])
        XCTAssertEqual(m.current?.breakId, "newport")
        XCTAssertEqual(CareerModel.stateLine(m.current!), "1/3 CHALLENGES · CONTEST")
        XCTAssertEqual(CareerModel.stateLine(m.regions[1].stops[0]), "COMING IN A LATER BUILD")
    }

    func testOrdinals() {
        XCTAssertEqual([1, 2, 3, 4, 11, 12, 13, 21, 22].map(Format.ordinal), ["1ST", "2ND", "3RD", "4TH", "11TH", "12TH", "13TH", "21ST", "22ND"])
    }
}
