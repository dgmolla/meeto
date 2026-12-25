import XCTest
@testable import MeadowEngine

/// Parts 1 to 3 of the human-voice plan: every sentence Bee says that is fixed text has a recorded clip in the app, and a sentence
/// with numbers is said by one whole clip when it has one, else by number clips (0 to 999, still going or ending) joined with template clips, and the hand-off greeting is said by "Hi there!" for every nickname.
final class SpokenClipsTests: XCTestCase {
    private let clips = SpokenClips.bundled
    /// The bundled clips without the whole sentences: what plays for a sentence that has no whole clip (three-digit problems, a sentence that never passed). The sweeps judge it too.
    private lazy var pieced = SpokenClips(voice: clips.voice, clips: clips.clips, numbers: clips.numbers)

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
        let lines = Set((FixedLines.all() + FixedLines.templatePieces()).map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") })
        XCTAssertEqual(clips.clips.keys.filter { !lines.contains($0) }.sorted(), [], "a clip for a line no longer spoken; re-run render.py")
    }

    /// The clips are judged at one pause (SENTENCE_PAUSE in voice_common.py) and played at another unless the two agree; the same goes for the gap inside a joined sentence.
    func testPlayerPausesMatchTheOnesTheClipsAreJudgedAt() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts/voice/voice_common.py")
        let lines = try String(contentsOf: url).split(separator: "\n")
        func value(_ name: String) -> Double? { lines.first { $0.hasPrefix("\(name) = ") }.flatMap { Double($0.dropFirst("\(name) = ".count)) } }
        XCTAssertEqual(value("SENTENCE_PAUSE"), SpokenClips.sentencePause)
        XCTAssertEqual(value("PIECE_GAP"), SpokenClips.pieceGap)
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

