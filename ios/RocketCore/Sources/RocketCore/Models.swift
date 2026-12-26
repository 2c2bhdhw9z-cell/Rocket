import Foundation

// The shapes saved in the private rocket-data repository (rule 43).
// JSON uses snake_case keys, e.g. settings.monthly_cap_usd.

public enum ThemeChoice: String, Codable, CaseIterable, Sendable {
    case system, light, dark, softMatcha = "soft_matcha", warmPaper = "warm_paper"

    public var title: String {
        switch self {
        case .system: return "Automatic"
        case .light: return "Light"
        case .dark: return "Dark"
        case .softMatcha: return "Soft Matcha"
        case .warmPaper: return "Warm Paper"
        }
    }
}

public enum BuildMode: String, Codable, CaseIterable, Sendable {
    case quick, guided
    public var title: String { self == .quick ? "Quick" : "Guided" }
}

public enum RunMode: String, Codable, CaseIterable, Sendable {
    case autoRun = "auto_run", askFirst = "ask_first"
    public var title: String { self == .autoRun ? "Auto-Run" : "Ask First" }
}

public struct Settings: Codable, Equatable, Sendable {
    public var schemaVersion: Int = 1
    /// Unused since the monthly cap was removed (the OneProvider balance is the limit); kept so older settings still read.
    public var monthlyCapUsd: Double?
    public var timeZone: String = TimeZone.current.identifier
    public var theme: ThemeChoice = .system
    public var compactionCeiling: Int = 120_000
    public var buildAllLimitUsd: Double = 15
    /// Auto-Run unless the owner picks Ask First: file changes never ask either way (they're versions you can undo).
    public var runMode: RunMode = .autoRun
    public var sourceLimitsConfirmed: Bool = false
    /// Role routing (rule 13). nil = Rocket picks a mid-priced model from the list.
    public var builderModel: String?
    /// No longer used (one model does everything); kept so older settings files still read.
    public var cheapModel: String?
    /// Plans, roadmaps and Guided documents (nil = the builder). Card pictures (nil = gpt-image-2).
    public var planningModel: String?
    public var pictureModel: String?
    /// Other AI connections (OpenRouter, Anthropic, Custom). Keys are locked away; only names and addresses live here.
    public var connections: [AIConnection] = []
    /// The backup connection and its model, used when OneProvider has a problem.
    public var backupConnection: String?
    public var backupModel: String?
    /// Model ids that failed the tool test: they may plan and chat but never build (rule 12).
    public var planOnlyModels: [String] = []
    public var createdAt: Date = Date()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case schemaVersion, monthlyCapUsd, timeZone, theme, compactionCeiling, buildAllLimitUsd
        case runMode, sourceLimitsConfirmed, builderModel, cheapModel, createdAt
        case planningModel, pictureModel, connections, backupConnection, backupModel, planOnlyModels
    }

    /// Every field is optional when reading, so an older or newer settings.json never resets the cap.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? d.schemaVersion
        monthlyCapUsd = try? c.decodeIfPresent(Double.self, forKey: .monthlyCapUsd)
        timeZone = (try? c.decodeIfPresent(String.self, forKey: .timeZone)) ?? d.timeZone
        theme = (try? c.decodeIfPresent(ThemeChoice.self, forKey: .theme)) ?? d.theme
        compactionCeiling = (try? c.decodeIfPresent(Int.self, forKey: .compactionCeiling)) ?? d.compactionCeiling
        buildAllLimitUsd = (try? c.decodeIfPresent(Double.self, forKey: .buildAllLimitUsd)) ?? d.buildAllLimitUsd
        runMode = (try? c.decodeIfPresent(RunMode.self, forKey: .runMode)) ?? d.runMode
        sourceLimitsConfirmed = (try? c.decodeIfPresent(Bool.self, forKey: .sourceLimitsConfirmed)) ?? false
        builderModel = try? c.decodeIfPresent(String.self, forKey: .builderModel)
        cheapModel = try? c.decodeIfPresent(String.self, forKey: .cheapModel)
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? d.createdAt
        planningModel = try? c.decodeIfPresent(String.self, forKey: .planningModel)
        pictureModel = try? c.decodeIfPresent(String.self, forKey: .pictureModel)
        connections = (try? c.decodeIfPresent([AIConnection].self, forKey: .connections)) ?? []
        backupConnection = try? c.decodeIfPresent(String.self, forKey: .backupConnection)
        backupModel = try? c.decodeIfPresent(String.self, forKey: .backupModel)
        planOnlyModels = (try? c.decodeIfPresent([String].self, forKey: .planOnlyModels)) ?? []
    }

    public mutating func markPlanOnly(_ id: String, toolsWork: Bool) {
        if toolsWork { planOnlyModels.removeAll { $0 == id } }
        else if !planOnlyModels.contains(id) { planOnlyModels.append(id) }
    }
}

