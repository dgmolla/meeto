import Foundation

/// Every sentence Bee says that does not depend on a number or a nickname. Each has a recorded clip (SpokenClips);
/// a sentence with a number in it is built from number clips and template pieces (`templatePieces`), and the hand-off greeting with a nickname in it is said by `greetingFallback` (no name has a clip for now).
public enum FixedLines {
    public static let welcome = "Hi! I'm your guide. Meadow is a quiet place where your math grows, one flower at a time."

    /// The start of the hand-off greeting. SpokenClips says `greetingFallback` for it, whatever the nickname: no name clips ship for now.
    public static let greetingPrefix = "Hi, "
    public static let greetingFallback = "Hi there!"

    /// Said when the phone is handed to the child. The nickname is the only part that changes.
    public static func handoff(name: String) -> String { "\(greetingPrefix)\(name)! Let's see where you are. There is no wrong way to do it." }

    /// The hand-off screen's title. It stays on screen and is not spoken: Bee speaks only `handoff(name:)`, so every word comes from a clip.
    public static func handoffTitle(name: String) -> String { "Pass the phone to \(name)" }

    /// Said when a day's session opens.
    public static func sessionIntro(skill: String, count: Int) -> String {
        "Let's work on \(skill). \(count) problems today. When you finish them, you're done."
    }

    // The stage screens (welcome, placement) read their title and then their line.
    public static let welcomeTitle = "meadow"
    public static func placementIntroTitle(recheck: Bool) -> String { recheck ? "Let's see how far you've come" : "Let's see where you are" }
    public static let placementIntroLine = "Show me what you know. No hints and no red marks. Some will be easy."
    public static func placementDoneTitle(recheck: Bool) -> String { recheck ? "Look how far you've come!" : "Great start!" }
    public static func placementDoneLine(recheck: Bool) -> String {
        recheck ? "Thanks for showing me. See you at the next session." : "Thanks for showing me. Your first day is waiting."
    }
    // The restart screen is silent, so these two lines have no clips.
    public static let restartTitle = "Meadow needs a fresh start"
    public static let restartLine = "Please close Meadow and open it again."

    /// What a stage screen's speaker says: the title as a sentence of its own, then the line.
    public static func stageText(title: String, line: String) -> String {
        let closed = title.last.map { ".!?".contains($0) } ?? true
        return closed ? "\(title) \(line)" : "\(title). \(line)"
    }

    // The Done screen. The flower line is shown without a full stop; Bee says it with one.
    public static let doneTitle = "Done for today!"
    public static func doneFlowerLine(justBloomed: Bool, grewToday: Bool) -> String {
        justBloomed ? "Your flower bloomed!" : (grewToday ? "Your flower grew today" : "Your flower is growing")
    }
    public static let doneBecause = "It grew because you finished."
    public static let doneSticker = "A sticker for you"
    /// The streak the Done screen shows, without its full stop, as the card writes it; Bee says it with one (`doneText`). The number is a clip of the shipped number voice.
    public static func streakLine(_ days: Int) -> String { "\(days) \(days == 1 ? "day" : "days") in a row" }
    private static func closed(_ line: String) -> String { ".!?".contains(line.last ?? " ") ? line : line + "." }

    /// What Bee reads on the Done card, in the order the card shows it: the title, the flower line, why it grew, the streak and, when a sticker shows, the sticker.
    public static func doneText(justBloomed: Bool, grewToday: Bool, streak: Int, sticker: Bool) -> String {
        var lines = [doneTitle, closed(doneFlowerLine(justBloomed: justBloomed, grewToday: grewToday)), doneBecause]
        if streak > 0 { lines.append(closed(streakLine(streak))) }
        if sticker { lines.append(closed(doneSticker)) }
        return lines.joined(separator: " ")
    }

    /// Bee's lines when a wrong tap on a step or in the teach step has no reviewed slip line that fits, or the one that fits would say the answer.
    public static let stepSlipFallback = "Look at the lit part of the picture, then try again."
    public static let teachSlipFallback = "Let's look at this one together."

    /// Who read each fallback line before a child heard it, by its exact words, as a slip line's `reviewed` names who read it.
    /// The words are written out again rather than taken from the constants above: a reworded fallback has no reader here
    /// until a person reads it, and the step tests that every line Bee answers a wrong tile with was read then fail.
    public static let fallbackReaders: [String: String] = [
        "Look at the lit part of the picture, then try again.": "captain",
        "Let's look at this one together.": "captain",
    ]

    /// What Bee says before she asks the child to answer a step of a worked example alone.
    public static func nowYou(prompt: String) -> String { "Now you. \(prompt)" }

    /// Seeds the list is built from. The coverage test sweeps other seeds, so a gap here shows up there.
    public static let sweepSeeds: Range<UInt64> = 0..<150

    /// A sentence with a digit in it says a number, which is built from number pieces, not recorded whole.
    public static func isFixed(_ sentence: String) -> Bool { !sentence.contains(where: \.isNumber) }

    /// The fixed sentences in a line of spoken text, in the order they come.
    public static func fixedSentences(in text: String) -> [String] { SpeechText.sentences(text).filter(isFixed) }

