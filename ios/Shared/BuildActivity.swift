import Foundation
import ActivityKit

/// A running build, shown on the Lock Screen and in the Dynamic Island.
struct BuildActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// "Building", "Needs you", "Done", "Didn't work"
        var phase: String
        /// The latest line, like "✓ write file index.html".
        var line: String
        var startedAt: Date
        var finished: Bool
    }

    var projectName: String
    var slug: String
}
