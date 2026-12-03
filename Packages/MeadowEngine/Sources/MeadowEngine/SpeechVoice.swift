import Foundation

/// A text-to-speech voice reduced to what choosing needs, so the choice is testable without AVFoundation.
public struct VoiceCandidate: Equatable {
    public enum Quality: Int, Comparable { case standard = 0, enhanced = 1, premium = 2
        public static func < (a: Quality, b: Quality) -> Bool { a.rawValue < b.rawValue }
    }
    public let id: String
    public let name: String
    /// BCP-47 tag as AVSpeechSynthesisVoice reports it, for example "en-US".
    public let language: String
    public let quality: Quality
    public init(id: String, name: String, language: String, quality: Quality) {
        self.id = id; self.name = name; self.language = language; self.quality = quality
    }
}

public enum SpeechVoice {
    /// Named voices that read warmly, tried in this order among voices of equal quality.
    public static let preferredNames = ["Samantha", "Ava", "Allison", "Nicky", "Susan", "Evan", "Nathan"]

    /// The best installed English voice, or nil when none is English (the caller then keeps the system default).
    /// Order: quality (premium, enhanced, standard), then en-US before other English, then the preferred names.
    /// Ties fall back to the list's own order so the pick is stable between launches.
    public static func best(from voices: [VoiceCandidate]) -> VoiceCandidate? {
        let english = voices.enumerated().filter { $0.element.language.lowercased().hasPrefix("en") }
        return english.min { a, b in
            let ka = key(a.element), kb = key(b.element)
            return ka != kb ? ka.lexicographicallyPrecedes(kb) : a.offset < b.offset
        }?.element
    }

    private static func key(_ v: VoiceCandidate) -> [Int] {
        let us = v.language.replacingOccurrences(of: "_", with: "-").lowercased() == "en-us" ? 0 : 1
        let named = preferredNames.firstIndex(of: v.name) ?? preferredNames.count
        return [-v.quality.rawValue, us, named]
    }
}
