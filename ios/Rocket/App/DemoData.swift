import Foundation
import UIKit
import RocketCore

/// Demo mode: launched with -demo by the screenshot tests. No network, no keys.
enum LaunchOptions {
    static var args: [String] { ProcessInfo.processInfo.arguments }
    static var demo: Bool { args.contains("-demo") }
    static func value(_ name: String) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    static var screen: String? { value("-screen") }
    static var appearance: String? { value("-appearance") }
    static var phase: String? { value("-phase") }
}

extension AppModel {
    func loadDemo() {
        user = GitHubUser(login: "2c2bhdhw9z-cell", id: 1, name: "Ben", avatarUrl: nil)
        token = GitHubToken(accessToken: "demo", kind: "app")
        var s = Settings()
        s.builderModel = "claude-sonnet-5"
        s.sourceLimitsConfirmed = true
        if LaunchOptions.screen == "settings-connections" {
            s.connections = [AIConnection.make(.openrouter)]
            s.backupConnection = "openrouter"; s.backupModel = "anthropic/claude-sonnet-5"
            connectionModels = ["openrouter": ["anthropic/claude-sonnet-5", "openai/gpt-5.5"]]
        }
        settings = s
        flyCatalog = .demo
        spentThisMonth = 12.40
        prepaidFuel = PrepaidFuel(lastSeen: 18.40, afterTopUp: 60)
        buildComputer.models = [
            ("claude-sonnet-5", 2, 10), ("claude-sonnet-5-thinking", 2, 10), ("claude-opus-5-5", 5, 25), ("claude-haiku-5-5", 1, 5), ("claude-opus-5", 5, 25), ("claude-opus-5-thinking", 5, 25),
            ("claude-haiku-4-5", 1, 5), ("gpt-6-sol", 2, 10), ("gpt-5.6-terra", 2, 12), ("gemini-4-neon", 3, 15),
            ("deepseek-v4-pro", 1.32, 3.96), ("grok-4.7", 3, 15), ("qwen3.8-max", 1.2, 6), ("kimi-k3", 0.6, 2.5), ("glm-5.4", 0.6, 2.2),
            ("minimax-m3.1-flash", 0.15, 0.6), ("minimax-m3", 0.3, 1.2), ("mimo-v2.6-pro", 0.435, 0.87), ("mimo-v2.6-flash", 0.14, 0.28),
        ].map { ProviderModel(id: $0.0, contextLength: OneProviderCatalog.models[$0.0]?.context ?? 200_000, price: ModelPrice(input: $0.1, output: $0.2), supportsTools: true) }
        let now = Date()
        projects = ProjectsIndex(projects: [
            Project(slug: "club-scores", name: "Club Scores", repo: "rocket-p-club-scores", pinned: true,
                    updatedAt: now.addingTimeInterval(-3600)),
            Project(slug: "grocery-list", name: "Grocery List", repo: "rocket-p-grocery-list",
                    updatedAt: now.addingTimeInterval(-86400), mode: .quick),
            Project(slug: "pixel-runner", name: "Pixel Runner", repo: "rocket-p-pixel-runner",
                    updatedAt: now.addingTimeInterval(-3 * 86400)),
        ])
        roadmaps["club-scores"] = Roadmap(milestones: [
            Milestone(position: 0, title: "Scoreboard home screen",
                      description: "A home screen listing this season's matches with the score of each. Tapping a match opens its details. Done when the list shows real saved matches, not placeholder rows.",
                      glyphWords: "trophy cup", iconName: "trophy", status: .done, doneBy: .system,
                      mockupBrief: "Scoreboard", mockupPaths: ["projects/club-scores/pictures/demo.png"], commitShas: ["a1b2c3d"]),
            Milestone(position: 1, title: "Add a match",
                      description: "A + button opens a form for the two teams, the date and the final score. Saving adds it to the list at once. Done when a saved match is still there after reopening the app.",
                      glyphWords: "plus sign", iconName: "plus.circle", status: .done, doneBy: .system, commitShas: ["d4e5f6a"]),
            Milestone(position: 2, title: "Player stats",
                      description: "Each player gets a page with goals, assists and matches played, worked out from the saved matches. Done when the numbers match the matches entered; nothing is faked with sample numbers.",
                      glyphWords: "bar chart", iconName: "chart.bar", status: .inProgress, threadId: "t1",
                      mockupBrief: "Player page"),
            Milestone(position: 3, title: "Member logins",
                      description: "Club members sign in with an email code, and only members can add or edit matches. Done when a signed-out visitor can read scores but cannot change them.",
                      glyphWords: "key", iconName: "key"),
            Milestone(position: 4, title: "Share a result",
                      description: "A share button on each match makes a tidy picture of the score to send to the group chat.",
                      glyphWords: "paper plane", iconName: "paperplane"),
        ])
        if LaunchOptions.screen == "workspace-effort" {
            settings.builderModel = "gpt-6-sol"
            thinkingPicks["club-scores"] = "High"
        }
        if LaunchOptions.screen == "workspace-bc-failed" {
            buildComputer.status = .failed("Your build computer didn't answer in time. Check your connection, then try again.")
            buildComputer.failureDetail = "setUp: timed out waiting for the build computer to start (60 s)"
        }
        if LaunchOptions.screen == "roadmap-broken", var r = roadmaps["club-scores"] {
            r.milestones[1].specSlug = "add-a-match"
            r.milestones[1].retestFailed = "npm test failed:\nFAIL src/addMatch.test.ts › saving keeps the match after reopening"
            roadmaps["club-scores"] = r
        }
        threads["club-scores"] = [
            ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner,
                        text: "Make an app for my five-a-side club to keep scores and player stats."),
            ChatMessage(threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                        text: "Got it. I've looked around and written a plan in five pieces, starting with the scoreboard."),
        ]
        // Home and the chat show Club Scores building, with its live lines (the screens' building state).
        if ["home", "workspace", "workspace-model-menu"].contains(LaunchOptions.screen ?? "") {
            buildComputer.runningJob["club-scores"] = "demo-job"
            buildComputer.buildJobs.insert("demo-job")
            buildComputer.events["club-scores"] = [
                "Read the saved matches", "Worked out goals and assists", "Writing src/PlayerPage.tsx",
            ].map { WorkerEvent(type: "text", text: $0, jobId: "demo-job") }
            threads["club-scores"]! += [
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Build the player stats next."),
            ]
        }
        if LaunchOptions.screen == "workspace-ready" {
            threads["club-scores"]! += [
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Build the player stats next."),
                ChatMessage(threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Each player now has a page with goals, assists and matches played, worked out from your saved matches.\n\nSaved as a checkpoint (4be1c0a).",
                            commitSha: "4be1c0a9d2ffffff"),
            ]
        }
        if LaunchOptions.screen == "workspace-steer" {
            threads["club-scores"]! += [
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Build the scoreboard"),
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Steering: make the buttons green"),
            ]
        }
        if LaunchOptions.screen == "workspace-quick-list" {
            let mid = roadmaps["club-scores"]?.milestones.first { $0.status == .inProgress }?.id ?? "t1"
            quickLists[mid] = [
                SpecInfo.Step(n: 1, title: "Show each player's goals and games", done: false, changes: "src/App.tsx, src/players.ts", check: "npm test"),
                SpecInfo.Step(n: 2, title: "Work the numbers out from saved matches", done: false, changes: "src/stats.ts", check: "npm test"),
            ]
        }
        if LaunchOptions.screen == "workspace-plan" {
            // Both replies were written in Plan Mode: the first only talks (no button, and nothing to open), the second is a plan.
            threads["club-scores"] = [
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Put the milestones in the plan"),
                ChatMessage(id: "demo-talk", threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Your Plan tab has all five steps now.", steps: [ChatStep(kind: "thought", text: "<!-- -->")], workedMs: 10_000),
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Add a page for each player"),
                ChatMessage(id: "demo-plan", threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Here's the plan:\n1. Add a Players list linked from the scoreboard.\n2. Give each player a page with goals, assists and games played.\n3. Work the numbers out from the saved matches, so nothing is typed twice.\nTap Build this plan to build it."),
            ]
        }
        if LaunchOptions.screen == "workspace-chat-tools" {
            threads["club-scores"]! += [
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "How is the score worked out?"),
                ChatMessage(threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Three points for a win, one for a draw:\n```ts\nexport const points = (us: number, them: number) =>\n  us > them ? 3 : us === them ? 1 : 0\n```\nThe table sorts by points, then goal difference."),
                ChatMessage(threadId: "club-scores", parentId: nil, role: .owner, provenance: .owner, text: "Publish it"),
                ChatMessage(id: "demo-failed", threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "OneProvider is busy right now. Wait a minute and try again."),
            ]
        }
        if LaunchOptions.screen == "workspace-run-alerts" {
            threads["club-scores"]! += [
                ChatMessage(threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Players page added.", commitSha: "4be1c0a9d2"),
                ChatMessage(id: "demo-failed", threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "The app stopped building after the last change."),
                ChatMessage(id: "demo-finished", threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Step 3 passed. Every milestone on the Roadmap is green."),
            ]
            failedReplies.insert("demo-failed")
            finishedReplies.insert("demo-finished")
            limitPaused["club-scores"] = PausedRun(path: "/specs/build-all", extra: [:])
            liveStopped["club-scores"] = "demo-job"
        }
        if LaunchOptions.screen == "workspace-continued" {
            chatLists["club-scores"] = [
                ChatThread(id: "club-scores", projectSlug: "club-scores", title: "First chat", continuedIn: "c2"),
                ChatThread(id: "c2", projectSlug: "club-scores", title: "First chat (part 2)", continuedFrom: "club-scores",
                           summary: "Goals: a five-a-side score app."),
            ]
            activeChat["club-scores"] = "c2"
            threads["c2"] = [
                ChatMessage(threadId: "c2", parentId: nil, role: .summary, provenance: .agent,
                            text: "Continued from “First chat”.\n\nGoals and instructions: “Make an app for my five-a-side club to keep scores and player stats.” Decisions: scores first, then player pages; green buttons. Work done: scoreboard and the add-a-match form. Open items: player stats."),
                ChatMessage(threadId: "c2", parentId: nil, role: .owner, provenance: .owner, text: "Now the player pages."),
                ChatMessage(threadId: "c2", parentId: nil, role: .assistant, provenance: .agent,
                            text: "Each player now has a page with goals, assists and matches played.", commitSha: "4be1c0a9d2"),
            ]
        }
        if let ps = roadmaps["club-scores"]?.milestones.first(where: { $0.status == .inProgress }) {
            var spec = SpecInfo(specSlug: "player-stats")
            spec.text = [
                "requirements": "## What It Does\n- Each player has a page with **goals**, **assists** and **matches played**.\n- Numbers come from saved matches only.",
                "design": "## How It Looks & Works\n- A list of players sorted by goals.\n- Tapping a player opens their page with three big numbers.",
                "tasks": "- [x] 1. Add a players table\n- [x] 2. Work out goals and assists\n- [ ] 3. Player list screen\n- [ ] 4. Player page",
            ]
            spec.approved = ["requirements", "design", "tasks"]
            spec.tasks = [.init(n: 1, title: "Add a players table", done: true), .init(n: 2, title: "Work out goals and assists", done: true),
                          .init(n: 3, title: "Player list screen", done: false), .init(n: 4, title: "Player page", done: false)]
            specs[ps.id] = spec
        }
        canvases["club-scores"] = RocketCore.Canvas(items: [
            CanvasItem(kind: .picture, title: "Club badge.png", x: 40, y: 40, addedBy: .owner, size: 182_000, assetRef: "demo-badge"),
            CanvasItem(kind: .note, title: "Season rules", x: 300, y: 40, remember: true, addedBy: .owner, text: "Matches are 2 × 20 minutes. Draws count as 1 point."),
            CanvasItem(kind: .link, title: "league.example.com", x: 40, y: 260, addedBy: .owner, url: "https://league.example.com"),
            CanvasItem(kind: .pdf, title: "Fixtures 2027.pdf", x: 300, y: 260, summary: "Twelve fixtures from March to June, home games on Tuesdays.", addedBy: .agent, size: 640_000, assetRef: "demo-fixtures"),
        ])
        skills = [
            SkillInfo(name: "web-react-vite-tailwind", description: "Build web apps with React, Vite and Tailwind.", scope: "builtin", trust: "builtin", off: false),
            SkillInfo(name: "supabase-logins", description: "Email-code logins and saved data with Supabase.", scope: "builtin", trust: "builtin", off: false),
            SkillInfo(name: "games", description: "Small browser games with a game loop and touch controls.", scope: "builtin", trust: "builtin", off: true),
            SkillInfo(name: "roadmaps-and-checklists", description: "Turn a big idea into milestones and checklists.", scope: "builtin", trust: "builtin", off: false),
            SkillInfo(name: "club-colours", description: "Use the club's green and gold everywhere.", scope: "project", trust: "owner", off: false),
        ]
        dataLayouts["club-scores"] = DataLayout(tables: [.init(name: "matches", columns: ["home", "away", "played_on", "score"]),
                                                         .init(name: "players", columns: ["name", "number"])],
                                                migrations: [.init(name: "20270301_matches.sql", sql: "", destructive: false)])
        supabaseProject = SupabaseProject(id: "demo", name: "rocket-apps", region: "us-east-2", status: "ACTIVE_HEALTHY", organizationId: nil)
        integrations = IntegrationsFile(items: [
            { var i = Integration(id: "linear", kind: .mcp, name: "Linear", url: "https://mcp.linear.app/mcp", projects: ["club-scores"],
                                  pins: ["list_issues": "a", "create_issue": "b"],
                                  allowed: [Allowance(tool: "create_issue", project: "club-scores", until: Date().addingTimeInterval(20 * 3600))]); i.hasKey = true; return i }(),
            Integration(id: "weather", kind: .webapi, name: "Weather", baseUrl: "https://api.weather.gov/", docsUrl: "https://www.weather.gov/documentation/services-web-api"),
        ])
        supabaseUsage = SupabaseUsage(databaseBytes: 38_400_000, fileBytes: 12_100_000)
        keepAliveStatus = KeepAlive.Status(at: Date().addingTimeInterval(-2 * 3600), ok: true, failuresInARow: 0)
        if LaunchOptions.screen == "settings-sign-in-ended" { signInEnded = true }
        switch LaunchOptions.phase {
        case "signIn": user = nil; phase = .signIn
        case "signedInProblem":
            signedInProblem = FriendlyError("Signed in, but Rocket can't reach GitHub right now.", detail: "The Internet connection appears to be offline.")
            phase = .signedInProblem
        case "signInAgain":
            signInEnded = true
            signInProblem = FriendlyError.signInEnded().message
            phase = .signIn
        case "storageMissing", "storageElsewhere":
            let missing = RocketDataRepo.NotFound(login: user?.login ?? "you", elsewhere: LaunchOptions.phase == "storageElsewhere" ? "my-studio" : nil)
            storageMissing = missing
            signedInProblem = missing.friendly
            phase = .signedInProblem
        case "keys": phase = .keys
        case "limits": phase = .limits
        default: phase = .ready
        }
    }
}

/// Files for the demo Files tab (no network).
enum DemoData {
    /// The screenshot run's stand-ins for a Canvas picture and a PDF's first page.
    static func canvasThumbnail(_ item: CanvasItem) -> UIImage {
        let size = CGSize(width: 480, height: 320)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            if item.kind == .pdf {
                UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
                ("Fixtures 2027" as NSString).draw(at: CGPoint(x: 36, y: 30), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 34), .foregroundColor: UIColor.black])
                UIColor(white: 0.85, alpha: 1).setFill()
                for i in 0..<6 { ctx.fill(CGRect(x: 36, y: 100 + CGFloat(i) * 34, width: i % 2 == 0 ? 400 : 330, height: 12)) }
            } else {
                UIColor(red: 0.13, green: 0.36, blue: 0.22, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
                UIColor(red: 0.98, green: 0.85, blue: 0.35, alpha: 1).setFill()
                UIBezierPath(ovalIn: CGRect(x: 170, y: 90, width: 140, height: 140)).fill()
                ("FC" as NSString).draw(at: CGPoint(x: 204, y: 128), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 52), .foregroundColor: UIColor(red: 0.13, green: 0.36, blue: 0.22, alpha: 1)])
            }
        }
    }

    static func files(_ dir: String) -> [RepoEntry] {
        func f(_ n: String, _ s: Int) -> RepoEntry { RepoEntry(name: n, path: dir.isEmpty ? n : "\(dir)/\(n)", type: "file", size: s) }
        func d(_ n: String) -> RepoEntry { RepoEntry(name: n, path: dir.isEmpty ? n : "\(dir)/\(n)", type: "dir") }
        switch dir {
        case "": return RepoEntry.sorted([d("src"), d("public"), d(".rocket"), f("package.json", 812), f("index.html", 420),
                                          f("vite.config.ts", 233), f("README.md", 1290), f("tailwind.config.js", 301)])
        case "src": return RepoEntry.sorted([d("components"), f("App.tsx", 2380), f("main.tsx", 244), f("matches.ts", 1630), f("index.css", 96)])
        case "src/components": return RepoEntry.sorted([f("MatchRow.tsx", 1104), f("ScoreBadge.tsx", 512), f("AddMatchSheet.tsx", 2210)])
        default: return []
        }
    }

    static func fileText(_ path: String) -> String {
        if path.hasSuffix("README.md") { return "# Club Scores\n\nA home screen listing this season's matches with the score of each.\n\nBuilt with Rocket." }
        return "export default function App() {\n  return <MatchList />\n}\n"
    }

    static let checkpoints: [Checkpoint] = [
        Checkpoint(sha: "4be1c0a9d2ffffff", at: Date().addingTimeInterval(-2 * 3600), subject: "Players page added"),
        Checkpoint(sha: "d4e5f6a000000000", at: Date().addingTimeInterval(-86400), subject: "Add a match form"),
        Checkpoint(sha: "a1b2c3d000000000", at: Date().addingTimeInterval(-3 * 86400), subject: "Scoreboard home screen"),
    ]

    static let problems: [Problem] = [
        Problem(at: Date().addingTimeInterval(-900), job: "quick", kind: "build",
                message: "The app stopped building after the last change: npm run build failed on src/App.tsx.", slug: "club-scores"),
        Problem(at: Date().addingTimeInterval(-7200), job: "spec", kind: "check",
                message: "A later milestone's checks failed: saving a match is no longer kept after reopening.", slug: "club-scores"),
    ]
}

