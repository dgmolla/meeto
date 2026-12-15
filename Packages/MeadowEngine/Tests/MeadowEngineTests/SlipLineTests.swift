import XCTest
@testable import MeadowEngine

/// the lines Bee says for a slip are reviewed, short, kind, and never give the answer.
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
        // "One ten" names the unit the tens place counts, as the trade steps say "a ten", so it counts no amount; a line that says
        // ten as an amount is still caught, and `TutorGuard` still catches a line that states an answer of ten.
        let amounts = words.indices.filter { !(words[$0] == "ten" && $0 > 0 && words[$0 - 1] == "one") }.map { words[$0] }
        for w in numberWords where amounts.contains(w) { out.append("number word \(w)") }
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

    /// The captain asked for the trade lines to say how much a place goes down by: "go down by one ten or down by one hundred".
    func testOneTenNamesAPlaceButTenAsAnAmountFails() {
        XCTAssertEqual(Self.problems(in: line("Think about the trade. Did the tens go down by one ten?"), answers: []), [])
        XCTAssertEqual(Self.problems(in: line("Take away ten."), answers: []), ["number word ten"])
        XCTAssertEqual(Self.problems(in: line("Did the tens go down by ten?"), answers: []), ["number word ten"])
    }

    // MARK: The shipped file

    func testEveryShippedLineIsReviewedShortKindAndSafe() throws {
        let lines = try shippedFile()
        XCTAssertFalse(lines.isEmpty)
        XCTAssertEqual(Set(lines.map(\.id)).count, lines.count, "line ids are unique")
        for l in lines { XCTAssertEqual(Self.problems(in: l, answers: []), [], l.id) }
    }

    /// Asked as the tutor asks, with the place the slip happened, so a slip whose only lines name another place has none.
    func testEveryWrongChoiceOnEverySkillHasALineAtBothRungs() throws {
        let lines = SlipLines(lines: try shippedFile())
        var missing = Set<String>(), asked = Set<String>()
        for skill in try SkillGraph.loadBundled().skills {
            for seed in 1...2000 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: seed % 7, seed: UInt64(seed))
                for slip in item.choiceSlips.compactMap({ $0 }) {
                    let place = slip.place(on: item), key = "\(item.kind).\(slip.rawValue)\(place.map { " in the \($0)" } ?? "")"
                    asked.insert(key)
                    for rung in 1...2 where lines.text(kind: item.kind, slip: slip, rung: rung, place: place) == nil { missing.insert("\(key) at rung \(rung)") }
                }
            }
        }
        XCTAssertGreaterThan(asked.count, 60)
        XCTAssertEqual(missing.sorted(), [], "no line")
        for rung in 1...2 { XCTAssertTrue(lines.lines.contains { $0.kind == "any" && $0.slip == .tappedBeforeLooking && $0.rung == rung }) }
    }

    /// A line that names a place is said only for a slip that happened there (MDW-87): on 652 - 381 the tens line was said for a kept hundred.
    func testALineThatNamesAPlaceIsSaidOnlyForASlipInThatPlace() {
        let tens = SlipLine(id: "t", kind: "sub3", slip: .keptTheTen, place: .tens, rung: 1, text: "Tens.", reviewed: "captain")
        let hundreds = SlipLine(id: "h", kind: "sub3", slip: .keptTheTen, place: .hundreds, rung: 1, text: "Hundreds.", reviewed: "captain")
        let anyPlace = SlipLine(id: "n", kind: "sub3", slip: .keptTheTen, rung: 1, text: "Trade.", reviewed: "captain")
        let lines = SlipLines(lines: [anyPlace, tens, hundreds])
        XCTAssertEqual(lines.text(kind: "sub3", slip: .keptTheTen, rung: 1, place: .hundreds), "Hundreds.")
        XCTAssertEqual(lines.text(kind: "sub3", slip: .keptTheTen, rung: 1, place: .tens), "Tens.", "the place's own line comes before one that names none")
        XCTAssertEqual(lines.text(kind: "sub3", slip: .keptTheTen, rung: 1, place: .ones), "Trade.")
        XCTAssertEqual(lines.text(kind: "sub3", slip: .keptTheTen, rung: 1), "Trade.", "no known place: only a line that names none")
        XCTAssertNil(SlipLines(lines: [tens]).text(kind: "sub3", slip: .keptTheTen, rung: 1, place: .hundreds), "never the tens line for a hundred")
        let unread = SlipLine(id: "u", kind: "sub3", slip: .keptTheTen, place: .hundreds, rung: 1, text: "Unread.", reviewed: nil)
        XCTAssertNil(SlipLines(lines: [tens, unread]).text(kind: "sub3", slip: .keptTheTen, rung: 1, place: .hundreds), "an unread line for the place is not replaced by another place's")
    }

    /// Where a take-away trade slip happened, from the problem's digits: 654 - 383 is short only in the tens, 542 - 128 and 15 - 7 in the ones.
    func testATradeSlipHappenedInTheShortPlaceOrTheOneAboveIt() {
        func sub(_ a: Int, _ b: Int, kind: String) -> Item {
            Item(id: "s", skillId: "s", kind: kind, type: .multipleChoice, prompt: "How many are left?", equation: "\(a) \u{2212} \(b) = ?",
                 workspace: Workspace(filled: a - b, total: a, takeAway: true, blocks: [a]), choices: [a - b], correctChoice: 0, target: a - b)
        }
        let cases: [(Item, WalkPlace, WalkPlace)] = [
            (sub(654, 383, kind: "sub3"), .tens, .hundreds), (sub(542, 128, kind: "sub3"), .ones, .tens),
            (sub(305, 168, kind: "sub3"), .ones, .tens), (sub(52, 27, kind: "sub2Regroup"), .ones, .tens), (sub(15, 7, kind: "subtractWithin20"), .ones, .tens),
        ]
        for (item, smaller, kept) in cases {
            XCTAssertEqual(Slip.smallerFromLarger.place(on: item), smaller, item.equation)
            XCTAssertEqual(Slip.keptTheTen.place(on: item), kept, item.equation)
            XCTAssertNil(Slip.countedOneOff.place(on: item), "a slip that names no trade")
        }
        let add = Item(id: "a", skillId: "a", kind: "add3", type: .multipleChoice, prompt: "How many altogether?", equation: "341 + 467 = ?",
                       workspace: Workspace(filled: 341, total: 808, blocks: [341, 467]), choices: [808], correctChoice: 0, target: 808)
        XCTAssertNil(Slip.keptTheTen.place(on: add), "adding has no trade to keep")
    }

    func testNoShippedLineStatesTheAnswerOfAnyItemItIsSpokenOn() throws {
        let lines = try shippedFile()
        for skill in try SkillGraph.loadBundled().skills {
            for seed in 1...300 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: seed % 7, seed: UInt64(seed))
                for slip in Set(item.choiceSlips.compactMap { $0 }) + [.tappedBeforeLooking] {
                    for l in lines where (l.kind == item.kind || l.kind == "any") && l.slip == slip && (l.place == nil || l.place == slip.place(on: item)) {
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
