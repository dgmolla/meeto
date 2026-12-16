import Foundation

/// One part of a spoken line: a recorded clip, or text the phone's own voice reads because no clip exists for it.
public enum SpeechSegment: Equatable {
    case clip(sentence: String, file: String)
    case text(String)
    /// One sentence with numbers, said by its template clips and number clips played back to back, in order.
    case joined(sentence: String, files: [String])
}

/// The recorded clips of Bee's fixed lines, by the sentence each one says. The clips are made ahead of time (scripts/voice)
/// and ship in the app, so nothing here reaches the network or runs a model.
public struct SpokenClips: Equatable {
    public struct Entry: Codable, Equatable { public let file: String; public let seconds: Double }
    /// Number clips by the digits written ("47"): one said with the voice still going, one with it falling at the end of a sentence.
    public struct Numbers: Codable, Equatable {
        public var still: [String: Entry]
        public var ending: [String: Entry]
        public init(still: [String: Entry] = [:], ending: [String: Entry] = [:]) { self.still = still; self.ending = ending }
    }
    public let voice: String
    /// Fixed lines, and the template pieces that sit between the numbers of a sentence ("plus", "make how many?").
    public let clips: [String: Entry]
    public let numbers: Numbers
    /// Sentences with numbers said whole in one go, by the sentence as written ("38 plus 45."). A sentence with one plays it instead of its pieced clips; any other sentence is still pieced.
    public let sentences: [String: Entry]

    public init(voice: String, clips: [String: Entry], numbers: Numbers = Numbers(), sentences: [String: Entry] = [:]) {
        self.voice = voice; self.clips = clips; self.numbers = numbers; self.sentences = sentences
    }

    static let folder = "Clips"
    /// Beside manifest.json, so a run of scripts/voice/render.py (which rewrites the manifest) never touches the whole sentences.
    static let sentencesName = "sentences"

    public static func loadBundled() throws -> SpokenClips {
        guard let url = Bundle.module.url(forResource: "manifest", withExtension: "json", subdirectory: folder) else { throw EngineError.missingContent("Clips/manifest.json") }
        struct File: Codable { let voice: String; let clips: [String: Entry]; let numbers: Numbers? }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        return SpokenClips(voice: file.voice, clips: file.clips, numbers: file.numbers ?? Numbers(), sentences: loadSentences())
    }

    /// The whole-sentence clips, or none when the file is missing or unreadable: every sentence then plays from its pieced clips as before.
    private static func loadSentences() -> [String: Entry] {
        struct File: Codable { let sentences: [String: Entry] }
        guard let url = Bundle.module.url(forResource: sentencesName, withExtension: "json", subdirectory: folder),
              let file = try? JSONDecoder().decode(File.self, from: Data(contentsOf: url)) else { return [:] }
        return file.sentences
    }

    /// Empty when the manifest is missing, so a broken bundle degrades to the phone's voice for every line (a test guards the bundle).
    public static let bundled: SpokenClips = (try? loadBundled()) ?? SpokenClips(voice: "", clips: [:])

