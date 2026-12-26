import XCTest

/// Photographs every main screen in Light and Dark using demo data (rule 49).
/// CI passes SCREENSHOT_DIR; the simulator can write straight to the Mac's disk.
final class ScreenshotTests: XCTestCase {
    let screens: [(name: String, args: [String])] = [
        ("01-sign-in", ["-phase", "signIn"]),
        ("02-keys", ["-phase", "keys"]),
        ("03-signed-in-problem", ["-phase", "signedInProblem"]),
        ("04-hard-limits", ["-phase", "limits"]),
        ("62-sign-in-again", ["-phase", "signInAgain"]),
        ("63-storage-missing", ["-phase", "storageMissing"]),
        ("64-storage-moved", ["-phase", "storageElsewhere"]),
        ("65-github", ["-screen", "settings-github"]),
        ("66-sign-in-ended", ["-screen", "settings-sign-in-ended"]),
        ("05-home", ["-screen", "home"]),
        ("06-workspace-chat", ["-screen", "workspace"]),
        ("07-milestone-chat", ["-screen", "workspace-milestone"]),
        ("09-workspace-preview", ["-screen", "workspace-preview"]),
        ("10-workspace-canvas", ["-screen", "workspace-canvas"]),
        ("11-roadmap", ["-screen", "roadmap"]),
        ("12-settings", ["-screen", "settings"]),
        ("14-import", ["-screen", "home-import"]),
        ("61-import-github-repos", ["-screen", "home-import-github"]),
        ("15-skill-picker", ["-screen", "workspace-skills"]),
        ("16-project-skills", ["-screen", "workspace-project-skills"]),
        ("17-new-chat", ["-screen", "new-chat"]),
        ("18-integrations", ["-screen", "integrations"]),
        ("19-files", ["-screen", "workspace-files"]),
        ("20-context-meter", ["-screen", "workspace-context"]),
        ("21-composer-photos", ["-screen", "workspace-photos"]),
        ("22-model-picker", ["-screen", "workspace-models"]),
        ("23-new-milestone", ["-screen", "roadmap-new"]),
        ("24-continued-chat", ["-screen", "workspace-continued"]),
        ("25-markup", ["-screen", "workspace-markup"]),
        ("26-point-change", ["-screen", "workspace-point"]),
        ("28-add-skill", ["-screen", "integrations-add-skill"]),
        ("29-phone-calendar", ["-screen", "integrations-phone"]),
        ("30-key-expiring", ["-screen", "home-key-expiring"]),
        ("31-rules", ["-screen", "workspace-rules"]),
        ("32-roadmap-broken", ["-screen", "roadmap-broken"]),
        ("33-phone-contacts", ["-screen", "integrations-phone-contacts"]),
        ("34-phone-location", ["-screen", "integrations-phone-location"]),
        ("35-copy-to-rocket", ["-screen", "copy-to-rocket"]),
        ("36-skill-search", ["-screen", "integrations-skill-search"]),
        ("37-canvas-board", ["-screen", "workspace-canvas-board"]),
        ("38-home-large-text", ["-screen", "home", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]),
        ("39-helpers", ["-screen", "workspace-helpers"]),
        ("40-watch-sites", ["-screen", "workspace-watch"]),
        ("41-thinking-effort", ["-screen", "workspace-effort"]),
        ("42-chat-error", ["-screen", "workspace-bc-failed"]),
        ("43-chat-tools", ["-screen", "workspace-chat-tools"]),
        ("44-context-window", ["-screen", "workspace-context-detail"]),
        ("45-plan-mode", ["-screen", "workspace-plan"]),
        ("46-steering", ["-screen", "workspace-steer"]),
        ("47-run-alerts", ["-screen", "workspace-run-alerts"]),
        ("48-home-certificate", ["-screen", "home-cert-expiring"]),
        ("49-home-credit-low", ["-screen", "home-e2b-low"]),
        ("50-backup-ai", ["-screen", "settings-connections"]),
        ("51-skill-from-chat", ["-screen", "workspace-skill-draft"]),
        ("52-delete-all", ["-screen", "settings-delete-all"]),
        ("53-history", ["-screen", "workspace-history"]),
        ("54-problems", ["-screen", "workspace-problems"]),
        ("55-file-editor", ["-screen", "workspace-file-edit"]),
        ("56-allowances", ["-screen", "settings-allowances"]),
        ("58-quick-checklist", ["-screen", "workspace-quick-list"]),
        ("60-model-menu", ["-screen", "workspace-model-menu"]),
        ("67-apps", ["-screen", "apps"]),
        ("68-fuel", ["-screen", "home-fuel"]),
        ("69-app-sheet", ["-screen", "workspace-app-sheet"]),
        ("70-appearance", ["-screen", "settings-appearance"]),
        ("71-storage", ["-screen", "settings-storage"]),
        ("72-ai-services", ["-screen", "settings-keys"]),
        ("77-ai-service", ["-screen", "settings-ai-service"]),
        ("74-skills", ["-screen", "settings-skills"]),
        ("75-this-iphone", ["-screen", "settings-phone"]),
        ("76-build-computer", ["-screen", "settings-computer"]),
        ("80-canvas-open", ["-screen", "canvas-open"]),
        ("81-canvas-draw", ["-screen", "canvas-draw"]),
        ("82-canvas-note", ["-screen", "canvas-note"]),
        ("83-canvas-chat", ["-screen", "canvas-chat"]),
        ("84-canvas-empty", ["-screen", "canvas-empty"]),
        ("85-canvas-write", ["-screen", "canvas-write"]),
        ("86-canvas-large-text", ["-screen", "workspace-canvas-board", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]),
        ("73-chat-large-text", ["-screen", "workspace", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]),
    ]