    func testRenderScriptPieceListMatchesTheTemplatePieces() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts/voice/pieces.txt")
        // `MEADOW_WRITE_LINES=1 swift test --filter testRenderScriptPieceListMatchesTheTemplatePieces` rewrites the list after Bee's words change.
        if ProcessInfo.processInfo.environment["MEADOW_WRITE_LINES"] != nil {
            try (FixedLines.templatePieces().joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
        let listed = try String(contentsOf: url).split(separator: "\n").map(String.init)
        XCTAssertEqual(listed, FixedLines.templatePieces(), "scripts/voice/pieces.txt is out of date; regenerate it")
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

    /// The captain's words for the finish tune: Bee reads the Done card (title, flower line, why it grew, streak, sticker) from recorded clips, never the phone voice.
    func testTheDoneCardIsReadInTheOrderItShowsAndEverySentenceHasRecordedClips() {
        XCTAssertEqual(FixedLines.doneText(justBloomed: false, grewToday: true, streak: 3, sticker: true),
                       "Done for today! Your flower grew today. It grew because you finished. 3 days in a row. A sticker for you.")
        XCTAssertEqual(FixedLines.doneText(justBloomed: true, grewToday: true, streak: 1, sticker: false),
                       "Done for today! Your flower bloomed! It grew because you finished. 1 day in a row.")
        XCTAssertEqual(FixedLines.doneText(justBloomed: false, grewToday: false, streak: 12, sticker: true),
                       "Done for today! Your flower is growing. It grew because you finished. 12 days in a row. A sticker for you.")
        for (bloomed, grew) in [(true, true), (false, true), (false, false)] {
            for streak in [1, 2, 9, 14, 365] {
                let text = FixedLines.doneText(justBloomed: bloomed, grewToday: grew, streak: streak, sticker: true)
                let parts = clips.segments(for: text, recorded: true)
                XCTAssertEqual(parts.count, 5, text)
                for part in parts { if case .text(let said) = part { XCTFail("the phone voice would read \"\(said)\"") } }
            }
        }
    }

    func testTheWelcomeLinePlaysAsThreeClips() {
        let parts = clips.segments(for: FixedLines.welcome, recorded: true)
        XCTAssertEqual(parts.count, 3)
        XCTAssertTrue(parts.allSatisfy { if case .clip = $0 { return true } else { return false } })
    }

    func testOneVoiceSpeaksALineSoASentenceWithNoClipSendsTheWholeLineToThePhoneVoice() {
        let parts = clips.segments(for: "How many altogether? Seven plus a number nobody recorded, 1234.", recorded: true)
        XCTAssertEqual(parts, [.text("How many altogether?"), .text("Seven plus a number nobody recorded, 1234.")])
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

    // MARK: Numbers

    /// Typed from how a person would say each sentence: a number with more words after it keeps the voice going, the last one ends it.
    func testSentencesAreCutAtTheirNumbersWithTheLastOneEnding() {
        XCTAssertEqual(SpeechText.parts("707 plus 276."), [.number(707, ending: false), .words("plus"), .number(276, ending: true)])
        XCTAssertEqual(SpeechText.parts("Is it 7, or 8?"), [.words("Is it"), .number(7, ending: false), .words("or"), .number(8, ending: true)])
        XCTAssertEqual(SpeechText.parts("Count what is left over: 6."), [.words("Count what is left over:"), .number(6, ending: true)])
        XCTAssertEqual(SpeechText.parts("How many tens are in 859?"), [.words("How many tens are in"), .number(859, ending: true)])
        XCTAssertEqual(SpeechText.parts("5 problems today."), [.number(5, ending: false), .words("problems today.")])
        XCTAssertEqual(SpeechText.parts("Add the tens: 0 and 7, plus the new ten, make 8."),
                       [.words("Add the tens:"), .number(0, ending: false), .words("and"), .number(7, ending: false), .words("plus the new ten, make"), .number(8, ending: true)])
    }

    /// A number with no clip must never be read as a nearby one: these have no parts, so the line goes to the phone voice.
    func testNumbersThatHaveNoClipHaveNoParts() {
        for sentence in ["Take 1000 away.", "Add 3.5 more.", "Add 007 more.", "Tap 10s.", "Take -3 away.", "Take 1,234 away.", "There are none."] {
            XCTAssertNil(SpeechText.parts(sentence), sentence)
        }
        XCTAssertEqual(SpeechText.parts("Take 999 away.")?[1], .number(999, ending: false))
    }

    func testEveryNumberFrom0To999HasAStillClipAndAnEndingClip() {
        for n in 0...999 {
            for (tone, table) in [("still", clips.numbers.still), ("ending", clips.numbers.ending)] {
                guard let file = table[String(n)]?.file, let url = clips.url(forFile: file) else { XCTFail("no \(tone) clip for \(n)"); continue }
                XCTAssertGreaterThan((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0, 0, "\(tone) \(n)")
            }
        }
        XCTAssertEqual(Set(clips.numbers.still.values.map(\.file)).intersection(Set(clips.numbers.ending.values.map(\.file))), [], "one file said both tones")
    }

    func testAJoinedSentencePlaysItsNumbersAndPiecesInOrderWithTheRightTones() throws {
        let segments = clips.segments(for: "707 plus 276.", recorded: true)
        guard case .joined(_, let files) = try XCTUnwrap(segments.first), segments.count == 1 else { return XCTFail("\(segments)") }
        XCTAssertEqual(files, [clips.numbers.still["707"]?.file, clips.file(for: "plus"), clips.numbers.ending["276"]?.file].compactMap { $0 })
        XCTAssertEqual(files.count, 3)
    }

    /// What each number clip file says, and in which tone, read back from the manifest rather than from the code that joins.
    private var numberOfFile: [String: (n: Int, ending: Bool)] {
        var out: [String: (Int, Bool)] = [:]
        for (key, entry) in clips.numbers.still { out[entry.file] = (Int(key)!, false) }
        for (key, entry) in clips.numbers.ending { out[entry.file] = (Int(key)!, true) }
        return out
    }

    /// Seeded sweep: every problem, walkthrough step, step prompt, hint and session opening the generators make across many seeds plays wholly from clips, and,
    /// pieced from number and template clips (a sentence with a whole clip is checked by the hearing in scripts/voice/render_whole.py instead), the numbers its clips say, in order and tone, are the digits of the sentence.
    private func assertEveryLineIsRecorded(seeds: Range<UInt64>) throws {
        let graph = try SkillGraph.loadBundled()
        let texts = FixedLines.spokenTexts(seeds: seeds, graph: graph)
        XCTAssertGreaterThan(texts.count, 1000)
        let said = numberOfFile
        var joined = 0
        for text in Set(texts) {
            XCTAssertFalse(clips.segments(for: text, recorded: true).contains { if case .text = $0 { return true } else { return false } }, "falls back to the phone voice: \(text)")
            let segments = pieced.segments(for: text, recorded: true)
            XCTAssertFalse(segments.contains { if case .text = $0 { return true } else { return false } }, "no pieced clips either: \(text)")
            for (sentence, segment) in zip(SpeechText.sentences(text), segments) {
                guard case .joined(_, let files) = segment else { continue }
                joined += 1
                let digits = sentence.split(whereSeparator: { !$0.isNumber }).map { Int($0)! }
                let heard = files.compactMap { said[$0] }
                XCTAssertEqual(heard.map(\.n), digits, sentence)
                // Only a number that closes the sentence ("707 plus 276.") falls; any number with words after it keeps the voice going.
                let closes = sentence.trimmingCharacters(in: CharacterSet(charactersIn: ".?!")).hasSuffix(String(digits.last!))
                XCTAssertEqual(heard.map(\.ending), Array(repeating: false, count: heard.count - 1) + [closes], sentence)
                for f in files { XCTAssertGreaterThan((try? FileManager.default.attributesOfItem(atPath: clips.url(forFile: f)!.path)[.size] as? Int) ?? 0, 0, sentence) }
            }
        }
        XCTAssertGreaterThan(joined, 50, "the sweep met almost no sentences with numbers")
    }

    /// scripts/voice/voice_common.py piece_text decides a piece's tone from its last character: a piece before a number must not end a sentence, and the last piece must.
    func testPiecesBeforeANumberDoNotCloseASentenceAndTheLastOneDoes() throws {
        let graph = try SkillGraph.loadBundled()
        for sentence in FixedLines.numberSentences(seeds: 0..<150, graph: graph) {
            let parts = try XCTUnwrap(SpeechText.parts(sentence), sentence)
            for (i, part) in parts.enumerated() {
                guard case .words(let text) = part else { continue }
                let closes = ".?!".contains(text.last!)
                XCTAssertEqual(closes, i == parts.count - 1, "\(text) in \(sentence)")
            }
        }
    }

    func testSeededSweepEveryLineWithNumbersPlaysFromClips() throws { try assertEveryLineIsRecorded(seeds: 0..<150) }
    func testSeededSweepOtherSeedsAlsoPlayFromClips() throws { try assertEveryLineIsRecorded(seeds: 150..<500) }

    func testSessionOpeningIsCoveredForEveryCountAndSkill() throws {
        let graph = try SkillGraph.loadBundled()
        for skill in graph.skills {
            for count in 1..<40 {
                let parts = clips.segments(for: FixedLines.sessionIntro(skill: skill.kidName, count: count), recorded: true)
                XCTAssertFalse(parts.contains { if case .text = $0 { return true } else { return false } }, "\(skill.kidName) \(count)")
            }
        }
    }

    // MARK: Greeting

    private func isClip(_ segment: SpeechSegment) -> String? { if case .clip(_, let f) = segment { return f } else { return nil } }

    private let stand = SpokenClips(voice: "t", clips: ["Hi there!": .init(file: "there.m4a", seconds: 1), "Let's see where you are.": .init(file: "see.m4a", seconds: 1)])

    /// MDW-109: the captain chose no name clips for now, so any nickname is greeted with "Hi there!".
    func testAnyNicknameIsGreetedWithHiThere() {
        XCTAssertEqual(stand.segments(for: "\(FixedLines.greetingPrefix)Maya! Let's see where you are.", recorded: true).compactMap(isClip), ["there.m4a", "see.m4a"])
        for nickname in ["Xyzzy", "Zo\u{EB}", "7"] {
            XCTAssertEqual(stand.segments(for: "Hi, \(nickname)!", recorded: true).compactMap(isClip), ["there.m4a"], nickname)
        }
    }

    /// The greeting rule must not turn another sentence into "Hi there!".
    func testOnlyTheGreetingFallsBackToHiThere() {
        XCTAssertEqual(stand.segments(for: "Look at Maya!", recorded: true), [.text("Look at Maya!")])
        XCTAssertEqual(stand.segments(for: "Hi, Maya?", recorded: true), [.text("Hi, Maya?")])
        XCTAssertEqual(stand.segments(for: "Hi, !", recorded: true), [.text("Hi, !")])
    }

    func testAGreetingWithNoHiThereClipSendsTheLineToThePhoneVoice() {
        XCTAssertEqual(SpokenClips(voice: "t", clips: [:]).segments(for: "Hi, Xyzzy!", recorded: true), [.text("Hi, Xyzzy!")])
    }

    /// The hand-off line of any nickname plays wholly from clips, its greeting by the "Hi there!" clip.
    func testTheHandoffLinePlaysFromClipsForAnyNickname() throws {
        let hiThere = try XCTUnwrap(clips.clips["Hi there!"]?.file)
        for nickname in ["Maya", "Leo", "Qwxzv", "Aaliyah-Rose", "7", "\u{1F41D}", "Zo\u{EB} B."] {
            let parts = clips.segments(for: FixedLines.handoff(name: nickname))
            XCTAssertEqual(parts.count, 3, nickname)
            XCTAssertEqual(isClip(parts[0]), hiThere, nickname)
            XCTAssertFalse(parts.contains { isClip($0) == nil }, nickname)
        }
    }

    /// The hand-off screen speaks `handoff(name:)` alone; its title stays on screen. The title has no clip, so speaking it would send the whole line to the phone voice.
    func testTheHandoffTitleHasNoClipSoOnlyTheGreetingLineIsSpoken() {
        let title = FixedLines.handoffTitle(name: "Leo")
        XCTAssertEqual(title, "Pass the phone to Leo")
        XCTAssertTrue(clips.segments(for: FixedLines.stageText(title: title, line: FixedLines.handoff(name: "Leo"))).contains { isClip($0) == nil })
        XCTAssertFalse(clips.segments(for: FixedLines.handoff(name: "Leo")).contains { isClip($0) == nil })
    }

    func testTheWelcomeLinePlaysFromClipsByDefault() {
        XCTAssertFalse(clips.segments(for: FixedLines.welcome).contains { isClip($0) == nil })
    }

    /// Writes what the engine would play for a sample of sentences, for scripts/voice/check_joins.py to join and listen to.
    func testWriteJoinSampleWhenAsked() throws {
        guard let path = ProcessInfo.processInfo.environment["MEADOW_WRITE_JOINS"] else { return }
        let graph = try SkillGraph.loadBundled()
        let sentences = FixedLines.numberSentences(seeds: 0..<400, graph: graph).sorted()
        var sample: [[String: Any]] = []
        var rng = SeededGenerator(seed: 7)
        for sentence in sentences.shuffled(using: &rng).prefix(300) {
            guard case .joined(_, let files)? = pieced.segments(for: sentence, recorded: true).first else { continue }
            sample.append(["sentence": sentence, "files": files])
        }
        try JSONSerialization.data(withJSONObject: sample, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: path))
    }

    // MARK: Whole sentences (MDW-208, from the captain's "Speech doesn't sound natural": a number sentence said whole in one go, not pieced)

    private static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    private func listedWholeSentences() throws -> [String] {
        try String(contentsOf: Self.repoRoot.appendingPathComponent("scripts/voice/sentences.txt")).split(separator: "\n").map(String.init)
    }

    /// A sentence with a whole clip plays that one clip instead of its number and template clips; a sentence without one still plays pieced.
    func testAWholeSentenceClipPlaysInPlaceOfItsPieces() throws {
        let pieces = SpokenClips(voice: "t", clips: ["plus": .init(file: "plus.m4a", seconds: 1), "and": .init(file: "and.m4a", seconds: 1)],
                                 numbers: .init(still: ["38": .init(file: "38s.m4a", seconds: 1), "45": .init(file: "45s.m4a", seconds: 1)],
                                                ending: ["45": .init(file: "45e.m4a", seconds: 1)]),
                                 sentences: ["38 plus 45.": .init(file: "whole.m4a", seconds: 3)])
        XCTAssertEqual(pieces.segments(for: "38 plus 45.", recorded: true), [.clip(sentence: "38 plus 45.", file: "whole.m4a")])
        // A text with extra spaces still finds the whole clip; the segment names the sentence as it was written.
        XCTAssertEqual(pieces.segments(for: "38  plus 45.", recorded: true), [.clip(sentence: "38  plus 45.", file: "whole.m4a")])
        // A sentence with no whole clip ("38 and 45.") keeps today's clips.
        let other = pieces.segments(for: "38 and 45.", recorded: true)
        XCTAssertEqual(other, [.joined(sentence: "38 and 45.", files: ["38s.m4a", "and.m4a", "45e.m4a"])])
    }

    /// The captain's rule (d:b798cf2a): the shipped clips stay. Whole clips are added beside them under new names and never reuse a shipped file.
    func testWholeClipsReuseNoShippedFile() {
        let shipped = Set(clips.clips.values.map(\.file) + clips.numbers.still.values.map(\.file) + clips.numbers.ending.values.map(\.file))
        XCTAssertEqual(clips.sentences.values.map(\.file).filter { shipped.contains($0) }, [])
    }

    /// Everything the generators make for a skill other than the three-digit one is on the list the whole clips are made from. Seeds 0..<500 cost seconds; the full list is rebuilt with MEADOW_WRITE_LINES.
    func testTheWholeSentenceListHoldsTheSentencesOfTheFirstSeeds() throws {
        let graph = try SkillGraph.loadBundled()
        if ProcessInfo.processInfo.environment["MEADOW_WRITE_LINES"] != nil {
            let url = Self.repoRoot.appendingPathComponent("scripts/voice/sentences.txt")
            try (FixedLines.wholeSentences(graph: graph).joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
        let listed = Set(try listedWholeSentences())
        XCTAssertGreaterThan(listed.count, 5000, "the list of whole sentences read far too few")
        XCTAssertEqual(FixedLines.wholeSentences(seeds: 0..<500, graph: graph).filter { !listed.contains($0) }, [], "scripts/voice/sentences.txt is out of date; regenerate it")
    }

    /// Each listed sentence has a whole clip that is not empty, or is named in sentences.json's `unmade` (it never passed words, pace and no break, so it plays pieced).
    func testEveryListedSentenceHasAWholeClipOrIsNamedUnmade() throws {
        struct File: Codable { let unmade: [String] }
        let url = Self.repoRoot.appendingPathComponent("Packages/MeadowEngine/Sources/MeadowEngine/Clips/sentences.json")
        let unmade = Set(try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).unmade)
        var missing: [String] = [], empty: [String] = []
        for sentence in try listedWholeSentences() {
            guard let file = clips.wholeFile(for: sentence) else { if !unmade.contains(sentence) { missing.append(sentence) }; continue }
            let size = (try? FileManager.default.attributesOfItem(atPath: clips.url(forFile: file)?.path ?? "")[.size] as? Int) ?? 0
            if (size ?? 0) == 0 { empty.append(sentence) }
        }
        XCTAssertEqual(Array(missing.prefix(10)), [], "listed sentences with no whole clip and not named unmade; run scripts/voice/render_whole.py")
        XCTAssertEqual(Array(empty.prefix(10)), [])
        XCTAssertEqual(unmade.filter { clips.wholeFile(for: $0) != nil }.sorted(), [])
    }
}
