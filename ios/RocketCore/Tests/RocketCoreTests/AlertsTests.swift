import XCTest
@testable import RocketCore

final class AlertsTests: XCTestCase {
    func testNotificationsGroupPerProjectAndSayWhatToDo() {
        let d = AlertPlan.done(project: "Club Scores", slug: "club-scores", job: "j1", text: "Added the match list.")
        XCTAssertEqual(d.thread, "club-scores"); XCTAssertEqual(d.kind, .done); XCTAssertEqual(d.title, "Club Scores: done")
        let f = AlertPlan.failed(project: "Club Scores", slug: "club-scores", job: "j2", text: "")
        XCTAssertTrue(f.body.contains("last working version"))
        let a = AlertPlan.needsYou(project: "P", slug: "p", requestId: "r", action: "delete table", deletesData: true)
        XCTAssertTrue(a.body.contains("only be approved inside Rocket"))
        XCTAssertEqual(AlertPlan.approvedFollowUp(project: "P", slug: "p", requestId: "r", ok: true, approved: true).body, "Approved, building again.")
        XCTAssertTrue(AlertPlan.approvedFollowUp(project: "P", slug: "p", requestId: "r", ok: false, approved: true).body.hasPrefix("Couldn't reach your build computer"))
        XCTAssertEqual(AlertPlan.done(project: "P", slug: "p", job: "j", text: String(repeating: "x", count: 300)).body.count, 158)
    }

    func testCertificateWarnings() {
        XCTAssertNil(CertificateWarning.message(daysLeft: 31))
        XCTAssertNil(CertificateWarning.message(daysLeft: nil))
        XCTAssertEqual(CertificateWarning.message(daysLeft: 1), "Your signing certificate ends tomorrow. Get a new certificate, then do the Welcome back steps.")
        XCTAssertTrue(CertificateWarning.message(daysLeft: 12)!.contains("in 12 days"))
        XCTAssertEqual(CertificateWarning.step(daysLeft: 20), 30); XCTAssertEqual(CertificateWarning.step(daysLeft: 5), 7); XCTAssertEqual(CertificateWarning.step(daysLeft: 0), 1)
    }

    func testCheckInReadsTheJob() {
        XCTAssertEqual(CheckIn.read(nil), .gone)
        XCTAssertEqual(CheckIn.read(["status": "running"]), .running)
        XCTAssertEqual(CheckIn.read(["status": "done", "text": "Built."]), .done("Built."))
        XCTAssertEqual(CheckIn.read(["status": "failed", "error": "No"]), .failed("No"))
        XCTAssertEqual(CheckIn.read(["status": "running", "waiting": ["requestId": "r", "actionHash": "h", "action": "write file", "deletesData": false]]),
                       .waiting(requestId: "r", actionHash: "h", action: "write file", deletesData: false))
    }

    func testCapPause() {
        XCTAssertTrue(CapPause.resumesJob(path: "/specs/build-all"))
        XCTAssertFalse(CapPause.resumesJob(path: "/quick-build"))
    }
}
