import Foundation

public extension Item {
    /// What is read aloud for the problem: the question as shown, then the numbers said the way a person says them
    /// ("3 plus what makes 10"), never a symbol read-out ("plus ... equals what"). One tested place, so no view says it differently.
    var spokenLine: String {
        let o = operands
        switch kind {
        case "countObjects":
            return "\(prompt)."
        case "compareMore", "compareLess":
            return "\(prompt) Is it \(workspace.groups[0]), or \(workspace.groups[1])?"
        case "fillTo":
            return "\(prompt) \(workspace.filled) plus what makes \(workspace.total)."
        case "addWithin10", "addMakeTen", "add2", "add2Regroup", "add3":
            return o.count >= 2 ? "\(prompt) \(o[0]) plus \(o[1])." : prompt
        case "subtractWithin10", "subtractWithin20", "sub2", "sub2Regroup", "sub3":
            return o.count >= 2 ? "\(prompt) \(o[0]) take away \(o[1])." : prompt
        default:
            // Place value: the question already names the number ("How many tens are in 47?").
            return prompt
        }
    }
}
