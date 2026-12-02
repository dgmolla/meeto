import XCTest
@testable import MeadowEngine

/// Every question is one clear question or action in kid words, says what to do without a strategy lecture,
/// never states the answer, and is read aloud the way a person says it.
final class PromptClarityTests: XCTestCase {
    func allItems(seeds: ClosedRange<UInt64> = 1...150) throws -> [Item] {
        var out: [Item] = []
        for skill in try SkillGraph.loadBundled().skills { for seed in seeds { out.append(try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: Int(seed % 9), seed: seed)) } }
        return out
    }

    func testEveryKindHasTheExpectedClearPrompt() throws {
        var seen: [String: String] = [:]
        for item in try allItems() {
            let n = item.operands.first ?? 0
            let expected: String
            switch item.kind {
            case "countObjects": expected = "Tap \(item.target) dots"
            case "compareMore": expected = "Which group has more dots?"
            case "compareLess": expected = "Which group has fewer dots?"
            case "fillTo": expected = "How many more make \(item.workspace.total)?"
            case "addWithin10", "addMakeTen", "add2", "add2Regroup", "add3": expected = "How many altogether?"
            case "subtractWithin10", "subtractWithin20", "sub2", "sub2Regroup", "sub3": expected = "How many are left?"
            case "tensDigit", "tens3Digit": expected = "How many tens are in \(n)?"
            case "onesDigit", "ones3Digit": expected = "How many ones are in \(n)?"
            case "hundredsDigit": expected = "How many hundreds are in \(n)?"
            default: XCTFail("a kind with no audited prompt: \(item.kind)"); continue
            }
            XCTAssertEqual(item.prompt, expected, item.kind)
            seen[item.kind] = item.prompt
        }
        XCTAssertEqual(seen.count, 19, "every kind in the track is audited: \(seen.keys.sorted())")
    }

    func testPromptsAreShortAndNeverATeachingLecture() throws {
        for item in try allItems() {
            let words = item.prompt.split(separator: " ").count
            XCTAssertLessThanOrEqual(words, 8, item.prompt)
            let lower = item.prompt.lowercased()
            for strategy in ["first", "then", "trade", "regroup", "carry", "borrow", "make 10 first"] { XCTAssertFalse(lower.contains(strategy), "\(item.kind): \"\(item.prompt)\" teaches instead of asking") }
            XCTAssertTrue(item.prompt.hasSuffix("?") || item.kind == "countObjects", "a question, or a clear action: \(item.prompt)")
        }
    }

    func testNoPromptEverStatesTheAnswerAndTheSpokenLineSaysOnlyWhatIsOnScreen() throws {
        func numerals(_ text: String) -> Set<Int> { Set(text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }) }
        for item in try allItems() {
            // A tap item names how many to tap (that is the task), and a compare item shows both counts (the answer is one of them).
            if item.kind != "countObjects" && !item.kind.hasPrefix("compare") {
                XCTAssertFalse(TutorGuard.statesAnswer(item.prompt, answer: item.answerText), "\(item.kind): \(item.prompt) / \(item.answerText)")
            }
            // The spoken line reads the problem as shown; it adds no number of its own. (A given number can equal the answer, as in 5 + ? = 10.)
            XCTAssertTrue(numerals(item.spokenLine).isSubset(of: numerals(item.prompt).union(numerals(item.equation)).union(item.workspace.groups.isEmpty ? [] : Set(item.workspace.groups)).union([item.workspace.total, item.workspace.filled])), "\(item.kind): \(item.spokenLine)")
        }
    }

    func testTheSpokenLineIsTheQuestionPlusTheProblemReadNaturally() throws {
        var samples: [String: Item] = [:]
        for item in try allItems() { samples[item.kind] = item }
        for item in samples.values {
            let said = item.spokenLine
            XCTAssertTrue(said.hasPrefix(item.prompt), "the spoken line starts with the visible question: \(said)")
            for symbol in ["+", "\u{2212}", "-", "=", "?\u{200B}"] { XCTAssertFalse(said.contains(symbol), "no symbol read-out: \(said)") }
        }
        let fill = try ItemGenerators.make(generator: "makeTen", skillId: "make10", index: 0, seed: 1)
        XCTAssertEqual(fill.spokenLine, "How many more make 10? \(fill.workspace.filled) plus what makes 10.")
        let add = try ItemGenerators.make(generator: "addWithin10", skillId: "add10", index: 0, seed: 1)
        XCTAssertEqual(add.spokenLine, "How many altogether? \(add.operands[0]) plus \(add.operands[1]).")
        let sub = try ItemGenerators.make(generator: "subtractWithin20", skillId: "sub20", index: 0, seed: 1)
        XCTAssertEqual(sub.spokenLine, "How many are left? \(sub.operands[0]) take away \(sub.operands[1]).")
        let cmp = try ItemGenerators.make(generator: "compare", skillId: "compare", index: 0, seed: 1)
        XCTAssertEqual(cmp.spokenLine, "\(cmp.prompt) Is it \(cmp.workspace.groups[0]), or \(cmp.workspace.groups[1])?")
    }

    func testTheCompareLineAsksInsteadOfShowingTwoBareNumbers() throws {
        for item in try allItems() where item.kind.hasPrefix("compare") {
            XCTAssertEqual(item.equation, "\(item.workspace.groups[0]) or \(item.workspace.groups[1])?")
            XCTAssertFalse(item.equation.contains("  "), "no double-space gap")
        }
    }
}
