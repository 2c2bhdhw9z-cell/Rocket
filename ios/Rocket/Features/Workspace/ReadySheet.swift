import SwiftUI
import RocketCore

/// Shown when a run ends with a new version saved: what changed, and where to try it.
struct ReadySheet: View {
    var project: Project
    var openPreview: () -> Void
    var publish: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let live = model.published[project.slug]
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                SitePreview(project: project, width: g.size.width, radius: 0)
                    .frame(width: g.size.width, height: g.size.height, alignment: .top)
                    .clipped()
                    .allowsHitTesting(false)
                card(t, live: live)
                    .padding(.horizontal, 8).padding(.bottom, 8)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.primary)
                    .frame(width: 40, height: 40).contentShape(Circle())
            }
            .buttonStyle(.plain).rocketGlass(Circle())
            .padding(14)
            .accessibilityLabel("Close")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(40)
        .presentationBackground(t.sheet)
    }

    private func card(_ t: TK, live: URL?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Circle().fill(TK.done).frame(width: 8, height: 8)
                Text(live != nil ? "Live · \(when)" : "Built \(when)").tkFont(14, weight: .semibold).foregroundStyle(TK.done)
            }
            Text(versionCount > 0 ? "Version \(versionCount) is out" : "\(project.name) is ready")
                .tkFont(30, weight: .bold).foregroundStyle(t.text).lineLimit(2).padding(.top, 8)
            if !whatsNew.isEmpty {
                Text(whatsNew).tkFont(16).foregroundStyle(t.secondary).lineLimit(3).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Address").tkFont(13).foregroundStyle(t.secondary)
                    if let live {
                        Text(live.absoluteString.replacingOccurrences(of: "https://", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/")))
                            .tkFont(16).foregroundStyle(t.text).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    } else {
                        HStack {
                            Text("Not on the web yet").tkFont(16).foregroundStyle(t.text)
                            Spacer()
                            Button("Publish", action: publish).tkFont(15, weight: .semibold).foregroundStyle(appearance.accentText)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let r = lastReply, let sha = r.commitSha {
                    row(t, "Saved", "\(sha.prefix(7)) · \(shortAgo(r.createdAt))")
                }
                if let earlier = earlierVersion {
                    row(t, "Earlier", "Version \(versionCount - 1) · \(shortAgo(earlier.createdAt))")
                }
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(t.text.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.text.opacity(0.07), lineWidth: 0.5))
            .padding(.top, 18)
            HStack(spacing: 10) {
                if let owner = model.storageOwner, let u = URL(string: "https://github.com/\(owner)/\(project.repo)\(project.branch.map { "/tree/\($0)" } ?? "")") {
                    Link(destination: u) {
                        Label("Code", systemImage: "chevron.left.forwardslash.chevron.right")
                            .tkFont(17, weight: .semibold).foregroundStyle(t.text)
                            .frame(width: 150, height: 56)
                            .background(Capsule().fill(t.text.opacity(0.1)))
                            .overlay(Capsule().strokeBorder(t.text.opacity(0.1), lineWidth: 0.5))
                    }
                }
                Button(action: openPreview) {
                    Text("Open app")
                        .tkFont(17, weight: .semibold)
                        .foregroundStyle(t.dark ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Capsule().fill(t.text))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("openPreview")
            }
            .padding(.top, 18)
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 20)
        .background(RoundedRectangle(cornerRadius: 36, style: .continuous).fill(t.sheet))
        .overlay(RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(t.text.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.35), radius: 30, y: -6)
    }

    private func row(_ t: TK, _ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(t.hairline).frame(height: 0.5).padding(.leading, 16)
            HStack {
                Text(label).tkFont(15).foregroundStyle(t.secondary)
                Spacer()
                Text(value).tkFont(15).foregroundStyle(t.text).monospacedDigit().lineLimit(1)
            }
            .padding(.horizontal, 16).frame(minHeight: 50)
        }
    }

    private var versions: [ChatMessage] {
        (model.threads[model.chatKey(project.slug)] ?? []).filter { $0.commitSha != nil }
    }
    private var versionCount: Int { versions.count }
    private var earlierVersion: ChatMessage? { versions.count > 1 ? versions[versions.count - 2] : nil }
    private var when: String {
        guard let r = lastReply else { return "just now" }
        return Date().timeIntervalSince(r.createdAt) < 120 ? "just now" : shortAgo(r.createdAt)
    }

    private var lastReply: ChatMessage? {
        (model.threads[model.chatKey(project.slug)] ?? []).last { $0.role == .assistant }
    }

    private var whatsNew: String {
        guard let r = lastReply else { return "" }
        return r.text.components(separatedBy: "\n\nSaved as a checkpoint").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
