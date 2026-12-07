// The campaign against the real data/campaign.json: a level and a perfect 10 at the break before.
import XCTest
import Foundation
@testable import SurfMeta

final class CampaignTests: XCTestCase {
    func testABreakNeedsItsLevelAndAPerfectTenAtTheOneBefore() throws {
        let rules = try ProgressionRules.load(ProfileTests.repo.appendingPathComponent("data/progression.json"))
        let campaign = try CampaignRules.load(ProfileTests.repo.appendingPathComponent("data/campaign.json"))
        var p = PlayerProfile.new(rules: rules, seed: 1)
        XCTAssertTrue(p.isUnlocked("newport", campaign: campaign))
        XCTAssertFalse(p.isUnlocked("malibu", campaign: campaign))
        var goal = try XCTUnwrap(p.nextGoal(campaign))
        XCTAssertEqual(goal.next.id, "malibu")
        XCTAssertTrue(goal.needsLevel)
        XCTAssertEqual(goal.needsPerfectAt, "Newport")

        XCTAssertFalse(p.recordScore(9_999, at: "newport", campaign: campaign))
        XCTAssertFalse(p.recordScore(50_000, at: "tube_lab", campaign: campaign), "the test scene is not in the campaign")
        XCTAssertTrue(p.recordScore(10_000, at: "newport", campaign: campaign))
        XCTAssertFalse(p.recordScore(12_000, at: "newport", campaign: campaign), "only the first counts")
        XCTAssertFalse(p.isUnlocked("malibu", campaign: campaign), "still needs the level")
        p.level = campaign.breaks[1].level
        XCTAssertTrue(p.isUnlocked("malibu", campaign: campaign))
        goal = try XCTUnwrap(p.nextGoal(campaign))
        XCTAssertEqual(goal.next.id, "lower_trestles")

        XCTAssertEqual(campaign.breaks.last?.id, "mavericks")
        XCTAssertEqual(campaign.breaks.last?.level, 25, "owner: the biggest break at level 25")
        XCTAssertLessThanOrEqual(campaign.breaks.last!.level, rules.levelCap)
    }
}
