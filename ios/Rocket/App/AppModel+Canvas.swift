import ImageIO
import QuickLookThumbnailing
import RocketCore
import UIKit
import UniformTypeIdentifiers

/// The Canvas (build step 7): what the owner and the AI put there, the pictures of it, and Rocket's look at each new thing.
extension AppModel {
    /// The Canvas as it's shown: what's saved, and what's still on its way there.
    func canvas(_ slug: String) -> RocketCore.Canvas {
        var c = canvases[slug] ?? RocketCore.Canvas()
        c.items += (canvasArriving[slug] ?? []).filter { new in !c.items.contains { $0.id == new.id } }
        return c
    }

    func loadCanvas(_ slug: String) async {
        guard !demo, let repo = dataRepo else { return }
        if canvases[slug] == nil, let kept = CanvasShelf.canvas(slug) { canvases[slug] = kept }
        // A change made here meanwhile wins: what comes back doesn't have it yet.
        let changes = canvasChanges[slug]
        guard let c = try? await repo.canvas(slug), canvasSaving[slug, default: 0] == 0, canvasChanges[slug] == changes else { return }
        canvases[slug] = c
        CanvasShelf.keep(c, slug)
    }

    func updateCanvas(_ slug: String, _ message: String, after: (() async -> Void)? = nil, _ change: @escaping (inout RocketCore.Canvas) -> Void) {
        var c = canvases[slug] ?? RocketCore.Canvas()
        change(&c)
        canvases[slug] = c
        guard !demo, let repo = dataRepo else { return }
        canvasSaving[slug, default: 0] += 1
        canvasChanges[slug, default: 0] += 1
        Task {
            var failed: Error?
            do {
                let saved = try await repo.updateCanvas(slug, message, change)
                if canvasSaving[slug] == 1 { canvases[slug] = saved; CanvasShelf.keep(saved, slug) }
            } catch { failed = error }
            canvasSaving[slug, default: 1] -= 1
            if let failed { show(failed) } else { await after?() }
        }
    }

    private func changeCanvasItem(_ slug: String, _ id: String, _ message: String, after: (() async -> Void)? = nil, _ change: @escaping (inout CanvasItem) -> Void) {
        updateCanvas(slug, message, after: after) { c in
            if let i = c.items.firstIndex(where: { $0.id == id }) { change(&c.items[i]) }
        }
    }

    // MARK: Adding

    /// One box for both: a web address becomes a link, anything else a note.
    @discardableResult
    func addWords(_ slug: String, _ words: String) -> String? {
        let clean = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if let url = LinkPage.address(in: clean) { return addLink(slug, url) }
        let item = CanvasItem(kind: .note, title: canvas(slug).freeTitle(Naming.note), addedBy: .owner, text: clean)
        canvasLooking.insert(item.id)
        updateCanvas(slug, "rocket: canvas note", after: { [weak self] in await self?.look(slug, item.id, standIn: item.title, text: clean, new: true) }) { $0.put(item) }
        if demo { canvasLooking.remove(item.id) }
        return item.id
    }

    /// A link shows its page's own name and picture, when it has them.
    private func addLink(_ slug: String, _ url: URL) -> String {
        var first = CanvasItem(kind: .link, title: "", addedBy: .owner, url: url.absoluteString)
        first.title = first.site ?? url.absoluteString
        arrive(slug, first)
        let start = first
        Task {
            var item = start
            let page = await WebFetch.page(url)
            let said = page.map { LinkPage.read($0.html, at: $0.url) }
            if let title = said?.title { item.title = title }
            var picture: UIImage?
            if let from = said?.picture, let data = await WebFetch.picture(from), let small = await CanvasShelf.shrink(data, to: 1600) {
                picture = small
                item.assetRef = try? await uploadCanvasFile(slug, name: "site.jpg", data: small.jpegData(compressionQuality: 0.85) ?? Data())
                if let ref = item.assetRef { await keepPicture(small, for: ref) }
            }
            let done = item
            land(slug, done, "rocket: canvas link", after: { [weak self] in
                await self?.look(slug, done.id, text: page?.html, picture: picture, new: true)
            })
        }
        return start.id
    }

