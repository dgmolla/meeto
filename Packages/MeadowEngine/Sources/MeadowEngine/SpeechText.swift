import Foundation

public enum SpeechText {
    /// Spoken sentences for a line: symbols said as words, then split at sentence ends so the voice can breathe between them.
    public static func sentences(_ text: String) -> [String] {
        let said = words(text)
        var out: [String] = []
        var current = ""
        let chars = Array(said)
        for (i, c) in chars.enumerated() {
            current.append(c)
            guard ".?!".contains(c) else { continue }
            // "3.5" is one number, not two sentences: a full stop between digits does not end a sentence.
            if c == ".", i > 0, i + 1 < chars.count, chars[i - 1].isNumber, chars[i + 1].isNumber { continue }
            if i + 1 == chars.count || chars[i + 1].isWhitespace {
                out.append(current); current = ""
            }
        }
        out.append(current)
        return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }
    }

    /// Operators and marks that a voice would read as nothing or as a symbol name.
    public static func words(_ text: String) -> String {
        var s = text
        for (symbol, word) in [("+", " plus "), ("−", " take away "), ("–", " take away "), ("×", " times "), ("÷", " divided by "), ("=", " makes ")] {
            s = s.replacingOccurrences(of: symbol, with: word)
        }
        // A hyphen between digits is a minus ("9-4"); inside a word it stays ("well-done").
        s = s.replacingOccurrences(of: #"(?<=\d)\s*-\s*(?=\d)"#, with: " take away ", options: .regularExpression)
        s = s.replacingOccurrences(of: "_", with: " ")
        return s.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
}
