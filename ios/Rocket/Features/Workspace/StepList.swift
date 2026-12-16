import SwiftUI
import RocketCore

/// The AI's steps in the chat: its thinking ("Thought", tap to read it), what it did ("Read src/App.tsx",
/// "Ran npm test") and the short lines it wrote between steps. Used live ("Working for 36s") and on the reply ("Worked for 1m 12s").
struct StepRows: View {
    struct Item: Identifiable { let id: String; let step: ChatStep }
    let items: [Item]
    /// Older steps fold away past this many (one tap shows them).
    var visible = 12
    @State private var showAll = false
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let hidden = showAll ? 0 : max(0, items.count - visible)
        VStack(alignment: .leading, spacing: 11) {
            if hidden > 0 {
                Button { withAnimation(.snappy) { showAll = true } } label: {
                    HStack(spacing: 10) {
                        StepIcon(name: "ellipsis", t: t)
                        Text("\(hidden) earlier \(hidden == 1 ? "step" : "steps")").tkFont(14, weight: .medium).foregroundStyle(t.secondary)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            ForEach(items.dropFirst(hidden)) { StepRow(step: $0.step) }
        }
    }
}

/// One step. Thoughts open and close; long notes open too.
struct StepRow: View {
    let step: ChatStep
    @State private var open = false
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        switch step.kind {
        case "thought":
            VStack(alignment: .leading, spacing: 7) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    HStack(spacing: 10) {
                        StepIcon(name: "brain", t: t)
                        Text("Thought").tkFont(15, weight: .medium).foregroundStyle(t.text.opacity(0.85))
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.tertiary)
                            .rotationEffect(.degrees(open ? 90 : 0))
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? "Hide what it thought" : "Show what it thought")
                if open {
                    Text(MessageRow.rich(step.text ?? "")).tkFont(14).lineSpacing(2).foregroundStyle(t.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 32)
                        .transition(.opacity)
                }
            }
        case "tool":
            let name = step.name ?? ""
            let v = StepLines.verb(tool: name)
            HStack(spacing: 10) {
                StepIcon(name: step.ok == false ? "exclamationmark.triangle" : v.icon, t: t)
                Text(v.verb).tkFont(15, weight: .medium).foregroundStyle(t.text.opacity(0.85)).layoutPriority(1)
                if let target = step.target, !target.isEmpty, StepLines.showsTarget(tool: name) {
                    Text(target).tkFont(13, design: .monospaced).foregroundStyle(t.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                if step.ok == false { Text("didn't work").tkFont(13).foregroundStyle(t.secondary).layoutPriority(1) }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 28)
            .accessibilityElement(children: .combine)
        default:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                StepIcon(name: "text.bubble", t: t)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                Text(MessageRow.rich(step.text ?? "")).tkFont(14).lineSpacing(2).foregroundStyle(t.secondary)
                    .lineLimit(open ? nil : 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { open.toggle() } }
        }
    }
}

struct StepIcon: View {
    let name: String
    let t: TK
    var body: some View {
        Image(systemName: name).font(.system(size: 13, weight: .medium)).foregroundStyle(t.secondary)
            .frame(width: 22, height: 22)
    }
}

/// Under a finished reply: "Worked for 1m 12s ›", which opens the run's steps.
struct WorkedRow: View {
    let steps: [ChatStep]
    let workedMs: Int?
    @State private var open = false
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let title = workedMs.map { "Worked for \(StepLines.duration(Int(($0 + 500) / 1000)))" } ?? "Steps"
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(title).tkFont(14, weight: .medium).foregroundStyle(t.secondary)
                    if !steps.isEmpty {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.tertiary)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(steps.isEmpty)
            .accessibilityLabel(steps.isEmpty ? title : open ? "\(title). Hide the steps" : "\(title). Show the steps")
            if open {
                VStack(alignment: .leading, spacing: 11) {
                    if let s = StepLines.summary(steps) { Text(s).tkFont(13).foregroundStyle(t.tertiary) }
                    StepRows(items: steps.enumerated().map { StepRows.Item(id: "\($0.offset)", step: $0.element) })
                }
                .padding(.leading, 2)
                .transition(.opacity)
            }
        }
    }
}
