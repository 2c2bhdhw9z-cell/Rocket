import Foundation
import MetricKit

/// iOS's own crash and hang reports for Rocket (MetricKit), handed over on the next launch. They're kept on the phone
/// until Rocket's computer is connected, then sent there (POST /diagnostics), so a crash can be read line by line
/// instead of guessed at. Nothing else is collected.
final class CrashReports: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = CrashReports()

    private let lock = NSLock()
    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "crash-reports.json")
    }

    func start() {
        MXMetricManager.shared.add(self)
        // Reports iOS already had waiting from earlier crashes.
        keep(MXMetricManager.shared.pastDiagnosticPayloads)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) { keep(payloads) }

    private func keep(_ payloads: [MXDiagnosticPayload]) {
        let wanted = payloads.filter { !($0.crashDiagnostics ?? []).isEmpty || !($0.hangDiagnostics ?? []).isEmpty }
        guard !wanted.isEmpty else { return }
        let texts = wanted.compactMap { String(data: $0.jsonRepresentation(), encoding: .utf8) }
        lock.lock(); defer { lock.unlock() }
        var all = waitingUnlocked()
        all.append(contentsOf: texts)
        try? JSONEncoder().encode(Array(all.suffix(20))).write(to: url, options: .atomic)
    }

    private func waitingUnlocked() -> [String] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    /// Sends what's waiting to Rocket's computer; kept for next time if that fails.
    @MainActor
    func send(_ bc: BuildComputer) async {
        lock.lock(); let all = waitingUnlocked(); lock.unlock()
        guard !all.isEmpty, bc.isReady else { return }
        guard (try? await bc.call("POST", "/diagnostics", ["reports": all])) != nil else { return }
        lock.lock(); try? FileManager.default.removeItem(at: url); lock.unlock()
    }
}
