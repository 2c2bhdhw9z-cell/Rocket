import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Apple's Files picker, done the way the owner's Continuum app does it (proven on the same phone):
/// - `asCopy: true`. Rocket is sideloaded and re-signed, and iOS doesn't give a re-signed app the grant that an
///   open-in-place pick (`asCopy: false`) needs: the file looks selectable, Open lights up and nothing happens.
///   With a copy, iOS hands over the app's own copy of each file and no grant is needed.
/// - Presented straight from UIKit's topmost screen, never through a SwiftUI sheet or `.fileImporter`
///   (which on real iPhones can also leave Open doing nothing).
/// - The picker's delegate is weak, so it's held here until the picker reports back.
/// Folders can't be picked in copy mode (Apple only supports files there): zip a folder in Files first.
@MainActor
enum FilePicker {
    private static var active: (picker: UIDocumentPickerViewController, delegate: Delegate)?

    /// Shows the picker. `onPick` gets the chosen files (read off the main thread), or nothing on Cancel.
    static func present(multiple: Bool = true, types: [UTType] = [.item], onPick: @escaping ([PickedFile]) -> Void) {
        if let a = active, a.picker.presentingViewController != nil || a.picker.isBeingPresented { return }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = multiple
        picker.shouldShowFileExtensions = true
        let delegate = Delegate { urls in
            // Let the picker finish sliding away before anything else is shown (iOS drops a sheet shown too soon).
            Task {
                let files = await Task.detached(priority: .userInitiated) { () -> [PickedFile] in
                    let out = urls.compactMap(PickedFile.read)
                    for u in urls { try? FileManager.default.removeItem(at: u) }   // our own copies
                    return out
                }.value
                try? await Task.sleep(for: .milliseconds(450))
                active = nil
                if !files.isEmpty { onPick(files) }
            }
        }
        picker.delegate = delegate
        picker.presentationController?.delegate = delegate
        active = (picker, delegate)
        presentWhenSettled(picker, tries: 12)
    }

    /// Waits for a menu or sheet that is still animating in or out (tapping "Files" in a menu closes the menu first).
    private static func presentWhenSettled(_ picker: UIDocumentPickerViewController, tries: Int) {
        guard let top = topViewController() else { active = nil; return }
        if (top.isBeingDismissed || top.isBeingPresented || top.transitionCoordinator != nil), tries > 0 {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                presentWhenSettled(picker, tries: tries - 1)
            }
            return
        }
        top.present(picker, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    private final class Delegate: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        let done: ([URL]) -> Void
        private var reported = false
        init(done: @escaping ([URL]) -> Void) { self.done = done }

        private func report(_ urls: [URL]) {
            guard !reported else { return }
            reported = true
            done(urls)
        }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { report(urls) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { report([]) }
        /// Swiped away without a pick.
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { report([]) }
    }
}

extension View {
    /// Shows the Files picker when `isPresented` turns true (and sets it back), the Continuum way (see `FilePicker`).
    func filePicker(isPresented: Binding<Bool>, multiple: Bool = true, types: [UTType] = [.item],
                    onPick: @escaping ([PickedFile]) -> Void) -> some View {
        onChange(of: isPresented.wrappedValue) { _, show in
            guard show else { return }
            isPresented.wrappedValue = false
            FilePicker.present(multiple: multiple, types: types, onPick: onPick)
        }
    }
}

struct PickedFile: Equatable, Sendable {
    var name: String
    var data: Data

    /// Reads a picked file (an app-owned copy, so no permission is needed; the scope call is harmless).
    nonisolated static func read(_ url: URL) -> PickedFile? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url) else { return nil }
        return PickedFile(name: url.lastPathComponent, data: d)
    }

    var isPicture: Bool { UTType(filenameExtension: (name as NSString).pathExtension)?.conforms(to: .image) == true }
}
