import XCTest
@testable import MeadowEngine

/// The worked example is a walkthrough: ordered steps, each pointing at part of the picture, ending on the
/// example's own result, and never saying the kid's own answer.
final class WorkedExampleTests: XCTestCase {
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }

    /// Every item the app can make, with a nearby example for it.
    func pairs(seeds: ClosedRange<UInt64> = 1...120) throws -> [(item: Item, example: Item)] {
        var out: [(Item, Item)] = []
        for skill in try graph().skills {
            for seed in seeds {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: Int(seed % 9), seed: seed)
                out.append((item, try ItemGenerators.nearby(of: item, generator: skill.generator, seed: seed)))
            }
        }
        return out
    }

    func testEveryKindWalksThroughAtLeastThreeStepsEachWithSomethingHighlighted() throws {
        var kinds = Set<String>()
        for (_, ex) in try pairs() {
            kinds.insert(ex.kind)
            let steps = WorkedExample.steps(for: ex)
            XCTAssertGreaterThanOrEqual(steps.count, 3, ex.kind)
            XCTAssertTrue(steps.dropLast().allSatisfy { $0.highlight != .none }, "every step but the closing one points at something: \(ex.kind)")
            // A step that only counts says no line, so it has no caption either: its numbers are the picture.
            XCTAssertTrue(steps.allSatisfy { $0.spoken.isEmpty ? ($0.counting != nil && $0.caption.isEmpty) : !$0.caption.isEmpty }, "every step says a line or counts")
        }
        let expected: Set<String> = ["countObjects", "compareMore", "compareLess", "addWithin10", "addMakeTen", "fillTo", "subtractWithin10", "subtractWithin20",
                                     "tensDigit", "onesDigit", "hundredsDigit", "tens3Digit", "ones3Digit", "add2", "add2Regroup", "sub2", "sub2Regroup", "add3", "sub3"]
        XCTAssertEqual(kinds, expected, "every kind in the bundled track has a walkthrough")
    }

    func testNoStepEverSaysTheKidsOwnAnswer() throws {
        for (item, ex) in try pairs() {
            for step in WorkedExample.steps(for: ex) {
                for text in [step.caption, step.spoken, step.running ?? ""] {
                    XCTAssertFalse(TutorGuard.statesAnswer(text, answer: item.answerText), "\(item.kind) \(item.answerText): \"\(text)\"")
                }
            }
        }
    }

    func testEveryNumberAStepMentionsIsCoveredByAllNumbers() throws {
        for (_, ex) in try pairs(seeds: 1...40) {
            XCTAssertTrue(WorkedExample.numbers(in: WorkedExample.steps(for: ex)).isSubset(of: ex.allNumbers), ex.kind)
        }
    }

    func testTheLastStepShowsTheExamplesOwnResult() throws {
        for (_, ex) in try pairs() {
            let last = WorkedExample.steps(for: ex).last!
            XCTAssertEqual(last.running, ex.answerText, "\(ex.kind): the walkthrough ends on the example's result")
        }
    }

    func testHighlightsPointInsideThePicture() throws {
        for (_, ex) in try pairs() {
            let slots = ex.kind == "countObjects" ? 20 : ex.workspace.total
            for step in WorkedExample.steps(for: ex) {
                switch step.highlight {
                case .dots(let r): XCTAssertTrue(r.lowerBound >= 0 && r.upperBound <= slots, "\(ex.kind) \(r) of \(slots)")
                case .group(let g): XCTAssertTrue(g < ex.workspace.groups.count, ex.kind)
                case .allGroups: XCTAssertFalse(ex.workspace.groups.isEmpty, ex.kind)
                case .takenAway(let n): XCTAssertTrue(n > 0 && n < ex.workspace.total, ex.kind)
                case .place(let p):
                    XCTAssertFalse(ex.workspace.blocks.isEmpty, ex.kind)
                    if p == .hundreds { XCTAssertTrue(ex.workspace.blocks.contains { $0 >= 100 }, ex.kind) }
                case .none: break
                }
            }
        }
    }

    func testCountingNeverReadsOutARunningCount() throws {
        let ex = try ItemGenerators.make(generator: "countObjects", skillId: "count20", index: 0, seed: 3)
        let steps = WorkedExample.steps(for: ex)
        XCTAssertEqual(steps.dropLast().compactMap(\.running), [], "the dots light up in rows; only the last step says the total")
        XCTAssertEqual(steps.first?.highlight, .dots(0..<1))
    }

    func testRegroupingExamplesShowTheTrade() throws {
        for (_, ex) in try pairs() where ["add2Regroup", "sub2Regroup", "add3", "sub3"].contains(ex.kind) {
            let steps = WorkedExample.steps(for: ex)
            let said = steps.map(\.caption).joined(separator: " ")
            if ex.kind == "add2Regroup" || ex.kind == "sub2Regroup" { XCTAssertTrue(said.contains("Trade"), "\(ex.kind): \(said)") }
            XCTAssertEqual(steps.last?.highlight, WalkHighlight.none)
        }
    }

    func testTheWorkedExampleTurnCarriesTheStepsAndTheExampleAndNoNumbersInItsText() throws {
        let g = try graph()
        let item = try ItemGenerators.make(generator: "addWithin10", skillId: "add10", index: 0, seed: 4)
        let example = try ItemGenerators.nearby(of: item, generator: "addWithin10", seed: 4)
        var prior: [TutorTurn] = []
        var last: TutorTurn?
        for _ in 0..<3 {
            let turn = ScriptedFallbackPolicy().nextTurn(for: TutorContext(item: item, skillName: g.skill("add10")!.kidName, attempts: [], priorTurns: prior, nearbyExample: example, doNotState: item.answerText))
            prior.append(turn); last = turn
        }
        XCTAssertEqual(last?.kind, .workedExample)
        XCTAssertEqual(last?.walkthrough, WorkedExample.steps(for: example))
        XCTAssertEqual(last?.example, example)
        XCTAssertFalse(last!.text.contains(where: \.isNumber))
        XCTAssertNotEqual(last?.example?.id, item.id, "never the kid's own item")
    }

    func testWalkthroughsAreDeterministic() throws {
        let ex = try ItemGenerators.make(generator: "threeDigit", skillId: "add3", index: 2, seed: 9)
        XCTAssertEqual(WorkedExample.steps(for: ex), WorkedExample.steps(for: ex))
    }
}

