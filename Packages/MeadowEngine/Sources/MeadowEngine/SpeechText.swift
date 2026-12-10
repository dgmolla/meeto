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

    /// One part of a sentence with numbers in it: words a template clip says, or a number a number clip says.
    public enum Part: Equatable {
        case words(String)
        /// `ending` is true for the last thing in the sentence, said with a falling voice; any other number leaves the voice still going.
        case number(Int, ending: Bool)
    }

    /// The sentence cut at its numbers, or nil when it has no number or a number that has no clip (above 999, a decimal, glued to a letter).
    /// Every number is exactly the digits written in the sentence, so a join can never say a different number than the one shown.
    public static func parts(_ sentence: String) -> [Part]? {
        let chars = Array(sentence)
        var parts: [Part] = []
        var words = ""
        var i = 0
        func flush() {
            let run = words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            words = ""
            let trimmed = String(run.drop(while: { ",;: ".contains($0) }))
            if !trimmed.isEmpty { parts.append(.words(trimmed)) }
        }
        while i < chars.count {
            let c = chars[i]
            guard c.isASCII, c.isNumber else { words.append(c); i += 1; continue }
            var j = i
            while j < chars.count, chars[j].isASCII, chars[j].isNumber { j += 1 }
            let digits = String(chars[i..<j])
            let before = i > 0 ? chars[i - 1] : " "
            let after = j < chars.count ? chars[j] : " "
            let decimal = j + 1 < chars.count && ".,".contains(after) && chars[j + 1].isNumber
            guard digits.count <= 3, digits == "0" || !digits.hasPrefix("0"), !before.isLetter, !after.isLetter, before != "-", !decimal,
                  let n = Int(digits) else { return nil }
            flush()
            parts.append(.number(n, ending: false))
            i = j
        }
        // Only closing marks after the last number ("4." or "8?") make it the end; words after it leave it still going.
        if !words.contains(where: { $0.isLetter }), let last = parts.indices.last, case .number(let n, _) = parts[last] {
            parts[last] = .number(n, ending: true)
        } else {
            flush()
        }
        return parts.contains(where: { if case .number = $0 { return true } else { return false } }) ? parts : nil
    }
}
