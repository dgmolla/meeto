import XCTest
@testable import MeadowEngine

/// The meadow pops a flower only when it grows a stage, never when it moves back or stays.
final class GrowthTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func profile(_ records: [String: SkillRecord]) -> ChildProfile { ChildProfile(nickname: "T", records: records) }

    func testPassingASkillGrowsItAndNothingElse() throws {
        let g = try SkillGraph.loadBundled()
        let before = profile(["count20": SkillRecord(state: .current)])
        let after = profile(["count20": SkillRecord(state: .passedAlone)])
        XCTAssertEqual(g.grownSkills(from: before, to: after, now: now), ["count20"])
    }

    func testABloomSetBackToABudDoesNotCountAsGrowth() throws {
        let g = try SkillGraph.loadBundled()
        let before = profile(["count20": SkillRecord(state: .mastered)])
        let after = profile(["count20": SkillRecord(state: .current, shaky: true)])
        XCTAssertEqual(g.grownSkills(from: before, to: after, now: now), [])
    }

    func testAnUnchangedProfileGrowsNothing() throws {
        let g = try SkillGraph.loadBundled()
        let p = profile(["count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .current)])
        XCTAssertEqual(g.grownSkills(from: p, to: p, now: now), [])
    }

    func testAnInferredSkillConfirmedAloneGrowsFromSproutToBloom() throws {
        let g = try SkillGraph.loadBundled()
        let before = profile(["parts5": SkillRecord(state: .inferred)])
        let after = profile(["parts5": SkillRecord(state: .passedAlone)])
        XCTAssertEqual(g.grownSkills(from: before, to: after, now: now), ["parts5"])
    }
}
