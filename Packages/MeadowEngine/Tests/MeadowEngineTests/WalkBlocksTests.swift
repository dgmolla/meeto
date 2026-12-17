import XCTest
@testable import MeadowEngine

/// MDW-223 F5 remainder (the captain's ask for MDW-210: "an actual walk thru"): the walkthrough's blocks trade, and each place lights and crosses off
/// as Bee says its numbers.
extension WalkTimelineTests {
    private func pieced() -> SpokenClips { SpokenClips(voice: clips.voice, clips: clips.clips, numbers: clips.numbers) }

    // MARK: Layout

    func testTenOnesJoinIntoANewTenForTheLastNumber() {
        let join = WalkTrade(direction: .join, from: .ones, to: .tens)
        // 27 + 15: twelve ones, so ten of them join and 2 are left.
        let made = WalkBlocks.layout(numbers: [27, 15], trades: [WalkTradeProgress(trade: join, stage: .made)])
        XCTAssertEqual(made.counts.map(\.ones), [2, 0])
        XCTAssertEqual(made.counts.map(\.tens), [2, 1])
        XCTAssertEqual(made.transit, .init(shape: .tens, count: 1, area: .ones))
        let moved = WalkBlocks.layout(numbers: [27, 15], trades: [WalkTradeProgress(trade: join, stage: .moved)])
        XCTAssertEqual(moved.counts.map(\.tens), [2, 2])
        XCTAssertEqual(moved.fresh, [.tens: 1])
        XCTAssertNil(moved.transit)
    }

    func testATenBreaksIntoTenOnesAndAHundredIntoTenTens() {
        let tenBreak = WalkTrade(direction: .breakUp, from: .tens, to: .ones)
        // 52 - 17: 2 ones are not enough, so a ten breaks into ten ones: 4 tens and 12 ones.
        let made = WalkBlocks.layout(numbers: [52], trades: [WalkTradeProgress(trade: tenBreak, stage: .made)])
        XCTAssertEqual(made.counts[0].tens, 4)
        XCTAssertEqual(made.counts[0].ones, 2)
        XCTAssertEqual(made.transit, .init(shape: .ones, count: 10, area: .tens))
        // 305 - 168 trades a hundred for ten tens, then a ten for ten ones.
        let hundred = WalkTrade(direction: .breakUp, from: .hundreds, to: .tens)
        let both = WalkBlocks.layout(numbers: [305], trades: [WalkTradeProgress(trade: hundred, stage: .moved), WalkTradeProgress(trade: tenBreak, stage: .moved)])
        XCTAssertEqual([both.counts[0].hundreds, both.counts[0].tens, both.counts[0].ones], [2, 9, 15])
        XCTAssertEqual(both.fresh, [.tens: 10, .ones: 10])
    }

    /// 152 + 263 makes a new hundred from 11 tens: the walkthrough sizes each place to the biggest picture the trade passes through, so the picture
    /// list is the start, the tens gone, and the new hundred in place.
    func testPicturesAreTheStartAndEachStageOfTheTrade() {
        let hundredJoin = WalkTrade(direction: .join, from: .tens, to: .hundreds)
        let pictures = WalkBlocks.pictures(numbers: [152, 263], trades: [hundredJoin])
        XCTAssertEqual(pictures.count, 3)
        XCTAssertEqual(pictures[0].counts.map(\.tens), [5, 6])
        XCTAssertEqual(pictures[1].counts.map(\.tens), [1, 0], "ten tens leave: the last number's six first, then four of the first's")
        XCTAssertEqual(pictures[1].transit, .init(shape: .hundreds, count: 1, area: .tens))
        XCTAssertEqual(pictures[2].counts.map(\.hundreds), [1, 3])
        XCTAssertEqual(WalkBlocks.pictures(numbers: [152, 263], trades: []).count, 1)
    }

    // MARK: Timeline

    func testAddingWithANewTenJoinsTheOnesWhileBeeSaysTradeThenTheTenSitsInTheTens() throws {
        let item = try example(kind: "add2Regroup")
        let steps = WorkedExample.steps(for: item)
        let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
        let tradeStep = try XCTUnwrap(steps.firstIndex { $0.blocks?.trade != nil })
        XCTAssertEqual(steps[tradeStep].blocks?.trade, WalkTrade(direction: .join, from: .ones, to: .tens))
        let beat = try XCTUnwrap(timeline.beats(ofStep: tradeStep).first { $0.sentence.hasPrefix("Trade ten ones") })
        // Nothing has moved as the sentence starts; the ten ones join a third of the way in and the stick has moved to the tens by three quarters.
        XCTAssertEqual(beat.picture.trades, [])
        XCTAssertEqual(beat.cues.map(\.offset), [beat.duration * 0.35, beat.duration * 0.75])
        XCTAssertEqual(beat.cues.map { $0.picture.trades.map(\.stage) }, [[.made], [.moved]])
        // The trade stays for every later beat, so the tens step draws the new ten.
        let later = try XCTUnwrap(timeline.beats.last { $0.step > tradeStep })
        XCTAssertEqual(later.picture.trades.map(\.stage), [.moved])
        // Before the trade step nothing is traded.
        XCTAssertEqual(timeline.beats[0].picture.trades, [])
    }

