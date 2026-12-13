import Foundation

/// A short list of ready-made remote tool servers the owner can connect in one tap (rule 66).
public struct MCPPreset: Equatable, Identifiable, Sendable {
    public var name: String
    public var url: String
    public var about: String
    /// One of `MCPPreset.categories` (other than "All"), for the Connectors directory filters.
    public var category: String
    /// A neutral SF Symbol for the directory row.
    public var symbol: String
    public var id: String { url }
    public init(name: String, url: String, about: String, category: String = "Dev", symbol: String = "puzzlepiece.extension") {
        self.name = name; self.url = url; self.about = about; self.category = category; self.symbol = symbol
    }

    public static let categories = ["All", "Dev", "Design", "Productivity", "Payments", "Cloud"]

    public static let readyMade: [MCPPreset] = [
        .init(name: "Linear", url: "https://mcp.linear.app/mcp", about: "Issues, projects and cycles.", category: "Productivity", symbol: "checklist"),
        .init(name: "Notion", url: "https://mcp.notion.com/mcp", about: "Pages and databases.", category: "Productivity", symbol: "doc.text"),
        .init(name: "GitHub", url: "https://api.githubcopilot.com/mcp/", about: "Issues, pull requests and the API.", category: "Dev", symbol: "chevron.left.forwardslash.chevron.right"),
        .init(name: "Sentry", url: "https://mcp.sentry.dev/mcp", about: "Errors and performance.", category: "Dev", symbol: "exclamationmark.triangle"),
        .init(name: "Stripe", url: "https://mcp.stripe.com", about: "Payments and customers.", category: "Payments", symbol: "creditcard"),
        .init(name: "Atlassian", url: "https://mcp.atlassian.com/v1/sse", about: "Jira and Confluence.", category: "Productivity", symbol: "square.grid.2x2"),
        .init(name: "PayPal", url: "https://mcp.paypal.com/mcp", about: "Payments and invoices.", category: "Payments", symbol: "dollarsign.circle"),
        .init(name: "Cloudflare", url: "https://bindings.mcp.cloudflare.com/mcp", about: "Workers, DNS and accounts.", category: "Cloud", symbol: "cloud"),
        .init(name: "Figma", url: "https://mcp.figma.com/mcp", about: "Design files and components.", category: "Design", symbol: "pencil.and.outline"),
        .init(name: "Vercel", url: "https://mcp.vercel.com", about: "Projects, deployments and logs.", category: "Cloud", symbol: "triangle"),
        .init(name: "Supabase", url: "https://mcp.supabase.com/mcp", about: "Databases, auth and storage.", category: "Dev", symbol: "cylinder.split.1x2"),
        .init(name: "Intercom", url: "https://mcp.intercom.com/mcp", about: "Conversations and contacts.", category: "Productivity", symbol: "bubble.left.and.bubble.right"),
        .init(name: "Webflow", url: "https://mcp.webflow.com/sse", about: "Sites, pages and CMS collections.", category: "Design", symbol: "macwindow"),
    ]
}
