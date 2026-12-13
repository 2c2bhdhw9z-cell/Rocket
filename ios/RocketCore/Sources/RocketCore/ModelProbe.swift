import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The model test when a key is added (Part 5E item 6): chat, tools, pictures, and how much it can read.
public struct ModelProbeResult: Equatable, Sendable {
    public var id: String
    public var chat: Bool
    public var tools: Bool
    public var vision: Bool
    public var context: Int?
    public init(id: String, chat: Bool, tools: Bool, vision: Bool, context: Int?) {
        self.id = id; self.chat = chat; self.tools = tools; self.vision = vision; self.context = context
    }

    /// A model that fails the tool test can plan but not build.
    public var canBuild: Bool { chat && tools && Compaction.canBuild(context: context) }

    public var summary: String {
        var parts: [String] = []
        parts.append(chat ? "chat works" : "chat failed")
        parts.append(tools ? "tools work" : "tools failed (can plan, not build)")
        parts.append(vision ? "can see pictures" : "no pictures")
        if let c = context { parts.append("reads about \(Self.short(c))") }
        return parts.joined(separator: ", ")
    }

    static func short(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.0fk", Double(n) / 1000) }
        if n >= 1000 { return "\(n / 1000)k" }
        return "\(n)"
    }
}

public enum ModelProbe {
    /// A 1×1 PNG used only to ask whether the model can see a picture.
    public static let tinyPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==")!

    public static func chatBody(model: String, wire: AIConnection.Wire) -> [String: Any] {
        if wire == .anthropic {
            return ["model": model, "max_tokens": 16, "messages": [["role": "user", "content": "Reply with the single word pong."]]]
        }
        return ["model": model, "max_tokens": 16, "messages": [["role": "user", "content": "Reply with the single word pong."]]]
    }

    /// Tool test: offer one tool and hint the model to call it (OneProvider rewrites forced tool_choice).
    public static func toolsBody(model: String, wire: AIConnection.Wire) -> [String: Any] {
        let tool = ["name": "ping", "description": "Return pong. Call this.", "input_schema": ["type": "object", "properties": [:] as [String: Any], "additionalProperties": false]] as [String: Any]
        if wire == .anthropic {
            return ["model": model, "max_tokens": 32, "tools": [tool], "messages": [["role": "user", "content": "Call the ping tool now."]]]
        }
        let oai = ["type": "function", "function": ["name": "ping", "description": "Return pong. Call this.", "parameters": ["type": "object", "properties": [:] as [String: Any]]]] as [String: Any]
        return ["model": model, "max_tokens": 32, "tools": [oai], "messages": [["role": "user", "content": "Call the ping tool now."]]]
    }

    public static func visionBody(model: String, wire: AIConnection.Wire) -> [String: Any] {
        let b64 = tinyPNG.base64EncodedString()
        if wire == .anthropic {
            let content: [[String: Any]] = [
                ["type": "image", "source": ["type": "base64", "media_type": "image/png", "data": b64]],
                ["type": "text", "text": "Reply with the single word pong."],
            ]
            return ["model": model, "max_tokens": 16, "messages": [["role": "user", "content": content]]]
        }
        let content: [[String: Any]] = [
            ["type": "text", "text": "Reply with the single word pong."],
            ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(b64)"]],
        ]
        return ["model": model, "max_tokens": 16, "messages": [["role": "user", "content": content]]]
    }

    public static func sawToolCall(status: Int, body: Data, wire: AIConnection.Wire) -> Bool {
        guard (200..<300).contains(status) else { return false }
        let o = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        if wire == .anthropic {
            let content = o?["content"] as? [[String: Any]] ?? []
            return content.contains { ($0["type"] as? String) == "tool_use" || $0["name"] != nil }
        }
        let choices = o?["choices"] as? [[String: Any]] ?? []
        return choices.contains { ch in
            let msg = ch["message"] as? [String: Any]
            if let calls = msg?["tool_calls"] as? [Any], !calls.isEmpty { return true }
            return (msg?["function_call"] as? [String: Any]) != nil
        }
    }

    public static func sawChat(status: Int, body: Data) -> Bool {
        guard (200..<300).contains(status) else { return false }
        let t = String(data: body, encoding: .utf8) ?? ""
        return !t.isEmpty
    }

    public static func context(from catalog: ProviderModel?) -> Int? { catalog?.contextLength }

    public static func endpoint(_ conn: AIConnection) -> String {
        conn.wire == .anthropic ? conn.baseURL + "/messages" : conn.baseURL + "/chat/completions"
    }

    public static func request(_ conn: AIConnection, key: String, body: [String: Any]) -> URLRequest {
        var r = URLRequest(url: URL(string: endpoint(conn))!)
        r.httpMethod = "POST"
        r.timeoutInterval = 30
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if conn.wire == .anthropic {
            r.setValue(key, forHTTPHeaderField: "x-api-key")
            r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return r
    }

    public static func run(connection conn: AIConnection, key: String, model: ProviderModel, transport: HTTPTransport) async -> ModelProbeResult {
        let chatR: HTTPResponse
        let toolR: HTTPResponse
        let visR: HTTPResponse
        do {
            chatR = try await transport.send(request(conn, key: key, body: chatBody(model: model.id, wire: conn.wire)))
            toolR = try await transport.send(request(conn, key: key, body: toolsBody(model: model.id, wire: conn.wire)))
            visR = try await transport.send(request(conn, key: key, body: visionBody(model: model.id, wire: conn.wire)))
        } catch {
            return ModelProbeResult(id: model.id, chat: false, tools: false, vision: false, context: model.contextLength)
        }
        return ModelProbeResult(
            id: model.id,
            chat: sawChat(status: chatR.status, body: chatR.body),
            tools: sawToolCall(status: toolR.status, body: toolR.body, wire: conn.wire),
            vision: sawChat(status: visR.status, body: visR.body),
            context: model.contextLength
        )
    }
}
