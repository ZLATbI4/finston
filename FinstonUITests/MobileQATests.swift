import XCTest

final class MobileQATests: XCTestCase {
    func testHistorySwipeRevealsDeleteAndRequiresConfirmation() {
        let app = testApp()
        app.launch()
        addExpense("13", to: app)
        addExpense("7", to: app)

        let rows = app.buttons.matching(identifier: "expense-row")
        let removed = rows.matching(NSPredicate(format: "label CONTAINS %@", "7.00")).firstMatch
        let remaining = rows.matching(NSPredicate(format: "label CONTAINS %@", "13.00")).firstMatch
        let swipeAction = app.buttons["history-swipe-delete"]
        let prompt = app.staticTexts["Delete expense?"]
        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch

        XCTAssertTrue(removed.waitForExistence(timeout: 5))
        removed.swipeLeft()
        XCTAssertTrue(swipeAction.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(swipeAction.frame.height, 44)
        XCTAssertFalse(prompt.exists)
        XCTAssertEqual(rows.count, 2)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "History swipe reveals Delete"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        swipeAction.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(removed.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(summary.label.contains("20.00"), summary.label)

        removed.swipeLeft()
        XCTAssertTrue(swipeAction.waitForExistence(timeout: 5))
        swipeAction.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(removed.waitForNonExistence(timeout: 5))
        XCTAssertTrue(remaining.exists)
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(summary.label.contains("13.00"), summary.label)

        app.terminate()
        app.launch()
        XCTAssertTrue(remaining.waitForExistence(timeout: 5))
        XCTAssertFalse(removed.exists)
        remaining.tap()
        XCTAssertTrue(app.buttons["expense-save"].waitForExistence(timeout: 5))
    }

    func testSavingIncomeKeepsAllAndSwitchesAConflictingHistoryType() {
        let app = testApp()
        app.launch()
        addExpense("13", to: app)
        let add = app.buttons["add-expense"]
        let rows = app.buttons.matching(identifier: "expense-row")
        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch

        func addIncome(_ value: String) {
            add.tap()
            let type = app.buttons["entry-operation-type"]
            XCTAssertTrue(type.waitForExistence(timeout: 5))
            type.tap()
            app.buttons["Income"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["New Income"].waitForExistence(timeout: 5))
            let amount = app.textFields["expense-amount"]
            amount.tap()
            amount.typeText(value)
            app.buttons["expense-save"].tap()
            XCTAssertTrue(summary.waitForExistence(timeout: 5))
        }

        addIncome("50")
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows.firstMatch.label.contains("+") && rows.firstMatch.label.contains("50.00"), rows.firstMatch.label)
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("−"), rows.element(boundBy: 1).label)
        XCTAssertTrue(summary.label.contains("37.00"), summary.label)

        app.buttons["Filters"].tap()
        app.buttons["history-operation-type"].tap()
        app.buttons["Expenses"].firstMatch.tap()
        app.navigationBars["Filters"].buttons["Done"].tap()
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("13.00"))