    func testTakingAwayWithATradeBreaksATenWhileBeeSaysTrade() throws {
        let item = try example(kind: "sub2Regroup")
        let steps = WorkedExample.steps(for: item)
        let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
        let tradeStep = try XCTUnwrap(steps.firstIndex { $0.blocks?.trade != nil })
        XCTAssertEqual(steps[tradeStep].blocks?.trade, WalkTrade(direction: .breakUp, from: .tens, to: .ones))
        let beat = try XCTUnwrap(timeline.beats(ofStep: tradeStep).first { $0.sentence.hasPrefix("Trade a ten") })
        XCTAssertEqual(beat.cues.map { $0.picture.trades.map(\.stage) }, [[.made], [.moved]])
        // The ones step after it starts with the ten ones already in the ones.
        let ones = try XCTUnwrap(timeline.beats.first { $0.step == tradeStep + 1 })
        XCTAssertEqual(ones.picture.trades.map(\.stage), [.moved])
    }

    func testEveryTradeInAnyExampleFinishesAndIsNeverLeftHalfMoved() throws {
        for item in try examples() where StepList.supports(item.kind) {
            let steps = WorkedExample.steps(for: item)
            let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
            let trades = steps.compactMap { $0.blocks?.trade }
            let last = try XCTUnwrap(timeline.beats.last)
            XCTAssertEqual(last.cues.last?.picture.trades.map(\.trade) ?? last.picture.trades.map(\.trade), trades, item.equation)
            XCTAssertTrue((last.cues.last?.picture ?? last.picture).trades.allSatisfy { $0.stage == .moved }, item.equation)
        }
    }

