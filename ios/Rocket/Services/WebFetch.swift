import Foundation

/// Web pages for the build computer (web_search, web_open and Canvas links). It isn't allowed on the open
/// internet (rule 2), so the phone fetches public https pages and sends back what came back, at most 2 MB.
/// Only public addresses: no local network, no IP addresses, checked again on every redirect.
/// No cookies or logins of yours go with the request (a fresh, private session each time).
enum WebFetch {
    static let maxBytes = 2_000_000
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Mobile/15E148 Safari/604.1"

    static func isPublicHTTPS(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), !host.isEmpty else { return false }
        if host == "localhost" || [".localhost", ".local", ".internal", ".home.arpa", ".lan"].contains(where: { host.hasSuffix($0) }) { return false }
        // IP addresses (v4 or v6) are refused: public pages have names, and this keeps the home network out.
        if host.contains(":") { return false }
        let parts = host.split(separator: ".")
        if parts.count == 4, parts.allSatisfy({ Int($0) != nil }) { return false }
        return host.contains(".")
    }

    /// The answer for the build computer: JSON with status, final address, content type and body.
    static func run(_ raw: String) async -> (ok: Bool, result: String?, error: String?) {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)), isPublicHTTPS(url) else {
            return (false, nil, "Rocket only opens public https addresses.")
        }
        do {
            let (data, http) = try await load(url, accept: "text/html,application/xhtml+xml,text/plain;q=0.9,*/*;q=0.5")
            let out: [String: Any] = [
                "status": http?.statusCode ?? 0,
                "url": http?.url?.absoluteString ?? url.absoluteString,
                "contentType": http?.value(forHTTPHeaderField: "Content-Type") ?? "",
                "body": String(decoding: data.prefix(maxBytes), as: UTF8.self),
            ]
            let json = (try? JSONSerialization.data(withJSONObject: out)).flatMap { String(data: $0, encoding: .utf8) }
            return json.map { (true, $0, nil) } ?? (false, nil, "The page couldn't be packed up for the build computer.")
        } catch {
            let e = error as NSError
            if e.code == NSURLErrorCancelled { return (false, nil, "That page redirected to an address Rocket won't open.") }
            if e.code == NSURLErrorTimedOut { return (false, nil, "That page took too long to answer.") }
            if e.code == NSURLErrorNotConnectedToInternet { return (false, nil, "The iPhone is offline right now.") }
            return (false, nil, "The iPhone couldn't open that page (\(e.localizedDescription)).")
        }
    }

    /// A page the owner put on the Canvas: where it ended up and its HTML. Nil when it can't be opened.
    static func page(_ url: URL) async -> (url: URL, html: String)? {
        guard isPublicHTTPS(url), let (data, http) = try? await load(url, accept: "text/html,application/xhtml+xml"),
              let http, http.statusCode < 400, http.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("html") != false else { return nil }
        return (http.url ?? url, String(decoding: data.prefix(maxBytes), as: UTF8.self))
    }

    /// The picture a page shows when it's shared.
    static func picture(_ url: URL) async -> Data? {
        guard isPublicHTTPS(url), let (data, http) = try? await load(url, accept: "image/*"), let http, http.statusCode < 400, data.count < 10_000_000 else { return nil }
        return data
    }

    private static func load(_ url: URL, accept: String) async throws -> (Data, HTTPURLResponse?) {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(accept, forHTTPHeaderField: "Accept")
        req.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: .ephemeral, delegate: RedirectGuard(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: req)
        return (data, response as? HTTPURLResponse)
    }

    /// Follows a redirect only to another public https address.
    private final class RedirectGuard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            if WebFetch.isPublicHTTPS(request.url) {
                completionHandler(request)
            } else {
                completionHandler(nil)
                task.cancel()
            }
        }
    }
}
