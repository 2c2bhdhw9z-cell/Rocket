import Foundation

/// Waits for the owner to approve a GitHub device code. It never ends silently: it ends with a token or with a reason,
/// and it says what it last heard from GitHub so the screen can show it.
public final class DeviceSignIn: @unchecked Sendable {
    public enum Outcome: Equatable, Sendable {
        case token(GitHubToken)
        case expired
        case denied
        case failed(String)
        case cancelled
    }

    /// What the screen shows under the code while it waits.
    public struct Progress: Equatable, Sendable {
        public var line: String
        public var trouble: Bool
    }

    private let flow: GitHubDeviceFlow
    private let code: DeviceCode
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async -> Void
    private let lock = NSLock()
    private var nudged = false
    private var stopped = false

    public init(flow: GitHubDeviceFlow, code: DeviceCode,
                now: @escaping @Sendable () -> Date = { Date() },
                sleep: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.flow = flow; self.code = code; self.now = now; self.sleep = sleep
    }

    /// Back in the app after approving in Safari: check right now instead of waiting out the interval.
    public func nudge() { lock.lock(); nudged = true; lock.unlock() }
    public func stop() { lock.lock(); stopped = true; lock.unlock() }

    private func takeNudge() -> Bool { lock.lock(); defer { lock.unlock() }; let n = nudged; nudged = false; return n }
    private var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }

    public func run(progress: @Sendable (Progress) -> Void = { _ in }) async -> Outcome {
        var interval = max(5, code.interval)
        let started = now()
        let deadline = started.addingTimeInterval(TimeInterval(code.expiresIn))
        var next = started.addingTimeInterval(TimeInterval(interval))
        var misses = 0
        progress(Progress(line: "Waiting for you to approve on GitHub…", trouble: false))
        while true {
            if isStopped || Task.isCancelled { return .cancelled }
            if now() >= deadline { return .expired }
            if now() < next && !takeNudge() {
                await sleep(0.5)
                continue
            }
            let result: DevicePollResult
            do {
                result = try await flow.poll(deviceCode: code.deviceCode, currentInterval: interval, now: now())
                misses = 0
            } catch {
                misses += 1
                next = now().addingTimeInterval(TimeInterval(interval))
                // A few missed checks are normal (the phone was away); more than that is said out loud, and it keeps trying.
                if misses >= 3 { progress(Progress(line: "Can't reach GitHub right now. Still trying…", trouble: true)) }
                continue
            }
            next = now().addingTimeInterval(TimeInterval(interval))
            switch result {
            case .pending: progress(Progress(line: "Waiting for you to approve on GitHub…", trouble: false))
            case .slowDown(let n): interval = n > interval ? n : interval + 5; next = now().addingTimeInterval(TimeInterval(interval))
            case .token(let t): return .token(t)
            case .expired: return .expired
            case .denied: return .denied
            case .failed(let why): return .failed(Self.plain(why))
            }
        }
    }

    /// GitHub's error codes in plain words.
    public static func plain(_ code: String) -> String {
        switch code {
        case "device_flow_disabled": return "Device sign-in is switched off for the Rocket GitHub App. In the app's settings on GitHub, tick “Enable Device Flow”."
        case "incorrect_client_credentials": return "GitHub doesn't recognise the Client ID. Check it in the GitHub App's page (it starts with Iv)."
        case "incorrect_device_code": return "This sign-in code is no longer valid. Get a new one."
        case "unsupported_grant_type": return "GitHub didn't accept Rocket's sign-in request. Get a new code."
        case "unreadable reply", "no token": return "GitHub's reply wasn't readable. Get a new code."
        default: return "GitHub said: \(code)"
        }
    }
}
