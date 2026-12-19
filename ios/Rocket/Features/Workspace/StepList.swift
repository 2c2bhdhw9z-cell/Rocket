import SwiftUI
import RocketCore

/// The AI's steps in the chat: its thinking (shown as it thinks), what it did ("Read src/App.tsx", "Ran npm test")
/// and the short lines it wrote between steps. Used live ("Working for 36s") and on the reply ("Worked for 1m 12s").
struct StepRows: View {
    struct Item: Identifiable { let id: String; let step: ChatStep }
    let items: [Item]
    /// Older steps fold away past this many (one tap shows them).
    var visible = 40
    @State private var showAll = false
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let hidden = showAll ? 0 : max(0, items.count - visible)
        VStack(alignment: .leading, spacing: 12) {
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

/// The steps in a box of their own that keeps the newest line in view (it scrolls once it's full).
struct StepBox: View {
    let items: [StepRows.Item]
    var maxHeight: CGFloat = 360
    @State private var height: CGFloat = 0
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            StepRows(items: items)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(height, 1), maxHeight))
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(t.text.opacity(t.dark ? 0.05 : 0.035)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
    }
}

/// One step. A thought is its own words in italics; long notes open with a tap.
struct StepRow: View {
    let step: ChatStep
    @State private var open = false
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        switch step.kind {
        case "thought":
            Text(MessageRow.rich(step.text ?? "")).italic().tkFont(14).lineSpacing(2).foregroundStyle(t.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Thought: \(step.text ?? "")")
        case "tool":
            let name = step.name ?? ""
            let v = StepLines.verb(tool: name)
            let opens = step.input != nil || step.output != nil
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    HStack(spacing: 10) {
                        StepIcon(name: step.ok == false ? "exclamationmark.triangle" : v.icon, t: t)
                        Text(v.verb).tkFont(15, weight: .medium).foregroundStyle(t.text.opacity(0.85)).layoutPriority(1)
                        if let target = step.target, !target.isEmpty, StepLines.showsTarget(tool: name) {
                            Text(target).tkFont(13, design: .monospaced).foregroundStyle(t.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        if step.ok == false { Text("didn't work").tkFont(13).foregroundStyle(t.secondary).layoutPriority(1) }
                        Spacer(minLength: 0)
                        if opens {
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.tertiary)
                                .rotationEffect(.degrees(open ? 90 : 0))
                        }
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!opens)
                .accessibilityElement(children: .combine)
                .accessibilityHint(opens ? (open ? "Hides the details" : "Shows the command and what came back") : "")
                if open, opens { StepDetail(input: step.input, output: step.output, command: name == "bash" || name == "run_command", t: t) }
            }
        default:
            Text(MessageRow.rich(step.text ?? "")).tkFont(14).lineSpacing(2).foregroundStyle(t.text.opacity(0.8))
                .lineLimit(open ? nil : 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.snappy) { open.toggle() } }
        }
    }
}

/// An opened tool step: the whole command (or what it was given) and what came back, in a code box you can copy from.
struct StepDetail: View {
    let input: String?
    let output: String?
    var command = false
    let t: TK

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let input, !input.isEmpty { block(command ? "$ \(input)" : input, title: command ? "Command" : "Input") }
            if let output, !output.isEmpty { block(output, title: "Output") }
        }
        .padding(.leading, 32)
        .transition(.opacity)
    }

    private func block(_ text: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).tkFont(11, weight: .semibold).foregroundStyle(t.tertiary)
            // Wrapped, all of it: the step list itself scrolls.
            Text(text).font(.system(size: 12, design: .monospaced)).foregroundStyle(t.text.opacity(0.85))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(t.dark ? 0.35 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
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

/// Above a finished reply: "Worked for 1m 12s ›", which opens what it thought and did.
struct WorkedRow: View {
    let steps: [ChatStep]
    let workedMs: Int?
    @State private var open = false
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let title = workedMs.map { "Worked for \(StepLines.duration(Int(($0 + 500) / 1000)))" } ?? "Steps"
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).tkFont(14, weight: .medium).foregroundStyle(t.secondary)
                        if !steps.isEmpty {
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.tertiary)
                                .rotationEffect(.degrees(open ? 90 : 0))
                        }
                        Spacer(minLength: 0)
                    }
                    if let s = StepLines.summary(steps) { Text(s).tkFont(12).foregroundStyle(t.tertiary).lineLimit(1) }
                }
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(steps.isEmpty)
            .accessibilityLabel(steps.isEmpty ? title : open ? "\(title). Hide the steps" : "\(title). Show the steps")
            if open {
                StepBox(items: steps.enumerated().map { StepRows.Item(id: "\($0.offset)", step: $0.element) }, maxHeight: 440)
                    .transition(.opacity)
            }
        }
    }
}
