import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One plain-English problem with one recovery action (design rule 8, rule 8).
public struct FriendlyError: Error, Equatable, Sendable, LocalizedError {
    public var message: String
    public var action: String
    public var detail: String
    public init(_ message: String, action: String = "Try again", detail: String = "") {
        self.message = message; self.action = action; self.detail = detail
    }
    public var errorDescription: String? { message }
    /// The action on errors that mean GitHub no longer accepts this sign-in.
    public static let signInAgainAction = "Sign in to GitHub again"
    /// GitHub won't accept this sign-in any more, and it couldn't be renewed.
    public static func signInEnded(detail: String = "") -> FriendlyError {
        FriendlyError("Your GitHub sign-in has ended. Sign in again to carry on.", action: signInAgainAction, detail: detail)
    }
}

public struct HTTPResponse: Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data
    public init(status: Int, headers: [String: String], body: Data) {
        self.status = status; self.body = body
        var h: [String: String] = [:]
        for (k, v) in headers { h[k.lowercased()] = v }
        self.headers = h
    }
    public func header(_ name: String) -> String? { headers[name.lowercased()] }
    public var ok: Bool { (200..<300).contains(status) }
    public var text: String { String(data: body, encoding: .utf8) ?? "" }
}

/// Swappable so tests never touch the network.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}
    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, resp): (Data, URLResponse)
        do {
            (data, resp) = try await URLSession.shared.data(for: request, delegate: Redirects())
        } catch {
            throw FriendlyError("Couldn't reach the internet. Check your connection.", detail: "\(error)")
        }
        guard let http = resp as? HTTPURLResponse else { return HTTPResponse(status: 0, headers: [:], body: data) }
        var headers: [String: String] = [:]
        for (k, v) in http.allHeaderFields { headers["\(k)"] = "\(v)" }
        return HTTPResponse(status: http.statusCode, headers: headers, body: data)
    }
}

/// GitHub sends a moved repository's old address on to the new one. The system may leave the sign-in off the request
/// that follows, and a private repository then looks like it isn't there. So the sign-in goes along, but only within
/// the same site: a download that continues on another host never gets it.
final class Redirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(Self.next(request, after: task.originalRequest))
    }

    static func next(_ request: URLRequest, after original: URLRequest?) -> URLRequest {
        var next = request
        let a = original?.url, b = request.url
        let sameSite = a?.host != nil && a?.host?.lowercased() == b?.host?.lowercased() && a?.scheme == b?.scheme && a?.port == b?.port
        next.setValue(sameSite ? original?.value(forHTTPHeaderField: "Authorization") : nil, forHTTPHeaderField: "Authorization")
        return next
    }
}

public enum FormEncoding {
    public static func encode(_ fields: [(String, String)]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let s = fields.map { k, v in
            "\(k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)"
        }.joined(separator: "&")
        return Data(s.utf8)
    }
}
