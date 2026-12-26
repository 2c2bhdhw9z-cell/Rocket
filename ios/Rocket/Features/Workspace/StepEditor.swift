import SwiftUI
import RocketCore

/// One step of the plan: its name, what it's for, and how it's doing.
struct StepEditor: View {
    @State var milestone: Milestone
    var isNew: Bool
    var save: (Milestone) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var naming: Bool

    var body: some View {
        let valid = !milestone.title.trimmingCharacters(in: .whitespaces).isEmpty
        RKForm {
            RKSection {
                TextField("What to build", text: $milestone.title).focused($naming).submitLabel(.next)
                TextField("What it should do, in your own words", text: $milestone.description, axis: .vertical).lineLimit(5...14)
            }
            if !isNew {
                TKCaps("How it's doing")
                RKSegments(options: [(MilestoneStatus.pending, "Not started"), (.inProgress, "Started"), (.done, "Done")], selection: $milestone.status)
            }
        }
        .pageHeader(isNew ? "New step" : "Step", action: .init(title: "Save", enabled: valid) { save(milestone); dismiss() })
        .tkSheet()
        .presentationDetents(isNew ? [.medium, .large] : [.large])
        .onAppear { if isNew { naming = true } }
    }
}

/// A milestone picture from the project's repository.
extension MockupImage {
    /// The screenshot run's stand-in for a drawn card picture.
    static func demoPicture() -> UIImage {
        let size = CGSize(width: 300, height: 620)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(white: 0.08, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            ("Scores" as NSString).draw(at: CGPoint(x: 22, y: 50), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.white])
            for i in 0..<5 {
                UIColor(white: 0.18, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: 18, y: 110 + CGFloat(i) * 92, width: 264, height: 76), cornerRadius: 16).fill()
                (["Lions 3 – 1 Hawks", "Owls 2 – 2 Foxes", "Bears 0 – 4 Lions", "Hawks 1 – 0 Owls", "Foxes 5 – 3 Bears"][i] as NSString)
                    .draw(at: CGPoint(x: 34, y: 136 + CGFloat(i) * 92), withAttributes: [.font: UIFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: UIColor.white])
            }
            UIColor(white: 0.92, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 226, y: 556, width: 50, height: 50)).fill()
        }
    }
}

struct MockupImage: View {
    let project: Project
    let path: String
    @Environment(AppModel.self) private var model
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else { RoundedRectangle(cornerRadius: 18).fill(Color.ink.opacity(0.06)) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .task(id: path) {
            if model.demo { image = Self.demoPicture(); return }
            guard let api = model.api else { return }
            // Card pictures the AI drew live in rocket-data; older ones in the project itself.
            let inData = path.hasPrefix("projects/")
            guard let owner = inData ? model.storageOwner : model.repoOwner(project) else { return }
            if let d = try? await api.getRaw(owner: owner, repo: inData ? RocketDataRepo.name : project.repo, path: path,
                                             ref: inData ? nil : project.branch) { image = UIImage(data: d) }
        }
    }
}
