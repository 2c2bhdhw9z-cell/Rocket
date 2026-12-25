import SwiftUI
import RocketCore

/// How one app is doing, in the words the whole app uses. "Needs you" only when a question is really open.
extension AppModel {
    struct AppState: Equatable {
        var word: String
        var pulse: Pulse? = nil
    }

    /// Questions the AI is waiting on (Ask First, deleting data, paying).
    func openQuestions(_ slug: String) -> [WorkerEvent] {
        guard let job = buildComputer.runningJob[slug] else { return [] }
        return (buildComputer.events[slug] ?? []).filter { $0.jobId == job && $0.type == "needs_answer" }
    }

    func state(of slug: String) -> AppState {
        if buildComputer.runningJob[slug] != nil {
            if !openQuestions(slug).isEmpty { return AppState(word: "Needs you", pulse: .need) }
            return AppState(word: buildComputer.isBuilding(slug) ? "Building" : "Working", pulse: .busy)
        }
        if limitPaused[slug] != nil { return AppState(word: "Paused", pulse: .need) }
        if published[slug] != nil { return AppState(word: "On the web") }
        return AppState(word: "Up to date")
    }

    /// Fuel is nearly gone (the gauge at the top turns amber).
    var fuelLow: Bool { (prepaidFuel.fraction ?? 1) <= 0.1 || keyBalance?.warning() != nil }

    /// The one thing worth knowing before you send, if there is one.
    var quietWarning: String? {
        keyBalance?.warning() ?? (BuildComputer.machineURLSet ? nil : e2bCredit.warning) ?? spendGap
    }
}
