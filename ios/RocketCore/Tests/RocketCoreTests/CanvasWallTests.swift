import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import RocketCore

/// The Canvas that lays itself out: its three parts, the wall, and the words around it.
final class CanvasWallTests: XCTestCase {
    private let width = 374.0

    private func check(_ shapes: [CanvasWall.Shape], width: Double? = nil, file: StaticString = #filePath, line: UInt = #line) -> [CGRect] {
        let w = width ?? self.width
        let r = CanvasWall.places(shapes, width: w)
        XCTAssertEqual(r.count, shapes.count, file: file, line: line)
        for (i, a) in r.enumerated() {
            XCTAssertGreaterThanOrEqual(a.minX, -0.01, file: file, line: line)
            XCTAssertLessThanOrEqual(a.maxX, w + 0.01, file: file, line: line)
            XCTAssertGreaterThan(a.height, 40, file: file, line: line)
            for b in r.dropFirst(i + 1) { XCTAssertFalse(a.insetBy(dx: 0.1, dy: 0.1).intersects(b.insetBy(dx: 0.1, dy: 0.1)), "\(a) and \(b) overlap", file: file, line: line) }
        }
        // Every row reaches both edges.
        for (_, row) in Dictionary(grouping: r, by: { ($0.minY * 10).rounded() }) {
            XCTAssertEqual(row.map(\.minX).min()!, 0, accuracy: 0.01, file: file, line: line)
            XCTAssertEqual(row.map(\.maxX).max()!, w, accuracy: 0.01, file: file, line: line)
        }
        return r
    }

    func testEverythingKeepsItsShapeAndFillsTheWidth() {
        let r = check([.picture(1.57), .picture(1), .picture(1.5)])
        // Two or more in a row: nothing is cut.
        for (rect, ratio) in zip(r, [1.57, 1, 1.5]) where rect.width < width - 1 { XCTAssertEqual(rect.width / rect.height, ratio, accuracy: 0.01) }
        XCTAssertTrue(check([]).isEmpty)
        XCTAssertEqual(CanvasWall.places([.plain], width: 0), [.zero], "before the page knows how wide it is")
    }

    func testAnUprightPictureShares() {
        // A document beside a note, instead of a strip cut out of its middle.
        let r = check([.note("Matches are 2 × 20 minutes.\nA win is 3 points, a draw is 1.\nLevel on points? Goal difference decides."), .picture(0.7), .plain, .note("Lions, Foxes, Hawks, Owls and Bears.")])
        XCTAssertLessThan(r[1].width, width - 1)
        XCTAssertEqual(r[1].width / r[1].height, 0.7, accuracy: 0.01)
    }

    func testANoteAloneIsAsTallAsItsWords() {
        let text = "Draws count as 1 point."
        XCTAssertEqual(check([.note(text)])[0].height, max(60, CanvasWall.guess(text, width)), accuracy: 0.01)
    }

    func testOddShapesAndManyThings() {
        _ = check([.picture(0.01), .picture(90), .picture(.nan), .picture(.infinity)])
        _ = check((0..<60).map { [.picture(0.6 + Double($0 % 7) * 0.3), .note(String(repeating: "word ", count: $0 % 23)), .plain][$0 % 3] })
        _ = check([.picture(1.2), .plain, .note("A")], width: 700)
        _ = check([.picture(1.2), .plain, .note("A")], width: 292)
    }

    func testThePartsAndOlderCanvases() {
        XCTAssertEqual(CanvasItem(kind: .picture, title: "a", addedBy: .agent).section, .screen)
        XCTAssertEqual(CanvasItem(kind: .picture, title: "a", addedBy: .owner).section, .look)
        XCTAssertEqual(CanvasItem(kind: .note, title: "a", group: "ideas").section, .work)
        XCTAssertEqual(CanvasItem(kind: .note, title: "a", group: "How it should look").section, .look)
        let c = Canvas(items: [CanvasItem(id: "1", kind: .picture, title: "Home", addedBy: .agent), CanvasItem(id: "2", kind: .note, title: "Old"),
                               CanvasItem(id: "3", kind: .picture, title: "Table", addedBy: .agent), CanvasItem(id: "4", kind: .link, title: "New")])
        XCTAssertEqual(c.things(in: .screen).map(\.id), ["1", "3"], "in the order they were built")
        XCTAssertEqual(c.things(in: .work).map(\.id), ["4", "2"], "the newest first")
    }