    /// Puts a picture or a file on the Canvas. It shows at once; the file itself goes to the project's "canvas" release
    /// behind it, never into the code (rule 31). Without a name (a photo) the AI names it.
    func addFile(_ slug: String, name: String?, type: UTType? = nil, data original: Data) async {
        var data = original, ext = (name.map { ($0 as NSString).pathExtension } ?? "").lowercased()
        if ext.isEmpty { ext = type?.preferredFilenameExtension ?? (name == nil ? "jpg" : "") }
        let kind = CanvasKind.forFile("x.\(ext)")
        var title = name ?? canvas(slug).freeTitle(kind == .video ? "Video" : "Photo")
        if kind == .picture, let jpeg = await CanvasShelf.readable(data) {
            data = jpeg
            if name != nil { title = (title as NSString).deletingPathExtension + ".jpg" }
            ext = "jpg"
        }
        let id = UUID().uuidString.lowercased(), named = title
        var item = CanvasItem(id: id, kind: kind, title: named, addedBy: .owner, size: data.count, assetRef: "new-\(id)")
        let shown = kind == .picture ? await CanvasShelf.shrink(data, to: CanvasShelf.small) : nil
        if let shown { await keepPicture(shown, for: item.assetRef!) }
        arrive(slug, item)
        if demo { land(slug, item, ""); return }
        do {
            let ref = try await uploadCanvasFile(slug, name: name ?? "\(named).\(ext)", data: data)
            item.assetRef = ref
            if let shown { await keepPicture(shown, for: ref) }
            let done = item, sent = data, seen = kind == .picture ? await CanvasShelf.shrink(data, to: 1600) : nil
            land(slug, done, "rocket: canvas file \(named)", after: { [weak self] in
                await self?.look(slug, done.id, standIn: name == nil ? named : nil, file: sent, picture: seen, new: true)
            })
        } catch {
            canvasArriving[slug]?.removeAll { $0.id == id }
            canvasLooking.remove(id)
            show(error)
        }
    }

    private func uploadCanvasFile(_ slug: String, name: String, data: Data) async throws -> String {
        guard let api, let p = project(slug), let owner = repoOwner(p) else { throw FriendlyError("Sign in to GitHub first.", action: "OK") }
        let rel = try await api.canvasRelease(owner: owner, repo: p.repo)
        let asset = try await api.uploadAsset(release: rel, name: "\(UUID().uuidString.prefix(8))-\(name.replacingOccurrences(of: " ", with: "_"))", data: data, contentType: "application/octet-stream")
        return String(asset.id)
    }

    /// Shows something new before it's saved.
    private func arrive(_ slug: String, _ item: CanvasItem) {
        canvasArriving[slug, default: []].append(item)
        if !demo { canvasLooking.insert(item.id) }
    }

    /// Saves something that was on its way, unless it was removed meanwhile.
    private func land(_ slug: String, _ item: CanvasItem, _ message: String, after: (() async -> Void)? = nil) {
        guard canvasArriving[slug]?.contains(where: { $0.id == item.id }) == true else { canvasLooking.remove(item.id); return }
        updateCanvas(slug, message, after: after) { $0.put(item) }
        canvasArriving[slug]?.removeAll { $0.id == item.id }
    }

    // MARK: Rocket's look at a new thing

