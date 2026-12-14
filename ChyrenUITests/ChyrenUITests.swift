import XCTest
import Foundation

final class ChyrenUITests: XCTestCase {
    private func launch(_ arguments: [String] = ["--ui-testing"]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func element(labelContains fragment: String, in app: XCUIApplication) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS %@", fragment)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// Taps a switch until its accessibility value reaches `target`, trying the
    /// control's center first and then row-area points around it. The Form row
    /// toggles the switch natively, so a tap beside the control is still a real
    /// user path. Still fails the test if no tap flips the value.
    private func flipSwitch(_ element: XCUIElement, in app: XCUIApplication, to target: String, timeout: TimeInterval = 8) {
        let frame = element.frame
        var points = [
            CGPoint(x: frame.midX, y: frame.midY),
            CGPoint(x: frame.midX - frame.width * 0.75, y: frame.midY),
            CGPoint(x: frame.maxX - 30, y: frame.midY),
            CGPoint(x: frame.minX - 30, y: frame.midY)
        ]
        points = points.filter { $0.x > 0 && $0.y > 0 }
        let base = element.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let deadline = Date().addingTimeInterval(timeout)
        var attempt = 0
        while Date() < deadline {
            if (element.value as? String) == target { return }
            let point = points[attempt % points.count]
            base.withOffset(CGVector(dx: point.x - frame.minX, dy: point.y - frame.minY)).tap()
            attempt += 1
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        }
    }

    func testLaunchIsAvatarFirstAndPrimaryControlsAreAccessible() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Chyren"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Type instead"].exists)
        XCTAssertTrue(app.buttons["Open Chyren menu"].exists)
    }

    func testTypedChatUsesDeterministicMockGateway() {
        let app = launch()
        let typeButton = app.buttons["Type instead"]
        XCTAssertTrue(typeButton.waitForExistence(timeout: 10))
        typeButton.tap()
        let field = app.textFields["Write a message…"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Round six typed-chat smoke test")
        let send = app.buttons["Send message"]
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertTrue(element(labelContains: "Mocked Chyren reply.", in: app).waitForExistence(timeout: 10))
    }

    func testMemoryOptInThenOptOutPurgesSavedNote() {
        let app = launch()
        app.buttons["Open Chyren menu"].tap()
        XCTAssertTrue(app.navigationBars["Menu"].waitForExistence(timeout: 5))
        let privacyMenuItem = app.buttons["Privacy & Permissions"]
        XCTAssertTrue(privacyMenuItem.waitForExistence(timeout: 5))
        privacyMenuItem.tap()
        XCTAssertTrue(app.navigationBars["Privacy & Permissions"].waitForExistence(timeout: 5))
        let memoryToggle = app.switches["local-memory-toggle"]
        XCTAssertTrue(memoryToggle.waitForExistence(timeout: 5))
        flipSwitch(memoryToggle, in: app, to: "1")
        XCTAssertEqual(memoryToggle.value as? String, "1")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Open Chyren menu"].waitForExistence(timeout: 5))
        app.buttons["Open Chyren menu"].tap()
        XCTAssertTrue(app.navigationBars["Menu"].waitForExistence(timeout: 5))
        let memoryMenuItem = app.buttons["Memory & Ledger"]
        XCTAssertTrue(memoryMenuItem.waitForExistence(timeout: 5))
        memoryMenuItem.tap()
        XCTAssertTrue(app.navigationBars["Memory & Ledger"].waitForExistence(timeout: 5))
        let add = app.buttons["Add a memory note"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Round six purge fixture")
        let editor = app.textViews["memory-content"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("This test note must be purged when memory is disabled.")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Memory & Ledger"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Round six purge fixture"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        XCTAssertTrue(app.buttons["Open Chyren menu"].waitForExistence(timeout: 5))
        app.buttons["Open Chyren menu"].tap()
        XCTAssertTrue(app.navigationBars["Menu"].waitForExistence(timeout: 5))
        let privacyMenuItemAfterSave = app.buttons["Privacy & Permissions"]
        XCTAssertTrue(privacyMenuItemAfterSave.waitForExistence(timeout: 5))
        privacyMenuItemAfterSave.tap()
        XCTAssertTrue(app.navigationBars["Privacy & Permissions"].waitForExistence(timeout: 5))
        let disable = app.switches["local-memory-toggle"]
        XCTAssertTrue(disable.waitForExistence(timeout: 5))
        flipSwitch(disable, in: app, to: "0")
        XCTAssertEqual(disable.value as? String, "0")
        let entryCount = app.descendants(matching: .any).matching(identifier: "memory-entry-count").firstMatch
        XCTAssertTrue(entryCount.waitForExistence(timeout: 5))
        XCTAssertEqual(entryCount.label, "Saved memory entries: 0")
    }

    func testReportAndLocalBlockControlsAreHonestAndUsable() {
        let app = launch()
        app.buttons["Type instead"].tap()
        let field = app.textFields["Write a message…"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Please create a deterministic test reply.")
        app.buttons["Send message"].tap()
        let reply = element(labelContains: "Mocked Chyren reply.", in: app)
        XCTAssertTrue(reply.waitForExistence(timeout: 10))

        reply.press(forDuration: 1.1)
        let report = app.buttons["Report this AI response"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        report.tap()
        let saveReport = app.buttons["Save report locally"]
        XCTAssertTrue(saveReport.waitForExistence(timeout: 5))
        saveReport.tap()

        reply.press(forDuration: 1.1)
        let block = app.buttons["Block this conversation locally"].firstMatch
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        block.tap()
        let confirm = app.buttons["Block this conversation locally"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "blocked locally")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send message"].isEnabled)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        let rootMenuButton = app.buttons["Open Chyren menu"]
        XCTAssertTrue(rootMenuButton.waitForExistence(timeout: 8))
        rootMenuButton.tap()
        XCTAssertTrue(app.navigationBars["Menu"].waitForExistence(timeout: 8))
        let privacyMenuItem = app.buttons["Privacy & Permissions"]
        XCTAssertTrue(privacyMenuItem.waitForExistence(timeout: 5))
        privacyMenuItem.tap()
        XCTAssertTrue(app.navigationBars["Privacy & Permissions"].waitForExistence(timeout: 8))
        let reportCount = app.descendants(matching: .any).matching(identifier: "pending-report-count").firstMatch
        let blockCount = app.descendants(matching: .any).matching(identifier: "local-block-count").firstMatch
        for _ in 0..<5 {
            if reportCount.exists && blockCount.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(reportCount.waitForExistence(timeout: 5))
        XCTAssertTrue(blockCount.waitForExistence(timeout: 5))
        XCTAssertEqual(reportCount.label, "Pending local report drafts: 1")
        XCTAssertEqual(blockCount.label, "Locally blocked conversations: 1")
    }

    func testUnconfiguredGatewayExplainsPairingAndKeepsTypedFallback() {
        let app = launch(["--ui-testing-unconfigured"])
        XCTAssertTrue(app.buttons["Pair device"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Type instead"].exists)
        app.buttons["Pair device"].tap()
        XCTAssertTrue(app.textFields["HTTPS gateway URL"].waitForExistence(timeout: 5))
    }

    func testAccessibilitySmokeForStatusNavigationAndChatFallback() {
        let app = launch()
        XCTAssertTrue(app.buttons["Open Chyren menu"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Type instead"].exists)
        XCTAssertTrue(element(labelContains: "Chyren status:", in: app).exists)
        app.buttons["Type instead"].tap()
        XCTAssertTrue(app.textFields["Write a message…"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Send message"].exists)
    }
}
