// The app's side of progression: rewards on the results screen, the surfer stats a ride starts with, and the title
// buttons. The numbers themselves are tested in game/SurfMeta.
import XCTest
import SpriteKit
import SurfMeta
@testable import SurfExe

final class PlayerProgressTests: XCTestCase {
    private func progress() throws -> PlayerProgress {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "progression", withExtension: "json"), "data/progression.json is bundled")
        let packs = try XCTUnwrap(Bundle.main.url(forResource: "packs", withExtension: "json"), "data/packs.json is bundled")
        let campaign = try XCTUnwrap(Bundle.main.url(forResource: "campaign", withExtension: "json"), "data/campaign.json is bundled")
        return PlayerProgress(rules: try ProgressionRules.load(url), packRules: try PackRules.load(packs),
                              campaign: try CampaignRules.load(campaign), store: nil)
    }

    func testANewPlayerRidesAtTheCurrentTuning() throws {
        let s = try XCTUnwrap(try progress().rideOptions.surfer)
        XCTAssertEqual([s.skill, s.speed, s.style], [5, 5, 5])
    }

    func testAFinishedRidePaysAndSaysSo() throws {
        let p = try progress()
        p.finish(RideResult(outcome: "completed", scoreMilli: 9_000, tricks: [], ticks: 1_800))
        let a = try XCTUnwrap(p.lastAward)
        XCTAssertGreaterThan(a.xp, 0)
        XCTAssertTrue(p.awardLine(a).hasPrefix("+\(a.xp) XP"))
        XCTAssertEqual(p.profile.rides, 1)
        XCTAssertTrue(p.levelLine.hasPrefix("LVL "))
    }

    func testSpentTokensReachTheNextRide() throws {
        let p = try progress()
        for _ in 0..<300 { p.finish(RideResult(outcome: "completed", scoreMilli: 20_000, tricks: [], ticks: 1_800)) }
        XCTAssertGreaterThan(p.profile.unspentTokens, 2)
        p.spendToken(on: "technique"); p.spendToken(on: "technique")
        XCTAssertEqual(p.rideOptions.surfer?.skill, p.rules.rankToSim[2])
    }

    func testTitleButtonsSitBetweenTheMiddleAndThePrompt() throws {
        let p = try progress()
        let menus = MenuScreens()
        let size = CGSize(width: 390, height: 844)
        menus.layout(size: size)
        var settings = Settings()
        settings.practice = true
        menus.show(.title, breakName: "NEWPORT", settings: settings, progress: p)
        XCTAssertNil(menus.hit(CGPoint(x: 195, y: 422)), "the middle of the screen starts the ride")
        XCTAssertNil(menus.hit(CGPoint(x: 195, y: 844 * 0.55)), "where the lineup UI test taps")
        var found: [MenuScreens.Button] = []
        for y in stride(from: 60.0, through: 420.0, by: 2) { if let b = menus.hit(CGPoint(x: 195, y: y)), found.last != b { found.append(b) } }
        XCTAssertEqual(found, [.packs, .surfer, .quiver, .spot, .practice, .wave, .stance], "bottom to top")

        menus.page = .surfer
        menus.show(.title, breakName: "NEWPORT", settings: settings, progress: p)
        found = []
        for y in stride(from: 60.0, through: 420.0, by: 2) { if let b = menus.hit(CGPoint(x: 195, y: y)), found.last != b { found.append(b) } }
        XCTAssertEqual(found, [.back, .reset, .stat(2), .stat(1), .stat(0)])
    }

    func testPacksNeedCoinsThenFillTheInventory() throws {
        let p = try progress()
        XCTAssertFalse(p.openPack("standard"))
        XCTAssertEqual(p.lastPack, ["NOT ENOUGH COINS"])
        for _ in 0..<200 { p.finish(RideResult(outcome: "completed", scoreMilli: 30_000, tricks: [], ticks: 1_800)) }
        let before = p.profile.coins
        XCTAssertTrue(p.openPack("standard"))
        XCTAssertEqual(p.lastPack.count, 3)
        XCTAssertEqual(p.profile.packState.opened, 1)
        _ = before
    }

    func testTheQuiverListsTheRiddenClassEquippedFirst() throws {
        let p = try progress()
        p.nextRideClass()
        XCTAssertEqual(p.profile.rideClass, "fish", "owner 2026-12-08: shortboard, fish, longboard are the starters")
        let boards = p.quiverBoards
        XCTAssertEqual(boards.count, 1)
        XCTAssertTrue(p.quiverLine(boards[0]).hasPrefix("* "), "the equipped one is marked")
    }

    func testThePagesFitTheirButtons() throws {
        let p = try progress()
        let menus = MenuScreens()
        menus.layout(size: CGSize(width: 375, height: 667))
        for page in [MenuScreens.Page.quiver, .packs] {
            menus.page = page
            menus.show(.title, breakName: "NEWPORT", settings: Settings(), progress: p)
            XCTAssertEqual(menus.hit(CGPoint(x: 187, y: 667 * 0.44)) != nil, true, "\(page): the first row is a button")
            XCTAssertNil(menus.hit(CGPoint(x: 187, y: 333)), "\(page): the middle is clear")
        }
    }

    func testAPerfectTenIsPrestigeAndNoLongerGatesTheNextStop() throws {
        // Owner 2026-12-08: a top-2 contest finish clears a stop; a perfect 10 is an optional prestige challenge.
        let p = try progress()
        // Newport Tour (owner 2026-12-10): the next stop is the next Newport event, not an unbuilt break.
        XCTAssertEqual(p.campaignLine, "NEXT: JETTY JAM  LVL 3")
        // One clean barrel is about 15 raw points: a good wave, not a 10 (data/progression.json ride.waveScale).
        p.finish(RideResult(outcome: "completed", scoreMilli: 15_000, tricks: [], ticks: 1_800), at: "newport")
        XCTAssertFalse(p.lastPerfect)
        XCTAssertEqual(p.waveMilli(15_000), 8_000)
        p.finish(RideResult(outcome: "completed", scoreMilli: 40_000, tricks: [], ticks: 1_800), at: "newport")
        XCTAssertTrue(p.awardLine(try XCTUnwrap(p.lastAward)).hasSuffix("PERFECT 10!"))
        XCTAssertFalse(p.campaignLine.contains("A 10 AT"))
    }
}