public struct Project: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String { slug }
    public var slug: String
    public var name: String
    public var repo: String
    public var pinned: Bool
    public var archived: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var mode: BuildMode
    /// Set when the project lives on its own branch of rocket-data ("project/<slug>") because
    /// GitHub wouldn't let Rocket create a repository. Nil for a normal rocket-p-<slug> repo.
    public var branch: String?
    /// Who gave it its name: a NameSource, or nil in files from older versions. Text, so an unknown one never spoils the whole list.
    public var nameSource: String?

    public var isBranchProject: Bool { branch != nil }

    public init(slug: String, name: String, repo: String, pinned: Bool = false, archived: Bool = false,
                createdAt: Date = Date(), updatedAt: Date = Date(), mode: BuildMode = .guided, branch: String? = nil, nameSource: NameSource? = nil) {
        self.branch = branch; self.nameSource = nameSource?.rawValue
        self.slug = slug; self.name = name; self.repo = repo; self.pinned = pinned
        self.archived = archived; self.createdAt = createdAt; self.updatedAt = updatedAt; self.mode = mode
    }
}

public struct ProjectsIndex: Codable, Equatable, Sendable {
    public var projects: [Project] = []
    public init(projects: [Project] = []) { self.projects = projects }

    /// Pinned first, then most recently changed. Archived ones are hidden.
    public var visible: [Project] {
        projects.filter { !$0.archived }.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            return $0.updatedAt > $1.updatedAt
        }
    }
}

public enum MilestoneStatus: String, Codable, CaseIterable, Sendable {
    case pending, inProgress = "in_progress", done
}

public enum DoneBy: String, Codable, Sendable { case system, owner }

/// Rule 21.
public struct Milestone: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String
    public var position: Int
    public var title: String
    public var description: String
    public var glyphWords: String
    public var iconName: String
    public var status: MilestoneStatus
    public var doneBy: DoneBy?
    public var threadId: String?
    public var specSlug: String?
    public var mockupBrief: String?
    public var mockupPaths: [String]
    public var mockupStale: Bool
    public var commitShas: [String]
    public var branch: String
    public var updatedAt: Date
    /// A later change broke this finished milestone's checks: which check failed and its last lines.
    public var retestFailed: String?
    public var retestAt: Date?

    public init(id: String = UUID().uuidString.lowercased(), position: Int, title: String, description: String,
                glyphWords: String = "", iconName: String = "circle.dashed", status: MilestoneStatus = .pending,
                doneBy: DoneBy? = nil, threadId: String? = nil, specSlug: String? = nil, mockupBrief: String? = nil,
                mockupPaths: [String] = [], mockupStale: Bool = false, commitShas: [String] = [],
                branch: String = "main", updatedAt: Date = Date()) {
        self.id = id; self.position = position; self.title = title; self.description = description
        self.glyphWords = glyphWords; self.iconName = iconName; self.status = status; self.doneBy = doneBy
        self.threadId = threadId; self.specSlug = specSlug; self.mockupBrief = mockupBrief
        self.mockupPaths = mockupPaths; self.mockupStale = mockupStale; self.commitShas = commitShas
        self.branch = branch; self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, position, title, description, glyphWords, iconName, status, doneBy, threadId, specSlug
        case mockupBrief, mockupPaths, mockupStale, commitShas, branch, updatedAt, retestFailed, retestAt
    }

    /// Lenient: the build computer and older versions may leave fields out.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        position = (try? c.decode(Int.self, forKey: .position)) ?? 0
        title = (try? c.decode(String.self, forKey: .title)) ?? "Untitled"
        description = (try? c.decode(String.self, forKey: .description)) ?? ""
        glyphWords = (try? c.decode(String.self, forKey: .glyphWords)) ?? ""
        iconName = (try? c.decode(String.self, forKey: .iconName)) ?? "circle.dashed"
        status = (try? c.decode(MilestoneStatus.self, forKey: .status)) ?? .pending
        doneBy = try? c.decodeIfPresent(DoneBy.self, forKey: .doneBy)
        threadId = try? c.decodeIfPresent(String.self, forKey: .threadId)
        specSlug = try? c.decodeIfPresent(String.self, forKey: .specSlug)
        mockupBrief = try? c.decodeIfPresent(String.self, forKey: .mockupBrief)
        mockupPaths = (try? c.decode([String].self, forKey: .mockupPaths)) ?? []
        mockupStale = (try? c.decode(Bool.self, forKey: .mockupStale)) ?? false
        commitShas = (try? c.decode([String].self, forKey: .commitShas)) ?? []
        branch = (try? c.decode(String.self, forKey: .branch)) ?? "main"
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
        retestFailed = try? c.decodeIfPresent(String.self, forKey: .retestFailed)
        retestAt = try? c.decodeIfPresent(Date.self, forKey: .retestAt)
    }

    public var brokenSinceDone: Bool { status == .done && retestFailed != nil }
}

