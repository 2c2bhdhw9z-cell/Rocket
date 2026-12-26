import SwiftUI
import RocketCore

/// "Copy to Rocket" from another app's share sheet: pick which app gets the file.
struct CopyToRocketSheet: View {
    let file: IncomingFile
    @Environment(AppModel.self) private var model
    @State private var busy: String?

    private var projects: [Project] { model.projects.projects.filter { !$0.archived } }

    var body: some View {
        RKForm {
            RKGroup {
                RKRow(icon: "page", title: file.name, subtitle: ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file), accessory: .plain)
            }
            if projects.isEmpty {
                RKFootnote("Make an app first, then share the file again.")
            } else {
                TKCaps("Which app is it for?")
                RKGroup {
                    ForEach(Array(projects.enumerated()), id: \.element.id) { i, p in
                        if i > 0 { RKDivider(inset: 62) }
                        Button {
                            busy = p.slug
                            Task {
                                await model.addFile(p.slug, name: file.name, data: file.data)
                                busy = nil
                                model.incomingFile = nil
                                model.openTabRequest = .canvas
                                model.openRequest = p.slug
                            }
                        } label: {
                            HStack(spacing: 14) {
                                AppThumb(project: p)
                                Text(p.name).tkFont(17).foregroundStyle(Color.ink)
                                Spacer()
                                if busy == p.slug { ProgressView() }
                            }
                            .padding(.horizontal, 16).frame(minHeight: 58).contentShape(Rectangle())
                        }
                        .disabled(busy != nil)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .pageHeader("Add to an app", leave: { model.incomingFile = nil })
        .tkSheet()
    }
}