    func testTheAppsLineSurvivesSaving() throws {
        let c = Canvas(items: [CanvasItem(kind: .note, title: "a")], about: "Scores for a club.")
        let back = try JSONCoding.decoder.decode(Canvas.self, from: try JSONCoding.encoder.encode(c))
        XCTAssertEqual(back.about, "Scores for a club.")
        XCTAssertNil(try JSONCoding.decoder.decode(Canvas.self, from: Data(#"{"items":[]}"#.utf8)).about)
    }

    func testNamesLeaveOutEndings() {
        XCTAssertEqual(CanvasItem(kind: .picture, title: "Club badge.png").name, "Club badge")
        XCTAssertEqual(CanvasItem(kind: .picture, title: "Version 2.0").name, "Version 2.0")
        XCTAssertEqual(CanvasItem(kind: .pdf, title: "Fixtures 2027.pdf").name, "Fixtures 2027")
        XCTAssertEqual(CanvasItem(kind: .ipa, title: "Club.ipa").name, "Club.ipa")
        let pdf = CanvasItem(kind: .pdf, title: "Fixtures.pdf", assetRef: "1")
        XCTAssertEqual(pdf.title(renamedTo: "Games"), "Games.pdf")
        XCTAssertEqual(pdf.title(renamedTo: "Games.PDF"), "Games.PDF")
        XCTAssertEqual(CanvasItem(kind: .note, title: "Rules").title(renamedTo: "New rules"), "New rules")
        XCTAssertEqual(CanvasItem(kind: .picture, title: "Home / start").fileName, "Home - start.jpg")
        XCTAssertEqual(CanvasItem(kind: .link, title: "x", url: "https://www.example.com/a?b").site, "example.com")
        XCTAssertNil(CanvasItem(kind: .link, title: "x").site)
    }

    func testAStepFindsWhatItAdded() {
        let c = Canvas(items: [CanvasItem(id: "1", kind: .picture, title: "Scoreboard", addedBy: .agent)])
        func step(_ t: String?, name: String = "canvas_add", ok: Bool = true) -> ChatStep { ChatStep(kind: "tool", name: name, ok: ok, target: t) }
        XCTAssertEqual(c.added(by: step("Scoreboard"))?.id, "1")
        XCTAssertEqual(c.added(by: step("scoreboard.png"))?.id, "1")
        XCTAssertNil(c.added(by: step("League table")), "never a card for something that isn't there")
        XCTAssertNil(c.added(by: step("Scoreboard", ok: false)))
        XCTAssertNil(c.added(by: step("Scoreboard", name: "canvas_open")))
        XCTAssertNil(c.added(by: step(nil)))
    }

    func testHowFarAlong() {
        func plan(_ s: [MilestoneStatus]) -> Roadmap {
            Roadmap(milestones: s.enumerated().map { i, st in var m = Milestone(position: i, title: "Step \(i + 1)", description: ""); m.status = st; return m })
        }
        XCTAssertNil(Canvas.standing(plan([])))
        XCTAssertEqual(Canvas.standing(plan([.done, .done, .inProgress, .pending])), "2 of 4 steps are done. “Step 3” is being built.")
        XCTAssertEqual(Canvas.standing(plan([.pending, .pending])), "The plan has 2 steps.")
        XCTAssertEqual(Canvas.standing(plan([.inProgress])), "The plan has one step. “Step 1” is being built.")
        XCTAssertEqual(Canvas.standing(plan([.done, .done])), "Every step of the plan is done.")
    }

    func testWhatTheOwnerSaysAboutOneThing() throws {
        let item = CanvasItem(id: "1a2b3c4d-0000", kind: .picture, title: "Table (new) “A”.png")
        let sent = CanvasNote.message(about: item, "Make the points bigger.\nAnd green.")
        XCTAssertTrue(sent.hasPrefix("On the Canvas: “Table (new) “A”” (1a2b3c4d)\n"))
        let back = try XCTUnwrap(CanvasNote.parse(sent))
        XCTAssertEqual([back.name, back.id, back.words], ["Table (new) “A”", "1a2b3c4d", "Make the points bigger.\nAnd green."])
        XCTAssertNil(CanvasNote.parse("Put it on the Canvas: “Table” (now)"))
        XCTAssertNil(CanvasNote.parse("On the Canvas: “half"))
    }

    func testAVeryLongNoteStaysReasonable() {
        let r = CanvasWall.places([.note(String(repeating: "Every match counts. ", count: 400))], width: 374)
        XCTAssertEqual(r[0], CGRect(x: 0, y: 0, width: 374, height: 300))
    }

    func testAddingTwiceIsOnceAndTheSameFileIsANewVersion() {
        var c = Canvas()
        let photo = CanvasItem(id: "a", kind: .picture, title: "Photo", assetRef: "1")
        XCTAssertEqual(c.put(photo), "a")
        XCTAssertEqual(c.put(photo), "a")
        XCTAssertEqual(c.items.count, 1)
        XCTAssertEqual(c.freeTitle("Photo"), "Photo 2")
        XCTAssertEqual(c.freeTitle("Note"), "Note")
        XCTAssertEqual(c.put(CanvasItem(id: "b", kind: .pdf, title: "Games.pdf", assetRef: "2")), "b")
        XCTAssertEqual(c.put(CanvasItem(id: "c", kind: .pdf, title: "Games.pdf", assetRef: "3")), "b")
        XCTAssertEqual(c.items.last?.versions, ["2"])
        XCTAssertEqual(c.put(CanvasItem(id: "d", kind: .link, title: "Games.pdf", assetRef: "4", url: "https://example.com")), "d", "a link is never a version of a file")
    }

    func testAWebAddressIsALinkAndTheRestIsANote() {
        for s in ["example.com", " https://www.example.com/a?b=c ", "league.example.co.uk/table", "HTTP://example.com:8080/x", "bücher.de"] { XCTAssertNotNil(LinkPage.address(in: s), s) }
        for s in ["", "A win is 3 points.", "Version 1.2", "1.2", "see example.com", "example.com is nice", "readme", "https://", "10.0.0.1"] { XCTAssertNil(LinkPage.address(in: s), s) }
        XCTAssertEqual(LinkPage.address(in: "example.com")?.absoluteString, "https://example.com")
    }

    func testWhatAPageSaysAboutItself() {
        let page = URL(string: "https://league.example.com/table/2027")!
        let a = LinkPage.read("""
        <html><head><title>Home | Site</title><meta property="og:title" content="Town &amp; Country
          Five-a-side"><meta content='/share.png?a=1&amp;b=2' property='og:image'></head>
        """, at: page)
        XCTAssertEqual(a.title, "Town & Country Five-a-side")
        XCTAssertEqual(a.picture?.absoluteString, "https://league.example.com/share.png?a=1&b=2")
        let b = LinkPage.read("<head><title lang=en> The  table </title></head>", at: page)
        XCTAssertEqual(b.title, "The table")
        XCTAssertNil(b.picture)
        XCTAssertNil(LinkPage.read("<p>nothing</p>", at: page).title)
    }
}