    private static func key(_ sentence: String) -> String { sentence.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// The clip file's name for a sentence, or nil when none was made for it.
    public func file(for sentence: String) -> String? { clips[Self.key(sentence)]?.file }

    /// The clip that says a sentence with numbers whole, or nil when none was made for it.
    public func wholeFile(for sentence: String) -> String? { sentences[Self.key(sentence)]?.file }

    /// The clip files that say a sentence with numbers, in order: a number clip for each number, a template clip for each run of words.
    /// Nil when the sentence has no number, a number has no clip, or a template piece has none.
    public func pieceFiles(for sentence: String) -> [String]? {
        guard let parts = SpeechText.parts(sentence) else { return nil }
        var files: [String] = []
        for part in parts {
            switch part {
            case .words(let text): guard let f = clips[text]?.file else { return nil }; files.append(f)
            case .number(let n, let ending): guard let f = (ending ? numbers.ending : numbers.still)[String(n)]?.file else { return nil }; files.append(f)
            }
        }
        return files
    }

    /// The clip for a greeting sentence ("Hi, Maya!") that has no clip of its own: every nickname is greeted with "Hi there!". No name clips ship for now,
    /// and only the hand-off greeting can reach this, so no other sentence is ever changed.
    func greetingFile(for sentence: String) -> String? {
        guard sentence.hasPrefix(FixedLines.greetingPrefix), sentence.hasSuffix("!"), sentence.count > FixedLines.greetingPrefix.count + 1 else { return nil }
        return file(for: FixedLines.greetingFallback)
    }

    /// Where the clip file lives in the app bundle. Nil when the sentence has no clip or the file is not in the bundle.
    public func url(forFile file: String) -> URL? {
        Bundle.module.url(forResource: (file as NSString).deletingPathExtension, withExtension: (file as NSString).pathExtension, subdirectory: Self.folder)
    }

    /// Whether Bee's recorded voice is what children hear. The captain chose that Bee takes over all at once, once numbers and
    /// nicknames are recorded too. Numbers are in and every nickname has a greeting, so Bee speaks in the recorded voice; a line with any part
    /// that has no clip is still read whole by the phone voice.
    public static let recordedVoiceIsLive = true

    /// Seconds of silence Speaker leaves after a recorded sentence. The clips' pace is judged with it (SENTENCE_PAUSE in scripts/voice/voice_common.py), so change both together.
    public static let sentencePause = 0.45

    /// Seconds of silence between the clips of one joined sentence: enough to keep two words apart, short enough that it reads as one sentence.
    public static let pieceGap = 0.06

    /// What a beat of a walkthrough plays: the clip files in order and how long they last together (the gap between pieced clips counted), or nil when any is missing.
    public struct Playback: Equatable { public let files: [String]; public let seconds: Double }

    /// The clips that say one sentence and their length, picked as `segments` picks them: the fixed clip, the whole-sentence clip, then the pieces.
    public func playback(for sentence: String) -> Playback? {
        let k = Self.key(sentence)
        if let e = clips[k] ?? sentences[k] { return Playback(files: [e.file], seconds: e.seconds) }
        guard let parts = SpeechText.parts(sentence) else { return nil }
        var entries: [Entry] = []
        for part in parts {
            switch part {
            case .words(let text): guard let e = clips[text] else { return nil }; entries.append(e)
            case .number(let n, let ending): guard let e = (ending ? numbers.ending : numbers.still)[String(n)] else { return nil }; entries.append(e)
            }
        }
        return Playback(files: entries.map(\.file), seconds: entries.map(\.seconds).reduce(0, +) + Self.pieceGap * Double(entries.count - 1))
    }

    /// When each part of a sentence with numbers is said, in seconds from the sentence's start, stretched to `duration` (the beat's own length).
    /// Said from its pieces the times are the manifest's; a sentence said whole has no word times, so each part gets its share of the clip by an
    /// estimated length (a number about as long as 1.5 words), which nobody has measured.
    public struct PartTime: Equatable { public let part: SpeechText.Part; public let start: Double; public let end: Double }
    public func partTimes(of sentence: String, duration: Double) -> [PartTime]? {
        guard let parts = SpeechText.parts(sentence) else { return nil }
        let k = Self.key(sentence)
        // The manifest's own length of each piece, when the sentence is said from its pieces.
        var lengths: [Double]? = nil
        if clips[k] == nil, sentences[k] == nil {
            lengths = parts.compactMap { part -> Double? in
                switch part {
                case .words(let text): return clips[text]?.seconds
                case .number(let n, let ending): return (ending ? numbers.ending : numbers.still)[String(n)]?.seconds
                }
            }
            if lengths?.count != parts.count { lengths = nil }
        }
        let pieced = lengths != nil
        let lengths2 = lengths ?? parts.map { if case .words(let t) = $0 { return Double(t.split(separator: " ").count) } else { return 1.5 } }
        let gap = pieced ? Self.pieceGap : 0
        let total = lengths2.reduce(0, +) + gap * Double(lengths2.count - 1)
        let scale = pieced || total == 0 ? 1 : duration / total
        var at = 0.0, out: [PartTime] = []
        for (part, length) in zip(parts, lengths2) {
            let end = at + length * scale
            out.append(PartTime(part: part, start: at, end: end))
            at = end + gap
        }
        return out
    }

    /// The clip of one counted number: still while more numbers follow, ending on the last.
    public func playback(forNumber n: Int, ending: Bool) -> Playback? {
        guard let e = (ending ? numbers.ending : numbers.still)[String(n)] else { return nil }
        return Playback(files: [e.file], seconds: e.seconds)
    }

    /// A line as parts in order. One voice speaks a whole line: it plays Bee's clips only when every sentence has one, and
    /// otherwise the phone voice reads every sentence. With `recorded` off nothing plays from a clip.
    public func segments(for text: String, recorded: Bool = SpokenClips.recordedVoiceIsLive) -> [SpeechSegment] {
        let sentences = SpeechText.sentences(text)
        let made: [SpeechSegment?] = sentences.map { sentence in
            if let f = file(for: sentence) { return .clip(sentence: sentence, file: f) }
            if let f = wholeFile(for: sentence) { return .clip(sentence: sentence, file: f) }
            if let files = pieceFiles(for: sentence) { return .joined(sentence: sentence, files: files) }
            if let f = greetingFile(for: sentence) { return .clip(sentence: sentence, file: f) }
            return nil
        }
        guard recorded, !made.isEmpty, !made.contains(where: { $0 == nil }) else { return sentences.map(SpeechSegment.text) }
        return made.compactMap { $0 }
    }
}
