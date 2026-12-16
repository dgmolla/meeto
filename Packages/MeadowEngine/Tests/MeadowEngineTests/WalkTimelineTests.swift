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

    /// A clips set with no whole sentences, so "3 and 4 make 7." can only be said from its pieces.
    func testAPiecedSentenceLastsItsManifestClipsPlusThePieceGaps() throws {
        let pieced = SpokenClips(voice: clips.voice, clips: clips.clips, numbers: clips.numbers)
        let step = WalkStep(caption: "3 and 4 make 7.", highlight: .none)
        let timeline = WalkTimeline.make(steps: [step], clips: pieced, pace: pace)
        let manifest = [clips.numbers.still["3"]!, clips.clips["and"]!, clips.numbers.still["4"]!, clips.clips["make"]!, clips.numbers.ending["7"]!]
        XCTAssertEqual(timeline.beats.count, 1)
        XCTAssertEqual(timeline.beats[0].files, manifest.map(\.file))
        XCTAssertEqual(timeline.beats[0].duration, manifest.map(\.seconds).reduce(0, +) + 0.06 * 4, accuracy: 1e-9, "five clips, four 0.06 s gaps")
    }

    func testPlaceValueBlocksAreCountedBetweenTheKindAndHowManyThereAre() throws {
        let item = try example(kind: "tensDigit")
        let tens = item.workspace.blocks[0] / 10 % 10
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        let step = try XCTUnwrap(timeline.beats.first { $0.sentence == "The tall sticks are tens." }?.step)
        let beats = timeline.beats(ofStep: step)
        XCTAssertEqual(beats.map(\.sentence).first, "The tall sticks are tens.")
        XCTAssertEqual(beats.dropFirst().dropLast().map(\.sentence), (1...tens).map(String.init))
        XCTAssertEqual(beats.dropFirst().dropLast().map(\.blocks), (1...tens).map { Optional($0) })
        XCTAssertEqual(beats.last?.sentence, "There are \(tens).")
    }

    func testMakingTenKeepsTheSlidingDotsOutOfTheirSpotsUntilTheSlide() throws {
        let item = try example(kind: "addMakeTen")
        let a = item.workspace.groups[0], need = 10 - a
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        XCTAssertTrue(timeline.beats(ofStep: 0).allSatisfy { $0.pendingSlide == a..<(a + need) })
        XCTAssertNil(timeline.beats(ofStep: 1).first?.pendingSlide)
        XCTAssertTrue(timeline.beats(ofStep: 2).allSatisfy { $0.pendingSlide == nil })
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

    /// The picture takes everything from one beat: before the slide the spots are empty, from the slide beat on they are filled for good.
    func testTheShownBeatFillsTheFirstFramesSpotsFromTheSlideOnAndForGood() throws {
        let item = try example(kind: "addMakeTen")
        let a = item.workspace.groups[0]
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace)
        XCTAssertEqual(timeline.shown(at: nil)?.pendingSlide, a..<10, "before any beat the first step's picture")
        let slideBeat = try XCTUnwrap(timeline.firstBeat(ofStep: 1))
        for index in slideBeat..<timeline.beats.count { XCTAssertNil(timeline.shown(at: index)?.pendingSlide, "beat \(index) has the spots filled") }
        XCTAssertEqual(timeline.shown(at: slideBeat - 1)?.pendingSlide, a..<10)
    }

    /// F29, the captain's number trail: each counted number sits in its dot and stays, the big number counts up with Bee, and the last
    /// number moves down to become the answer only when she says it.
    func testCountingSevenKeepsEachNumberInItsDotAndHandsTheLastDownAsTheAnswer() throws {
        let item = try example(kind: "countObjects") { $0.target == 7 }
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        XCTAssertEqual(beats[0].numbers, [:])
        XCTAssertNil(beats[0].running)
        XCTAssertEqual(beats[1].numbers, [0: 1])
        XCTAssertEqual(beats[3].numbers, [0: 1, 1: 2, 2: 3])
        XCTAssertEqual(beats.dropFirst().prefix(7).map(\.running), ["1", "2", "3", "4", "5", "6", "7"])
        // The numbers stay while Bee says "All counted.", and the answer is not set before "There are 7."
        XCTAssertEqual(beats[8].numbers, [0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6, 6: 7])
        XCTAssertEqual(beats[8].running, "7")
        XCTAssertFalse(beats[8].handedDown)
        // On "There are 7." the 7 leaves its dot to become the answer.
        XCTAssertEqual(beats[9].numbers, [0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6])
        XCTAssertEqual(beats[9].running, "7")
        XCTAssertTrue(beats[9].handedDown)
    }

    func testCountingTenContinuesTheTrailOnTheSecondRow() throws {
        let item = try example(kind: "countObjects") { $0.target == 10 }
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        let sixth = try XCTUnwrap(beats.first { $0.sentence == "6" })
        XCTAssertEqual(sixth.numbers, [0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6])
        XCTAssertEqual(sixth.marked, 0..<6)
    }

    func testPlaceValueCountsTheTensOnTheirBlocksAndSetsTheResultOnlyWhenBeeSaysIt() throws {
        let item = try example(kind: "tensDigit") { ($0.workspace.blocks.first ?? 0) / 10 % 10 == 3 }
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        let tensKind = try XCTUnwrap(beats.first { $0.sentence == "The tall sticks are tens." })
        XCTAssertNil(tensKind.running)
        let counts = beats.filter { $0.kind == .count && $0.highlight == .place(.tens) }
        XCTAssertEqual(counts.map(\.running), ["1", "2", "3"])
        XCTAssertEqual(counts.last?.numbers, [0: 1, 1: 2, 2: 3])
        let there = try XCTUnwrap(beats.first { $0.sentence == "There are 3." })
        XCTAssertEqual(there.running, "3")
        XCTAssertTrue(there.handedDown)
        let onesKind = try XCTUnwrap(beats.first { $0.sentence == "The little dots are ones." })
        XCTAssertEqual(onesKind.numbers, [:])
        XCTAssertNil(onesKind.running)
    }

    func testMakingTenSetsTenOnlyAfterTheDotsHaveSlid() throws {
        let item = try example(kind: "addMakeTen")
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        let slideAt = try XCTUnwrap(beats.firstIndex { $0.slide != nil })
        XCTAssertNotEqual(beats[slideAt].running, "10")
        XCTAssertEqual(beats[slideAt + 1].running, "10")
        XCTAssertEqual(beats[slideAt + 1].kind, .silent)
    }

    func testComparingNumbersEachGroupsDotsFromItsOwnFirstSlot() throws {
        let item = try example(kind: "compareMore")
        let g = item.workspace.groups
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        let last = try XCTUnwrap(beats.last { $0.step == 1 && $0.kind == .count })
        XCTAssertEqual(last.numbers[0], 1)
        XCTAssertEqual(last.numbers[g[0]], 1)
        XCTAssertEqual(last.numbers[g[0] + g[1] - 1], g[1])
    }

    /// F29: the caption follows the beat. A line shows its own sentence, a count the numbers said so far in that run, and a silent beat keeps
    /// the caption before it, so "There are 3." is not up while Bee counts the tens.
    func testTheCaptionFollowsTheBeatAndNeverGivesTheCountAway() throws {
        let item = try example(kind: "tensDigit") { ($0.workspace.blocks.first ?? 0) / 10 % 10 == 3 }
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        let kind = try XCTUnwrap(beats.firstIndex { $0.sentence == "The tall sticks are tens." })
        XCTAssertEqual(beats[kind...].prefix(5).map(\.caption), ["The tall sticks are tens.", "1", "1, 2", "1, 2, 3", "There are 3."])
        let swap = try XCTUnwrap(timelineWithSilentBeats().beats.first { $0.kind == .silent })
        XCTAssertEqual(swap.caption, "Take away 2.")
    }

    private func timelineWithSilentBeats() -> WalkTimeline {
        let steps = [WalkStep(caption: "Start with 5 dots.", highlight: .dots(0..<5), running: "5"),
                     WalkStep(caption: "Take away 2.", highlight: .takenAway(2), running: "5 \u{2212} 2", event: .crossOff(count: 2))]
        return WalkTimeline.make(steps: steps, clips: clips, pace: pace)
    }

    /// F33: a step's value is up from its first line, so "6 + ?" and "9 − 3" are seen; a result Bee says later waits for her words.
    func testAStepsValueIsUpFromItsFirstLineUnlessBeeSaysItLater() throws {
        let item = try example(kind: "subtractWithin10")
        let steps = WorkedExample.steps(for: item)
        let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
        let total = item.workspace.total, taken = steps[1].running
        XCTAssertEqual(timeline.beats(ofStep: 0).first?.running, "\(total)")
        XCTAssertEqual(timeline.beats(ofStep: 1).first?.running, taken, "\"Take away 3.\" shows its value")
        XCTAssertEqual(timeline.beats(ofStep: 2).first?.running, taken, "\"Count what is left.\" shows its value until the count begins")
        let fill = WalkTimeline.make(steps: WorkedExample.steps(for: try example(kind: "fillTo")), clips: clips, pace: pace)
        XCTAssertEqual(fill.beats(ofStep: 1).first?.running, WorkedExample.steps(for: try example(kind: "fillTo"))[1].running)
        let ten = WalkTimeline.make(steps: WorkedExample.steps(for: try example(kind: "addMakeTen")), clips: clips, pace: pace)
        let first = try XCTUnwrap(ten.beats(ofStep: 0).first?.running)
        XCTAssertEqual(ten.beats(ofStep: 1).first?.running, first, "the slide's own 10 waits for the dots to arrive")
    }

    /// F33: a trade step lights the same place as the step before, so the total Bee is talking about (the 12) stays up through it.
    func testATradeStepKeepsTheTotalOfTheStepBefore() throws {
        for kind in ["add2Regroup", "add3"] {
            let steps = WorkedExample.steps(for: try example(kind: kind))
            let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
            var checked = 0
            for i in 1..<steps.count where steps[i].highlight == steps[i - 1].highlight {
                if case .place = steps[i].highlight, let before = timeline.beats(ofStep: i - 1).last?.running {
                    checked += 1
                    XCTAssertEqual(timeline.beats(ofStep: i).first?.running, before, "\(kind) step \(i) keeps \(before)")
                }
            }
            XCTAssertGreaterThan(checked, 0, "\(kind) has a step that lights the same place again")
        }
    }

    /// F35: a count of one place never lands on another: the beat says which place its numbers are on.
    func testNumbersCountedOnOnesBlocksAreMarkedAsOnesNotTens() throws {
        let item = try example(kind: "tensDigit") { $0.workspace.blocks[0] % 10 > 0 && $0.workspace.blocks[0] / 10 % 10 > 0 }
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        XCTAssertEqual(beats.last { $0.kind == .count }?.numbersPlace, .ones)
        XCTAssertEqual(beats.first { $0.kind == .count }?.numbersPlace, .tens)
        let dots = WalkTimeline.make(steps: WorkedExample.steps(for: try example(kind: "countObjects")), clips: clips, pace: pace).beats
        XCTAssertNil(dots.last?.numbersPlace)
    }

    /// F34: the number that moves down is the one counted last, and it is named only until it has moved.
    func testTheLastNumberCountedKnowsItsDotUntilItMovesDown() throws {
        let item = try example(kind: "countObjects") { $0.target == 7 }
        let beats = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: clips, pace: pace).beats
        XCTAssertEqual(beats.dropFirst().prefix(7).map(\.leadSlot), (0..<7).map { Optional($0) })
        XCTAssertEqual(beats[8].leadSlot, 6)
        XCTAssertNil(beats[9].leadSlot)
        XCTAssertTrue(beats[9].handedDown)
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
