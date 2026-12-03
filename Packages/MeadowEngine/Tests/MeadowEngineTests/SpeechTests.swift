import XCTest
@testable import MeadowEngine

/// Intent: the spoken audio should not sound like a robot (captain's feedback on build 2, STEERING 2026-12-02 PR 7).
final class SpeechTests: XCTestCase {
    private func v(_ name: String, _ lang: String, _ q: VoiceCandidate.Quality) -> VoiceCandidate {
        VoiceCandidate(id: "com.apple.\(name).\(lang).\(q)", name: name, language: lang, quality: q)
    }

    func testPremiumBeatsEnhancedBeatsStandard() {
        let list = [v("Samantha", "en-US", .standard), v("Zoe", "en-US", .enhanced), v("Ava", "en-US", .premium)]
        XCTAssertEqual(SpeechVoice.best(from: list)?.name, "Ava")
        XCTAssertEqual(SpeechVoice.best(from: Array(list.dropLast()))?.name, "Zoe")
    }

    func testUSEnglishBeatsOtherEnglishAtEqualQualityButQualityWins() {
        let sameQuality = [v("Daniel", "en-GB", .enhanced), v("Zoe", "en-US", .enhanced)]
        XCTAssertEqual(SpeechVoice.best(from: sameQuality)?.name, "Zoe")
        let better = [v("Zoe", "en-US", .enhanced), v("Daniel", "en-GB", .premium)]
        XCTAssertEqual(SpeechVoice.best(from: better)?.name, "Daniel")
    }

    func testPreferredNameBreaksTiesAndOrderBreaksTheRest() {
        let list = [v("Zoe", "en-US", .enhanced), v("Nicky", "en-US", .enhanced), v("Ava", "en-US", .enhanced)]
        XCTAssertEqual(SpeechVoice.best(from: list)?.name, "Ava")
        let none = [v("Zoe", "en-US", .standard), v("Yuri", "en-US", .standard)]
        XCTAssertEqual(SpeechVoice.best(from: none)?.name, "Zoe")
    }

    func testNonEnglishIsIgnoredAndNoEnglishGivesNil() {
        XCTAssertEqual(SpeechVoice.best(from: [v("Amelie", "fr-CA", .premium), v("Tom", "en-AU", .standard)])?.name, "Tom")
        XCTAssertNil(SpeechVoice.best(from: [v("Amelie", "fr-CA", .premium)]))
        XCTAssertNil(SpeechVoice.best(from: []))
    }

    func testSentencesSplitAtEndsAndKeepDecimals() {
        XCTAssertEqual(SpeechText.sentences("How many altogether? 3 plus 4."), ["How many altogether?", "3 plus 4."])
        XCTAssertEqual(SpeechText.sentences("Count them. All counted!  There are 7."), ["Count them.", "All counted!", "There are 7."])
        XCTAssertEqual(SpeechText.sentences("It is 3.5 long"), ["It is 3.5 long"])
        XCTAssertEqual(SpeechText.sentences("   "), [])
    }

    func testSymbolsBecomeWords() {
        XCTAssertEqual(SpeechText.words("3 + 4 = 7"), "3 plus 4 makes 7")
        XCTAssertEqual(SpeechText.words("9 − 4"), "9 take away 4")
        XCTAssertEqual(SpeechText.words("9-4"), "9 take away 4")
        XCTAssertEqual(SpeechText.words("a well-done 3 × 2"), "a well-done 3 times 2")
    }

    func testEveryRealItemsSpokenLineSurvivesIntoSentences() throws {
        for skill in try SkillGraph.loadBundled().skills {
            for seed in UInt64(1)...12 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: Int(seed % 9), seed: seed)
                let said = SpeechText.sentences(item.spokenLine).joined(separator: " ")
                XCTAssertFalse(said.isEmpty, item.kind)
                XCTAssertFalse(said.contains("+") || said.contains("="), "\(item.kind): \(said)")
            }
        }
    }
}
