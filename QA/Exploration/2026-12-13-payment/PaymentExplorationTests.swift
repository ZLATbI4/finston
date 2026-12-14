import XCTest

final class PaymentExplorationTests: XCTestCase {
    func testArchive() {
        draft()
        select("Bank card")
        app.buttons["expense-save"].tap()
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Payment methods"].tap()
        app.buttons["Bank card"].swipeLeft()
        app.buttons["Remove"].tap()
        app.buttons["Archive"].tap()
        XCTAssertTrue(app.buttons["Restore"].firstMatch.waitForExistence(timeout: 5))
        app.tabBars.buttons["History"].tap()
        row.tap()
        XCTAssertEqual(payment.label, "Payment method, Bank card")
        app.buttons["Cancel"].tap()
        draft()
        capture("Fallback")
        XCTAssertEqual(payment.label, "Payment method, Cash")
        payment.tap()
        XCTAssertTrue(app.buttons["Unspecified"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Bank card"].exists)
        app.buttons["Cash"].tap()
        app.buttons["Cancel"].tap()
        app.tabBars.buttons["Settings"].tap()
        if !app.buttons["Restore"].exists { app.buttons["Payment methods"].tap() }
        app.buttons["Restore"].tap()
        XCTAssertTrue(app.buttons["Bank card"].waitForExistence(timeout: 5))
        app.tabBars.buttons["History"].tap()
        draft()
        XCTAssertEqual(payment.label, "Payment method, Bank card")
    }
    let app = XCUIApplication()
    var payment: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Payment")).firstMatch
    }

    override func setUp() {
        continueAfterFailure = false
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    func draft() {
        app.buttons["add-expense"].tap()
        let done = app.buttons["expense-dismiss-keyboard"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        app.textFields["expense-amount"].typeText("23")
        done.tap()
        XCTAssertTrue(payment.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    func select(_ name: String) {
        payment.tap()
        app.buttons[name].tap()
        XCTAssertTrue(payment.wait(for: \.label, toEqual: "Payment method, " + name, timeout: 5))
    }

    func capture(_ name: String) {
        print("OBS", name, payment.label)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testClearedPaymentAfterEdit() {
        draft()
        select("Unspecified")
        app.buttons["expense-save"].tap()
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        draft()
        XCTAssertEqual(payment.label, "Payment method, Unspecified")
        app.buttons["Cancel"].tap()
        row.tap()
        XCTAssertEqual(payment.label, "Payment method, Unspecified")
        select("Bank card")
        app.buttons["expense-save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        draft()
        capture("After edit")
        XCTAssertEqual(payment.label, "Payment method, Unspecified")
    }


    func testRoundTrip() {
        draft()
        for name in ["Unspecified"] {
            select(name)
            capture("Before " + name)
            for type in ["Income", "Expense"] {
                app.buttons["entry-operation-type"].tap()
                app.buttons[type].firstMatch.tap()
                XCTAssertTrue(payment.wait(for: \.isHittable, toEqual: true, timeout: 5))
                capture(type + " " + name)
            }
        }
        app.buttons["expense-save"].tap()
        app.buttons["expense-row"].firstMatch.tap()
        capture("Saved")
        XCTAssertEqual(payment.label, "Payment method, Unspecified")
    }
}
