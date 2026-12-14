import XCTest

final class ImportMappingUITests: XCTestCase {
    private let workbook = "Finston Mapping QA"
    private let longName = "🧾 Мобильная связь и домашний интернет для загородного дома"

    private func openMapping(largeText: Bool = false) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        let russian = largeText
        app.launchArguments += ["-AppleLanguages", russian ? "(ru)" : "(en)", "-AppleLocale", russian ? "ru_RU" : "en_US"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        app.tabBars.buttons[russian ? "Настройки" : "Settings"].tap()
        let link = app.buttons[russian ? "Импорт данных" : "Import data"]
        reveal(link, in: app)
        link.tap()
        app.buttons["import-choose"].tap()
        let browser = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "Обзор"])).firstMatch
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", workbook)).firstMatch
        if !file.waitForExistence(timeout: 2), browser.exists { browser.tap() }
        let onDevice = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "На\u{00A0}iPhone", "На iPhone", "На моём iPhone", "На моем iPhone"])).firstMatch
        if !file.waitForExistence(timeout: 1) {
            if !onDevice.exists, app.navigationBars.buttons.firstMatch.exists {
                app.navigationBars.buttons.firstMatch.tap()
            }
            if onDevice.waitForExistence(timeout: 2) { onDevice.tap() }
        }
        let foundWorkbook = file.waitForExistence(timeout: 4)
        if !foundWorkbook {
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Document picker"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        try XCTSkipUnless(foundWorkbook, "Stage the synthetic mapping workbook in Files as described in QA/README.md.")
        file.tap()
        let mapping = app.buttons["import-category-mapping"]
        XCTAssertTrue(app.buttons["import-confirm"].waitForExistence(timeout: 8))
        reveal(mapping, in: app)
        mapping.tap()
        return app
    }

    private func reveal(_ item: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 where !item.isHittable { app.swipeUp() }
        XCTAssertTrue(item.isHittable, item.description)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testExplicitChildDestinationSurvivesParentChangeAndImports() throws {
        let app = try openMapping()
        let lower = app.buttons["import-parent-expense-food"]
        XCTAssertTrue((lower.value as? String)?.contains("🍜 Food") == true)
        let typo = app.buttons["import-parent-expense-Fodo"]
        XCTAssertTrue((typo.value as? String)?.contains("Create") == true)
        typo.tap()
        XCTAssertTrue(app.staticTexts["Suggested matches"].firstMatch.waitForExistence(timeout: 4))
        app.buttons["🍜 Food"].tap()
        XCTAssertTrue((typo.value as? String)?.contains("🍜 Food") == true)
        let expand = app.buttons["import-expand-expense-Food"]
        reveal(expand, in: app)
        expand.tap()
        let delivery = app.buttons["import-child-expense-Food-Delivery"]
        reveal(delivery, in: app)
        delivery.tap()
        app.buttons["Category"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("Transport")
        app.buttons["🚗 Transport"].tap()
        app.buttons["Subcategory"].tap()
        app.buttons["🚕 Taxi"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue((delivery.value as? String)?.contains("Taxi") == true)
        let parent = app.buttons["import-parent-expense-Food"]
        parent.tap()
        app.buttons["🩺 Health"].tap()
        XCTAssertTrue((delivery.value as? String)?.contains("Transport") == true)
        let groceries = app.buttons["import-child-expense-Food-Groceries"]
        XCTAssertFalse((groceries.value as? String ?? "").contains("Create"))
        XCTAssertTrue((groceries.value as? String ?? "").contains("Health"))
        XCTAssertTrue(app.staticTexts["To another category: 8"].exists)
        attach(app, "Explicit child destination")
        app.navigationBars["Map categories"].buttons.firstMatch.tap()
        app.buttons["import-confirm"].tap()
        let result = app.staticTexts["import-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        XCTAssertTrue(result.label.contains("47"))
        app.tabBars.buttons["History"].tap()
        app.buttons["history-selected-month"].tap()
        let year = app.buttons["history-month-year"]
        if !(year.value as? String ?? "").contains("2026") {
            year.tap()
            app.buttons["2026"].firstMatch.tap()
        }
        app.buttons.matching(identifier: "history-month-option")
            .matching(NSPredicate(format: "label == %@", "December")).firstMatch.tap()
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.waitForExistence(timeout: 5))
    }

    func testBlankWorkbookChildCanMapToExistingGroceriesWithoutCreatingSourceCategory() throws {
        let app = try openMapping()
        app.buttons["import-expand-expense-A"].tap()
        let emptyChild = app.buttons["import-child-expense-A-"]
        emptyChild.tap()
        app.buttons["Category"].tap()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("Food")
        app.buttons["🍜 Food"].tap()
        app.buttons["Subcategory"].tap()
        app.buttons["🥦 Groceries"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue((emptyChild.value as? String)?.contains("Groceries") == true)
        XCTAssertFalse((app.buttons["import-parent-expense-A"].value as? String ?? "").contains("Create"))
        app.navigationBars["Map categories"].buttons.firstMatch.tap()
        app.buttons["import-confirm"].tap()
        XCTAssertTrue(app.staticTexts["import-result"].waitForExistence(timeout: 8))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Categories"].tap()
        XCTAssertTrue(app.buttons["🍜 Food"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["🔵 A"].exists)
        app.buttons["🍜 Food"].tap()
        XCTAssertEqual(app.buttons["🥦 Groceries"].value as? String, "Transactions: 31")
    }

    func testShortAndLongMappingLabelsAtMaximumTextSize() throws {
        let app = try openMapping(largeText: true)
        let short = app.buttons["import-parent-expense-A"]
        reveal(short, in: app)
        attach(app, "Short mapping at maximum text size")
        let long = app.buttons["import-parent-expense-" + longName]
        reveal(long, in: app)
        XCTAssertGreaterThanOrEqual(long.frame.height, 44)
        XCTAssertTrue((long.value as? String)?.contains("загородного дома") == true)
        attach(app, "Long mapping at maximum text size")
    }
}
