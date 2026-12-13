import SwiftUI
import RocketCore

/// The model menu that opens from the chip in the chat box (a glass popover on iOS 26).
/// Two pages: the first screen (shortlist) and "All models" swapped in right there
/// (back chevron on the left). No popups or menus anywhere.
/// - Tap a model (either page): it becomes the current pick, swapping with the current one.
/// - Hold a model in All models: it is carried back to the first screen, where you drop
///   it into any slot you choose (tap a row to drop there, or "Drop at end").
/// The effort (thinking level) control is not in this picker: it sits next to the model
/// chip in the composer (see `EffortMenu` in Composer.swift) and works for every model.
struct ModelMenu: View {
    var slug: String?
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var showingAll = false
    @State private var pinned: [String] = UserDefaults.standard.stringArray(forKey: "rocket.shortlist.v1") ?? []
    @State private var carried: String? = nil
    @State private var suppressTap = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let current = model.settings.builderModel.map(Thinking.base)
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
                                    if suppressTap { suppressTap = false } else { pick(m.id) }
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
                Text(carried != nil ? "Drop \(ModelName.pretty(carried!)) into a slot" : "Model")
                    .tkFont(13, weight: .semibold).foregroundStyle(t.secondary).padding(.horizontal, 12).padding(.top, 4)
                let rows = shortlist(current)
                ForEach(rows) { m in
                    let index = rows.firstIndex(where: { $0.id == m.id }) ?? 0
                    Button { carried != nil ? place(carried!, at: index) : pick(m.id) } label: {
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
                if carried != nil {
                    Button { place(carried!, at: rows.count) } label: {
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
    }

    /// Every pickable model, in the AI service's order.
    private var allModels: [ProviderModel] {
        let listed = Set(Thinking.listed(model.buildComputer.models.map(\.id)))
        return model.buildComputer.models.filter { $0.supportsTools != false && listed.contains($0.id) }
    }

    /// The first screen: the current model, then pinned models, filled up to three with
    /// other models from the same maker, in the AI service's order.
    private func shortlist(_ current: String?) -> [ProviderModel] {
        let listed = Set(Thinking.listed(model.buildComputer.models.map(\.id)))
        let all = model.buildComputer.models.filter { $0.supportsTools != false && listed.contains($0.id) }
        let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        var ids: [String] = []
        if let current, byId[current] != nil { ids.append(current) }
        for p in pinned where p != current && byId[p] != nil && !ids.contains(p) { ids.append(p) }
        if let current, let mine = byId[current] {
            let maker = ModelName.maker(mine.id, ownedBy: mine.ownedBy)
            let others = all.filter { $0.id != current && !ids.contains($0.id) && ModelName.maker($0.id, ownedBy: $0.ownedBy) == maker }
            for o in others where ids.count < 3 { ids.append(o.id) }
        } else {
            for m in all where ids.count < 3 && !ids.contains(m.id) { ids.append(m.id) }
        }
        return ids.prefix(3).compactMap { byId[$0] }
    }

    /// Tap: make it the current pick (swaps with the current model).
    private func pick(_ id: String) {
        Task { await model.updateSettings("rocket: builder model") { $0.builderModel = Thinking.base(id) } }
    }

    /// Drop the carried model into the first screen at the tapped row's position.
    private func place(_ id: String, at displayIndex: Int) {
        var p = pinned
        p.removeAll { $0 == id }
        let hasCurrent = model.settings.builderModel != nil
        let pinnedIndex = max(0, min(displayIndex - (hasCurrent ? 1 : 0), p.count))
        p.insert(id, at: pinnedIndex)
        pinned = p
        UserDefaults.standard.set(p, forKey: "rocket.shortlist.v1")
        carried = nil
    }
}

/// One model row in the menu: name and cost, checkmark when it is the current model.
private struct ModelRow: View {
    let m: ProviderModel
    let current: String?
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
        let maker = ModelName.maker(m.id, ownedBy: m.ownedBy)
        guard let p = m.price else { return maker }
        let per = p.input + p.output * 0.25
        return "\(maker) · " + (per < 1 ? "Low cost" : per < 6 ? "Medium cost" : "High cost")
    }
}
