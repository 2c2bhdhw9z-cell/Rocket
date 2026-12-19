import SwiftUI
import UIKit
import RocketCore

/// A file the AI sent with its reply, right in the chat: tap Download and the iPhone's share sheet opens with it
/// (Save to Files, or open it in another app such as a signer for an .ipa).
struct FileCard: View {
    let file: ChatFile
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var loading = false
    @State private var problem: String?
    @State private var shared: SharedFile?

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(alignment: .leading, spacing: 6) {
            Button { Task { await open() } } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon).font(.system(size: 20, weight: .regular)).foregroundStyle(t.text)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.text.opacity(t.dark ? 0.1 : 0.06)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.name).tkFont(15, weight: .semibold).foregroundStyle(t.text).lineLimit(1).truncationMode(.middle)
                        Text(file.sizeText).tkFont(13).foregroundStyle(t.secondary)
                    }
                    Spacer(minLength: 8)
                    if loading {
                        ProgressView()
                    } else {
                        Label("Download", systemImage: "arrow.down.circle.fill").labelStyle(.iconOnly)
                            .font(.system(size: 26)).foregroundStyle(t.text)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(t.raised))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(loading)
            .accessibilityLabel("Download \(file.name), \(file.sizeText)")
            if let problem { Text(problem).tkFont(12).foregroundStyle(.orange) }
        }
        .sheet(item: $shared) { s in ActivitySheet(items: [s.url]).ignoresSafeArea() }
    }

    private var icon: String {
        switch (file.name as NSString).pathExtension.lowercased() {
        case "ipa", "apk": return "app.badge"
        case "zip", "tar", "gz", "tgz": return "doc.zipper"
        case "png", "jpg", "jpeg", "gif", "webp", "heic": return "photo"
        case "mp4", "mov": return "film"
        case "pdf": return "doc.richtext"
        default: return "doc"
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
