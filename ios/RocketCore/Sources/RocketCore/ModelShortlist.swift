import Foundation

/// The model menu's first screen: a short list of slots you arrange yourself.
/// The rule: a slot only changes when you put something in it, and nothing ever falls off the list.
/// - Hold a model in All models, then tap a slot: the model takes that slot. If it was already on the
///   list, the two swap places.
/// - "Drop at end" adds a slot (up to `maxSlots`).
/// - Tapping a slot only moves the tick; the order stays as it is.
/// - Tapping a model in All models makes it the pick and puts it in the old pick's slot.
public enum ModelShortlist {
    public static let maxSlots = 5

    /// What the first screen shows. With a saved list: those models (still offered, no repeats). Before
    /// anything is saved: the older first screen (the pick, the older pinned list, then the same maker's
    /// models up to three), so the menu looks the same after an update. The pick is always shown.
    public static func rows(saved: [String]?, legacyPinned: [String], current: String?,
                            available: [String], maker: (String) -> String) -> [String] {
        let offered = Set(available)
        var out: [String] = []
        if let saved {
            for id in saved where offered.contains(id) && !out.contains(id) && out.count < maxSlots { out.append(id) }
        } else {
            if let c = current, offered.contains(c) { out.append(c) }
            for p in legacyPinned where offered.contains(p) && !out.contains(p) { out.append(p) }
            if let c = current, offered.contains(c) {
                let mk = maker(c)
                for a in available where out.count < 3 && !out.contains(a) && maker(a) == mk { out.append(a) }
            } else {
                for a in available where out.count < 3 && !out.contains(a) { out.append(a) }
            }
            out = Array(out.prefix(3))
        }
        if let c = current, offered.contains(c), !out.contains(c) { out.insert(c, at: 0) }
        return out
    }

    /// A held model dropped on slot `index`. Returns the new list, and the new pick when the dropped
    /// model replaced the ticked slot (so the tick stays with that slot).
    public static func drop(_ id: String, at index: Int, in rows: [String], current: String?) -> (rows: [String], pick: String?) {
        var r = rows
        guard r.indices.contains(index) else { return (append(id, to: r), nil) }
        if let j = r.firstIndex(of: id) {
            r.swapAt(j, index)
            return (r, nil)
        }
        let replacedPick = r[index] == current
        r[index] = id
        return (r, replacedPick ? id : nil)
    }

    /// "Drop at end": a new last slot, or the model moves to the end if it's already listed.
    public static func append(_ id: String, to rows: [String]) -> [String] {
        var r = rows
        if let j = r.firstIndex(of: id) {
            r.remove(at: j)
            r.append(id)
            return r
        }
        guard r.count < maxSlots else { return r }
        r.append(id)
        return r
    }

    /// Whether "Drop at end" can add the held model.
    public static func canAppend(_ id: String, to rows: [String]) -> Bool {
        rows.contains(id) || rows.count < maxSlots
    }

    /// A model tapped in All models becomes the pick. If it isn't on the first screen, it takes the old
    /// pick's slot; nothing else moves.
    public static func picked(_ id: String, previous: String?, in rows: [String]) -> [String] {
        var r = rows
        if r.contains(id) { return r }
        if let previous, let i = r.firstIndex(of: previous) {
            r[i] = id
        } else {
            r.insert(id, at: 0)
        }
        return r
    }
}
