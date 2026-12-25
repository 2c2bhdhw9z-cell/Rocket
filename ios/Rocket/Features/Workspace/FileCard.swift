import SwiftUI
import UIKit
import RocketCore

/// A file the AI sent with its reply, right in the chat: tap Download and the iPhone's share sheet opens with it
/// (Save to Files, or open it in another app such as a signer for an .ipa).
struct FileCard: View {
    let file: ChatFile
    @Environment(AppModel.self) private var model
    @State private var loading = false
    @State private var problem: String?
    @State private var shared: SharedFile?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { Task { await open() } } label: {
                HStack(spacing: 12) {
                    Image(ic: icon).icon(24).foregroundStyle(Color.ink)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(file.name).tkFont(16, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
                        Text(file.sizeText).tkFont(14).foregroundStyle(Color.soft)
                    }
                    Spacer(minLength: 8)
                    if loading { ProgressView() } else { Image(ic: "save").icon(24).foregroundStyle(Color.soft) }
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.raised))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(loading)
            .accessibilityLabel("Download \(file.name), \(file.sizeText)")
            if let problem { QuietNote(text: problem) }
        }
        .sheet(item: $shared) { s in ActivitySheet(items: [s.url]).ignoresSafeArea() }
    }

    private var icon: String {
        switch (file.name as NSString).pathExtension.lowercased() {
        case "ipa", "apk": return "phone"
        case "zip", "tar", "gz", "tgz": return "zip"
        case "png", "jpg", "jpeg", "gif", "webp", "heic": return "photo"
        case "mp4", "mov": return "play"
        case "pdf": return "page"
        default: return "page"
        }
    }

    private func open() async {
        problem = nil
        loading = true
        defer { loading = false }
        do {
            guard await model.buildComputer.ensureReady(model) else { throw FriendlyError("Rocket's computer isn't connected yet. Try again in a moment.") }
            let url = try await model.buildComputer.download("/files/\(file.id)", name: file.name)
            shared = SharedFile(url: url)
        } catch {
            problem = (error as? FriendlyError)?.message ?? "The download didn't work. Try again."
        }
    }
}

struct SharedFile: Identifiable { let url: URL; var id: String { url.path } }

/// The iPhone's share sheet for files (Save to Files, AirDrop, open in another app).
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