public struct Roadmap: Codable, Equatable, Sendable {
    public var milestones: [Milestone] = []
    public init(milestones: [Milestone] = []) { self.milestones = milestones }

    public var ordered: [Milestone] { milestones.sorted { $0.position < $1.position } }
    public var allDone: Bool { !milestones.isEmpty && milestones.allSatisfy { $0.status == .done } }
}

public enum Role: String, Codable, Sendable { case owner, assistant, tool, summary, system }
public enum Provenance: String, Codable, Sendable { case owner, agent, external }

/// Messages form a tree (rule 5): parent_id lets forks share history.
public struct ChatMessage: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String
    public var threadId: String
    public var parentId: String?
    public var role: Role
    public var provenance: Provenance
    public var text: String
    public var commitSha: String?
    public var createdAt: Date
    /// A reply's "Worked for" list: what the AI thought and did on the way (saved by the build computer).
    public var steps: [ChatStep]?
    /// How long the reply's run took, in milliseconds.
    public var workedMs: Int?
    /// Files the AI sent with this reply (an .ipa, a zip…), kept on Rocket's computer to download.
    public var files: [ChatFile]?

    public init(id: String = UUID().uuidString.lowercased(), threadId: String, parentId: String?, role: Role,
                provenance: Provenance, text: String, commitSha: String? = nil, createdAt: Date = Date(),
                steps: [ChatStep]? = nil, workedMs: Int? = nil, files: [ChatFile]? = nil) {
        self.id = id; self.threadId = threadId; self.parentId = parentId; self.role = role
        self.provenance = provenance; self.text = text; self.commitSha = commitSha; self.createdAt = createdAt
        self.steps = steps; self.workedMs = workedMs; self.files = files
    }
}

/// A file the AI sent in the chat: its id on Rocket's computer (GET /files/<id>), name and size.
public struct ChatFile: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var size: Int
    public init(id: String, name: String, size: Int) { self.id = id; self.name = name; self.size = size }

    public static func list(_ any: Any?) -> [ChatFile]? {
        guard let arr = any as? [Any], !arr.isEmpty, let d = try? JSONSerialization.data(withJSONObject: arr) else { return nil }
        return try? JSONDecoder().decode([ChatFile].self, from: d)
    }

    /// "998 KB", "4.2 MB".
    public var sizeText: String { ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file) }
}

/// Chat lists merged without doubles: the same message (by id) once, the saved copy winning.
public enum ChatMerge {
    /// rocket-data's lines with this phone's messages that aren't there, each at its own time: before, between or after
    /// them. Nothing on this phone is dropped because later messages were saved and earlier ones weren't (26 Dec: a
    /// whole chat was only here). A reply the phone added itself (with "Saved as a checkpoint" on it) is the same
    /// message as rocket-data's copy, so it isn't shown twice (19 Dec).
    public static func merge(saved: [ChatMessage], local: [ChatMessage], hidden: Set<String> = []) -> [ChatMessage] {
        let ids = Set(saved.map(\.id))
        let mine = Set(local.map(\.id))
        // A saved message this phone has under another id: its words tell. One it knows by id only stands for itself,
        // so the same words sent twice stay two messages.
        let texts = Set(saved.filter { !hidden.contains($0.id) && !mine.contains($0.id) }.map(\.text))
        var out = saved
        for m in local where !ids.contains(m.id) && !texts.contains(m.text) && !texts.contains(m.text.components(separatedBy: "\n\nSaved as a checkpoint (")[0]) {
            // Same second counts as after: times are kept in whole seconds once a chat has been saved on the phone.
            out.insert(m, at: out.lastIndex { $0.createdAt <= m.createdAt }.map { $0 + 1 } ?? 0)
        }
        return out
    }
}