/// Borrowing must never go through a negative number, especially across a zero in the tens place.
final class WalkthroughBorrowingTests: XCTestCase {
    func sub3(_ a: Int, _ b: Int) -> Item {
        Item(id: "t", skillId: "add3", kind: "sub3", type: .multipleChoice, prompt: "", equation: "\(a) \u{2212} \(b) = ?",
             workspace: Workspace(filled: a - b, total: a, takeAway: true, blocks: [a]), choices: [a - b, 1, 2, 3], correctChoice: 0, target: a - b)
    }

    func testBorrowingAcrossAZeroTradesAHundredFirst() {
        let steps = WorkedExample.steps(for: sub3(305, 148))
        let said = steps.map(\.caption)
        XCTAssertTrue(said[0].contains("no tens to trade"), said.joined(separator: " | "))
        XCTAssertTrue(said[1].contains("Trade a ten for ten ones"))
        XCTAssertEqual(steps.last?.running, "157")
        for step in steps { XCTAssertFalse(step.caption.contains("-"), step.caption); XCTAssertFalse((step.running ?? "").contains("-")) }
    }

    func testEveryThreeDigitSubtractionWalksThroughNonNegativeNumbersAndEndsOnTheResult() {
        for a in stride(from: 201, through: 999, by: 7) {
            for b in stride(from: 101, to: a, by: 13) {
                let ex = sub3(a, b)
                let steps = WorkedExample.steps(for: ex)
                for step in steps {
                    XCTAssertFalse(step.caption.contains("-"), "\(a) - \(b): \(step.caption)")
                    XCTAssertFalse((step.running ?? "").contains("-"), "\(a) - \(b)")
                }
                XCTAssertEqual(steps.last?.running, "\(a - b)", "\(a) - \(b)")
                // The per-place results add back up to the answer.
                let places = steps.filter { $0.caption.hasPrefix("Take away the") }.compactMap { Int($0.running ?? "") }
                XCTAssertEqual(places.count, 3)
                XCTAssertEqual(places[2] * 100 + places[1] * 10 + places[0], a - b, "\(a) - \(b)")
            }
        }
    }

    func testTwoDigitTradesStayNonNegativeToo() throws {
        for seed in UInt64(1)...300 {
            let ex = try ItemGenerators.make(generator: "sub2Regroup", skillId: "sub2r", index: 0, seed: seed)
            let steps = WorkedExample.steps(for: ex)
            let places = steps.filter { $0.caption.hasPrefix("Take away the") }.compactMap { Int($0.running ?? "") }
            XCTAssertEqual(places.count, 2)
            XCTAssertEqual(places[1] * 10 + places[0], ex.target, ex.equation)
        }
    }
}
