import XCTest
@testable import RocketCore

final class ConnectionsTests: XCTestCase {
    func testPresetsAndEgress() {
        let or = AIConnection.make(.openrouter)
        XCTAssertEqual(or.host, "openrouter.ai"); XCTAssertEqual(or.wire, .openai)
        XCTAssertEqual(or.egress, IntegrationSecret(host: "openrouter.ai", header: "Authorization", secretName: "rocket_ai_openrouter", prefix: "Bearer "))
        let an = AIConnection.make(.anthropic)
        XCTAssertEqual(an.egress?.header, "x-api-key"); XCTAssertEqual(an.egress?.prefix, "")
        XCTAssertEqual(an.workerJSON["protocol"] as? String, "anthropic")
        let c = AIConnection.make(.custom, name: "Lab", baseURL: " https://ai.example.com/v1/ ", wire: .openai, id: "abcdef12-xyz")
        XCTAssertEqual(c.id, "custom-abcdef12"); XCTAssertEqual(c.baseURL, "https://ai.example.com/v1"); XCTAssertTrue(c.isValid)
        XCTAssertEqual(c.secretName, "rocket_ai_custom_abcdef12")
        XCTAssertFalse(AIConnection.make(.custom, baseURL: "http://ai.example.com").isValid)
        XCTAssertFalse(AIConnection.make(.custom, baseURL: "https://10.0.0.1/v1").isValid)
        XCTAssertFalse(AIConnection.make(.custom, baseURL: "https://localhost/v1").isValid)
    }

    func testKeyTestOnAdd() {
        let r = AIConnection.make(.anthropic).testRequest(key: "k")
        XCTAssertEqual(r.url?.absoluteString, "https://api.anthropic.com/v1/models")
        XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "k")
        XCTAssertNil(r.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(AIConnection.make(.openrouter).testRequest(key: "k").value(forHTTPHeaderField: "Authorization"), "Bearer k")
        XCTAssertEqual(AIConnection.readTest(status: 401, body: Data()), .refused)
        XCTAssertEqual(AIConnection.readTest(status: 200, body: Data(#"{"data":[{"id":"a"},{"id":"b"}]}"#.utf8)), .ok(models: ["a", "b"]))
        XCTAssertEqual(AIConnection.readTest(status: 500, body: Data()), .failed("HTTP 500"))
    }

    func testSettingsKeepConnectionsAndOlderFilesStillRead() throws {
        var s = Settings(); s.connections = [AIConnection.make(.openrouter)]; s.backupConnection = "openrouter"; s.planningModel = "p"; s.pictureModel = "img"
        let back = try JSONCoding.decoder.decode(Settings.self, from: try JSONCoding.encoder.encode(s))
        XCTAssertEqual(back.connections, s.connections); XCTAssertEqual(back.backupConnection, "openrouter")
        XCTAssertEqual(back.planningModel, "p"); XCTAssertEqual(back.pictureModel, "img")
        let old = try JSONCoding.decoder.decode(Settings.self, from: Data(#"{"monthly_cap_usd": 50}"#.utf8))
        XCTAssertEqual(old.monthlyCapUsd, 50); XCTAssertTrue(old.connections.isEmpty)
    }

    func testE2BCreditEstimate() {
        var l = E2BCreditLedger()
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let bc = E2BCreditLedger.Running(id: "bc", startedAt: t0, cpus: 1, memoryMB: 1024)
        l.record([bc], now: t0.addingTimeInterval(600))
        XCTAssertEqual(l.usedUsd, 600 * (0.000014 + 0.0000045), accuracy: 1e-9)
        l.record([bc], now: t0.addingTimeInterval(1200))   // only the new 10 minutes
        XCTAssertEqual(l.usedUsd, 1200 * 0.0000185, accuracy: 1e-9)
        l.record([bc], now: t0.addingTimeInterval(1200 + 5 * 3600))   // a long gap counts at most an hour
        XCTAssertEqual(l.usedUsd, (1200 + 3600) * 0.0000185, accuracy: 1e-9)
        XCTAssertNil(l.warning)
        l.usedUsd = 85
        XCTAssertTrue(l.warning!.contains("$15"))
        let parsed = E2BCreditLedger.parseRunning(Data(#"[{"sandboxID":"x","startedAt":"2026-11-30T10:00:00Z","cpuCount":2,"memoryMB":2048,"state":"running"},{"sandboxID":"y","startedAt":"2026-11-30T10:00:00.5Z","state":"paused"}]"#.utf8))
        XCTAssertEqual(parsed.map(\.id), ["x"]); XCTAssertEqual(parsed[0].cpus, 2)
    }

    func testDailySpendCheck() {
        let c = SpendCheck(at: Date(timeIntervalSince1970: 0), balance: 50, recorded: 10)
        XCTAssertFalse(c.isDue(now: Date(timeIntervalSince1970: 3600)))
        XCTAssertTrue(c.isDue(now: Date(timeIntervalSince1970: 21 * 3600)))
        XCTAssertNil(c.gap(balanceNow: 47, recordedNow: 13))            // matches
        XCTAssertNil(c.gap(balanceNow: 80, recordedNow: 10))            // a top-up
        XCTAssertNil(c.gap(balanceNow: 40, recordedNow: 2))             // a new month
        XCTAssertTrue(c.gap(balanceNow: 40, recordedNow: 12)!.hasPrefix("Your OneProvider balance dropped $10.00"))
        XCTAssertTrue(c.gap(balanceNow: 49.5, recordedNow: 15)!.hasPrefix("Rocket recorded $5.00"))
    }
}

final class PictureCostTests: XCTestCase {
    func testEstimate() {
        XCTAssertEqual(PictureCost.each(input: nil, output: nil), 0.02)
        XCTAssertEqual(PictureCost.each(input: 5, output: 30), (300 * 5 + 1056 * 30) / 1e6, accuracy: 1e-9)
        XCTAssertEqual(PictureCost.line(input: 5, output: 30), "Each screen card gets a picture, about 4¢ each.")
        XCTAssertEqual(PictureCost.line(input: 0, output: 200), "Each screen card gets a picture, about $0.21 each.")
    }
}
