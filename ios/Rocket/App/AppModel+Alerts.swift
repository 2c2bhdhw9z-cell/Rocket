import Foundation
import UIKit
import RocketCore

/// A job to run again: its endpoint and its own fields.
struct PausedRun {
    var path: String
    var extra: [String: Any]
}

/// Notifications, Lock Screen answers, background check-ins, the banner that ended early, and the cap pause.
extension AppModel {
    func projectName(_ slug: String) -> String { projects.projects.first { $0.slug == slug }?.name ?? slug }

    /// Opens a project on a tab (from a notification).
    func open(_ slug: String, tab: WorkspaceTab) {
        openTabRequest = tab
        openRequest = slug
    }

    private var away: Bool { UIApplication.shared.applicationState != .active }

    /// "Done" (with the preview's picture and Open preview) or "didn't work" (Go back to last working), when Rocket isn't on screen.
    func notifyIfAway(slug: String, job: String, done: Bool, text: String) {
        guard !demo, away, notified.insert("end-\(job)").inserted else { return }
        let name = projectName(slug)
        if done { Notifier.shared.post(.done(project: name, slug: slug, job: job, text: text), picture: PreviewShots.latest(slug)) }
        else { Notifier.shared.post(.failed(project: name, slug: slug, job: job, text: text)) }
    }

    /// "Needs you" with Approve / Not now on the Lock Screen. Deleting data only gets "Open Rocket".
    func askIfAway(slug: String, requestId: String, actionHash: String, action: String, deletesData: Bool) {
        guard !demo, away, notified.insert("ask-\(requestId)").inserted else { return }
        Notifier.shared.post(.needsYou(project: projectName(slug), slug: slug, requestId: requestId, action: action, deletesData: deletesData),
                             info: ["requestId": requestId, "actionHash": actionHash], category: deletesData ? "needs_you_in_app" : nil)
    }

    /// Approve / Not now from the Lock Screen (Face ID already asked by iOS). Retries once, then always says what happened.
    func answerFromLockScreen(slug: String, requestId: String, actionHash: String, approve: Bool) async {
        let body: [String: Any] = ["approve": approve, "actionHash": actionHash, "fromLockScreen": true]
        var ok = false
        for attempt in 0..<2 {
            if attempt == 1 { _ = await buildComputer.ensureReady(self) }
            if (try? await buildComputer.call("POST", "/approvals/\(requestId)", body)) != nil { ok = true; break }
        }
        Notifier.shared.post(.approvedFollowUp(project: projectName(slug), slug: slug, requestId: requestId, ok: ok, approved: approve),
                             category: ok ? nil : "needs_you_in_app")
    }

    /// Background check-in (iOS decides when): reads each running job and posts done / didn't work / needs you.
    func checkIn() async {
        guard !demo, !buildComputer.runningJob.isEmpty else { return }
        for (slug, job) in buildComputer.runningJob {
            let r = try? await buildComputer.call("GET", "/jobs/\(job)")
            switch CheckIn.read(r) {
            // The run stays marked until Rocket is open again, when catch-up puts its reply in the chat.
            case .done(let text): notifyIfAway(slug: slug, job: job, done: true, text: text)
            case .failed(let text): notifyIfAway(slug: slug, job: job, done: false, text: text)
            case .waiting(let rid, let hash, let action, let deletes): askIfAway(slug: slug, requestId: rid, actionHash: hash, action: action, deletesData: deletes)
            case .running, .gone: break
            }
        }
    }

    /// "Go back to last working": the newest checkpoint in this chat that came from a reply that worked.
    func goBackToLastWorking(_ slug: String) async {
        let list = threads[chatKey(slug)] ?? []
        guard let m = list.last(where: { $0.commitSha != nil && !failedReplies.contains($0.id) }) else {
            problem = FriendlyError("There's no earlier working checkpoint in this chat yet.", action: "OK")
            return
        }
        await goBack(slug, to: m)
    }

    /// The Lock Screen banner ended: stopping needs a deliberate tap; Keep going just hides the note.
    func stopLiveBuild(_ slug: String) async {
        if let job = liveStopped.removeValue(forKey: slug) { _ = try? await buildComputer.call("POST", "/jobs/\(job)/stop") }
    }

    /// Carry on after a run hit its own limit: a guided run resumes from its saved step, a chat with a short note.
    func carryOnAfterLimit(_ slug: String) async {
        guard let run = limitPaused.removeValue(forKey: slug) else { return }
        if CapPause.resumesJob(path: run.path) {
            await startJob(slug, run.path, run.extra, say: CapPause.carryOn)
        } else {
            await sendChat(CapPause.carryOn, slug: slug, milestoneId: currentChat(slug)?.milestoneId)
        }
    }
}