/// One line of a reply's step list: `thought` (the AI's thinking), `tool` (something it did) or `note`
/// (a short line it wrote between steps). Decoding never fails, so an odd step can't hide its message.
public struct ChatStep: Codable, Equatable, Hashable, Sendable {
    public var kind: String
    public var text: String?
    public var name: String?
    public var ok: Bool?
    public var target: String?
    /// A tool step's whole command (or input) and what came back: shown when the step is opened.
    public var input: String?
    public var output: String?

    public init(kind: String, text: String? = nil, name: String? = nil, ok: Bool? = nil, target: String? = nil, input: String? = nil, output: String? = nil) {
        self.kind = kind; self.text = text; self.name = name; self.ok = ok; self.target = target; self.input = input; self.output = output
    }

    private enum CodingKeys: String, CodingKey { case kind, text, name, ok, target, input, output }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decode(String.self, forKey: .kind)) ?? "note"
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? nil
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? nil
        ok = (try? c.decodeIfPresent(Bool.self, forKey: .ok)) ?? nil
        target = (try? c.decodeIfPresent(String.self, forKey: .target)) ?? nil
        input = (try? c.decodeIfPresent(String.self, forKey: .input)) ?? nil
        output = (try? c.decodeIfPresent(String.self, forKey: .output)) ?? nil
    }

    /// Steps as the build computer sends them in a job's end (plain JSON).
    public static func list(_ any: Any?) -> [ChatStep]? {
        guard let arr = any as? [Any], !arr.isEmpty, let d = try? JSONSerialization.data(withJSONObject: arr) else { return nil }
        return try? JSONDecoder().decode([ChatStep].self, from: d)
    }
}

public struct ChatThread: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String
    public var projectSlug: String
    public var title: String
    public var milestoneId: String?
    public var continuedFrom: String?
    public var continuedIn: String?
    public var branch: String
    public var createdAt: Date
    /// The chat this one was forked from (its own copy of the app lives on `branch`).
    public var forkedFrom: String?
    /// The carried-over summary of the chat this one continues.
    public var summary: String?
    /// Compact: the older part of this chat summed up in place, and the last message it covers.
    public var compactSummary: String?
    public var compactedThrough: String?
    /// Messages taken back by Edit or Regenerate: still in the log, left out of the chat.
    public var hidden: [String]?
    /// Who gave it its title: a NameSource, or nil in files from older versions.
    public var titleSource: String?

    public init(id: String = UUID().uuidString.lowercased(), projectSlug: String, title: String,
                milestoneId: String? = nil, continuedFrom: String? = nil, continuedIn: String? = nil,
                branch: String = "main", createdAt: Date = Date(), forkedFrom: String? = nil, summary: String? = nil, titleSource: NameSource? = nil) {
        self.id = id; self.projectSlug = projectSlug; self.title = title; self.milestoneId = milestoneId
        self.continuedFrom = continuedFrom; self.continuedIn = continuedIn; self.branch = branch; self.createdAt = createdAt
        self.forkedFrom = forkedFrom; self.summary = summary; self.titleSource = titleSource?.rawValue
    }

    public var isFork: Bool { forkedFrom != nil }
}

/// projects/<slug>/chats.json: every chat of a project. The first chat's id is the project slug.
public struct ChatsFile: Codable, Equatable, Sendable {
    public var chats: [ChatThread]
    public init(chats: [ChatThread] = []) { self.chats = chats }

    /// Always lists the first chat, so a project that never continued still has one —
    /// unless that first chat was deleted (in `deleted`, it stays gone, never re-listed).
    public func withFirst(_ slug: String, deleted: Set<String> = []) -> [ChatThread] {
        if deleted.contains(slug) { return chats }
        return chats.contains { $0.id == slug } ? chats : [ChatThread(id: slug, projectSlug: slug, title: "First chat")] + chats
    }
}

public enum JSONCoding {
    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    public static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
