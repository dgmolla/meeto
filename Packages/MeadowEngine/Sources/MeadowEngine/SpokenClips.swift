import Foundation

/// One part of a spoken line: a recorded clip, or text the phone's own voice reads because no clip exists for it.
public enum SpeechSegment: Equatable {
    case clip(sentence: String, file: String)
    case text(String)
}

/// The recorded clips of Bee's fixed lines, by the sentence each one says. The clips are made ahead of time (scripts/voice)
/// and ship in the app, so nothing here reaches the network or runs a model.
public struct SpokenClips: Equatable {
    public struct Entry: Codable, Equatable { public let file: String; public let seconds: Double }
    public let voice: String
    public let clips: [String: Entry]

    public init(voice: String, clips: [String: Entry]) { self.voice = voice; self.clips = clips }

    static let folder = "Clips"

    public static func loadBundled() throws -> SpokenClips {
        guard let url = Bundle.module.url(forResource: "manifest", withExtension: "json", subdirectory: folder) else { throw EngineError.missingContent("Clips/manifest.json") }
        struct File: Codable { let voice: String; let clips: [String: Entry] }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        return SpokenClips(voice: file.voice, clips: file.clips)
    }

    /// Empty when the manifest is missing, so a broken bundle degrades to the phone's voice for every line (a test guards the bundle).
    public static let bundled: SpokenClips = (try? loadBundled()) ?? SpokenClips(voice: "", clips: [:])

    private static func key(_ sentence: String) -> String { sentence.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// The clip file's name for a sentence, or nil when none was made for it.
    public func file(for sentence: String) -> String? { clips[Self.key(sentence)]?.file }

    /// Where the clip file lives in the app bundle. Nil when the sentence has no clip or the file is not in the bundle.
    public func url(forFile file: String) -> URL? {
        Bundle.module.url(forResource: (file as NSString).deletingPathExtension, withExtension: (file as NSString).pathExtension, subdirectory: Self.folder)
    }

    /// A line as parts in order: each sentence with a clip plays it, any other is left to the phone's voice.
    public func segments(for text: String) -> [SpeechSegment] {
        SpeechText.sentences(text).map { sentence in
            file(for: sentence).map { SpeechSegment.clip(sentence: sentence, file: $0) } ?? .text(sentence)
        }
    }
}
