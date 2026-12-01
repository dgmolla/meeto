import Foundation

/// Launch arguments used by the UI tests. Nothing here changes behavior in a normal launch.
struct LaunchOptions {
    var resetProfile = false
    var silent = false
    var seed: UInt64?

    static var current: LaunchOptions {
        let args = ProcessInfo.processInfo.arguments
        var o = LaunchOptions()
        o.resetProfile = args.contains("-uitest-reset")
        o.silent = args.contains("-uitest-silent")
        if let i = args.firstIndex(of: "-uitest-seed"), i + 1 < args.count { o.seed = UInt64(args[i + 1]) }
        return o
    }
}