    /// Every text Bee is asked to say for a problem, from the generators: the problem's own words, every walkthrough step, every step's prompt,
    /// the session opening, and the two hint lines of each problem kind. Numbers are still digits here.
    public static func spokenTexts(seeds: Range<UInt64>, graph: SkillGraph) -> [String] {
        var out: [String] = []
        var kinds = Set<String>()
        for skill in graph.skills {
            out.append(sessionIntro(skill: skill.kidName, count: 5))
            for seed in seeds {
                for index in 0..<2 {
                    guard let item = try? ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: index, seed: seed) else { continue }
                    kinds.insert(item.kind)
                    out.append(item.spokenLine)
                    for step in WorkedExample.steps(for: item) { out.append(step.spoken) }
                    for question in StepList.steps(for: item) { out.append(nowYou(prompt: question.prompt)) }
                }
            }
        }
        // The hints are written per problem kind, so every kind the generators make brings its two hint lines.
        for kind in kinds.sorted() {
            let script = ScriptedFallbackPolicy.script(forKind: kind)
            out.append(script.first); out.append(script.second)
        }
        return out
    }

    /// Sentences from the generators with no number in them.
    public static func sweep(seeds: Range<UInt64>, graph: SkillGraph) -> Set<String> {
        Set(spokenTexts(seeds: seeds, graph: graph).flatMap(fixedSentences(in:)))
    }

    /// Sentences with a number in them, each built from number clips and template pieces: the generators' and the Done screen's streak. The digits are the shown numbers.
    public static func numberSentences(seeds: Range<UInt64> = sweepSeeds, graph: SkillGraph) -> Set<String> {
        Set(spokenTexts(seeds: seeds, graph: graph).flatMap(SpeechText.sentences).filter { !isFixed($0) } + [closed(streakLine(1)), closed(streakLine(2))])
    }

    /// Seeds the whole-sentence list is built from. The problems a generator makes repeat: past these seeds those skills have almost no sentence the list lacks, and one it lacks plays pieced.
    public static let wholeSentenceSeeds: Range<UInt64> = 0..<16000

    /// The sentences with numbers that Bee says whole, in one go (scripts/voice/render_whole.py), sorted: every one the generators make for any skill except the three-digit one (`threeDigit`).
    /// Its hundreds of thousands of problems are too many to say whole, so its sentences stay pieced from number and template clips.
    public static func wholeSentences(seeds: Range<UInt64> = wholeSentenceSeeds, graph: SkillGraph) -> [String] {
        var out = Set<String>()
        for skill in graph.skills where skill.generator != "threeDigit" {
            for seed in seeds {
                for index in 0..<2 {
                    guard let item = try? ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: index, seed: seed) else { continue }
                    var texts = [item.spokenLine]
                    for step in WorkedExample.steps(for: item) { texts.append(step.spoken) }
                    for question in StepList.steps(for: item) { texts.append(nowYou(prompt: question.prompt)) }
                    for text in texts { out.formUnion(SpeechText.sentences(text).filter { !isFixed($0) }) }
                }
            }
        }
        return out.sorted()
    }

    /// The template pieces: the runs of words that sit between the numbers of those sentences, sorted. Each has a clip.
    public static func templatePieces(seeds: Range<UInt64> = sweepSeeds) -> [String] {
        guard let graph = try? SkillGraph.loadBundled() else { return [] }
        var out = Set<String>()
        for sentence in numberSentences(seeds: seeds, graph: graph) {
            for case .words(let text) in SpeechText.parts(sentence) ?? [] { out.insert(text) }
        }
        return out.sorted()
    }

    /// All of them, sorted. Skill names are said whole, even "Making 10": the voice reads the digits as words.
    public static func all(seeds: Range<UInt64> = sweepSeeds) -> [String] {
        guard let graph = try? SkillGraph.loadBundled() else { return [] }
        var out = Set<String>()
        out.formUnion(fixedSentences(in: welcome))
        out.formUnion(SpeechText.sentences(handoff(name: "@")).filter { !$0.contains("@") })
        out.insert(greetingFallback)
        out.formUnion(graph.skills.flatMap { fixedSentences(in: sessionIntro(skill: $0.kidName, count: 0)) }.filter { !$0.hasPrefix("0") })
        out.formUnion(graph.skills.map(\.kidName))
        out.formUnion(fixedSentences(in: ScriptedFallbackPolicy.workedExampleLine))
        for recheck in [false, true] {
            out.formUnion(fixedSentences(in: stageText(title: placementIntroTitle(recheck: recheck), line: placementIntroLine)))
            out.formUnion(fixedSentences(in: stageText(title: placementDoneTitle(recheck: recheck), line: placementDoneLine(recheck: recheck))))
        }
        out.formUnion(fixedSentences(in: stageText(title: welcomeTitle, line: welcome)))
        for (bloomed, grew) in [(true, true), (false, true), (false, false)] {
            out.formUnion(fixedSentences(in: doneText(justBloomed: bloomed, grewToday: grew, streak: 0, sticker: true)))
        }
        out.formUnion(fixedSentences(in: stepSlipFallback)); out.formUnion(fixedSentences(in: teachSlipFallback))
        out.formUnion(SlipLines.bundled.lines.filter { !($0.reviewed ?? "").isEmpty }.flatMap { fixedSentences(in: $0.text) })
        out.formUnion(sweep(seeds: seeds, graph: graph))
        return out.sorted()
    }
}