    override func setUp() { continueAfterFailure = true }

    /// Setup couldn't finish: the screen says so with Try again, never the Welcome screen.
    func testSignedInProblemIsNotWelcome() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-phase", "signedInProblem"]
        app.launch()
        XCTAssertTrue(app.buttons["tryAgain"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["problemTitle"].exists)
        XCTAssertFalse(app.buttons["Continue with GitHub"].exists)
        app.terminate()
    }

    /// The storage isn't where it was: there's a way to find it, and an empty one is never made without asking.
    func testMissingStorageOffersAWayBack() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-phase", "storageElsewhere"]
        app.launch()
        XCTAssertTrue(app.buttons["useStorage"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["tryAgain"].exists)
        app.buttons["startEmpty"].tap()
        XCTAssertTrue(app.buttons["Start empty"].waitForExistence(timeout: 5))
        app.terminate()
    }

    /// Build this plan belongs to a reply that holds a plan, and "Worked for" opens only when there is something in it.
    func testOnlyARealPlanCanBeBuilt() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-appearance", "dark", "-screen", "workspace-plan"]
        app.launch()
        XCTAssertTrue(app.buttons["implementPlan"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons.matching(identifier: "implementPlan").count, 1)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Plan, Ready")).count, 1)
        XCTAssertTrue(app.staticTexts["Your Plan tab has all five steps now."].exists)
    }

    /// A short sheet meets the bottom and both sides of the screen, and every way out of it works more than once.
    func testShortSheetsMeetTheEdgesAndClose() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-appearance", "dark", "-screen", "settings-ai-service"]
        app.launch()
        // The sheet's own frame is the whole screen here, so where the card is comes from its X and from the picture.
        let card = app.descendants(matching: .any)["shortSheet"].firstMatch, x = card.buttons["Close"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        sleep(1)
        XCTAssertGreaterThan(x.frame.minY, app.frame.height * 0.3, "It's a short one")
        let picture = XCUIScreen.main.screenshot().image, sheet = colour(picture, 0.02, 0.97)
        for (u, v) in [(0.004, 0.998), (0.5, 0.998), (0.996, 0.998), (0.004, 0.8), (0.996, 0.8)] {
            XCTAssertEqual(colour(picture, u, v), sheet, "Something shows beside or under the sheet at \(u), \(v)")
        }
        let gone = { (how: String) in XCTAssertTrue(card.waitForNonExistence(timeout: 5), "\(how) left its X at \(x.exists ? "\(x.frame)" : "nowhere")") }
        let again = {
            app.buttons.matching(NSPredicate(format: "label CONTAINS 'Vilao AI'")).firstMatch.tap()
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            sleep(1)
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap(); gone("A tap above"); again()
        // A small pull springs back, also one that starts on a button, and doesn't press it.
        let button = x.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        button.press(forDuration: 0.05, thenDragTo: button.withOffset(CGVector(dx: 0, dy: 40)), withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        XCTAssertTrue(card.exists)
        let top = button.withOffset(CGVector(dx: 150, dy: 0))
        top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 330))); gone("A pull down"); again()
        x.tap(); gone("The X"); again()
        x.tap(); gone("The X, once more")
        app.terminate()

        // One with the keyboard up, that closes itself after saving.
        app.launchArguments = ["-demo", "-appearance", "light", "-screen", "roadmap-new"]
        app.launch()
        let name = card.textFields["What to build"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        let tip = app.buttons["Continue"].firstMatch // the keyboard's own first-time tip
        if tip.waitForExistence(timeout: 2) { tip.tap() }
        name.tap()
        name.typeText("Season table")
        card.buttons["Save"].firstMatch.tap(); gone("Save")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Season table'")).firstMatch.waitForExistence(timeout: 5))
        app.terminate()
    }

