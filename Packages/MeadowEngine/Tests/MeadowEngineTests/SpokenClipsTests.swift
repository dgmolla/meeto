import XCTest
@testable import MeadowEngine

/// Part 1 of the human-voice plan: every sentence Bee says that is fixed text has a recorded clip in the app.
final class SpokenClipsTests: XCTestCase {
    private let clips = SpokenClips.bundled

    private func fileSize(_ sentence: String) -> Int? {
        guard let file = clips.file(for: sentence), let url = clips.url(forFile: file) else { return nil }
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
    }

    func testEveryFixedLineHasAClipFileThatIsNotEmpty() {
        let lines = FixedLines.all()
        XCTAssertGreaterThan(lines.count, 150, "the list of fixed lines read far too few")
        let missing = lines.filter { (fileSize($0) ?? 0) == 0 }
        XCTAssertEqual(missing, [], "lines with no clip; run scripts/voice/render.py")
    }

    /// The list is built from seeds 0..<150; a different run of seeds finds a fixed sentence the generators make that the list missed.
    func testSentencesFromOtherSeedsAreCovered() throws {
        let graph = try SkillGraph.loadBundled()
        let found = FixedLines.sweep(seeds: 150..<400, graph: graph)
        XCTAssertEqual(found.filter { (fileSize($0) ?? 0) == 0 }.sorted(), [])
    }

    func testEveryClipInTheManifestIsStillAFixedLine() {
        let lines = Set(FixedLines.all().map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") })
        XCTAssertEqual(clips.clips.keys.filter { !lines.contains($0) }.sorted(), [], "a clip for a line no longer spoken; re-run render.py")
    }

    /// The clips are judged at one pause (SENTENCE_PAUSE in voice_common.py) and played at another unless the two agree.
    func testPlayerPauseMatchesTheOneTheClipsAreJudgedAt() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts/voice/voice_common.py")
        let line = try String(contentsOf: url).split(separator: "\n").first { $0.hasPrefix("SENTENCE_PAUSE = ") }
        XCTAssertEqual(Double(line?.dropFirst("SENTENCE_PAUSE = ".count) ?? ""), SpokenClips.sentencePause)
    }

    func testRenderScriptListMatchesTheFixedLines() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts/voice/lines.txt")
        // `MEADOW_WRITE_LINES=1 swift test --filter testRenderScriptListMatchesTheFixedLines` rewrites the list after Bee's words change.
        if ProcessInfo.processInfo.environment["MEADOW_WRITE_LINES"] != nil {
            try (FixedLines.all().joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
        let listed = try String(contentsOf: url).split(separator: "\n").map(String.init)
        XCTAssertEqual(listed, FixedLines.all(), "scripts/voice/lines.txt is out of date; regenerate it")
    }

    /// Speaker looks up one sentence at a time, so a multi-sentence entry would ship a clip that nothing plays.
    func testEveryFixedLineIsOneSentence() {
        for entry in FixedLines.all() { XCTAssertEqual(SpeechText.sentences(entry), [entry], entry) }
    }

    func testEveryStageScreenSentenceIsFixedAndSplitsCleanly() {
        let text = FixedLines.stageText(title: FixedLines.placementDoneTitle(recheck: false), line: FixedLines.placementDoneLine(recheck: false))
        XCTAssertEqual(SpeechText.sentences(text), ["Great start!", "Thanks for showing me.", "Your first day is waiting."])
        XCTAssertEqual(SpeechText.sentences(FixedLines.stageText(title: "meadow", line: "Hi!")), ["meadow.", "Hi!"])
    }

    func testTheEngineFallbackLinesAndPlacementLinesHaveClips() {
        for line in [FixedLines.stepSlipFallback, FixedLines.teachSlipFallback, FixedLines.placementIntroLine, FixedLines.placementDoneLine(recheck: true),
                     FixedLines.welcomeTitle + ".", FixedLines.placementIntroTitle(recheck: true) + "."] {
            for sentence in SpeechText.sentences(line) { XCTAssertNotNil(clips.file(for: sentence), sentence) }
        }
    }

    func testTheWelcomeLinePlaysAsThreeClips() {
        let parts = clips.segments(for: FixedLines.welcome, recorded: true)
        XCTAssertEqual(parts.count, 3)
        XCTAssertTrue(parts.allSatisfy { if case .clip = $0 { return true } else { return false } })
    }

    func testOneVoiceSpeaksALineSoANumberSentenceSendsTheWholeLineToThePhoneVoice() {
        let parts = clips.segments(for: "How many altogether? 3 plus 4.", recorded: true)
        XCTAssertEqual(parts, [.text("How many altogether?"), .text("3 plus 4.")])
    }

    func testALineWithEverySentenceRecordedPlaysClipsOnlyWhenTheRecordedVoiceIsOn() {
        XCTAssertEqual(clips.segments(for: FixedLines.welcome, recorded: false).count, 3)
        XCTAssertTrue(clips.segments(for: FixedLines.welcome, recorded: false).allSatisfy { if case .text = $0 { return true } else { return false } })
        XCTAssertTrue(clips.segments(for: FixedLines.welcome, recorded: true).allSatisfy { if case .clip = $0 { return true } else { return false } })
    }

    func testClipLookupIgnoresExtraSpaces() {
        let c = SpokenClips(voice: "t", clips: ["Hello there.": .init(file: "a.m4a", seconds: 1)])
        XCTAssertEqual(c.file(for: "Hello   there."), "a.m4a")
        XCTAssertNil(c.file(for: "Hello there"))
    }

    func testNoClipsMeansEveryPartIsText() {
        XCTAssertEqual(SpokenClips(voice: "", clips: [:]).segments(for: "One. Two.", recorded: true), [.text("One."), .text("Two.")])
    }
}
