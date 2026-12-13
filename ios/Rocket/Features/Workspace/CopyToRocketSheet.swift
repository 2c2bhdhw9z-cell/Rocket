import SwiftUI
import RocketCore

/// "Copy to Rocket" from another app's share sheet: pick which project's Canvas gets the file.
struct CopyToRocketSheet: View {
    let file: IncomingFile
    @Environment(AppModel.self) private var model
    @State private var busy: String?

    private var projects: [Project] { model.projects.projects.filter { !$0.archived } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.name).lineLimit(2)
                            Text(ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "doc") }
                }
                Section("Add to which project's Canvas?") {
                    if projects.isEmpty {
                        Text("Make a project first, then share the file again.").foregroundStyle(.secondary)
                    }
                    ForEach(projects) { p in
                        Button {
                            busy = p.slug
                            Task {
                                await model.addFile(p.slug, name: file.name, data: file.data)
                                busy = nil
                                model.incomingFile = nil
                                model.openRequest = p.slug
                            }
                        } label: {
                            HStack {
                                Text(p.name).foregroundStyle(.primary)
                                Spacer()
                                if busy == p.slug { ProgressView() }
                            }
                        }
                        .disabled(busy != nil)
                    }
                }
            }
            .navigationTitle("Copy to Rocket")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.incomingFile = nil } }
            }
        }
    }
}
