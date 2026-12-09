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

    func testRenderScriptListMatchesTheFixedLines() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts/voice/lines.txt")
        let listed = try String(contentsOf: url).split(separator: "\n").map(String.init)
        XCTAssertEqual(listed, FixedLines.all(), "scripts/voice/lines.txt is out of date; regenerate it")
    }

    func testTheWelcomeLinePlaysAsThreeClips() {
        let parts = clips.segments(for: FixedLines.welcome)
        XCTAssertEqual(parts.count, 3)
        XCTAssertTrue(parts.allSatisfy { if case .clip = $0 { return true } else { return false } })
    }

    func testASentenceWithANumberIsLeftToThePhoneVoice() {
        let parts = clips.segments(for: "How many altogether? 3 plus 4.")
        guard parts.count == 2, case .clip(let sentence, _) = parts[0] else { return XCTFail("\(parts)") }
        XCTAssertEqual(sentence, "How many altogether?")
        XCTAssertEqual(parts[1], .text("3 plus 4."))
    }

    func testClipLookupIgnoresExtraSpaces() {
        let c = SpokenClips(voice: "t", clips: ["Hello there.": .init(file: "a.m4a", seconds: 1)])
        XCTAssertEqual(c.file(for: "Hello   there."), "a.m4a")
        XCTAssertNil(c.file(for: "Hello there"))
    }

    func testNoClipsMeansEveryPartIsText() {
        XCTAssertEqual(SpokenClips(voice: "", clips: [:]).segments(for: "One. Two."), [.text("One."), .text("Two.")])
    }
}
