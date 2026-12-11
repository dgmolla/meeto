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
    /// Whole sentences, and the template pieces that sit between the numbers of a sentence ("plus", "make how many?").
    public let clips: [String: Entry]
    public let numbers: Numbers
    /// "Hi, Maya!" said for each name that has a clip, by `nameKey`. A nickname that is not here is greeted with `FixedLines.greetingFallback`.
    /// The manifest has none for now (the captain chose no name clips until a better list is made), so every nickname is greeted with "Hi there!".
    public let names: [String: Entry]

    public init(voice: String, clips: [String: Entry], numbers: Numbers = Numbers(), names: [String: Entry] = [:]) {
        self.voice = voice; self.clips = clips; self.numbers = numbers; self.names = names
    }

    static let folder = "Clips"

    public static func loadBundled() throws -> SpokenClips {
        guard let url = Bundle.module.url(forResource: "manifest", withExtension: "json", subdirectory: folder) else { throw EngineError.missingContent("Clips/manifest.json") }
        struct File: Codable { let voice: String; let clips: [String: Entry]; let numbers: Numbers?; let names: [String: Entry]? }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        return SpokenClips(voice: file.voice, clips: file.clips, numbers: file.numbers ?? Numbers(), names: file.names ?? [:])
    }

    /// Empty when the manifest is missing, so a broken bundle degrades to the phone's voice for every line (a test guards the bundle).
    public static let bundled: SpokenClips = (try? loadBundled()) ?? SpokenClips(voice: "", clips: [:])

    private static func key(_ sentence: String) -> String { sentence.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// The clip file's name for a sentence, or nil when none was made for it.
    public func file(for sentence: String) -> String? { clips[Self.key(sentence)]?.file }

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

    /// How a nickname is looked up: letters only, lower case, accents folded, so "MAYA", " maya " and "Zoë" find the clips for "Maya" and "Zoe".
    /// A nickname with nothing but marks or digits has an empty key and so no clip.
    public static func nameKey(_ nickname: String) -> String {
        String(nickname.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).filter { $0.isLetter && $0.isASCII })
    }

    /// The clip for a greeting sentence ("Hi, Maya!") that has no clip of its own: the listed name's clip, or "Hi there!" for a nickname that is not listed.
    /// Nil for any other sentence, so only the hand-off greeting can ever change.
    func greetingFile(for sentence: String) -> String? {
        guard sentence.hasPrefix(FixedLines.greetingPrefix), sentence.hasSuffix("!") else { return nil }
        let name = sentence.dropFirst(FixedLines.greetingPrefix.count).dropLast()
        guard !name.isEmpty else { return nil }
        let key = Self.nameKey(String(name))
        return names[key]?.file ?? file(for: FixedLines.greetingFallback)
    }

    /// Where the clip file lives in the app bundle. Nil when the sentence has no clip or the file is not in the bundle.
    public func url(forFile file: String) -> URL? {
        Bundle.module.url(forResource: (file as NSString).deletingPathExtension, withExtension: (file as NSString).pathExtension, subdirectory: Self.folder)
    }

    /// Whether Bee's recorded voice is what children hear. The captain chose that Bee takes over all at once, once numbers and
    /// nicknames are recorded too. Numbers and names are now in, so Bee speaks in the recorded voice; a line with any part
    /// that has no clip is still read whole by the phone voice.
    public static let recordedVoiceIsLive = true

    /// Seconds of silence Speaker leaves after a recorded sentence. The clips' pace is judged with it (SENTENCE_PAUSE in scripts/voice/voice_common.py), so change both together.
    public static let sentencePause = 0.45

    /// Seconds of silence between the clips of one joined sentence: enough to keep two words apart, short enough that it reads as one sentence.
    public static let pieceGap = 0.06

    /// A line as parts in order. One voice speaks a whole line: it plays Bee's clips only when every sentence has one, and
    /// otherwise the phone voice reads every sentence. With `recorded` off nothing plays from a clip.
    public func segments(for text: String, recorded: Bool = SpokenClips.recordedVoiceIsLive) -> [SpeechSegment] {
        let sentences = SpeechText.sentences(text)
        let made: [SpeechSegment?] = sentences.map { sentence in
            if let f = file(for: sentence) { return .clip(sentence: sentence, file: f) }
            if let files = pieceFiles(for: sentence) { return .joined(sentence: sentence, files: files) }
            if let f = greetingFile(for: sentence) { return .clip(sentence: sentence, file: f) }
            return nil
        }
        guard recorded, !made.isEmpty, !made.contains(where: { $0 == nil }) else { return sentences.map(SpeechSegment.text) }
        return made.compactMap { $0 }
    }
}
