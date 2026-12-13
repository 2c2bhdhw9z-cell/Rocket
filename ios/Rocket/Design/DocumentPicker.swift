import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Files picker with every file selectable (and folders, which arrive zipped), several at once.
/// UIKit's picker directly, so two pickers in one screen never clash over which file types they allow.
struct DocumentPicker: UIViewControllerRepresentable {
    var multiple = true
    var folders = true
    let onPick: ([PickedFile]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        var types: [UTType] = [.item, .data, .content]
        if folders { types.append(.folder) }
        let p = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: false)
        p.allowsMultipleSelection = multiple
        p.shouldShowFileExtensions = true
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([PickedFile]) -> Void
        init(_ onPick: @escaping ([PickedFile]) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls.compactMap(PickedFile.read))
        }
    }
}

struct PickedFile: Equatable {
    var name: String
    var data: Data

    /// Reads a picked file; a folder comes back as a .zip of it (the system zips it for us).
    static func read(_ url: URL) -> PickedFile? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var isDir: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        var out: PickedFile?
        var err: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: isDir.boolValue ? .forUploading : [], error: &err) { u in
            if let d = try? Data(contentsOf: u) { out = PickedFile(name: url.lastPathComponent + (isDir.boolValue ? ".zip" : ""), data: d) }
        }
        return out
    }

    var isPicture: Bool { UTType(filenameExtension: (name as NSString).pathExtension)?.conforms(to: .image) == true }
}