    /// "Add the ones: 4 and 5 make 9." said from its pieces: each number lights its own group at the moment its clip starts.
    func testEachNumberInAnAddSentenceLightsItsOwnGroupAtItsClip() throws {
        let item = try example(kind: "add2") { $0.operands[0] % 10 + $0.operands[1] % 10 < 10 }
        let a = item.operands[0] % 10, b = item.operands[1] % 10
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: pieced(), pace: pace)
        let beat = try XCTUnwrap(timeline.beats.first { $0.sentence == "Add the ones: \(a) and \(b) make \(a + b)." })
        XCTAssertEqual(beat.cues.map { $0.picture.group }, [0, 1, nil])
        // The first number starts after "Add the ones:" and the piece gap; the second after "and"; each at the clip before it ends.
        let intro = clips.clips["Add the ones:"]!.seconds, first = clips.numbers.still[String(a)]!.seconds, and = clips.clips["and"]!.seconds
        let gap = SpokenClips.pieceGap
        XCTAssertEqual(beat.cues[0].offset, intro + gap, accuracy: 1e-9)
        XCTAssertEqual(beat.cues[1].offset, intro + gap + first + gap + and + gap, accuracy: 1e-9)
    }

    /// A sentence said whole has no word times: the groups light at an estimated share of it, still in order and inside the sentence.
    func testASentenceSaidWholeLightsItsGroupsInOrderInsideTheClip() throws {
        let item = try example(kind: "add2") { $0.operands[0] % 10 + $0.operands[1] % 10 < 10 }
        let a = item.operands[0] % 10, b = item.operands[1] % 10
        let sentence = "Add the ones: \(a) and \(b) make \(a + b)."
        let whole = SpokenClips(voice: clips.voice, clips: clips.clips, numbers: clips.numbers, sentences: [sentence: .init(file: "whole.m4a", seconds: 3.0)])
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: whole, pace: pace)
        let beat = try XCTUnwrap(timeline.beats.first { $0.sentence == sentence })
        XCTAssertEqual(beat.duration, 3.0)
        XCTAssertEqual(beat.cues.map { $0.picture.group }, [0, 1, nil])
        XCTAssertEqual(beat.cues.map(\.offset), beat.cues.map(\.offset).sorted())
        XCTAssertTrue(beat.cues.allSatisfy { $0.offset >= 0 && $0.offset < 3.0 })
    }

    func testTheNewTenIsLitAsBeeSaysPlusTheNewTen() throws {
        let item = try example(kind: "add2Regroup")
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: pieced(), pace: pace)
        let beat = try XCTUnwrap(timeline.beats.first { $0.sentence.hasPrefix("Add the tens:") && $0.sentence.contains("plus the new ten") })
        XCTAssertEqual(beat.cues.map { $0.picture.focusNew }, [false, false, true, false])
        XCTAssertEqual(beat.cues.map { $0.picture.group }, [0, 1, nil, nil])
    }

    /// Crossing off in take-away: one block at a time from "take away" until the number of blocks to take away has been said.
    func testTheOnesAreCrossedOffOneAtATimeAsBeeSaysTakeAway() throws {
        let item = try example(kind: "sub2Regroup")
        let taken = item.operands[1] % 10
        let timeline = WalkTimeline.make(steps: WorkedExample.steps(for: item), clips: pieced(), pace: pace)
        let beat = try XCTUnwrap(timeline.beats.first { $0.sentence.hasPrefix("Take away the ones:") })
        XCTAssertEqual(beat.cues.map { $0.picture.crossed[.ones] }, Array(1...taken).map { Optional($0) })
        XCTAssertEqual(beat.cues.map(\.offset), beat.cues.map(\.offset).sorted())
        // The first block is crossed as the words begin, and the last before Bee says what is left.
        let parts = try XCTUnwrap(pieced().partTimes(of: beat.sentence, duration: beat.duration))
        XCTAssertEqual(beat.cues[0].offset, parts[2].start, accuracy: 1e-9)
        XCTAssertLessThan(beat.cues.last!.offset, parts[4].start)
        // The next beat starts with them still crossed.
        let next = try XCTUnwrap(timeline.beats.first { $0.start > beat.start && $0.step == beat.step + 1 })
        XCTAssertEqual(next.picture.crossed[.ones], taken)
    }

    func testPartTimesAreTheManifestsOwnForPiecesAndAShareForAWholeClip() throws {
        let p = pieced()
        let times = try XCTUnwrap(p.partTimes(of: "3 and 4 make 7.", duration: 99))
        XCTAssertEqual(times.count, 5)
        XCTAssertEqual(times[0].start, 0)
        XCTAssertEqual(times[1].start, p.numbers.still["3"]!.seconds + SpokenClips.pieceGap, accuracy: 1e-9)
        let whole = SpokenClips(voice: "", clips: [:], sentences: ["3 and 4 make 7.": .init(file: "w.m4a", seconds: 2)])
        let shares = try XCTUnwrap(whole.partTimes(of: "3 and 4 make 7.", duration: 2))
        XCTAssertEqual(shares.last!.end, 2, accuracy: 1e-9)
        XCTAssertNil(p.partTimes(of: "Touch the first dot.", duration: 1))
    }

    func testTheBlocksAreReadOutAfterTheTradeAndTheCrossingOff() {
        let tenBreak = WalkTrade(direction: .breakUp, from: .tens, to: .ones)
        // 352 - 127: a ten breaks into ten ones, and seven of the twelve ones are crossed off.
        let layout = WalkBlocks.layout(numbers: [352], trades: [WalkTradeProgress(trade: tenBreak, stage: .moved)])
        XCTAssertEqual(layout.spoken(crossed: [.ones: 7]), "3 hundreds, 4 tens and 12 ones, 10 new ones made, 7 ones crossed off")
        let moving = WalkBlocks.layout(numbers: [352], trades: [WalkTradeProgress(trade: tenBreak, stage: .made)])
        XCTAssertEqual(moving.spoken(), "3 hundreds, 4 tens and 2 ones, with ten new ones on the way")
    }

    /// The step check plays one step of an example: the trades of the steps before it are already done, so the ones Bee crosses off are there.
    func testAStepPlayedAloneStartsWithTheTradesBeforeItDone() throws {
        let item = try example(kind: "sub2Regroup")
        let all = WorkedExample.steps(for: item)
        let onesStep = try XCTUnwrap(all.firstIndex { $0.blocks?.crossOff ?? 0 > 0 })
        let timeline = WalkTimeline.make(steps: [all[onesStep]], clips: pieced(), pace: pace)
        XCTAssertEqual(timeline.initial.trades.map(\.stage), [.moved])
        XCTAssertEqual(timeline.beats[0].picture.trades.map(\.stage), [.moved])
        let ones = item.operands[0] % 10 + 10
        let layout = WalkBlocks.layout(numbers: item.workspace.blocks, trades: timeline.initial.trades)
        XCTAssertEqual(layout.counts[0].ones, ones, "the ten ones Bee says are there to cross off")
        // A step that starts the example has nothing before it.
        XCTAssertEqual(WalkTimeline.make(steps: all, clips: clips, pace: pace).initial, .rest)
    }

    /// `settled(before:)` is the blocks as the steps before a step left them, with nothing lit for it.
    func testSettledBeforeAStepIsWhatTheStepsBeforeItLeft() throws {
        let item = try example(kind: "add2Regroup")
        let steps = WorkedExample.steps(for: item)
        let timeline = WalkTimeline.make(steps: steps, clips: clips, pace: pace)
        let tradeStep = try XCTUnwrap(steps.firstIndex { $0.blocks?.trade != nil })
        XCTAssertEqual(timeline.settled(before: tradeStep).trades, [])
        XCTAssertEqual(timeline.settled(before: tradeStep + 1).trades.map(\.stage), [.moved])
        XCTAssertNil(timeline.settled(before: tradeStep + 1).trading, "the places the trade lit are not lit for a step after it")
    }
}