extension FlyCatalog {
    /// A few of Fly.io's connectors, for the pictures of every screen.
    static let demo = FlyCatalog(
        available: [
            FlyConnector(provider: "notion", name: "Notion", description: "Pages and databases", categories: ["productivity"]),
            FlyConnector(provider: "slack", name: "Slack", description: "Messages and channels", categories: ["communication"]),
            FlyConnector(provider: "google_workspace", name: "Google Workspace", description: "Mail, calendar and files", categories: ["productivity"]),
            FlyConnector(provider: "github", name: "GitHub", description: "Code, issues and pull requests", categories: ["developer-tools"]),
            FlyConnector(provider: "figma", name: "Figma", description: "Design files", categories: ["design"]),
            FlyConnector(provider: "stripe", name: "Stripe", description: "Payments and customers", categories: ["finance"]),
            FlyConnector(provider: "supabase", name: "Supabase", description: "Databases and logins", categories: ["storage-databases"]),
            FlyConnector(provider: "sentry", name: "Sentry", description: "Errors in your apps", categories: ["developer-tools"]),
            FlyConnector(provider: "openai", name: "OpenAI", description: "GPT models", categories: ["ai-inference"], ai: true),
            FlyConnector(provider: "gemini", name: "Google Gemini", description: "Gemini models", categories: ["ai-inference"], ai: true),
            FlyConnector(provider: "mistral", name: "Mistral", description: "Mistral models", categories: ["ai-inference"], ai: true),
            FlyConnector(provider: "aiven", name: "Aiven", description: "Alerts and backup history", categories: ["storage-databases"]),
            FlyConnector(provider: "airtable", name: "Airtable", description: "Bases, tables and records", categories: ["productivity"]),
            FlyConnector(provider: "asana", name: "Asana", description: "Projects, goals and tasks", categories: ["productivity"]),
            FlyConnector(provider: "bedrock", name: "Amazon Bedrock", description: "Models in your AWS account", categories: ["developer-tools"]),
            FlyConnector(provider: "browserbase", name: "Browserbase", description: "Cloud browser sessions", categories: ["developer-tools"]),
            FlyConnector(provider: "bunny", name: "Bunny.net", description: "DNS zones and records", categories: ["developer-tools"]),
            FlyConnector(provider: "anthropic", name: "Anthropic", description: "Claude models", categories: ["ai-inference"], ai: true),
            FlyConnector(provider: "moonshot_ai", name: "Moonshot AI (Kimi)", description: "Kimi models", categories: ["ai-inference"], ai: true),
        ],
        connected: [
            FlyConnection(id: "demo-notion", provider: "notion", name: "Notion", account: "Riverside FC", categories: ["productivity"], gatewayBaseUrl: "https://example.com"),
            FlyConnection(id: "demo-openai", provider: "openai", name: "OpenAI", categories: ["ai-inference"], gatewayBaseUrl: "https://example.com", ai: true),
            demoVilao,
        ])

    /// A custom connection, which goes by what it points at.
    static let demoVilao: FlyConnection = {
        var c = FlyConnection(id: "demo-vilao", provider: "custom_api", name: "Vilao AI", account: "rocket-ai-api.vilao.ai", gatewayBaseUrl: "https://example.com", manageUrl: "https://fly.io", ai: true)
        c.logo = "vilao"
        return c
    }()
}