        addIncome("25")
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows.firstMatch.label.contains("25.00"))
        XCTAssertTrue(summary.label.contains("75.00"), summary.label)
        XCTAssertFalse(summary.label.contains("Difference"), summary.label)

        app.tabBars.buttons["Analytics"].tap()
        let analyticsTotal = app.staticTexts["analytics-total"]
        XCTAssertTrue(analyticsTotal.waitForExistence(timeout: 5))
        XCTAssertTrue(analyticsTotal.label.contains("13.00"), analyticsTotal.label)
        app.navigationBars.buttons["Income"].firstMatch.tap()
        XCTAssertTrue(analyticsTotal.label.contains("75.00"), analyticsTotal.label)
        app.tabBars.buttons["History"].tap()
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(summary.label.contains("75.00"), summary.label)
    }

    func testAccessibleHistoryAndExpenseControls() throws {
        let app = testApp()
        app.launch()

        let add = app.buttons["add-expense"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.label, "Add expense")
        XCTAssertGreaterThanOrEqual(add.frame.width, 56)
        XCTAssertGreaterThanOrEqual(add.frame.height, 56)
        let month = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(month.label.contains("Expenses"))
        XCTAssertTrue(month.label.contains("0.00"))
        try app.performAccessibilityAudit(for: .sufficientElementDescription)

        add.tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertEqual(amount.label, "Amount")
        XCTAssertEqual(app.descendants(matching: .any)["expense-note"].firstMatch.label, "Note")
        XCTAssertTrue(app.buttons["expense-save"].exists)
        XCTAssertFalse(app.buttons["expense-save"].isEnabled)
    }

    func testCurrencyListsUseWorldOrderWithoutHistory() {
        let app = testApp()
        app.launch()
        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["USD", "EUR", "JPY", "GBP", "CNY"], in: app)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Currency flags in the new expense picker"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let search = searchField("currency-search-field", in: app)
        search.tap()
        search.typeText("XOF")
        let xof = currencyRow("XOF", in: app)
        XCTAssertTrue(xof.waitForExistence(timeout: 5))
        XCTAssertEqual(currencyOptions(in: app).count, 1)
        let globe = XCTAttachment(screenshot: app.screenshot())
        globe.name = "Globe for a shared currency in the new expense picker"
        globe.lifetime = .keepAlways
        add(globe)
        xof.tap()
        let selected = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Currency, XOF")).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
    }

    func testCurrencyPickerAppearanceInSettingsAndExpenseEntry() {
        checkCurrencyPickerAppearance(preference: "dark", name: "dark appearance")
    }

    func testCurrencyPickerAppearanceInPurple() {
        checkCurrencyPickerAppearance(preference: "dracula", name: "Purple")
    }

    private func checkCurrencyPickerAppearance(preference: String, name: String) {
        let app = testApp()
        app.launchArguments += ["-appearancePreference", preference]
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()

        let reportTitle = "Report currency"
        app.tabBars.buttons["Settings"].tap()
        openCurrencyPicker(in: app, label: reportTitle)
        assertCurrencyOrder(["USD", "EUR"], in: app)
        captureCurrencyPicker(in: app, name: "Settings currency picker in " + name)
        app.navigationBars.buttons["Settings"].tap()

        app.tabBars.buttons["History"].tap()
        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["THB", "USD"], in: app)
        captureCurrencyPicker(in: app, name: "Expense currency picker in " + name)
        currencyRow("THB", in: app).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Currency, THB")).firstMatch
            .waitForExistence(timeout: 5))
    }

    private func captureCurrencyPicker(in app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testAWithdrawnCurrencyRemainsOnExistingEntriesButIsAbsentFromNewEntry() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "legacy-currency"
        app.launch()

        let existing = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(existing.waitForExistence(timeout: 5))
        XCTAssertTrue(existing.label.contains("BGN"), existing.label)
        existing.tap()
        openCurrencyPicker(in: app, label: "Currency")
        XCTAssertTrue(currencyRow("BGN", in: app).exists)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Cancel"].tap()

        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["USD", "EUR", "JPY"], in: app)
        let search = searchField("currency-search-field", in: app)
        search.tap()
        search.typeText("BGN")
        XCTAssertTrue(currencyOptions(in: app).allElementsBoundByIndex.isEmpty)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "IDR")
        XCTAssertTrue(currencyRow("IDR", in: app).waitForExistence(timeout: 5))
    }

    func testNewExpensePrioritizesUsedCurrencies() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()

        app.tabBars.buttons["Settings"].tap()
        openCurrencyPicker(in: app, label: "Report currency")
        assertCurrencyOrder(["USD", "EUR", "JPY", "GBP", "CNY"], in: app)
        app.navigationBars.buttons["Settings"].tap()

        app.tabBars.buttons["History"].tap()
        app.buttons["add-expense"].tap()
        let currency = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Currency,")).firstMatch
        XCTAssertTrue(currency.waitForExistence(timeout: 5))
        XCTAssertTrue(currency.label.hasPrefix("Currency, THB"), currency.label)
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["THB", "USD"], in: app)
        currencyRow("EUR", in: app).tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("13")
        app.buttons["expense-save"].tap()

        let saved = app.buttons.matching(identifier: "expense-row").matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "EUR", "13.00")
        ).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        let add = app.buttons["add-expense"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(currency.waitForExistence(timeout: 5))
        XCTAssertTrue(currency.label.hasPrefix("Currency, EUR"), currency.label)
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["EUR", "THB", "USD"], in: app)
        currencyRow("JPY", in: app).tap()
        app.buttons["Cancel"].tap()

        app.buttons["history-previous-month"].tap()
        for note in ["First purchase", "Second purchase"] {
            let original = app.buttons.matching(identifier: "expense-row")
                .matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
            XCTAssertTrue(original.waitForExistence(timeout: 5))
            original.tap()
            openCurrencyPicker(in: app, label: "Currency")
            currencyRow("USD", in: app).tap()
            app.buttons["expense-save"].tap()
            XCTAssertTrue(original.waitForExistence(timeout: 5))
        }

        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["EUR", "USD", "JPY"], in: app)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Cancel"].tap()

        app.buttons["history-next-month"].tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.swipeLeft()
        let delete = app.buttons["history-swipe-delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        XCTAssertTrue(app.staticTexts["Delete expense?"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(saved.waitForNonExistence(timeout: 5))
        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")
        assertCurrencyOrder(["EUR", "USD", "JPY"], in: app)
    }

    func testPaymentSelectionSurvivesOperationTypeChanges() {
        let app = testApp()
        app.launch()
        let payment = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Payment")).firstMatch
        let amount = app.textFields["expense-amount"]

        func checkPayment(_ name: String) {
            XCTAssertTrue(payment.wait(for: \.label, toEqual: "Payment method, " + name, timeout: 5))
        }

        func switchTo(_ type: String, expecting name: String) {
            app.buttons["entry-operation-type"].tap()
            app.buttons[type].firstMatch.tap()
            checkPayment(name)
        }

        app.buttons["add-expense"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        amount.typeText("23")
        app.buttons["expense-dismiss-keyboard"].tap()
        checkPayment("Cash")
        switchTo("Income", expecting: "Unspecified")
        switchTo("Expense", expecting: "Cash")

        for name in ["Bank card", "Unspecified"] {
            payment.tap()
            app.buttons[name].tap()
            checkPayment(name)
            switchTo("Income", expecting: name)
            switchTo("Expense", expecting: name)
        }
        XCTAssertEqual(amount.value as? String, "23")
        app.buttons["expense-save"].tap()
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        checkPayment("Unspecified")
    }

    func testNewExpenseFocusesAmountAndRemembersPayment() {
        let app = testApp()
        app.launch()
        let add = app.buttons["add-expense"]
        let amount = app.textFields["expense-amount"]
        let payment = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Payment")).firstMatch
        let save = app.buttons["expense-save"]
        let done = app.buttons["expense-dismiss-keyboard"]

        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        amount.typeText("14.5")
        XCTAssertEqual(amount.value as? String, "14.5")
        done.tap()
        XCTAssertTrue(payment.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(payment.label, "Payment method, Cash")
        payment.tap()
        app.buttons["Bank card"].tap()
        save.tap()

        let saved = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.tap()
        XCTAssertTrue(payment.waitForExistence(timeout: 5))
        XCTAssertEqual(payment.label, "Payment method, Bank card")
        app.buttons["Cancel"].tap()
        app.terminate()
        app.launch()
        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(payment.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(payment.label, "Payment method, Bank card")
        payment.tap()
        app.buttons["Cash"].tap()
        app.buttons["Cancel"].tap()
        add.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertEqual(payment.label, "Payment method, Bank card")
    }

    func testCurrencySearchStaysAboveResultsWhileTypingAndScrolling() {
        let app = testApp()
        app.launch()
        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")

        let search = searchField("currency-search-field", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let initialFrame = search.frame
        XCTAssertLessThan(initialFrame.midY, app.frame.height / 3)
        search.tap()
        search.typeText("zzz")
        XCTAssertEqual(currencyOptions(in: app).count, 0)
        XCTAssertEqual(search.frame.minY, initialFrame.minY, accuracy: 2, "Opening the keyboard and showing no matches should keep the field in place")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "thb")
        let baht = currencyRow("THB", in: app)
        XCTAssertTrue(baht.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(search.frame.maxY, baht.frame.minY)
        XCTAssertEqual(search.frame.minY, initialFrame.minY, accuracy: 2)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.53))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.31))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(search.isHittable)
        XCTAssertEqual(search.frame.minY, initialFrame.minY, accuracy: 2)
    }

    func testHistorySearchDismissesKeyboardWhenTappingOutside() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()
        app.buttons["history-previous-month"].tap()

        let keyboard = app.keyboards.firstMatch
        let search = app.textFields["history-search-field"]
        app.buttons["history-search"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        app.descendants(matching: .any)["history-month-total"].firstMatch.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["add-expense"].exists)

        search.tap()
        search.typeText("Second purchase")
        let results = app.buttons.matching(identifier: "expense-row")
        let row = results.firstMatch
        XCTAssertEqual(results.count, 1)
        XCTAssertTrue(row.label.contains("Second purchase"))
        let spaceBelowRow = keyboard.frame.minY - row.frame.maxY
        XCTAssertGreaterThan(spaceBelowRow, 0)
        let blankArea = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: app.frame.midX, dy: row.frame.maxY + spaceBelowRow / 2)
        )
        blankArea.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        XCTAssertEqual(search.value as? String, "Second purchase")
        XCTAssertEqual(results.count, 1)

        search.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["expense-save"].waitForExistence(timeout: 5))
    }

    func testHistorySearchKeepsSummaryAndFieldStable() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()
        app.buttons["history-previous-month"].tap()

        let total = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        let initialTotalFrame = total.frame
        let initialTotalLabel = total.label
        let selectedMonth = app.buttons["history-selected-month"]
        let initialMonth = selectedMonth.label
        app.buttons["history-search"].tap()
        let search = searchField("history-search-field", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let close = app.buttons["history-search-field-close"]
        XCTAssertTrue(close.isHittable)
        XCTAssertEqual(close.label, "Close search")
        let focusedFrame = search.frame
        let openTotalFrame = total.frame
        XCTAssertLessThan(focusedFrame.maxY, selectedMonth.frame.minY)
        XCTAssertGreaterThan(openTotalFrame.minY, initialTotalFrame.minY)
        search.tap()
        search.typeText("zzz")
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 0)
        XCTAssertEqual(total.label, initialTotalLabel, "No matches should keep the last visible month's total")
        XCTAssertEqual(total.frame.minY, openTotalFrame.minY, accuracy: 2)
        XCTAssertEqual(search.frame.minY, focusedFrame.minY, accuracy: 2)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "Second purchase")
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 1)
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.label.contains("Second purchase"))
        XCTAssertEqual(total.frame.minY, openTotalFrame.minY, accuracy: 2)
        XCTAssertEqual(search.frame.minY, focusedFrame.minY, accuracy: 2)
        close.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        XCTAssertEqual(selectedMonth.label, initialMonth)
        XCTAssertEqual(total.frame.minY, initialTotalFrame.minY, accuracy: 2)
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 4)

        app.buttons["history-search"].tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, search.placeholderValue)
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
    }

    func testHistorySearchClosesAtMaximumTextSizeInRussian() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["history-search"].tap()
        let search = app.textFields["history-search-field"]
        let close = app.buttons["history-search-field-close"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(close.isHittable)
        XCTAssertEqual(close.label, "Закрыть поиск")
        XCTAssertGreaterThanOrEqual(close.frame.width, 44)
        XCTAssertLessThan(search.frame.maxY, app.buttons["history-selected-month"].frame.minY)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Top History search at maximum text size in Russian"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        close.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
    }

    private func searchField(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.textFields[identifier]
    }

    func testCurrencySearchFindsNamesAndSavesTheSelectedCurrency() {
        let app = testApp()
        app.launch()
        app.buttons["add-expense"].tap()
        openCurrencyPicker(in: app, label: "Currency")

        let search = searchField("currency-search-field", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("zzz")
        XCTAssertEqual(currencyOptions(in: app).count, 0)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
        search.typeText("baht")
        let result = currencyRow("THB", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(currencyOptions(in: app).count, 1)
        result.tap()

        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("112")
        app.buttons["expense-save"].tap()
        let saved = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.label.contains("THB") && saved.label.contains("112.00"), saved.label)
    }

    func testConverterStartsInReportingCurrencyAndKeepsRowsWithMissingQuotes() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "converter"
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        searchCurrency("THB", under: "Report currency", in: app)
        app.tabBars.buttons["Converter"].tap()

        let thb = app.buttons["converter-row-THB"]
        let usd = app.buttons["converter-row-USD"]
        let eur = app.buttons["converter-row-EUR"]
        XCTAssertTrue(thb.waitForExistence(timeout: 5))
        XCTAssertEqual(thb.value as? String, "100.00")
        XCTAssertTrue(thb.frame.minY < usd.frame.minY && usd.frame.minY < eur.frame.minY)

        app.buttons["Add currency"].tap()
        let search = app.textFields["currency-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("xof")
        currencyRow("XOF", in: app).tap()
        let missing = app.buttons["converter-row-XOF"]
        XCTAssertTrue(missing.waitForExistence(timeout: 5))
        XCTAssertEqual(missing.value as? String, "Rate unavailable")
        XCTAssertEqual(usd.value as? String, "2.86")
    }

    func testConverterSelectsFirstAmountWhileQuotesLoad() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "converter-cold-rates"
        app.launch()
        let tab = app.tabBars.buttons["Converter"]
        tab.tap()

        let usd = app.buttons["converter-row-USD"]
        let eur = app.buttons["converter-row-EUR"]
        XCTAssertTrue(usd.waitForExistence(timeout: 5))
        XCTAssertEqual(usd.value as? String, "100.00")
        XCTAssertEqual(eur.value as? String, "Rate unavailable")
        let amount = app.descendants(matching: .any)["converter-amount"]
        let keypad = app.descendants(matching: .any)["converter-keypad"]
        XCTAssertFalse(amount.exists)
        usd.tap()

        let done = app.buttons["converter-dismiss-keyboard"]
        XCTAssertTrue(keypad.waitForExistence(timeout: 5))
        XCTAssertTrue(done.isHittable)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertLessThanOrEqual(done.frame.maxY, app.buttons["converter-key-1"].frame.minY)
        XCTAssertEqual(amount.value as? String, "100.00")
        app.buttons["converter-key-5"].tap()
        XCTAssertEqual(amount.value as? String, "5")
        XCTAssertEqual(eur.value as? String, "Rate unavailable")
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "4.00"), object: eur)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 15), .completed)
        XCTAssertEqual(amount.value as? String, "5")
        XCTAssertTrue(keypad.exists)
        done.tap()
        XCTAssertTrue(keypad.waitForNonExistence(timeout: 5))
        XCTAssertEqual(usd.value as? String, "5.00")

        usd.tap()
        XCTAssertTrue(keypad.waitForExistence(timeout: 5))
        app.buttons["converter-key-5"].tap()
        XCTAssertEqual(amount.value as? String, "5")
        done.tap()
        XCTAssertTrue(keypad.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Refresh rates"].wait(for: \.isEnabled, toEqual: true, timeout: 5))

        app.terminate()
        app.launch()
        tab.tap()
        XCTAssertTrue(eur.waitForExistence(timeout: 5))
        XCTAssertEqual(usd.value as? String, "5.00")
        XCTAssertEqual(eur.value as? String, "4.00")
    }

    func testConverterKeypadUsesLocalizedDecimalAndBackspace() {
        let app = testApp(language: "en", locale: "de_DE")
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "converter"
        app.launch()
        app.tabBars.buttons["Converter"].tap()
        let usd = app.buttons["converter-row-USD"]
        XCTAssertTrue(usd.waitForExistence(timeout: 5))
        usd.tap()

        let amount = app.descendants(matching: .any)["converter-amount"]
        let decimal = app.buttons["converter-key-decimal"]
        XCTAssertTrue(decimal.waitForExistence(timeout: 5))
        XCTAssertEqual(decimal.label, ",")
        app.buttons["converter-key-delete"].tap()
        decimal.tap()
        app.buttons["converter-key-5"].tap()
        decimal.tap()
        app.buttons["converter-key-2"].tap()
        XCTAssertEqual(amount.value as? String, "0,52")
        app.buttons["converter-key-delete"].tap()
        XCTAssertEqual(amount.value as? String, "0,5")
        XCTAssertEqual(app.buttons["converter-row-EUR"].value as? String, "0,40")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        app.buttons["converter-dismiss-keyboard"].tap()
        XCTAssertEqual(usd.value as? String, "0,50")

        usd.tap()
        let copy = app.buttons["Copy"]
        amount.press(forDuration: 0.8)
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        app.buttons["converter-row-EUR"].tap()
        let paste = app.buttons["Paste"]
        amount.press(forDuration: 0.8)
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        XCTAssertEqual(amount.value as? String, "0,50")

        app.typeKey("7", modifierFlags: [])
        XCTAssertEqual(amount.value as? String, "0,507")
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        app.buttons["converter-dismiss-keyboard"].tap()
        XCTAssertEqual(app.buttons["converter-row-EUR"].value as? String, "0,51")
    }

    func testConverterScrollsToTheNinthCurrencyAboveTheTabBar() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "converter-long"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let tabBar = app.tabBars.firstMatch
        tabBar.buttons["Converter"].tap()

        let first = app.buttons["converter-row-USD"]
        let last = app.buttons["converter-row-THB"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertFalse(last.exists && last.isHittable)
        // Start the drag inside a currency row to exercise scroll and reorder arbitration.
        for _ in 0..<6 {
            if last.exists && last.isHittable && last.frame.maxY < tabBar.frame.minY { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThan(last.frame.maxY, tabBar.frame.minY)
        last.tap()
        let amount = app.descendants(matching: .any)["converter-amount"]
        let keypad = app.descendants(matching: .any)["converter-keypad"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(keypad.waitForExistence(timeout: 5))
        XCTAssertTrue(amount.isHittable)
        XCTAssertLessThanOrEqual(amount.frame.maxY, keypad.frame.minY)
        let done = app.buttons["converter-dismiss-keyboard"]
        XCTAssertTrue(done.isHittable)
        XCTAssertLessThanOrEqual(done.frame.maxY, app.buttons["converter-key-1"].frame.minY)
        done.tap()
        XCTAssertTrue(keypad.waitForNonExistence(timeout: 5))
    }

    func testConverterRecalculatesReordersAndRestoresFavorites() {
        let app = testApp()
        app.launchArguments += ["-appearancePreference", "dracula"]
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "converter"
        app.launch()
        let tab = app.tabBars.buttons["Converter"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
        let usd = app.buttons["converter-row-USD"]
        let eur = app.buttons["converter-row-EUR"]
        let jpy = app.buttons["converter-row-JPY"]
        XCTAssertTrue(usd.waitForExistence(timeout: 5))
        XCTAssertEqual(usd.value as? String, "100.00")
        XCTAssertEqual(eur.value as? String, "80.00")

        app.buttons["Add currency"].tap()
        let search = app.textFields["currency-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("jpy")
        currencyRow("JPY", in: app).tap()
        XCTAssertTrue(jpy.waitForExistence(timeout: 5))

        let keypad = app.descendants(matching: .any)["converter-keypad"]
        usd.tap()
        XCTAssertTrue(keypad.waitForExistence(timeout: 5))
        eur.tap()
        let amount = app.descendants(matching: .any)["converter-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        let done = app.buttons["converter-dismiss-keyboard"]
        XCTAssertTrue(keypad.exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Converter active currency in Purple"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        XCTAssertEqual(usd.value as? String, "100.00")
        for key in ["2", "0", "decimal", "0", "7"] {
            app.buttons["converter-key-\(key)"].tap()
        }
        XCTAssertEqual(usd.value as? String, "25.09")
        XCTAssertEqual(jpy.value as? String, "3,763")
        done.tap()
        XCTAssertTrue(keypad.waitForNonExistence(timeout: 5))
        let source = jpy.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let target = usd.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        source.press(forDuration: 0.8, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.4)
        let reordered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            jpy.exists && usd.exists && jpy.frame.minY < usd.frame.minY
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [reordered], timeout: 5), .completed, "JPY should move above USD after saving the order")
        usd.swipeLeft(velocity: .fast)
        let delete = app.buttons["converter-delete-USD"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        XCTAssertTrue(usd.exists)
        delete.tap()
        XCTAssertTrue(usd.waitForNonExistence(timeout: 5))

        app.terminate()
        app.launch()
        tab.tap()
        XCTAssertTrue(jpy.waitForExistence(timeout: 5))
        XCTAssertTrue(jpy.frame.minY < eur.frame.minY)
        XCTAssertFalse(usd.exists)
        XCTAssertEqual(eur.value as? String, "20.07")
        XCTAssertEqual(jpy.value as? String, "3,763")
    }

    func testConverterKeepsAnEmptyPersonalListSeparateFromDemo() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "converter"
        app.launch()
        let converter = app.tabBars.buttons["Converter"]
        converter.tap()
        let euro = app.buttons["converter-row-EUR"]
        let dollar = app.buttons["converter-row-USD"]
        XCTAssertTrue(euro.waitForExistence(timeout: 5))
        for (code, row) in [("EUR", euro), ("USD", dollar)] {
            row.swipeLeft(velocity: .fast)
            let delete = app.buttons["converter-delete-\(code)"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            delete.tap()
            XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        }

        let add = app.buttons["Add currency"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        converter.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(euro.exists)
        XCTAssertFalse(dollar.exists)

        app.tabBars.buttons["History"].tap()
        app.buttons["try-demo-mode"].tap()
        let demo = app.switches["demo-mode"]
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        converter.tap()
        XCTAssertTrue(dollar.waitForExistence(timeout: 5))
        XCTAssertTrue(euro.exists)

        app.tabBars.buttons["Settings"].tap()
        for _ in 0..<3 where !demo.isHittable { app.swipeUp() }
        demo.switches.firstMatch.tap()
        converter.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(euro.exists)
        XCTAssertFalse(dollar.exists)
        add.tap()
        let search = app.textFields["currency-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("jpy")
        currencyRow("JPY", in: app).tap()
        XCTAssertTrue(app.buttons["converter-row-JPY"].waitForExistence(timeout: 5))
    }

    func testCurrencySearchWorksInReportingAndManualRates() {
        let app = testApp()
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        searchCurrency("JPY", under: "Report currency", in: app)

        app.buttons["Exchange rates"].tap()
        searchCurrency("EUR", under: "From currency", in: app)
        searchCurrency("GBP", under: "To currency", in: app)
        let source = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "From currency", "EUR")).firstMatch
        for _ in 0..<4 where !source.isHittable { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(source.isHittable)
    }

    private func searchCurrency(_ code: String, under label: String, in app: XCUIApplication) {
        openCurrencyPicker(in: app, label: label)
        let search = searchField("currency-search-field", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(code.lowercased())
        let result = currencyRow(code, in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(currencyOptions(in: app).count, 1)
        result.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        let selected = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", label, code)).firstMatch
        for _ in 0..<4 where !selected.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(selected.isHittable, label)
    }

    private func currencyRow(_ code: String, in app: XCUIApplication) -> XCUIElement {
        currencyOptions(in: app).matching(NSPredicate(format: "label BEGINSWITH %@", code + " ·")).firstMatch
    }

    private func openCurrencyPicker(in app: XCUIApplication, label: String) {
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        for _ in 0..<4 where !picker.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        XCTAssertTrue(currencyOptions(in: app).firstMatch.waitForExistence(timeout: 5))
    }

    private func currencyOptions(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label MATCHES %@", "[A-Z]{3} · .+"))
    }

    private func assertCurrencyOrder(_ expected: [String], in app: XCUIApplication) {
        let codes = currencyOptions(in: app).allElementsBoundByIndex.prefix(expected.count).map {
            String($0.label.prefix(3))
        }
        XCTAssertEqual(codes, expected)
    }

    func testFractionalCentRowsReconcileWithHistoryAndAnalytics() {
        let app = testApp()
        app.launch()
        addExpense("1.005", to: app)
        let rows = app.buttons.matching(identifier: "expense-row")
        let first = rows.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.label.contains("1.01"), first.label)
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        let month = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(day.label.contains("1.01"), day.label)
        XCTAssertTrue(month.label.contains("1.01"), month.label)
        first.tap()
        XCTAssertEqual(app.textFields["expense-amount"].value as? String, "1.005")
        app.buttons["Cancel"].tap()

        addExpense("1.015", to: app)
        XCTAssertTrue(rows.matching(NSPredicate(format: "label CONTAINS %@", "1.02")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(day.label.contains("2.03"), day.label)
        XCTAssertTrue(month.label.contains("2.03"), month.label)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Fractional-cent rows and totals"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        app.tabBars.buttons["Analytics"].tap()
        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("2.03"), total.label)
    }

    func testHistoryShowsDayAndMonthTotals() {
        let app = testApp()
        app.launch()
        addExpense("13", to: app)
        addExpense("7", to: app)

        let month = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertTrue(month.label.contains("20.00"))
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(day.label.contains("20.00"))
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 2)
    }

    func testHistoryMonthlyTotalFollowsTheCategoryFilter() {
        let app = testApp()
        app.launch()
        addExpense("13", to: app)
        app.buttons["add-expense"].tap()
        let category = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Category,")).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        app.buttons["👔 Clothing"].tap()
        XCTAssertTrue(app.buttons["Category, 👔 Clothing"].waitForExistence(timeout: 5))
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.wait(for: \.isHittable, toEqual: true, timeout: 5))
        amount.tap()
        amount.typeText("7")
        app.buttons["expense-save"].tap()

        let month = app.descendants(matching: .any)["history-month-total"].firstMatch
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        let rows = app.buttons.matching(identifier: "expense-row")
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertTrue(month.label.contains("20.00"), month.label)
        let filters = app.buttons["Filters"]
        filters.tap()
        category.tap()
        app.buttons["👔 Clothing"].tap()
        app.navigationBars["Filters"].buttons["Done"].tap()

        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Clothing"), rows.firstMatch.label)
        XCTAssertTrue(day.label.contains("7.00"), day.label)
        XCTAssertTrue(month.label.contains("7.00"), month.label)

        filters.tap()
        app.buttons["Clear filters"].tap()
        app.navigationBars["Filters"].buttons["Done"].tap()
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(day.label.contains("20.00"), day.label)
        XCTAssertTrue(month.label.contains("20.00"), month.label)
    }

    func testHistoryRowsShowReportCurrencyConversion() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()
        app.buttons["history-previous-month"].tap()

        let rows = app.buttons.matching(identifier: "expense-row")
        func row(_ note: String) -> XCUIElement {
            rows.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
        }
        let first = row("First purchase")
        let second = row("Second purchase")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.label.contains("60.00") && first.label.contains("1.80") && first.label.contains("USD"), first.label)
        XCTAssertTrue(second.label.contains("360.00") && second.label.contains("10.80") && second.label.contains("USD"), second.label)
        XCTAssertTrue(row("Same currency").label.contains("10.00"))
        XCTAssertFalse(row("Same currency").label.contains("Report amount"))
        XCTAssertTrue(row("Missing quote").label.contains("Rate unavailable"))
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        XCTAssertTrue(day.label.contains("22.60") && day.label.contains("partial"), day.label)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Original and converted expense amounts"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        app.tabBars.buttons["Settings"].tap()
        let reportCurrency = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Report currency")).firstMatch
        XCTAssertTrue(reportCurrency.waitForExistence(timeout: 5))
        reportCurrency.tap()
        let euro = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "EUR ·")).firstMatch
        for _ in 0..<10 where !euro.isHittable { app.swipeUp() }
        XCTAssertTrue(euro.isHittable)
        euro.tap()
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.label.contains("60.00") && first.label.contains("1.50") && first.label.contains("EUR"), first.label)
        XCTAssertTrue(second.label.contains("360.00") && second.label.contains("9.00") && second.label.contains("EUR"), second.label)
        XCTAssertTrue(day.label.contains("19.50") && day.label.contains("partial"), day.label)
    }

    func testHistoryRowConversionAtAccessibilityTextSize() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()
        app.buttons["history-previous-month"].tap()
        let row = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "First purchase")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("60,00") && row.label.contains("THB"), row.label)
        XCTAssertTrue(row.label.contains("Сумма в валюте отчёта") && row.label.contains("1,80") && row.label.contains("USD"), row.label)
        let month = app.buttons["history-selected-month"]
        let bottom = app.buttons["add-expense"].frame.minY
        let top = month.frame.maxY + 12
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: app.frame.midX, dy: bottom - 24))
        let end = origin.withOffset(CGVector(dx: app.frame.midX, dy: top + 16))
        for _ in 0..<6 where !row.isHittable || row.frame.maxY > bottom {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(row.isHittable)
        XCTAssertLessThanOrEqual(row.frame.maxY, bottom)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Russian converted amount at accessibility text size"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["history-search"].tap()
        XCTAssertTrue(searchField("history-search-field", in: app).waitForExistence(timeout: 5))
    }

    func testHistoryKeepsSavedConversionAfterChangingToTheBuddhistCalendar() {
        let app = testApp(locale: "en_US@calendar=gregorian")
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "history-row-conversion"
        app.launch()

        let previous = app.buttons["history-previous-month"]
        let month = app.buttons["history-selected-month"]
        let purchase = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "First purchase")).firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        previous.tap()
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        XCTAssertTrue(purchase.label.contains("1.80"), purchase.label)
        let gregorianTitle = month.label

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "EXPENSES_TEST_SEED")
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US@calendar=buddhist"]
        app.launch()
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        previous.tap()
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        XCTAssertNotEqual(month.label, gregorianTitle)
        XCTAssertTrue(purchase.label.contains("1.80") && purchase.label.contains("USD"), purchase.label)
    }

    func testHistoryMonthChangesFromHeaderAndPinnedDayFollowsScrolling() throws {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launch()

        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        let scroll = app.scrollViews.firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("36.00"))
        let dayOffset = day.frame.minY - summary.frame.maxY
        XCTAssertGreaterThanOrEqual(dayOffset, -1)
        XCTAssertGreaterThan(day.frame.width, app.frame.width * 0.8)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "history-day-total").count, 1)

        let calendar = Calendar.current
        let currentStart = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now)?.start)
        let previous = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: currentStart))
        let older = try XCTUnwrap(calendar.date(byAdding: .month, value: -3, to: currentStart))
        let empty = try XCTUnwrap(calendar.date(byAdding: .month, value: -2, to: currentStart))
        let style = Date.FormatStyle().month(.wide).year().locale(Locale(identifier: "en_US"))
        let selectedMonth = app.buttons["history-selected-month"]
        let previousButton = app.buttons["history-previous-month"]
        let nextButton = app.buttons["history-next-month"]

        for _ in 0..<5 { scroll.swipeUp(velocity: .fast) }
        XCTAssertEqual(selectedMonth.label, currentStart.formatted(style))
        XCTAssertTrue(summary.label.contains("36.00"), summary.label)
        XCTAssertTrue(previousButton.isHittable)
        previousButton.tap()
        XCTAssertEqual(selectedMonth.label, previous.formatted(style))
        XCTAssertTrue(summary.label.contains("54.00"), summary.label)
        XCTAssertTrue(day.label.contains(previous.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_US")))), day.label)
        XCTAssertEqual(day.frame.minY - summary.frame.maxY, dayOffset, accuracy: 2)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Historical month with pinned day surface"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        previousButton.tap()
        XCTAssertEqual(selectedMonth.label, empty.formatted(style))
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 0)
        previousButton.tap()
        XCTAssertEqual(selectedMonth.label, older.formatted(style))
        XCTAssertTrue(summary.label.contains("90.00"), summary.label)
        XCTAssertEqual(day.frame.minY - summary.frame.maxY, dayOffset, accuracy: 2)

        nextButton.tap()
        XCTAssertEqual(selectedMonth.label, empty.formatted(style))
        nextButton.tap()
        nextButton.tap()
        XCTAssertEqual(selectedMonth.label, currentStart.formatted(style))
        XCTAssertTrue(summary.label.contains("36.00"), summary.label)
        XCTAssertEqual(day.frame.minY - summary.frame.maxY, dayOffset, accuracy: 2)
    }

    func testHistoryJumpsToMonthAndReturnsToCurrentMonth() throws {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launch()

        let header = app.buttons["history-selected-month"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let initialTitle = header.label
        let calendar = Calendar.current
        let current = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now)?.start)
        let target = try XCTUnwrap(calendar.date(byAdding: .month, value: -3, to: current))
        let locale = Locale(identifier: "en_US")

        header.tap()
        let year = app.buttons["history-month-year"]
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        if !calendar.isDate(target, equalTo: current, toGranularity: .year) {
            year.tap()
            app.buttons[target.formatted(.dateTime.year().locale(locale))].firstMatch.tap()
        }
        let month = app.buttons.matching(identifier: "history-month-option")
            .matching(NSPredicate(format: "label == %@", target.formatted(.dateTime.month(.wide).locale(locale))))
            .firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        if !month.isHittable { app.swipeUp() }
        month.tap()
        let currentMonth = app.buttons["history-current-month"]
        XCTAssertTrue(currentMonth.waitForNonExistence(timeout: 5))
        XCTAssertEqual(header.label, target.formatted(.dateTime.month(.wide).year().locale(locale)))
        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(summary.label.contains("90.00"), summary.label)

        header.tap()
        XCTAssertTrue(currentMonth.waitForExistence(timeout: 5))
        currentMonth.tap()
        XCTAssertTrue(currentMonth.waitForNonExistence(timeout: 5))
        XCTAssertEqual(header.label, initialTitle)
        XCTAssertTrue(summary.label.contains("36.00"), summary.label)
    }

    func testHistoryPinnedDayConsumesTapOverExpense() throws {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
        app.launch()

        let header = app.descendants(matching: .any)["history-day-total"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let initialDay = header.label
        let rows = app.buttons.matching(identifier: "expense-row")
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let x = app.frame.width * 0.55
        let startY = app.frame.height * 0.675
        var covered: CGRect?
        for travel in [110.0, 160.0, 125.0, 200.0] {
            origin.withOffset(CGVector(dx: x, dy: startY)).press(
                forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: startY - travel)),
                withVelocity: .slow, thenHoldForDuration: 0
            )
            guard header.label != initialDay else { continue }
            let frame = header.frame
            covered = rows.allElementsBoundByIndex.lazy.map { $0.frame.intersection(frame) }
                .first { !$0.isNull && $0.height >= 12 && $0.minX < x && x < $0.maxX }
            if covered != nil { break }
        }
        let overlap = try XCTUnwrap(covered, "Expected a row beneath the pinned summary")
        origin.withOffset(CGVector(dx: x, dy: overlap.midY)).tap()
        XCTAssertFalse(app.buttons["expense-save"].exists)
        XCTAssertTrue(header.exists)

        func exposedRow() -> XCUIElement? {
            rows.allElementsBoundByIndex.first {
                $0.isHittable && $0.frame.minY >= header.frame.maxY && $0.frame.maxY < app.frame.maxY - 110
            }
        }
        let oldLabel = try XCTUnwrap(exposedRow()).label
        let headerY = header.frame.midY
        origin.withOffset(CGVector(dx: x, dy: headerY)).press(
            forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: headerY + 260)),
            withVelocity: .slow, thenHoldForDuration: 0
        )
        let exposed = try XCTUnwrap(exposedRow())
        XCTAssertNotEqual(exposed.label, oldLabel, "A swipe starting on the summary should scroll History")
        exposed.tap()
        XCTAssertTrue(app.buttons["expense-save"].waitForExistence(timeout: 5))
    }

    func testHistoryRevealsFirstExpenseBelowPinnedDayAfterClearingSearch() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
        app.launch()

        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let oldTotal = summary.label
        app.buttons["history-search"].tap()
        let search = app.textFields["history-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("NO_MATCH_99999")
        XCTAssertTrue(app.buttons["history-empty-clear-search"].waitForExistence(timeout: 5))
        summary.tap()
        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.typeText("173")
        let save = app.buttons["expense-save"]
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        let saved = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "173")).firstMatch
        let header = app.descendants(matching: .any)["history-day-total"].firstMatch
        XCTAssertTrue(saved.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(header.exists)
        XCTAssertGreaterThanOrEqual(saved.frame.minY, header.frame.maxY - 1)
        XCTAssertNotEqual(summary.label, oldTotal)
    }

    func testHistoryEmptyResultsOfferSearchFilterAndTypeRecovery() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launch()
        let filters = app.buttons["history-filters"]
        let rows = app.buttons.matching(identifier: "expense-row")
        let done = app.navigationBars["Filters"].buttons["Done"]
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertNotEqual(filters.value as? String, "Filters active")

        filters.tap()
        app.buttons["Payment method, All"].tap()
        app.buttons["Cash"].firstMatch.tap()
        done.tap()
        let clearFilters = app.buttons["history-empty-clear-filters"]
        XCTAssertTrue(clearFilters.waitForExistence(timeout: 5))
        XCTAssertEqual(filters.value as? String, "Filters active")
        clearFilters.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertNotEqual(filters.value as? String, "Filters active")

        filters.tap()
        app.buttons["history-operation-type"].tap()
        app.buttons["Income"].firstMatch.tap()
        done.tap()
        let showAll = app.buttons["history-empty-show-all"]
        XCTAssertTrue(showAll.waitForExistence(timeout: 5))
        XCTAssertEqual(filters.value as? String, "Filters active")
        showAll.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))

        app.buttons["history-search"].tap()
        let search = searchField("history-search-field", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("unmatched fixture query")
        let clearSearch = app.buttons["history-empty-clear-search"]
        XCTAssertTrue(clearSearch.waitForExistence(timeout: 5))
        clearSearch.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(filters.value as? String, "Filters active")
    }

    func testHistoryMonthUsesRussianTitles() throws {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launch()
        let selected = app.buttons["history-selected-month"]
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        let calendar = Calendar.current
        let currentStart = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now)?.start)
        let previous = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: currentStart))
        let style = Date.FormatStyle().month(.wide).year().locale(Locale(identifier: "ru_RU"))
        XCTAssertEqual(selected.label, currentStart.formatted(style))
        app.buttons["history-previous-month"].tap()
        XCTAssertEqual(selected.label, previous.formatted(style))
    }

    func testHistoryMonthPickerAtMaximumRussianTextSize() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()

        let header = app.buttons["history-selected-month"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let currentTitle = header.label
        app.buttons["history-previous-month"].tap()
        let previousTitle = header.label
        XCTAssertNotEqual(previousTitle, currentTitle)
        header.tap()

        let currentMonth = app.buttons["history-current-month"]
        XCTAssertTrue(currentMonth.waitForExistence(timeout: 5))
        XCTAssertTrue(currentMonth.isHittable)
        XCTAssertEqual(currentMonth.label, "Текущий месяц")
        XCTAssertTrue(app.buttons["history-month-year"].isHittable)
        let cancel = app.navigationBars.buttons["Отмена"]
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(currentMonth.waitForNonExistence(timeout: 5))
        XCTAssertEqual(header.label, previousTitle)

        header.tap()
        XCTAssertTrue(currentMonth.waitForExistence(timeout: 5))
        currentMonth.tap()
        XCTAssertTrue(currentMonth.waitForNonExistence(timeout: 5))
        XCTAssertEqual(header.label, currentTitle)
    }

    func testHistoryCanReachAFutureDatedIncome() throws {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "future-dated-income"
        app.launch()

        let next = app.buttons["history-next-month"]
        let header = app.buttons["history-selected-month"]
        let futureIncome = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "Future QA income")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(next.isEnabled)
        XCTAssertFalse(futureIncome.exists)
        next.tap()
        let nextMonth = try XCTUnwrap(Calendar.current.dateInterval(of: .month, for: .now)?.end)
        XCTAssertEqual(header.label, nextMonth.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US"))))
        XCTAssertTrue(futureIncome.waitForExistence(timeout: 5))
        XCTAssertTrue(futureIncome.label.contains("123.45"))
        XCTAssertFalse(next.isEnabled)
    }

    func testHistoryRevealsAnOperationMovedToAnotherMonth() throws {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "backdated-reveal"
        app.launch()

        let header = app.buttons["history-selected-month"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let calendar = Calendar.current
        let current = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now)?.start)
        let previous = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: current))
        let monthFormat = Date.FormatStyle().month(.wide).year().locale(Locale(identifier: "en_US"))
        XCTAssertEqual(header.label, current.formatted(monthFormat))

        let row = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "20.00")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let save = app.buttons["expense-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let date = app.datePickers.firstMatch
        XCTAssertTrue(date.exists)
        date.tap()
        let previousCalendarMonth = app.buttons["DatePicker.PreviousMonth"]
        XCTAssertTrue(previousCalendarMonth.waitForExistence(timeout: 5), app.debugDescription)
        previousCalendarMonth.tap()
        let dateLabel = previous.formatted(.dateTime.month(.wide).day().locale(Locale(identifier: "en_US")))
        let day = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", dateLabel)).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5), app.debugDescription)
        day.tap()
        if previousCalendarMonth.exists {
            app.navigationBars["Edit expense"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(previousCalendarMonth.waitForNonExistence(timeout: 5))
        XCTAssertTrue(save.isHittable)
        save.tap()

        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        XCTAssertTrue(header.wait(for: \.label, toEqual: previous.formatted(monthFormat), timeout: 5))
        // The moved row is older than all 18 rows in the destination month.
        XCTAssertTrue(row.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["history-month-total"].firstMatch.label.contains("38.00"))
    }

    func testEditingAnOperationRetainsItsExactDecimalAmount() {
        let app = testApp()
        app.launch()
        let value = "1.123456789012345678901"
        let amount = app.textFields["expense-amount"]
        let save = app.buttons["expense-save"]
        let row = app.buttons.matching(identifier: "expense-row").firstMatch

        let add = app.buttons["add-expense"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText(value)
        XCTAssertEqual(amount.value as? String, value)
        save.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        row.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertEqual(amount.value as? String, value)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertEqual(amount.value as? String, value)
    }

    func testHistoryRowsRemainReadableAtMaximumTextSize() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "accessibility-history"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let month = app.buttons["history-selected-month"]
        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch
        let day = app.descendants(matching: .any)["history-inline-day-total"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(day.label.contains("Расходы"), day.label)
        XCTAssertTrue(day.label.contains("USD"), day.label)
        XCTAssertFalse(app.descendants(matching: .any)["history-day-total"].firstMatch.exists)
        let rows = app.buttons.matching(identifier: "expense-row")
        let bottom = app.buttons["add-expense"].frame.minY
        let top = month.frame.maxY + 12
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: app.frame.midX, dy: bottom - 24))
        let end = origin.withOffset(CGVector(dx: app.frame.midX, dy: top + 16))
        func hasReadableRow() -> Bool {
            return rows.allElementsBoundByIndex.contains {
                $0.isHittable && $0.frame.minY >= top - 1 && $0.frame.maxY <= bottom + 1
            }
        }
        for _ in 0..<4 where !hasReadableRow() {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(hasReadableRow())
        XCTAssertTrue(month.isHittable)
        XCTAssertTrue(!summary.exists || summary.frame.maxY < top + 1)
        XCTAssertTrue(!day.exists || day.frame.minY < top)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Readable History rows at maximum text size"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testEditorSuggestsPreviouslySavedNotes() {
        let app = testApp()
        app.launch()
        let add = app.buttons["add-expense"]
        let amount = app.textFields["expense-amount"]
        let note = app.descendants(matching: .any)["expense-note"].firstMatch
        let done = app.buttons["expense-dismiss-keyboard"]
        let save = app.buttons["expense-save"]
        let suggestions = app.buttons.matching(identifier: "expense-note-suggestion")

        func startExpense() {
            add.tap()
            XCTAssertTrue(amount.waitForExistence(timeout: 5))
            amount.tap()
            amount.typeText("13")
            done.tap()
            app.swipeUp()
            note.tap()
        }

        startExpense()
        XCTAssertEqual(suggestions.count, 0)
        note.typeText("Train ticket")
        save.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        startExpense()
        XCTAssertTrue(suggestions["Train ticket"].waitForExistence(timeout: 5))
        note.typeText("Airport coffee")
        XCTAssertEqual(suggestions.count, 0)
        XCTAssertLessThanOrEqual(note.frame.maxY, done.frame.minY)
        save.tap()

        app.terminate()
        app.launch()
        startExpense()
        XCTAssertTrue(suggestions["Train ticket"].waitForExistence(timeout: 5))
        XCTAssertEqual(suggestions.firstMatch.label, "Airport coffee")
        note.typeText("TICKET")
        XCTAssertEqual(suggestions.count, 1)
        let match = suggestions["Train ticket"]
        XCTAssertTrue(match.wait(for: \.isHittable, toEqual: true, timeout: 5))
        match.tap()
        XCTAssertEqual(note.value as? String, "Train ticket")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(suggestions.count, 0)
        save.tap()
        let savedNoteRows = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "Train ticket"))
        XCTAssertTrue(savedNoteRows.element(boundBy: 1).waitForExistence(timeout: 5))
    }

    func testEditorKeepsNoteSuggestionsAndDoneAboveKeyboard() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "future-dated-income"
        app.launchArguments += ["-appearancePreference", "dracula"]
        app.launch()
        let expense = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        expense.tap()

        let note = app.descendants(matching: .any)["expense-note"].firstMatch
        let done = app.buttons["expense-dismiss-keyboard"]
        let suggestion = app.buttons.matching(identifier: "expense-note-suggestion")["Future QA income"]
        let keyboard = app.keyboards.firstMatch
        for _ in 0..<3 where !note.isHittable { app.swipeUp() }
        note.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        note.typeText("z")
        XCTAssertTrue(suggestion.waitForNonExistence(timeout: 5))
        note.typeText(XCUIKeyboardKey.delete.rawValue + "QA")
        XCTAssertEqual(note.value as? String, "QA")
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        XCTAssertTrue(suggestion.isHittable)
        XCTAssertTrue(done.isHittable)
        XCTAssertFalse(suggestion.frame.intersects(done.frame))
        XCTAssertEqual(suggestion.frame.midY, done.frame.midY, accuracy: 2)
        XCTAssertLessThanOrEqual(max(suggestion.frame.maxY, done.frame.maxY), keyboard.frame.minY + 1)
        XCTAssertLessThanOrEqual(note.frame.maxY, suggestion.frame.minY)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Note suggestion and Done above the keyboard"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        done.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "QA")
        XCTAssertFalse(suggestion.exists)

        note.tap()
        XCTAssertTrue(suggestion.wait(for: \.isHittable, toEqual: true, timeout: 5))
        suggestion.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Future QA income")
    }

    func testEditorDismissesKeyboardWhenTappingOutside() {
        let app = testApp()
        app.launch()
        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        let note = app.descendants(matching: .any)["expense-note"].firstMatch
        let tags = app.textFields["expense-tags"]
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("19")
        XCTAssertTrue(keyboard.exists)

        // The form's margin beside Amount contains no control.
        amount.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: -20, dy: 12)).tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        XCTAssertEqual(amount.value as? String, "19")

        amount.tap()
        openCurrencyPicker(in: app, label: "Currency")
        XCTAssertTrue(app.navigationBars["Currency"].waitForExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        app.navigationBars["Currency"].buttons.firstMatch.tap()
        app.swipeUp()

        tags.tap()
        tags.typeText("travel")
        note.tap()
        note.typeText("Airport coffee")
        XCTAssertEqual(note.value as? String, "Airport coffee")
        XCTAssertEqual(tags.value as? String, "travel")
        note.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: -20, dy: 8)).tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Airport coffee")
    }

    func testHistorySearchesNotesAndTags() {
        let app = testApp()
        app.launch()
        addExpense("7", to: app)

        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("13")
        app.buttons["expense-dismiss-keyboard"].tap()
        let note = app.descendants(matching: .any)["expense-note"].firstMatch
        for _ in 0..<3 where !note.isHittable { app.swipeUp() }
        note.tap()
        note.typeText("Airport coffee")
        app.buttons["expense-dismiss-keyboard"].tap()
        let tags = app.textFields["expense-tags"]
        for _ in 0..<3 where !tags.isHittable { app.swipeUp() }
        XCTAssertEqual(tags.label, "Tags")
        tags.tap()
        tags.typeText("travel, breakfast")
        XCTAssertEqual(tags.label, "Tags")
        app.buttons["expense-save"].tap()

        app.buttons["history-search"].tap()
        let search = searchField("history-search-field", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("AIRPORT")
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 1)
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.label.contains("13.00"))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "#TRAVEL")
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 1)
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.label.contains("13.00"))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7))
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 2)
    }

    func testRussianExpenseAtLargeTextSize() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let addButton = app.buttons["add-expense"]
        XCTAssertEqual(addButton.label, "Добавить расход")
        XCTAssertGreaterThanOrEqual(addButton.frame.height, 56)
        addButton.tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        let heading = app.staticTexts["expense-editor-title"]
        XCTAssertTrue(heading.isHittable)
        XCTAssertEqual(heading.label, "Добавить расход")
        let headingScreenshot = XCTAttachment(screenshot: app.screenshot())
        headingScreenshot.name = "Russian editor heading at maximum Dynamic Type"
        headingScreenshot.lifetime = .keepAlways
        add(headingScreenshot)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        amount.typeText("13")
        app.buttons["expense-dismiss-keyboard"].tap()
        let note = app.descendants(matching: .any)["expense-note"].firstMatch
        for _ in 0..<4 {
            if note.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(note.isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Russian editor at the configured text size"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        for _ in 0..<4 {
            if amount.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(amount.isHittable)
        XCTAssertEqual(amount.value as? String, "13")
        app.buttons["expense-save"].tap()
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(heading.label, "Редактировать расход")
    }

    func testMoveUsedCategoryIntoNewSubcategory() {
        let app = testApp()
        app.launch()
        addExpense("13", to: app)
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Categories"].tap()
        let source = app.buttons["🍜 Food"]
        XCTAssertEqual(source.value as? String, "Transactions: 1")
        app.swipeUp()
        for _ in 0..<4 where !source.isHittable { app.swipeDown() }
        let rowFrame = source.frame
        source.swipeLeft()
        app.buttons["Remove"].tap()
        let move = app.buttons["Move transactions and delete"]
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        let archive = app.buttons["Archive"]
        XCTAssertTrue(archive.exists)
        let actions = move.frame.union(archive.frame)
        let gap = max(rowFrame.minY - actions.maxY, actions.minY - rowFrame.maxY)
        XCTAssertLessThan(gap, 100, "The action menu should be adjacent to the selected row")
        let dialog = XCTAttachment(screenshot: app.screenshot())
        dialog.name = "Removal menu anchored to selected category"
        dialog.lifetime = .keepAlways
        add(dialog)
        move.tap()
        app.buttons["move-picker-category"].tap()
        let health = app.buttons["🩺 Health"]
        XCTAssertTrue(health.waitForExistence(timeout: 5))
        health.tap()
        app.buttons["move-add-subcategory"].tap()
        let name = app.textFields["choice-name"]
        name.tap()
        name.typeText("Nutrition purchases")
        app.buttons["choice-save"].tap()
        let confirm = app.buttons["Move transactions and delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Category transfer destination"
        preview.lifetime = .keepAlways
        add(preview)
        confirm.tap()
        XCTAssertTrue(source.waitForNonExistence(timeout: 5))
        app.buttons["🩺 Health"].tap()
        XCTAssertEqual(app.buttons["🔵 Nutrition purchases"].value as? String, "Transactions: 1")
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.label.contains("Nutrition purchases"))
    }

    func testCategoryCountsAtMaximumRussianTextSize() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launch()
        app.tabBars.buttons["Настройки"].tap()
        let categories = app.buttons["Категории"]
        for _ in 0..<5 where !categories.isHittable { app.swipeUp() }
        categories.tap()
        let food = app.buttons["🍜 Еда"]
        for _ in 0..<6 where !food.isHittable { app.swipeUp() }
        XCTAssertTrue(food.isHittable)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Category counts at maximum Dynamic Type"
        shot.lifetime = .keepAlways
        add(shot)
        food.tap()
        XCTAssertEqual(app.buttons["🥦 Продукты"].value as? String, "Операций: 0")
    }

    func testRenameTopLevelCategoryAndManageEmoji() {
        let app = testApp()
        app.launch()
        app.buttons["add-expense"].tap()
        app.buttons["expense-dismiss-keyboard"].tap()
        let subcategoryPicker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Subcategory")).firstMatch
        XCTAssertTrue(subcategoryPicker.waitForExistence(timeout: 5))
        subcategoryPicker.tap()
        app.buttons["🥦 Groceries"].tap()
        let amount = app.textFields["expense-amount"]
        amount.tap()
        amount.typeText("13")
        app.buttons["expense-save"].tap()
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.waitForExistence(timeout: 5))

        app.tabBars.buttons["Settings"].tap()
        app.buttons["Categories"].tap()
        let editFood = app.buttons.matching(identifier: "choice-edit-category")
            .matching(NSPredicate(format: "label == %@", "Edit 🍜 Food")).firstMatch
        XCTAssertTrue(editFood.waitForExistence(timeout: 5))
        editFood.tap()
        let name = app.textFields["choice-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Food")
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "Dining")
        app.buttons["choice-emoji-option-🍽️"].tap()
        app.buttons["choice-save"].tap()

        let dining = app.buttons["🍽️ Dining"]
        XCTAssertTrue(dining.waitForExistence(timeout: 5))
        dining.tap()
        XCTAssertTrue(app.buttons["Edit category"].exists)
        app.buttons["🥦 Groceries"].tap()
        let emoji = app.textFields["choice-emoji"]
        XCTAssertTrue(emoji.waitForExistence(timeout: 5))
        emoji.tap()
        emoji.typeText("text")
        XCTAssertFalse(app.buttons["choice-save"].isEnabled)
        app.buttons["choice-emoji-option-🛒"].tap()
        app.buttons["choice-save"].tap()
        XCTAssertTrue(app.buttons["🛒 Groceries"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        let expense = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        XCTAssertTrue(expense.label.contains("Dining"))
        XCTAssertTrue(expense.label.contains("🛒 Groceries"))
        expense.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "🍽️ Dining")).firstMatch.exists)
        app.buttons["Cancel"].tap()
        app.tabBars.buttons["Analytics"].tap()
        XCTAssertTrue(app.staticTexts["🍽️ Dining"].firstMatch.waitForExistence(timeout: 5))

        app.tabBars.buttons["Settings"].tap()
        app.buttons["Categories"].tap()
        dining.tap()
        app.buttons["🛒 Groceries"].tap()
        XCTAssertEqual(emoji.value as? String, "🛒")
        app.buttons["choice-emoji-remove"].tap()
        app.buttons["choice-save"].tap()
        XCTAssertTrue(app.buttons["🔵 Groceries"].waitForExistence(timeout: 5))
    }

    func testStarterCategoriesInRussian() {
        let app = testApp(language: "ru", locale: "ru_RU")
        app.launch()
        app.tabBars.buttons["Настройки"].tap()
        app.buttons["Категории"].tap()
        let food = app.buttons["🍜 Еда"]
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.tap()
        for child in ["🥦 Продукты", "🍔 Фастфуд", "🍽️ Рестораны", "☕️ Кофе"] {
            XCTAssertTrue(app.buttons[child].exists, child)
        }
        let categoryBack = app.navigationBars.buttons["Категории"]
        categoryBack.tap()
        let health = app.buttons["🩺 Здоровье"]
        for _ in 0..<3 where !health.isHittable { app.swipeUp() }
        XCTAssertTrue(health.isHittable)
        health.tap()
        for child in ["🏋️ Спортзал", "🥗 Питание", "💊 Аптека", "🏥 Приём врача"] {
            XCTAssertTrue(app.buttons[child].exists, child)
        }
        categoryBack.tap()
        let beauty = app.buttons["💄 Красота"]
        for _ in 0..<3 where !beauty.isHittable { app.swipeUp() }
        XCTAssertTrue(beauty.isHittable)
        beauty.tap()
        for child in ["💇 Стрижка", "🧴 Уход за кожей", "🪞 Косметика", "💅 Маникюр"] {
            XCTAssertTrue(app.buttons[child].exists, child)
        }
    }

    func testStarterCategoryCanAddAChildAndBeDeleted() {
        let app = testApp()
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Categories"].tap()
        let housing = app.buttons["🏠 Housing"]
        XCTAssertTrue(housing.waitForExistence(timeout: 5))
        housing.tap()
        app.buttons["Add item"].tap()
        let name = app.textFields["choice-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Maintenance")
        app.buttons["choice-save"].tap()
        XCTAssertTrue(app.buttons["🔵 Maintenance"].waitForExistence(timeout: 5))
        app.navigationBars["Subcategories"].buttons["Categories"].tap()
        housing.swipeLeft()
        let remove = app.buttons["Remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(housing.waitForNonExistence(timeout: 5))
    }

    func testMoneyManagerPeriodFixtureCrossesCalendarYears() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
        app.launch()
        let history = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(history.label.contains("900.00"), history.label)

        app.tabBars.buttons["Analytics"].tap()
        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("900.00"), total.label)
        let previous = app.buttons["analytics-previous-month"]
        let period = app.buttons["analytics-filters"]
        let calendar = Calendar.current
        let today = Date.now
        let monthsBackToDecember = calendar.component(.month, from: today)
        let monthLabel = Date.FormatStyle().month(.wide).year().locale(Locale(identifier: "en_US"))
        let monthlyTotals = [900, 1100, 1300, 1500, 1800]

        for offset in 1...monthsBackToDecember {
            guard let date = calendar.date(byAdding: .month, value: -offset, to: today) else {
                XCTFail("Could not calculate the expected calendar month")
                return
            }
            let expectedPeriod = date.formatted(monthLabel)
            let previousLabel = period.label
            // SpringBoard can briefly interrupt a touch. Retry only while the previous month is still shown.
            for _ in 0..<3 where period.label == previousLabel {
                if !previous.isHittable { app.activate() }
                previous.tap()
                let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", expectedPeriod), object: period)
                if XCTWaiter.wait(for: [changed], timeout: 2) == .completed { break }
            }
            XCTAssertTrue(period.label.contains(expectedPeriod), period.label)
            let expected = monthlyTotals[offset % monthlyTotals.count]
            XCTAssertTrue(total.label.replacingOccurrences(of: ",", with: "").contains("\(expected).00"), total.label)
        }
        XCTAssertTrue(period.label.contains("December"), period.label)
    }

    func testColdLaunchBaseline() {
        let app = testApp()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric()], options: options) {
            app.launch()
            XCTAssertTrue(app.buttons["add-expense"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testWarmResumeBaseline() {
        let app = testApp()
        app.launch()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        measure(metrics: [XCTClockMetric()], options: options) {
            XCUIDevice.shared.press(.home)
            startMeasuring()
            app.activate()
            XCTAssertTrue(app.buttons["add-expense"].waitForExistence(timeout: 5))
            stopMeasuring()
        }
    }

    func testLargeHistoryScrollBaseline() {
        let app = testApp()
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "large-history"
        app.launch()

        let first = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let originalLabel = first.label
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [
            XCTCPUMetric(application: app),
            XCTMemoryMetric(application: app),
            XCTOSSignpostMetric.scrollingAndDecelerationMetric
        ], options: options) {
            app.swipeUp(velocity: .fast)
            app.swipeDown(velocity: .fast)
        }
        // Opposite flicks can travel different distances. Restore the top outside the measurement.
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        for _ in 0..<3 {
            if first.label == originalLabel && first.frame.minY >= day.frame.maxY - 1 { break }
            app.swipeDown()
        }
        XCTAssertEqual(first.label, originalLabel)
        XCTAssertGreaterThanOrEqual(first.frame.minY, day.frame.maxY - 1)
        XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
        first.tap()
        XCTAssertTrue(app.textFields["expense-amount"].waitForExistence(timeout: 5))
    }

    private func testApp(language: String = "en", locale: String = "en_US") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        return app
    }

    private func addExpense(_ value: String, to app: XCUIApplication) {
        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText(value)
        app.buttons["expense-save"].tap()
    }
}