    /// The AI looks at something, says in a line what it took from it, and picks the part it goes in. Skipped when
    /// Rocket's computer isn't up: that's never a reason to start it (`catchUpCanvas` does it later).
    /// `standIn`: the title of something nobody named, so the AI names it too (unless it was renamed meanwhile).
    private func look(_ slug: String, _ id: String, standIn: String? = nil, text: String? = nil, file: Data? = nil, picture: UIImage? = nil, new: Bool = false) async {
        defer { canvasLooking.remove(id) }
        guard !demo else { return }
        if bcReady {
            canvasLooking.insert(id)
            var body: [String: Any] = ["slug": slug, "id": id, "spentUsd": spentThisMonth, "timeZone": settings.timeZone]
            addBuilder(slug, to: &body)
            if let text { body["text"] = String(text.prefix(400_000)) }
            // A picture small enough to send; any other file as it is, when it isn't big.
            if let small = picture?.jpegData(compressionQuality: 0.8) ?? file.flatMap({ $0.count < 3_000_000 ? $0 : nil }) { body["b64"] = small.base64EncodedString() }
            if standIn != nil { body["name"] = true }
            let r = try? await buildComputer.call("POST", "/canvas/summarize", body)
            if r?["summary"] is String || r?["section"] is String { await loadCanvas(slug) }
            if let standIn, let name = r?["name"] as? String {
                changeCanvasItem(slug, id, "rocket: name canvas item") { if $0.title == standIn { $0.title = name } }
            }
        }
        guard new, let item = canvases[slug]?.items.first(where: { $0.id == id }) else { return }
        pendingUndo = PendingUndo(text: "Put under “\(item.section.rawValue)”") { [weak self] in
            self?.updateCanvas(slug, "rocket: canvas remove") { $0.items.removeAll { $0.id == id } }
            self?.pendingUndo = nil
        }
    }

    /// Looks at what the owner added while Rocket's computer was asleep, a few at a time.
    func catchUpCanvas(_ slug: String) async {
        guard !demo, bcReady, canvasSaving[slug, default: 0] == 0 else { return }
        let waiting = (canvases[slug]?.items ?? []).filter { $0.addedBy == .owner && $0.summary == nil && !canvasLooked.contains($0.id) && !canvasLooking.contains($0.id) && $0.kind != .video }
        for item in waiting.suffix(4) {
            canvasLooked.insert(item.id)
            if item.kind == .link {
                guard let url = item.url.flatMap(URL.init(string:)), let page = await WebFetch.page(url) else { continue }
                await look(slug, item.id, text: page.html, picture: await canvasThumbnail(slug, item))
            } else if item.assetRef != nil {
                guard (item.size ?? 0) < 20_000_000, let file = try? await canvasFileURL(slug, item), let data = try? Data(contentsOf: file) else { continue }
                await look(slug, item.id, file: data, picture: item.kind == .picture ? await CanvasShelf.shrink(data, to: 1600) : nil)
            } else if let text = item.text, !text.isEmpty {
                await look(slug, item.id, text: text)
            }
        }
    }

    // MARK: Pictures

