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
        app.buttons["Privacy & Permissions"].tap()
        let memoryToggle = app.switches["Enable local memory"]
        XCTAssertTrue(memoryToggle.waitForExistence(timeout: 5))
        if (memoryToggle.value as? String) != "1" { memoryToggle.tap() }
        XCTAssertEqual(memoryToggle.value as? String, "1")

        app.buttons["Done"].tap()
        app.buttons["Open Chyren menu"].tap()
        app.buttons["Memory & Ledger"].tap()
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
        XCTAssertTrue(app.staticTexts["Round six purge fixture"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        app.buttons["Open Chyren menu"].tap()
        app.buttons["Privacy & Permissions"].tap()
        let disable = app.switches["Enable local memory"]
        XCTAssertTrue(disable.waitForExistence(timeout: 5))
        if (disable.value as? String) == "1" { disable.tap() }
        XCTAssertEqual(disable.value as? String, "0")
        XCTAssertEqual(app.staticTexts["memory-entry-count"].label, "Saved memory entries: 0")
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
        XCTAssertEqual(app.buttons["Done"].exists, true)
        app.buttons["Done"].tap()
        app.buttons["Open Chyren menu"].tap()
        app.buttons["Privacy & Permissions"].tap()
        XCTAssertEqual(app.staticTexts["pending-report-count"].label, "Pending local report drafts: 1")
        XCTAssertEqual(app.staticTexts["local-block-count"].label, "Locally blocked conversations: 1")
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
