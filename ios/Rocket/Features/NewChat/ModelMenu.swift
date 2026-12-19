import SwiftUI
import RocketCore

/// The model menu that opens from the chip in the chat box (a glass popover on iOS 26).
/// Two pages: the first screen (your slots) and "All models" swapped in right there
/// (back chevron on the left). No popups or menus anywhere. The rules are in `ModelShortlist`:
/// - Tap a slot: it becomes the pick. The order never changes by itself.
/// - Tap a model in All models: it becomes the pick and takes the old pick's slot.
/// - Hold a model in All models: it is carried back to the first screen. Tap a slot to put it there
///   (that slot is replaced; if the model was already listed, the two swap), or "Drop at end".
/// The effort (thinking level) control is not in this picker: it sits next to the model
/// chip in the composer (see `EffortBar` in Design/EffortBar.swift) and works for every model.
struct ModelMenu: View {
    var slug: String?
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var showingAll = false
    /// The first screen's slots as you arranged them (nil until the first time the menu has models).
    @State private var saved: [String]? = UserDefaults.standard.stringArray(forKey: Self.key)
    @State private var carried: String? = nil
    @State private var suppressTap = false

    private static let key = "rocket.shortlist.v2"
    /// The older pinned list, read once so the first screen looks the same after this update.
    private static let legacyKey = "rocket.shortlist.v1"

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let current = model.settings.builderModel.map(Thinking.base)
        let byId = Dictionary(allModels.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let rowIds = rows(current)
        VStack(alignment: .leading, spacing: 4) {
            if showingAll {
                HStack(spacing: 6) {
                    Button { withAnimation(.snappy) { showingAll = false } } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").tkFont(13, weight: .semibold)
                            Text("All models").tkFont(13, weight: .semibold)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(t.secondary)
                    .accessibilityIdentifier("allModelsBack")
                    .accessibilityLabel("Back to first screen")
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.top, 4)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(allModels) { m in
                            ModelRow(m: m, current: current)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if suppressTap { suppressTap = false } else { pickFromAll(m.id, current: current, rows: rowIds) }
                                }
                                .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                                    suppressTap = true
                                    carried = m.id
                                    withAnimation(.snappy) { showingAll = false }
                                })
                                .accessibilityAddTraits(m.id == current ? .isSelected : [])
                        }
                    }
                }
                .frame(maxHeight: 380)
            } else {
                HStack {
                    Text(carried.map { "Tap a slot to put \(ModelName.pretty($0)) there" } ?? "Model")
                        .tkFont(13, weight: .semibold).foregroundStyle(t.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    if carried != nil {
                        Button("Cancel") { withAnimation(.snappy) { carried = nil } }
                            .tkFont(13, weight: .semibold).foregroundStyle(t.text)
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("cancelCarry")
                    }
                }
                .padding(.horizontal, 12).padding(.top, 4)
                ForEach(Array(rowIds.enumerated()), id: \.element) { index, id in
                    if let m = byId[id] {
                        Button {
                            if let c = carried { drop(c, at: index, current: current, rows: rowIds) } else { pickSlot(id, rows: rowIds) }
                        } label: {
                            ModelRow(m: m, current: current)
                                .overlay {
                                    if carried != nil {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(t.text.opacity(0.5), lineWidth: 1.5, antialiased: true)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(m.id == current ? .isSelected : [])
                    }
                }
                if let c = carried, ModelShortlist.canAppend(c, to: rowIds) {
                    Button {
                        save(ModelShortlist.append(c, to: rowIds))
                        withAnimation(.snappy) { carried = nil }
                    } label: {
                        HStack {
                            Image(systemName: "plus").tkFont(13, weight: .semibold).foregroundStyle(t.secondary)
                            Text("Drop at end").tkFont(15).foregroundStyle(t.text)
                            Spacer()
                        }
                        .padding(.horizontal, 12).frame(height: 40).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("dropAtEnd")
                }
                Button { withAnimation(.snappy) { showingAll = true } } label: {
                    HStack {
                        Text("All models").tkFont(15).foregroundStyle(t.text)
                        Spacer()
                        Image(systemName: "chevron.right").tkFont(12, weight: .semibold).foregroundStyle(t.tertiary)
                    }
                    .padding(.horizontal, 12).frame(height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("allModels")
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 6)
        .frame(width: 300)
        .onAppear { freeze() }
        .task { await model.loadFly(quietly: true) }
        .onChange(of: model.buildComputer.models.count) { _, _ in freeze() }
    }

    /// Every pickable model, in the AI service's order.
    private var allModels: [ProviderModel] {
        let listed = Set(Thinking.listed(model.buildComputer.models.map(\.id)))
        return model.buildComputer.models.filter { $0.supportsTools != false && listed.contains($0.id) }
    }

    private func rows(_ current: String?) -> [String] {
        let makers = Dictionary(allModels.map { ($0.id, ModelName.maker($0.id, ownedBy: $0.ownedBy)) }, uniquingKeysWith: { a, _ in a })
        return ModelShortlist.rows(saved: saved, legacyPinned: UserDefaults.standard.stringArray(forKey: Self.legacyKey) ?? [],
                                   current: current, available: allModels.map(\.id), maker: { makers[$0] ?? ModelName.maker($0) })
    }

    /// The first time the menu has models, its slots are saved as they look, so they never shift by themselves.
    private func freeze() {
        guard saved == nil, !allModels.isEmpty else { return }
        save(rows(model.settings.builderModel.map(Thinking.base)))
    }

    private func save(_ r: [String]) {
        saved = r
        UserDefaults.standard.set(r, forKey: Self.key)
    }

    /// Tap a slot: it becomes the pick; nothing moves.
    private func pickSlot(_ id: String, rows: [String]) {
        save(rows)
        setPick(id)
    }

    /// Tap in All models: it becomes the pick and takes the old pick's slot.
    private func pickFromAll(_ id: String, current: String?, rows: [String]) {
        save(ModelShortlist.picked(id, previous: current, in: rows))
        setPick(id)
    }

    /// Drop the held model on a slot: that slot is replaced (or the two swap if it was already listed).
    private func drop(_ id: String, at index: Int, current: String?, rows: [String]) {
        let r = ModelShortlist.drop(id, at: index, in: rows, current: current)
        save(r.rows)
        if let p = r.pick { setPick(p) }
        withAnimation(.snappy) { carried = nil }
    }

    private func setPick(_ id: String) {
        Task { await model.updateSettings("rocket: builder model") { $0.builderModel = Thinking.base(id) } }
    }
}

/// One model row in the menu: name and cost, checkmark when it is the current model.
private struct ModelRow: View {
    let m: ProviderModel
    let current: String?
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ModelName.pretty(m.id)).tkFont(16, weight: .medium).foregroundStyle(t.text)
                Text(detail).tkFont(13).foregroundStyle(t.secondary)
            }
            Spacer(minLength: 8)
            if m.id == current {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(t.dark ? Color.black : Color.white)
                    .frame(width: 22, height: 22).background(Circle().fill(t.text))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private var detail: String {
        let made = ModelName.maker(m.id, ownedBy: m.ownedBy)
        // A model from a provider connected through Fly.io says which one it runs through.
        let maker = model.flyProviderName(m.id).map { $0 == made ? "\(made) direct" : "\(made) · via \($0)" } ?? made
        guard let p = m.price else { return maker }
        let per = p.input + p.output * 0.25
        return "\(maker) · " + (per < 1 ? "Low cost" : per < 6 ? "Medium cost" : "High cost")
    }
}