    /// A thing's picture for the wall (the picture itself, a PDF's first page, a video's first moment). It's kept on this
    /// phone, so the Canvas is there at once, also while Rocket's computer sleeps.
    func canvasThumbnail(_ slug: String, _ item: CanvasItem) async -> UIImage? {
        guard let ref = item.assetRef, item.hasPicture else { return nil }
        if let hit = CanvasShelf.memory.object(forKey: ref as NSString) { return hit }
        var img: UIImage?
        if demo { img = DemoData.canvasPicture(item) } else { img = await CanvasShelf.picture(ref) }
        if img == nil, !demo, let url = try? await canvasFileURL(slug, item) {
            if item.kind == .picture || item.kind == .link { img = await CanvasShelf.shrink(url, to: CanvasShelf.small) }
            else {
                let side = CanvasShelf.small / 3
                let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: 3, representationTypes: .thumbnail)
                img = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req).uiImage
            }
        }
        if let img { await keepPicture(img, for: ref) }
        return img
    }

    /// The picture as large as a screen needs, to look at and draw on.
    func canvasPicture(_ slug: String, _ item: CanvasItem) async -> UIImage? {
        guard !demo, item.kind == .picture, let url = try? await canvasFileURL(slug, item), let big = await CanvasShelf.shrink(url, to: 2600) else { return await canvasThumbnail(slug, item) }
        return big
    }

    private func keepPicture(_ img: UIImage, for ref: String) async {
        CanvasShelf.memory.setObject(img, forKey: ref as NSString)
        let shape = Double(img.size.width / max(1, img.size.height))
        if canvasShapes[ref] != shape {
            canvasShapes[ref] = shape
            if !demo { UserDefaults.standard.set(canvasShapes, forKey: "canvasShapes") }
        }
        if !demo { await CanvasShelf.keep(img, ref) }
    }

    /// A Canvas file's bytes from the project's "canvas" release, saved to a temporary file to show or open.
    func canvasFileURL(_ slug: String, _ item: CanvasItem) async throws -> URL {
        guard let ref = item.assetRef else { throw FriendlyError("There's no file behind this.", action: "OK") }
        guard !demo else { throw FriendlyError("The sample has no real files.", action: "OK") }
        guard !ref.hasPrefix("new-") else { throw FriendlyError("It's still being saved. Try again in a moment.", action: "OK") }
        let dir = FileManager.default.temporaryDirectory.appending(path: "canvas-\(ref.replacingOccurrences(of: ":", with: "-"))", directoryHint: .isDirectory)
        let url = dir.appending(path: item.fileName)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        // A Canvas file the AI added on Rocket's computer stays there (it never needed the phone to be open).
        if ref.hasPrefix("local:") {
            guard await buildComputer.ensureReady(self) else { throw FriendlyError("Rocket's computer isn't connected yet.", action: "Try again") }
            let got = try await buildComputer.download("/canvas/\(slug)/\(ref.dropFirst(6))", name: item.fileName)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.moveItem(at: got, to: url)
            return url
        }
        guard let api, let p = project(slug), let owner = repoOwner(p) else { throw FriendlyError("Sign in to GitHub first.", action: "OK") }
        let data = try await api.downloadAsset(owner: owner, repo: p.repo, id: ref)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    // MARK: Changing

    func toggleRemember(_ slug: String, _ item: CanvasItem) {
        changeCanvasItem(slug, item.id, "rocket: canvas remember") { $0.remember.toggle() }
    }

    func renameCanvasItem(_ slug: String, _ item: CanvasItem, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, n != item.name else { return }
        changeCanvasItem(slug, item.id, "rocket: canvas rename") { $0.title = $0.title(renamedTo: n) }
    }

    func moveCanvasItem(_ slug: String, _ item: CanvasItem, to section: CanvasSection) {
        changeCanvasItem(slug, item.id, "rocket: canvas move") { $0.group = section.rawValue }
    }

    /// The owner rewrote one of their notes: Rocket reads it again.
    func editCanvasNote(_ slug: String, _ item: CanvasItem, _ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean != item.text else { return }
        changeCanvasItem(slug, item.id, "rocket: canvas note", after: { [weak self] in await self?.look(slug, item.id, text: clean) }) { $0.text = clean; $0.summary = nil; $0.updatedAt = Date() }
    }

    func removeCanvasItem(_ slug: String, _ item: CanvasItem) {
        canvasArriving[slug]?.removeAll { $0.id == item.id }
        guard let at = canvases[slug]?.items.firstIndex(where: { $0.id == item.id }) else { return }
        updateCanvas(slug, "rocket: canvas remove") { $0.items.removeAll { $0.id == item.id } }
        pendingUndo = PendingUndo(text: "Removed “\(item.name)”") { [weak self] in
            self?.updateCanvas(slug, "rocket: canvas undo remove") { c in
                if !c.items.contains(where: { $0.id == item.id }) { c.items.insert(item, at: min(at, c.items.count)) }
            }
            self?.pendingUndo = nil
        }
    }

    // MARK: To the chat

    /// What the owner said about one thing goes to the chat with its picture, drawn on or not. While Rocket is working it
    /// waits its turn.
    func sendFromCanvas(_ slug: String, _ item: CanvasItem, _ words: String, picture: Data?) {
        let text = CanvasNote.message(about: item, words.trimmingCharacters(in: .whitespacesAndNewlines)), images = [picture].compactMap { $0 }
        if buildComputer.runningJob[slug] != nil { queueChat(slug, text: text, images: images) }
        else { Task { await sendChat(text, slug: slug, milestoneId: nil, images: images) } }
    }
}

extension CanvasItem {
    /// Something to show besides its name.
    var hasPicture: Bool { assetRef != nil && [.picture, .pdf, .video, .link].contains(kind) }
}

