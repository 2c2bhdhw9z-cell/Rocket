import Foundation
import UIKit
import UserNotifications
import RocketCore

/// Local notifications (rule 29): done (with a picture of the preview and Open preview), didn't work
/// (Go back to last working), needs you (Approve / Not now right on the Lock Screen, behind Face ID),
/// and the 80% fuel alert. They group per project.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    weak var model: AppModel?

    enum Action: String { case openPreview = "open_preview", goBack = "go_back", approve, notNow = "not_now", open }

    func setUp(_ model: AppModel) {
        self.model = model
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        let preview = UNNotificationAction(identifier: Action.openPreview.rawValue, title: "Open preview", options: [.foreground])
        let back = UNNotificationAction(identifier: Action.goBack.rawValue, title: "Go back to last working", options: [.foreground])
        // Approve needs the phone unlocked (Face ID) first; the system asks before Rocket gets the tap.
        let approve = UNNotificationAction(identifier: Action.approve.rawValue, title: "Approve", options: [.authenticationRequired])
        let notNow = UNNotificationAction(identifier: Action.notNow.rawValue, title: "Not now", options: [])
        let open = UNNotificationAction(identifier: Action.open.rawValue, title: "Open Rocket", options: [.foreground])
        c.setNotificationCategories([
            UNNotificationCategory(identifier: AlertPlan.Kind.done.rawValue, actions: [preview], intentIdentifiers: []),
            UNNotificationCategory(identifier: AlertPlan.Kind.failed.rawValue, actions: [back], intentIdentifiers: []),
            UNNotificationCategory(identifier: AlertPlan.Kind.needsYou.rawValue, actions: [approve, notNow], intentIdentifiers: []),
            UNNotificationCategory(identifier: "needs_you_in_app", actions: [open], intentIdentifiers: []),
        ])
    }

    /// Asks for notifications the first time a build starts (not at launch).
    func askOnce() {
        guard model?.demo == false, !UserDefaults.standard.bool(forKey: "askedNotifications") else { return }
        UserDefaults.standard.set(true, forKey: "askedNotifications")
        Task { _ = await BackgroundWork.requestNotificationPermission() }
    }

    /// Posts one notification. `info` rides along so a tap knows what to do.
    func post(_ plan: AlertPlan, info: [String: String] = [:], picture: URL? = nil, category: String? = nil) {
        let n = UNMutableNotificationContent()
        n.title = plan.title
        n.body = plan.body
        n.threadIdentifier = plan.thread
        n.categoryIdentifier = category ?? plan.kind.rawValue
        n.sound = .default
        n.userInfo = info.merging(["slug": plan.thread]) { a, _ in a }
        if plan.kind == .needsYou { n.interruptionLevel = .timeSensitive }
        if let picture, let copy = Self.copyForAttachment(picture),
           let a = try? UNNotificationAttachment(identifier: "preview", url: copy, options: nil) { n.attachments = [a] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: plan.id, content: n, trigger: nil))
    }

    /// iOS moves an attachment's file, so it gets its own copy.
    private static func copyForAttachment(_ url: URL) -> URL? {
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("notif-\(UUID().uuidString).jpg")
        return (try? FileManager.default.copyItem(at: url, to: dest)) != nil ? dest : nil
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo as? [String: String] ?? [:]
        let action = response.actionIdentifier
        await handle(action: action, info: info)
    }

    private func handle(action: String, info: [String: String]) async {
        guard let model, let slug = info["slug"] else { return }
        switch Action(rawValue: action) {
        case .openPreview: model.open(slug, tab: .preview)
        case .goBack:
            model.open(slug, tab: .chat)
            await model.goBackToLastWorking(slug)
        case .approve, .notNow:
            guard let rid = info["requestId"], let hash = info["actionHash"] else { return }
            await model.answerFromLockScreen(slug: slug, requestId: rid, actionHash: hash, approve: action == Action.approve.rawValue)
        case .open, .none:
            if slug != "fuel" { model.open(slug, tab: info["tab"].flatMap(WorkspaceTab.init(rawValue:)) ?? .chat) }
        }
    }
}

/// The last picture of each project's preview, taken when it finishes loading (for the "done" notification).
enum PreviewShots {
    static func url(_ slug: String) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("preview-\(slug).jpg")
    }
    static func save(_ image: UIImage, _ slug: String) {
        guard let d = image.jpegData(compressionQuality: 0.7) else { return }
        try? d.write(to: url(slug), options: .atomic)
    }
    static func latest(_ slug: String) -> URL? {
        FileManager.default.fileExists(atPath: url(slug).path) ? url(slug) : nil
    }
}
