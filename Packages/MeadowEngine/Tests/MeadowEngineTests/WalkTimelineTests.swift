import XCTest
@testable import MeadowEngine

/// MDW-210 piece 1: a worked example plays from one timeline, each beat timed from the clips Bee already ships.
final class WalkTimelineTests: XCTestCase {
    let clips = SpokenClips.bundled
    let pace = WalkPace.steady

    /// Every worked example the app can show, by the kind of skill it is for.
    func examples(seeds: ClosedRange<UInt64> = 1...60) throws -> [Item] {
        var out: [Item] = []
        for skill in try SkillGraph.loadBundled().skills {
            for seed in seeds {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: Int(seed % 9), seed: seed)
                out.append(try ItemGenerators.nearby(of: item, generator: skill.generator, seed: seed))
            }
        }
        return out
    }

    func example(kind: String, where match: (Item) -> Bool = { _ in true }) throws -> Item {
        let found = try examples(seeds: 1...400).first { $0.kind == kind && match($0) }
        return try XCTUnwrap(found, kind)
    }

    func testCountingSevenIsTenBeatsTheSevenNumbersOnTheirOwn() throws {
        let item = try example(kind: "countObjects") { $0.target == 7 }
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        XCTAssertEqual(timeline.beats.map(\.sentence), ["Touch the first dot.", "1", "2", "3", "4", "5", "6", "7", "All counted.", "There are 7."])
        // The still tone says 1 to 6 and the ending tone says 7.
        XCTAssertEqual(timeline.beats[1].files, [clips.numbers.still["1"]!.file])
        XCTAssertEqual(timeline.beats[6].files, [clips.numbers.still["6"]!.file])
        XCTAssertEqual(timeline.beats[7].files, [clips.numbers.ending["7"]!.file])
        // Each dot fills as its number is said, and the dots filled so far stay filled.
        XCTAssertEqual(timeline.beats[1].marked, 0..<1)
        XCTAssertEqual(timeline.beats[7].marked, 0..<7)
        XCTAssertEqual(timeline.beats[9].highlight, .dots(0..<7))
    }

    func testEveryBeatStartsWhenTheClipBeforeItEndsPlusThePause() throws {
        let item = try example(kind: "countObjects") { $0.target == 7 }
        let steps = WorkedExample.steps(for: item)
        let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
        XCTAssertEqual(timeline.beats[0].start, 0)
        for (a, b) in zip(timeline.beats, timeline.beats.dropFirst()) {
            let pause: Double
            if a.step != b.step { pause = pace.line + pace.step } else if a.kind == .count && b.kind == .count { pause = pace.count } else { pause = pace.line }
            XCTAssertEqual(b.start, a.end + pause, accuracy: 1e-9, "\(a.sentence) then \(b.sentence)")
        }
        // The manifest's own seconds: "Touch the first dot." lasts as long as its clip.
        XCTAssertEqual(timeline.beats[0].duration, clips.clips["Touch the first dot."]!.seconds, accuracy: 1e-9)
        // The counting demo at the steady pace is as long as the plan measured (14.7 s) to within the manifest's rounding.
        XCTAssertEqual(timeline.duration, 14.7, accuracy: 0.6)
    }

    func testAJoinedSentenceLastsItsClipsPlusThePieceGaps() throws {
        let item = try example(kind: "addWithin10")
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        let last = try XCTUnwrap(timeline.beats.last)
        let playback = try XCTUnwrap(clips.playback(for: last.sentence))
        XCTAssertEqual(last.duration, playback.seconds, accuracy: 1e-9)
        if playback.files.count > 1 {
            let lengths = last.files.map { f in (Array(clips.clips.values) + Array(clips.numbers.still.values) + Array(clips.numbers.ending.values)).first { $0.file == f }!.seconds }
            XCTAssertEqual(last.duration, lengths.reduce(0, +) + SpokenClips.pieceGap * Double(lengths.count - 1), accuracy: 1e-9)
        }
    }

    func testEveryBeatOfEveryExampleHasAClipForItsWords() throws {
        for item in try examples() {
            let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
            for beat in timeline.beats where beat.kind != .silent {
                XCTAssertFalse(beat.files.isEmpty, "\(item.kind) \(item.equation): no clip for \"\(beat.sentence)\"")
            }
            XCTAssertEqual(Set(timeline.beats.map(\.step)), Set(0..<timeline.stepCount), "every step has a beat: \(item.kind)")
            XCTAssertEqual(timeline.beats.map(\.start), timeline.beats.map(\.start).sorted())
        }
    }

    func testTakingAwayCrossesTheDotsOffOneAtATimeAfterTheLine() throws {
        let item = try example(kind: "subtractWithin10")
        let steps = WorkedExample.steps(for: item)
        let taken = steps[1].highlight == .none ? 0 : { if case .takenAway(let n) = steps[1].highlight { return n } else { return 0 } }()
        let beats = WalkTimeline.make(steps: steps, clips: clips, pace: pace).beats(ofStep: 1)
        XCTAssertEqual(beats.map(\.kind), [.line] + Array(repeating: .silent, count: taken))
        XCTAssertEqual(beats.map(\.crossed), [0] + Array(1...taken))
        // The crosses stay on the picture while Bee counts what is left.
        let after = WalkTimeline.make(steps: steps, clips: clips, pace: pace).beats(ofStep: 2)
        XCTAssertTrue(after.allSatisfy { $0.crossed == taken })
    }

    func testMakingTenSlidesTheDotsThatFillTheFirstFrameAsTheLinePlays() throws {
        let item = try example(kind: "addMakeTen")
        let g = item.workspace.groups, need = 10 - g[0]
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        XCTAssertEqual(timeline.beats(ofStep: 1).first?.slide, g[0]..<(g[0] + need))
        XCTAssertNil(timeline.beats(ofStep: 0).first?.slide)
        XCTAssertNil(timeline.beats(ofStep: 2).first?.slide)
    }

    func testPartsOfFiveCountsTheEmptySpotsAsTheyFill() throws {
        let item = try example(kind: "fillTo")
        let f = item.workspace.filled, total = item.workspace.total
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        let counts = timeline.beats.filter { $0.kind == .count }
        XCTAssertEqual(counts.map(\.sentence), (1...(total - f)).map(String.init))
        XCTAssertEqual(counts.last?.marked, f..<total)
    }

    func testCountingOnSaysTheNumbersAfterTheStartingGroup() throws {
        let item = try example(kind: "addWithin10")
        let g = item.workspace.groups
        let counts = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats.filter { $0.kind == .count }
        XCTAssertEqual(counts.map(\.sentence), ((g[0] + 1)...(g[0] + g[1])).map(String.init))
        XCTAssertEqual(counts.last?.highlight, .dots(0..<(g[0] + g[1])))
    }

    func testPaceNeverChangesTheOrderOfBeats() throws {
        let item = try example(kind: "sub2Regroup")
        let steps = WorkedExample.steps(for: item)
        let a = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
        let b = WalkTimeline.make(steps: steps, clips: clips, pace: WalkPace(count: 0.1, line: 0.1, step: 0, start: 0))
        XCTAssertEqual(a.beats.map(\.sentence), b.beats.map(\.sentence))
        XCTAssertGreaterThan(a.duration, b.duration)
    }
}
