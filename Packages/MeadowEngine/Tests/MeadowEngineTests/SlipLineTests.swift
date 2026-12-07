import XCTest
@testable import MeadowEngine

/// MDW-77 part 1: the lines Bee says for a slip are reviewed, short, kind, and never give the answer.
final class SlipLineTests: XCTestCase {
    static let banned = ["test", "exam", "score", "grade", "wrong", "mistake", "incorrect", "fail", "failed", "bad", "oops", "lose", "lost", "red"]
    static let numberWords = ["zero", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]

    /// Everything a line may not be, for one line and the answers it could sit beside.
    static func problems(in line: SlipLine, answers: [String]) -> [String] {
        var out: [String] = []
        let words = line.text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
        if (line.reviewed ?? "").isEmpty { out.append("unreviewed") }
        if line.text.isEmpty { out.append("empty") }
        if words.count > SlipLines.maxWords { out.append("over \(SlipLines.maxWords) words") }
        for w in banned where words.contains(w) { out.append("banned word \(w)") }
        if line.text.contains(where: \.isNumber) { out.append("a digit") }
        for w in numberWords where words.contains(w) { out.append("number word \(w)") }
        for a in answers where TutorGuard.statesAnswer(line.text, answer: a) { out.append("states the answer \(a)") }
        return out
    }

    func shippedFile() throws -> [SlipLine] {
        try SlipLines.loadBundled().lines
    }

    func testTheAppLoadsTheShippedLinesAndServesOne() throws {
        let served = SlipLines.bundled.text(kind: "add2Regroup", slip: .leftOutNewTen, rung: 1)
        XCTAssertEqual(served, "Look at the ones. Did they make a new tall stick?")
        XCTAssertEqual(SlipLines.bundled.text(kind: "fillTo", slip: .tappedBeforeLooking, rung: 1), "Let's look first. Point to each part of the picture.")
    }

    // MARK: The rules fail on a bad line

    func line(_ text: String, reviewed: String? = "captain") -> SlipLine {
        SlipLine(id: "t", kind: "add2", slip: .countedOneOff, rung: 1, text: text, reviewed: reviewed)
    }

    func testAGoodLinePasses() {
        XCTAssertEqual(Self.problems(in: line("Count the little dots again, one at a time."), answers: ["7"]), [])
    }

    func testAnUnreviewedLineFails() {
        XCTAssertEqual(Self.problems(in: line("Count again.", reviewed: nil), answers: []), ["unreviewed"])
        XCTAssertEqual(Self.problems(in: line("Count again.", reviewed: ""), answers: []), ["unreviewed"])
    }

    func testALineOverTwelveWordsFails() {
        XCTAssertEqual(Self.problems(in: line("One two three four five six seven eight nine ten eleven twelve thirteen"), answers: []).contains("over 12 words"), true)
        XCTAssertFalse(Self.problems(in: line("Look at the dots, then count each one slowly and carefully, please."), answers: []).contains("over 12 words"))
    }

    func testABannedWordFails() {
        for text in ["That is a mistake.", "Not a wrong answer, just look.", "Nice try on the test.", "Your score is fine.", "Time for your grade."] {
            XCTAssertFalse(Self.problems(in: line(text), answers: []).filter { $0.hasPrefix("banned") }.isEmpty, text)
        }
    }

    func testALineThatStatesTheAnswerFails() {
        XCTAssertEqual(Self.problems(in: line("Is it 85?"), answers: ["85"]).contains("states the answer 85"), true)
        XCTAssertEqual(Self.problems(in: line("It is eight."), answers: ["8"]).contains("states the answer 8"), true)
    }

    // MARK: The shipped file

    func testEveryShippedLineIsReviewedShortKindAndSafe() throws {
        let lines = try shippedFile()
        XCTAssertFalse(lines.isEmpty)
        XCTAssertEqual(Set(lines.map(\.id)).count, lines.count, "line ids are unique")
        for l in lines { XCTAssertEqual(Self.problems(in: l, answers: []), [], l.id) }
    }

    func testEveryWrongChoiceOnEverySkillHasALineAtBothRungs() throws {
        let lines = try shippedFile()
        var wanted = Set<String>()
        for skill in try SkillGraph.loadBundled().skills {
            for seed in 1...2000 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: seed % 7, seed: UInt64(seed))
                for slip in item.choiceSlips.compactMap({ $0 }) { wanted.insert("\(item.kind).\(slip.rawValue)") }
            }
        }
        XCTAssertGreaterThan(wanted.count, 60)
        for pair in wanted.sorted() {
            for rung in 1...2 {
                XCTAssertTrue(lines.contains { "\($0.kind).\($0.slip.rawValue)" == pair && $0.rung == rung }, "no line for \(pair) at rung \(rung)")
            }
        }
        for rung in 1...2 { XCTAssertTrue(lines.contains { $0.kind == "any" && $0.slip == .tappedBeforeLooking && $0.rung == rung }) }
    }

    func testNoShippedLineStatesTheAnswerOfAnyItemItIsSpokenOn() throws {
        let lines = try shippedFile()
        for skill in try SkillGraph.loadBundled().skills {
            for seed in 1...300 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: seed % 7, seed: UInt64(seed))
                for slip in Set(item.choiceSlips.compactMap { $0 }) + [.tappedBeforeLooking] {
                    for l in lines where (l.kind == item.kind || l.kind == "any") && l.slip == slip {
                        XCTAssertFalse(TutorGuard.statesAnswer(l.text, answer: item.answerText), "\(l.id) on \(item.equation)")
                    }
                }
            }
        }
    }

    func testOnlyReviewedLinesAreServed() {
        let drafted = SlipLine(id: "a", kind: "add2", slip: .countedOneOff, rung: 1, text: "Draft.", reviewed: nil)
        let read = SlipLine(id: "b", kind: "add2", slip: .countedOneOff, rung: 1, text: "Read.", reviewed: "captain")
        XCTAssertNil(SlipLines(lines: [drafted]).text(kind: "add2", slip: .countedOneOff, rung: 1))
        XCTAssertEqual(SlipLines(lines: [drafted, read]).text(kind: "add2", slip: .countedOneOff, rung: 1), "Read.")
    }
}
