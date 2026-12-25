import Foundation

/// The GitHub sign-in while Rocket is open. GitHub's sign-ins last 8 hours, and Rocket used to renew only when it
/// started: left open overnight, every GitHub call was refused while Settings still said "signed in" (25 Dec).
/// Every call now asks here first, so the sign-in is renewed in time, once, whoever asks; and when GitHub really
/// won't have it any more, the app hears that right away.
public actor GitHubSession {
    public enum Change: Equatable, Sendable {
        /// Renewed: the old one no longer works, so this one must be kept.
        case renewed(GitHubToken)
        /// GitHub won't accept this sign-in any more. Only signing in again helps.
        case ended
        /// It was refused before and works again after all.
        case working
    }

    private var token: GitHubToken
    private let renew: @Sendable (GitHubToken) async throws -> GitHubToken
    private let changed: @Sendable (Change) async -> Void
    private let now: @Sendable () -> Date
    private var running: Task<GitHubToken, Error>?
    /// GitHub refused to renew: asking again can't help.
    private var refused = false
    private var over = false

    public init(token: GitHubToken, now: @escaping @Sendable () -> Date = { Date() },
                renew: @escaping @Sendable (GitHubToken) async throws -> GitHubToken,
                changed: @escaping @Sendable (Change) async -> Void) {
        self.token = token; self.now = now; self.renew = renew; self.changed = changed
    }

    /// The access token to send now, renewed first when it's about to run out.
    public func current() async throws -> String {
        guard token.needsRefresh(now: now()), !refused else { return token.accessToken }
        do { return try await renewed().accessToken } catch {
            // Refused: GitHub's answer to the call itself settles it. A network blip: the one we have works until it runs out.
            if refused || (token.expiresAt ?? .distantPast) > now() { return token.accessToken }
            throw error
        }
    }

    /// GitHub refused `sent`: a newer access token to try once more, or nil when there is none.
    /// Throws when renewing failed for another reason (no network), which doesn't mean the sign-in ended.
    func replacement(for sent: String) async throws -> String? {
        if token.accessToken != sent { return token.accessToken }
        guard token.refreshToken != nil, !refused else { return nil }
        do { return try await renewed().accessToken } catch {
            if refused { return nil }
            throw error
        }
    }

    /// GitHub refused a call and there was nothing newer to try.
    func markEnded() async {
        guard !over else { return }
        over = true
        await changed(.ended)
    }

    /// GitHub accepted a call.
    func markWorking() async {
        guard over else { return }
        over = false
        await changed(.working)
    }

    /// One renewal at a time: a refresh token works once, so a second one sent alongside would end the sign-in.
    /// It runs on its own, so a screen that closes meanwhile can't lose the new token.
    private func renewed() async throws -> GitHubToken {
        if let running { return try await running.value }
        let old = token
        let task = Task {
            do {
                let fresh = try await renew(old)
                token = fresh
                running = nil
                await changed(.renewed(fresh))
                return fresh
            } catch {
                if SignInFinish.isSignInInvalid(error) { refused = true }
                running = nil
                throw error
            }
        }
        running = task
        return try await task.value
    }
}
