import Foundation

public enum SpeechText {
    /// Spoken sentences for a line, split at sentence ends so the voice can breathe between them.
    /// Lines arrive already in words (Item.spokenLine, WalkStep.spoken), so this adds no wording of its own.
    public static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            current.append(c)
            guard ".?!".contains(c) else { continue }
            // A mark ends a sentence only before a space or the end, so "3.5" stays whole.
            if i + 1 == chars.count || chars[i + 1].isWhitespace {
                out.append(current); current = ""
            }
        }
        out.append(current)
        return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }
    }
}