/// The Canvas and its pictures, kept on this phone.
enum CanvasShelf {
    static let memory = NSCache<NSString, UIImage>()
    /// The longest side of a picture on the wall, in pixels.
    static let small: CGFloat = 1100

    private static var folder: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "canvas", directoryHint: .isDirectory) }
    private static func file(_ name: String, _ ext: String) -> URL {
        folder.appending(path: String(name.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "-" }) + "." + ext)
    }
    private static func write(_ data: Data?, _ url: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data?.write(to: url, options: .atomic)
    }

    static func canvas(_ slug: String) -> RocketCore.Canvas? {
        (try? Data(contentsOf: file(slug, "json"))).flatMap { try? JSONCoding.decoder.decode(RocketCore.Canvas.self, from: $0) }
    }
    static func keep(_ c: RocketCore.Canvas, _ slug: String) { write(try? JSONCoding.encoder.encode(c), file(slug, "json")) }

    static func picture(_ ref: String) async -> UIImage? {
        await Task.detached { (try? Data(contentsOf: file(ref, "picture"))).flatMap(UIImage.init(data:)) }.value
    }
    static func keep(_ img: UIImage, _ ref: String) async {
        await Task.detached {
            let url = file(ref, "picture")
            guard !FileManager.default.fileExists(atPath: url.path) else { return }
            let seeThrough = img.cgImage.map { ![.none, .noneSkipFirst, .noneSkipLast].contains($0.alphaInfo) } ?? false
            write(seeThrough ? img.pngData() : img.jpegData(compressionQuality: 0.85), url)
        }.value
    }

    static func clear() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Making pictures smaller

    static func shrink(_ url: URL, to side: CGFloat) async -> UIImage? {
        await Task.detached { CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { smaller($0, side) } }.value
    }
    static func shrink(_ data: Data, to side: CGFloat) async -> UIImage? {
        await Task.detached { CGImageSourceCreateWithData(data as CFData, nil).flatMap { smaller($0, side) } }.value
    }
    /// Upright, whatever way the camera was held.
    private static func smaller(_ src: CGImageSource, _ side: CGFloat) -> UIImage? {
        CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary).map { UIImage(cgImage: $0) }
    }

    /// A JPEG the AI can see, when the picture isn't one it reads (an iPhone's HEIC), lies on its side or is very big.
    static func readable(_ data: Data) async -> Data? {
        await Task.detached {
            guard let src = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(src) as String? else { return nil }
            let turned = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])?[kCGImagePropertyOrientation] as? Int ?? 1
            if data.count < 3_000_000, turned == 1, [UTType.png, .jpeg, .gif, .webP].map(\.identifier).contains(type) { return nil }
            return smaller(src, 2400)?.jpegData(compressionQuality: 0.85)
        }.value
    }
}

/// The photos that went with a message, kept on this phone so the chat can show them (the chat's own record only says how many).
enum SentPhotos {
    private final class Box { let list: [UIImage]; init(_ l: [UIImage]) { list = l } }
    private static let memory = NSCache<NSString, Box>()
    private static var folder: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "sent", directoryHint: .isDirectory) }

    static func keep(_ images: [Data], for message: String) async {
        var list: [UIImage] = []
        for d in images { if let i = await CanvasShelf.shrink(d, to: 1000) { list.append(i) } }
        guard !list.isEmpty else { return }
        hold(list, for: message)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (n, i) in list.enumerated() { try? i.jpegData(compressionQuality: 0.8)?.write(to: folder.appending(path: "\(message)-\(n).jpg"), options: .atomic) }
    }

    static func hold(_ images: [UIImage], for message: String) { memory.setObject(Box(images), forKey: message as NSString) }

    static func of(_ message: String) -> [UIImage] {
        if let hit = memory.object(forKey: message as NSString) { return hit.list }
        let list = (0..<6).compactMap { UIImage(contentsOfFile: folder.appending(path: "\(message)-\($0).jpg").path) }
        memory.setObject(Box(list), forKey: message as NSString)
        return list
    }

    static func clear() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: folder)
    }
}
