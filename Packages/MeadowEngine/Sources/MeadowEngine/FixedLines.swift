import Foundation

/// Every sentence Bee says that does not depend on a number or a nickname. Each has a recorded clip (SpokenClips);
/// a sentence with a number in it waits for the number pieces, and one with a nickname for the names.
public enum FixedLines {
    public static let welcome = "Hi! I'm your guide. Meadow is a quiet place where your math grows, one flower at a time."

    /// Said when the phone is handed to the child. The nickname is the only part that changes.
    public static func handoff(name: String) -> String { "Hi, \(name)! Let's see where you are. There is no wrong way to do it." }

    /// Said when a day's session opens.
    public static func sessionIntro(skill: String, count: Int) -> String {
        "Let's work on \(skill). \(count) problems today. When you finish them, you're done."
    }

    // The stage screens (welcome, placement, restart) read their title and then their line.
    public static let welcomeTitle = "meadow"
    public static func placementIntroTitle(recheck: Bool) -> String { recheck ? "Let's see how far you've come" : "Let's see where you are" }
    public static let placementIntroLine = "Show me what you know. No hints and no red marks. Some will be easy."
    public static func placementDoneTitle(recheck: Bool) -> String { recheck ? "Look how far you've come!" : "Great start!" }
    public static func placementDoneLine(recheck: Bool) -> String {
        recheck ? "Thanks for showing me. See you at the next session." : "Thanks for showing me. Your first day is waiting."
    }
    public static let restartTitle = "Meadow needs a fresh start"
    public static let restartLine = "Please close Meadow and open it again."

    /// What a stage screen's speaker says: the title as a sentence of its own, then the line.
    public static func stageText(title: String, line: String) -> String {
        let closed = title.last.map { ".!?".contains($0) } ?? true
        return closed ? "\(title) \(line)" : "\(title). \(line)"
    }

    /// Bee's lines when a wrong tap on a step or in the teach step has no reviewed slip line that fits.
    public static let stepSlipFallback = "Look at the lit part of the picture, then try again."
    public static let teachSlipFallback = "Let's look at this one together."

    /// What Bee says before she asks the child to answer a step of a worked example alone.
    public static func nowYou(prompt: String) -> String { "Now you. \(prompt)" }

    /// Seeds the list is built from. The coverage test sweeps other seeds, so a gap here shows up there.
    public static let sweepSeeds: Range<UInt64> = 0..<150

    /// A sentence with a digit in it says a number, which is built from number pieces, not recorded whole.
    public static func isFixed(_ sentence: String) -> Bool { !sentence.contains(where: \.isNumber) }

    /// The fixed sentences in a line of spoken text, in the order they come.
    public static func fixedSentences(in text: String) -> [String] { SpeechText.sentences(text).filter(isFixed) }

    /// Sentences from the generators: the problem's own words, every walkthrough step and every step's prompt.
    public static func sweep(seeds: Range<UInt64>, graph: SkillGraph) -> Set<String> {
        var out = Set<String>()
        var kinds = Set<String>()
        for skill in graph.skills {
            for seed in seeds {
                for index in 0..<2 {
                    guard let item = try? ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: index, seed: seed) else { continue }
                    kinds.insert(item.kind)
                    out.formUnion(fixedSentences(in: item.spokenLine))
                    for step in WorkedExample.steps(for: item) { out.formUnion(fixedSentences(in: step.spoken)) }
                    for question in StepList.steps(for: item) { out.formUnion(fixedSentences(in: nowYou(prompt: question.prompt))) }
                }
            }
        }
        // The hints are written per problem kind, so every kind the generators make brings its two hint lines.
        for kind in kinds {
            let script = ScriptedFallbackPolicy.script(forKind: kind)
            out.formUnion(fixedSentences(in: script.first)); out.formUnion(fixedSentences(in: script.second))
        }
        return out
    }

    /// All of them, sorted. Skill names are said whole, even "Making 10": the voice reads the digits as words.
    public static func all(seeds: Range<UInt64> = sweepSeeds) -> [String] {
        guard let graph = try? SkillGraph.loadBundled() else { return [] }
        var out = Set<String>()
        out.formUnion(fixedSentences(in: welcome))
        out.formUnion(SpeechText.sentences(handoff(name: "@")).filter { !$0.contains("@") })
        out.formUnion(graph.skills.flatMap { fixedSentences(in: sessionIntro(skill: $0.kidName, count: 0)) }.filter { !$0.hasPrefix("0") })
        out.formUnion(graph.skills.map(\.kidName))
        out.insert(ScriptedFallbackPolicy.workedExampleLine)
        for recheck in [false, true] {
            out.formUnion(fixedSentences(in: stageText(title: placementIntroTitle(recheck: recheck), line: placementIntroLine)))
            out.formUnion(fixedSentences(in: stageText(title: placementDoneTitle(recheck: recheck), line: placementDoneLine(recheck: recheck))))
        }
        out.formUnion(fixedSentences(in: stageText(title: welcomeTitle, line: welcome)))
        out.formUnion(fixedSentences(in: stageText(title: restartTitle, line: restartLine)))
        out.formUnion(fixedSentences(in: stepSlipFallback)); out.formUnion(fixedSentences(in: teachSlipFallback))
        out.formUnion(SlipLines.bundled.lines.filter { !($0.reviewed ?? "").isEmpty }.flatMap { fixedSentences(in: $0.text) })
        out.formUnion(sweep(seeds: seeds, graph: graph))
        return out.sorted()
    }
}
