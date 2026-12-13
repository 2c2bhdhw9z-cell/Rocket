import Foundation
import BackgroundTasks
import UserNotifications

/// Background check-ins (rule 29). iOS decides when these run; Rocket says so plainly in Settings.
enum BackgroundWork {
    /// The app, so a check-in can reach the build computer.
    @MainActor static weak var model: AppModel?

    static var permitted: [String] {
        Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
    }

    static var refreshId: String? { permitted.first { $0.hasSuffix(".refresh") } }

    /// Registering an identifier that isn't in Info.plist crashes, so only register what's listed.
    static func register() {
        guard let id = refreshId else { return }
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
            // A check-in: read each running job on the build computer and post done / didn't work / needs you.
            schedule()
            let work = Task { @MainActor in
                await model?.checkIn()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel(); task.setTaskCompleted(success: false) }
        }
    }

    static func schedule() {
        guard let id = refreshId else { return }
        let req = BGAppRefreshTaskRequest(identifier: id)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    static func requestNotificationPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
}
