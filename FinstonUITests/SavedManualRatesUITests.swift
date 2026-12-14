import XCTest

final class SavedManualRatesUITests: XCTestCase {
    func testLegacyRateCanBeCopiedToTheConfirmedMonthWithoutReplacingAnotherRate() throws {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "legacy-manual-rate"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let previous = app.buttons["history-previous-month"]
        let purchase = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "Legacy rate purchase")).firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        previous.tap()
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        XCTAssertTrue(purchase.label.contains("Rate unavailable"), purchase.label)

        app.tabBars.buttons["Settings"].tap()
        app.buttons["Exchange rates"].tap()
        let savedRates = app.buttons["saved-manual-rates"]
        for _ in 0..<3 where !savedRates.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(savedRates.isHittable)
        savedRates.tap()

        let original = app.buttons["saved-manual-rate-0006-03-THB-USD"]
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        XCTAssertTrue(original.label.contains("0.032"), original.label)
        original.tap()
        let apply = app.buttons["apply-saved-manual-rate"]
        let confirm = app.buttons["confirm-saved-manual-rate"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let conflict = app.alerts.staticTexts["This month already has a different manual rate for this currency pair."]
        XCTAssertTrue(conflict.waitForExistence(timeout: 5))
        app.alerts.buttons["Done"].tap()

        let datePicker = app.datePickers.firstMatch
        datePicker.tap()
        let previousCalendarMonth = app.buttons["DatePicker.PreviousMonth"]
        XCTAssertTrue(previousCalendarMonth.waitForExistence(timeout: 5))
        previousCalendarMonth.tap()
        let calendar = Calendar.current
        let currentStart = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now)?.start)
        let previousStart = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: currentStart))
        let english = Locale(identifier: "en_US")
        let dayLabel = previousStart.formatted(.dateTime.month(.wide).day().locale(english))
        let day = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", dayLabel)).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        if previousCalendarMonth.exists {
            app.navigationBars["Copy rate to month"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(previousCalendarMonth.waitForNonExistence(timeout: 5))
        apply.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let monthLabel = previousStart.formatted(.dateTime.month(.wide).year().locale(english))
        XCTAssertTrue(app.staticTexts["Copy this rate to \(monthLabel)? The original will be kept."].exists)
        confirm.tap()
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved-manual-rate-")).count, 3)

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        XCTAssertTrue(purchase.label.contains("48.00"), purchase.label)
        app.terminate()
        app.launch()
        previous.tap()
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        XCTAssertTrue(purchase.label.contains("48.00"), purchase.label)
    }
}
