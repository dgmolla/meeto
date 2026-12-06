import XCTest
@testable import MeadowEngine

/// MDW-77 part 1: every wrong choice is built from a named slip.
final class SlipTests: XCTestCase {
    static let seeds: [UInt64] = Array(1...2000)

    func items(_ skill: Skill) throws -> [Item] {
        try Self.seeds.map { try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: Int($0 % 7), seed: $0) }
    }

    func testEveryWrongChoiceCarriesASlipAndTheRightOneCarriesNone() throws {
        for skill in try SkillGraph.loadBundled().skills {
            for item in try items(skill) where item.type == .multipleChoice {
                XCTAssertEqual(item.choiceSlips.count, item.choices.count, "\(skill.id) \(item.equation)")
                XCTAssertEqual(Set(item.choices).count, item.choices.count, "choices repeat: \(skill.id) \(item.equation) \(item.choices)")
                for (i, slip) in item.choiceSlips.enumerated() {
                    if i == item.correctChoice { XCTAssertNil(slip) } else { XCTAssertNotNil(slip, "\(skill.id) \(item.equation) choice \(item.choices[i])") }
                    XCTAssertNotEqual(slip, .tappedBeforeLooking, "a timing slip is never a choice")
                }
                XCTAssertEqual(item.choices[item.correctChoice], item.target)
            }
        }
    }

    /// A slip's number is what a child who made that slip would get: worked out here from the problem, not read from the generator.
    func testSlipValuesAreWhatThatSlipGives() throws {
        for skill in try SkillGraph.loadBundled().skills {
            for item in try items(skill) where item.type == .multipleChoice {
                let ops = item.operands
                for (i, slip) in item.choiceSlips.enumerated() {
                    guard let slip else { continue }
                    let v = item.choices[i], t = item.target
                    let note = "\(skill.id) \(item.equation) \(slip) \(v)"
                    switch slip {
                    case .leftOutNewTen: XCTAssertEqual(v, t - 10, note)
                    case .leftOutNewHundred: XCTAssertEqual(v, t - 100, note)
                    case .countedOneOff: XCTAssertEqual(abs(v - t), 1, note)
                    case .tensOffByOne: XCTAssertEqual(abs(v - t), 10, note)
                    case .hundredsOffByOne: XCTAssertEqual(abs(v - t), 100, note)
                    case .addedInstead: XCTAssertEqual(v, ops[0] + ops[1], note)
                    case .subtractedInstead: XCTAssertEqual(v, abs(ops[0] - ops[1]), note)
                    case .stoppedAtTen: XCTAssertEqual(v, 10, note)
                    case .gaveTheTakenAway: XCTAssertEqual(v, ops[1], note)
                    case .gaveAnAddend: XCTAssertTrue(ops.contains(v), note)
                    case .gaveThePart: XCTAssertEqual(v, ops[0], note)
                    case .nearMiss: XCTAssertLessThanOrEqual(abs(v - t), 4, note)
                    case .countedExtraTen: XCTAssertEqual(v, t + 10, note)
                    case .swappedDigits: XCTAssertEqual(v, SlipChoices.swapped(t), note)
                    case .keptTheTen where item.kind.hasPrefix("sub") && !item.kind.hasPrefix("subtract"): XCTAssertGreaterThan(v, t, note)
                    case .smallerFromLarger, .keptTheTen, .wrongPlace, .addedDigits, .pickedOtherGroup:
                        break
                    case .tappedBeforeLooking: XCTFail(note)
                    }
                }
            }
        }
    }

    func testSmallerFromLargerAndKeptTheTenAreWorkedOutByPlace() throws {
        // 52 - 27 is 25. Smaller from larger: 7 - 2 = 5 ones and 5 - 2 = 3 tens. Kept the ten: 12 - 7 = 5 ones, the tens left at 5 - 2 = 3.
        let a = SlipChoices.columnSlips(top: 52, bottom: 27)
        XCTAssertEqual(a.smaller, 35)
        XCTAssertEqual(a.kept, 35)
        let b = SlipChoices.columnSlips(top: 741, bottom: 268)
        XCTAssertEqual(b.smaller, 527)   // |1-8| = 7, |4-6| = 2, |7-2| = 5
        XCTAssertEqual(b.kept, 583)      // 11-8 = 3, 14-6 = 8, 7-2 = 5
        XCTAssertEqual(SlipChoices.columnSlips(top: 76, bottom: 31).smaller, 45, "no trade: the slip is the answer, so it is never offered")
    }

    func testAddingWithANewTenAlwaysOffersTheLeftOutNewTen() throws {
        for skill in try SkillGraph.loadBundled().skills {
            for item in try items(skill) where item.kind == "add2Regroup" || item.kind == "add3" {
                let o = item.operands
                guard o[0] % 10 + o[1] % 10 >= 10 else { continue }
                let i = item.choiceSlips.firstIndex(of: .leftOutNewTen)
                XCTAssertNotNil(i, "\(item.equation)")
                if let i { XCTAssertEqual(item.choices[i], item.target - 10) }
            }
        }
    }

    func testTakingAwayWithATradeOffersBothTradeSlipsWheneverTheyAreValid() throws {
        var checked = 0
        for skill in try SkillGraph.loadBundled().skills {
            for item in try items(skill) where item.kind == "sub2Regroup" || item.kind == "sub3" || item.kind == "subtractWithin20" {
                let a = item.operands[0], b = item.operands[1]
                guard a % 10 < b % 10 || (item.kind == "subtractWithin20" && a > 10 && a % 10 < b) else { continue }
                let limit = item.kind == "sub3" ? 999 : (item.kind == "sub2Regroup" ? 99 : 30)
                let smaller = item.kind == "subtractWithin20" ? a / 10 * 10 + (b - a % 10) : SlipChoices.columnSlips(top: a, bottom: b).smaller
                let kept = item.kind == "subtractWithin20" ? item.target + 10 : SlipChoices.columnSlips(top: a, bottom: b).kept
                for (value, slip) in [(smaller, Slip.smallerFromLarger), (kept, .keptTheTen)] where value != item.target && value <= limit && smaller != kept {
                    let i = item.choiceSlips.firstIndex(of: slip)
                    XCTAssertNotNil(i, "\(item.equation) misses \(slip) \(value)")
                    if let i { XCTAssertEqual(item.choices[i], value, item.equation) }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 1000, "the trade skills ran")
    }

    func testPlaceValueChoicesPointToAPlaceOrACountNotOnlyToNearMisses() throws {
        for skill in try SkillGraph.loadBundled().skills {
            for item in try items(skill) where ["onesDigit", "tensDigit", "hundredsDigit", "tens3Digit", "ones3Digit"].contains(item.kind) {
                let real = Set(item.choiceSlips.compactMap { $0 }.filter { $0 != .nearMiss })
                XCTAssertFalse(real.isEmpty, "place value points to a place or a count")
            }
        }
    }

    func testTheSlipOfATapIsReadFromTheChoiceTapped() throws {
        let item = try ItemGenerators.make(generator: "add2Regroup", skillId: "add2r", index: 0, seed: 7)
        let wrong = item.choiceSlips.firstIndex(of: .leftOutNewTen)!
        XCTAssertEqual(item.slip(for: .choice(wrong)), .leftOutNewTen)
        XCTAssertNil(item.slip(for: .choice(item.correctChoice)))
        XCTAssertNil(item.slip(for: .tapped(3)))
    }
}