    /// The drawer with your apps opens, and a tap beside it closes it. Closed, nothing of it covers the screen.
    func testTheDrawerOpensAndCloses() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-appearance", "dark", "-screen", "workspace-canvas"]
        app.launch()
        let menu = app.buttons["Your apps"].firstMatch, beside = app.buttons["Close your apps"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        XCTAssertFalse(beside.exists)
        for _ in 0..<2 {
            menu.tap()
            XCTAssertTrue(beside.waitForExistence(timeout: 3))
            sleep(1)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            XCTAssertTrue(beside.waitForNonExistence(timeout: 3))
        }
        XCTAssertTrue(menu.isHittable)
        app.terminate()
    }

    /// Open a screen from the Canvas, draw on it, send it: the drawing and the words are in the chat. A note lands on the
    /// wall, and what Rocket put on the Canvas opens from the chat too.
    func testDrawOnTheCanvasAndSendIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-appearance", "dark", "-screen", "workspace-canvas"]
        app.launch()
        let tile = app.buttons["Scoreboard"].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: tile)
        if XCTWaiter().wait(for: [ready], timeout: 6) != .completed {
            let spot = CGPoint(x: tile.frame.midX, y: tile.frame.midY)
            let there = app.descendants(matching: .any).allElementsBoundByIndex.filter { $0.frame.contains(spot) }
            XCTFail("Something covers the screen's picture: " + there.map { "\($0.elementType.rawValue) “\($0.label)” \($0.identifier) \($0.frame)" }.joined(separator: " | "))
        }
        tile.tap()
        let picture = app.descendants(matching: .any)["canvasPicture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 5))
        sleep(3) // it grows, and shows once that it can be drawn on
        let from = picture.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        from.press(forDuration: 0.05, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4)))
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForNonExistence(timeout: 3))
        from.press(forDuration: 0.05, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4)))
        let words = app.descendants(matching: .any)["chatField"].firstMatch
        words.tap()
        words.typeText("Make this bigger")
        app.buttons["Send"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["sentPhotos"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Make this bigger"].exists)

        app.buttons["Canvas"].firstMatch.tap()
        app.buttons["canvasAdd"].firstMatch.tap()
        app.buttons["Note or link"].firstMatch.tap()
        let box = app.descendants(matching: .any)["canvasWords"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        box.typeText("Everyone gets a shirt number")
        app.buttons["Put it on the Canvas"].tap()
        XCTAssertTrue(app.buttons["Note: Everyone gets a shirt number"].waitForExistence(timeout: 5))
        app.terminate()

        app.launchArguments = ["-demo", "-appearance", "dark", "-screen", "canvas-chat"]
        app.launch()
        let card = app.buttons["canvasCard"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(picture.waitForExistence(timeout: 5))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(picture.waitForNonExistence(timeout: 5))
        XCTAssertTrue(card.isHittable)
    }

    /// The colour at a place in the picture, from 0 to 1 across and down.
    private func colour(_ picture: UIImage, _ u: Double, _ v: Double) -> [UInt8] {
        guard let whole = picture.cgImage,
              let dot = whole.cropping(to: CGRect(x: (Double(whole.width - 1) * u).rounded(), y: (Double(whole.height - 1) * v).rounded(), width: 1, height: 1)) else { return [] }
        var rgba = [UInt8](repeating: 0, count: 4)
        rgba.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(dot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return rgba
    }

    func testPhotographEveryScreen() throws {
        let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory() + "rocket-shots"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for mode in ["light", "dark"] {
            for s in screens {
                let app = XCUIApplication()
                app.launchArguments = ["-demo", "-appearance", mode] + s.args
                app.launch()
                XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
                sleep(4)
                let shot = XCUIScreen.main.screenshot()
                let path = "\(dir)/\(s.name)-\(mode).png"
                try shot.pngRepresentation.write(to: URL(fileURLWithPath: path))
                let a = XCTAttachment(screenshot: shot)
                a.name = "\(s.name)-\(mode)"
                a.lifetime = .keepAlways
                add(a)
                app.terminate()
            }
        }
    }

    /// The chat must not move by itself: scroll up, wait, and check every message kept its place.
    func testChatStaysStillAfterScrollingUp() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-appearance", "dark", "-screen", "workspace-continued"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        sleep(4)
        app.scrollViews.firstMatch.swipeDown()
        sleep(1)
        func frames() -> [CGRect] { app.staticTexts.allElementsBoundByIndex.map { $0.frame } }
        let before = frames()
        sleep(2)
        let after = frames()
        XCTAssertFalse(before.isEmpty)
        XCTAssertEqual(before, after, "The chat moved on its own while idle")
    }
}
