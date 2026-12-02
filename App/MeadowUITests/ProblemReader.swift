import XCTest

/// Reads the problem on screen the way a kid would (the question, the numbers and the picture) and works out the answer.
/// One reader for every UI test, so a wording change is fixed in one place.
enum ProblemReader {
    static func numbers(_ text: String) -> [Int] { text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) } }

    static func answer(_ app: XCUIApplication) -> Int? {
        let text = app.staticTexts["equation"].label
        let prompt = app.staticTexts["prompt"].label
        let n = numbers(text)
        if text.contains(" of "), n.count == 2 { return n[1] }                                                      // tap: "3 of 7"
        if text.contains(" or "), n.count == 2 { return prompt.contains("more") ? max(n[0], n[1]) : min(n[0], n[1]) }   // compare: "3 or 8?"
        if text.contains("+"), text.contains("?"), n.count == 2 {                                                    // "a + b = ?" or "f + ? = total"
            return text.firstIndex(of: "?")! > text.firstIndex(of: "=")! ? n[0] + n[1] : n[1] - n[0]
        }
        if text.contains("\u{2212}"), n.count == 2 { return n[0] - n[1] }                                            // "a - b = ?"
        if n.count == 1 {                                                                                            // place value: the question names the place
            if prompt.contains("hundreds") { return n[0] / 100 }
            if prompt.contains("tens") { return n[0] / 10 % 10 }
            if prompt.contains("ones") { return n[0] % 10 }
            return n[0]
        }
        return nil
    }
}
