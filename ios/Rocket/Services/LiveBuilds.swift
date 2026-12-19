import Foundation
import ActivityKit

/// Starts, updates and ends the Lock Screen / Dynamic Island card for each running build.
/// Updates come from the build computer's live events, so they flow while Rocket is open or
/// in its background time; the card shows the build's own clock either way.
@MainActor
final class LiveBuilds {
    private var activities: [String: Activity<BuildActivityAttributes>] = [:]   // job id -> card
    /// When each card last changed: at most one change every 3 seconds (questions for you go at once).
    private var lastUpdate: [String: Date] = [:]
    /// The card's text stays short (iOS refuses a card bigger than 4 KB, and then it sticks on "Building").
    private static func short(_ s: String) -> String { s.count > 160 ? String(s.prefix(157)) + "…" : s }

    var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    /// iOS ended or the owner swiped away the card while the build still runs (job, slug).
    var onEndedEarly: ((String, String) -> Void)?

    func start(job: String, slug: String, project: String) {
        guard allowed, activities[job] == nil else { return }
        let state = BuildActivityAttributes.ContentState(phase: "Building", line: "Starting…", startedAt: Date(), finished: false)
        do {
            let a = try Activity.request(attributes: BuildActivityAttributes(projectName: project, slug: slug),
                                         content: .init(state: state, staleDate: Date().addingTimeInterval(30 * 60)))
            activities[job] = a
            // The build never stops because the banner did: Rocket only says so, with Stop build / Keep going.
            Task { [weak self] in
                for await st in a.activityStateUpdates where st == .ended || st == .dismissed {
                    guard let self, self.activities[job] != nil else { return }
                    self.activities[job] = nil
                    self.onEndedEarly?(job, slug)
                    return
                }
            }
        } catch {
            // Live Activities switched off for Rocket in Settings: the chat still shows everything.
        }
    }

    func update(job: String, line: String, needsYou: Bool = false) {
        guard let a = activities[job], !line.isEmpty else { return }
        if !needsYou, let last = lastUpdate[job], Date().timeIntervalSince(last) < 3 { return }
        lastUpdate[job] = Date()
        var s = a.content.state
        s.line = Self.short(line)
        s.phase = needsYou ? "Needs you" : "Building"
        Task { await a.update(.init(state: s, staleDate: Date().addingTimeInterval(30 * 60))) }
    }

    func finish(job: String, ok: Bool, line: String) {
        guard let a = activities.removeValue(forKey: job) else { return }
        lastUpdate[job] = nil
        var s = a.content.state
        s.phase = ok ? "Done" : "Didn't work"
        s.line = Self.short(line)
        s.finished = true
        Task { await a.end(.init(state: s, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(15 * 60))) }
    }
}
