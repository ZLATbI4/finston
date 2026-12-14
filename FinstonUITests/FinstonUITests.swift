import XCTest

final class FinstonUITests: XCTestCase {
    func testClearHistoryRequiresExactConfirmation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launchArguments += ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.tabBars.buttons["Настройки"].tap()
        let clear = app.buttons["clear-history"]
        for _ in 0..<8 where !clear.exists || !clear.isHittable { app.swipeUp() }
        clear.tap()
        let dialog = app.alerts.firstMatch
        let confirm = dialog.buttons["Удалить"]
        let input = dialog.textFields.firstMatch
        XCTAssertFalse(confirm.isEnabled)
        input.tap()
        input.typeText("Delete")
        XCTAssertFalse(confirm.isEnabled)
        dialog.buttons["Отмена"].tap()
        app.tabBars.buttons["История"].tap()
        XCTAssertTrue(row.exists)
        app.tabBars.buttons["Настройки"].tap()
        clear.tap()
        input.tap()
        input.typeText("delete")
        XCTAssertTrue(confirm.isEnabled)
        attachScreenshot("Russian history confirmation", from: app)
        confirm.tap()
        app.tabBars.buttons["История"].tap()
        XCTAssertTrue(app.buttons["try-demo-mode"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["try-demo-mode"].waitForExistence(timeout: 5))
    }

    func testClearHistoryDialogAtMaximumTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let clear = app.buttons["clear-history"]
        for _ in 0..<10 where !clear.exists || !clear.isHittable { app.swipeUp() }
        XCTAssertTrue(clear.isHittable)
        attachScreenshot("Final Settings action at maximum text size", from: app)
        clear.tap()
        let dialog = app.alerts.firstMatch
        XCTAssertTrue(dialog.textFields.firstMatch.waitForExistence(timeout: 5))
        attachScreenshot("English confirmation at maximum text size", from: app)
        XCTAssertFalse(dialog.buttons["Delete"].isEnabled)
        dialog.buttons["Cancel"].tap()
    }

    func testExpenseSurvivesRelaunch() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("13")
        app.buttons["expense-save"].tap()
        XCTAssertTrue(app.buttons["expense-row"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["expense-row"].waitForExistence(timeout: 5))
    }

    func testRussianHistoryAndEditor() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        XCTAssertTrue(app.navigationBars["История"].waitForExistence(timeout: 5))
        app.buttons["add-expense"].tap()
        XCTAssertTrue(app.navigationBars["Добавить расход"].waitForExistence(timeout: 5))
    }

    func testAdditionalLanguagesOpenHistoryAndExpenseEditor() {
        let locales: [(language: String, locale: String, history: String, settings: String, analytics: String,
                       tryDemo: String, editor: String, amount: String)] = [
            ("th", "th_TH", "ประวัติ", "การตั้งค่า", "วิเคราะห์", "ลองโหมดสาธิต", "เพิ่มค่าใช้จ่าย", "จำนวนเงิน"),
            ("ro", "ro_RO", "Istoric", "Configurări", "Analiză", "Încearcă modul demo", "Adaugă o cheltuială", "Sumă"),
            ("bg", "bg_BG", "История", "Настройки", "Анализ", "Изпробвайте демо режима", "Добавяне на разход", "Сума"),
            ("uk", "uk_UA", "Історія", "Параметри", "Аналітика", "Спробувати деморежим", "Додати витрату", "Сума"),
            ("ja", "ja_JP", "履歴", "設定", "分析", "デモモードを試す", "支出を追加", "金額"),
            ("id", "id_ID", "Riwayat", "Pengaturan", "Analisis", "Coba mode demo", "Tambah pengeluaran", "Jumlah"),
            ("de", "de_DE", "Verlauf", "Einstellungen", "Analyse", "Demomodus ausprobieren", "Ausgabe hinzufügen", "Betrag"),
            ("es", "es_ES", "Historial", "Ajustes", "Análisis", "Probar el modo demo", "Añadir gasto", "Importe"),
            ("es-MX", "es_MX", "Historial", "Configuración", "Análisis", "Prueba el modo demo", "Agregar gasto", "Monto"),
            ("pl", "pl_PL", "Historia", "Ustawienia", "Analiza", "Wypróbuj tryb demo", "Dodaj wydatek", "Kwota"),
            ("tr", "tr_TR", "Geçmiş", "Ayarlar", "Analiz", "Demo modunu dene", "Gider ekle", "Tutar"),
        ]

        for locale in locales {
            XCTContext.runActivity(named: locale.language) { _ in
                let app = XCUIApplication()
                app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
                app.launchArguments += ["-AppleLanguages", "(\(locale.language))", "-AppleLocale", "\(locale.locale)"]
                app.launch()

                XCTAssertTrue(app.navigationBars[locale.history].waitForExistence(timeout: 5))
                XCTAssertTrue(app.tabBars.buttons[locale.analytics].exists)
                XCTAssertTrue(app.tabBars.buttons[locale.settings].exists)
                XCTAssertEqual(app.buttons["try-demo-mode"].label, locale.tryDemo)
                app.buttons["add-expense"].tap()
                XCTAssertTrue(app.navigationBars[locale.editor].waitForExistence(timeout: 5))
                XCTAssertEqual(app.textFields["expense-amount"].label, locale.amount)

                app.terminate()
            }
        }
    }

    func testSpanishAndRomanianCustomPeriodOpensTheDateFilters() {
        let cases = [
            ("es", "ES", "Análisis", "Intervalo", "Filtros"),
            ("ro", "RO", "Analiză", "Interval", "Filtre")
        ]
        for (language, region, analytics, customPeriod, filters) in cases {
            let app = XCUIApplication()
            app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
            app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_\(region)"]
            app.launch()
            app.tabBars.buttons[analytics].tap()
            let range = app.buttons[customPeriod]
            XCTAssertTrue(range.waitForExistence(timeout: 5), language)
            if range.exists {
                attachScreenshot("\(language) Analytics period choices", from: app)
                range.tap()
                XCTAssertTrue(app.navigationBars[filters].waitForExistence(timeout: 5), language)
            }
            app.terminate()
        }
    }

    func testGermanGroupedAmountIsSavedAsThousands() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("1.234")
        XCTAssertEqual(amount.value as? String, "1.234")
        app.buttons["expense-save"].tap()

        let expense = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        XCTAssertTrue(expense.label.contains("1.234,00"), expense.label)
    }

    func testDarkThemePersistsAndSystemThemeCanBeRestored() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        let picker = app.buttons["appearance-picker"]
        settings.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        app.buttons["Dark"].tap()
        XCTAssertEqual(picker.value as? String, "Dark")

        app.terminate()
        app.launch()
        settings.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, "Dark")

        app.tabBars.buttons["History"].tap()
        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        attachScreenshot("Dark empty expense form", from: app)
        amount.tap()
        amount.typeText("13")
        attachScreenshot("Dark expense form", from: app)
        app.buttons["expense-save"].tap()
        XCTAssertTrue(app.buttons["expense-row"].waitForExistence(timeout: 5))
        attachScreenshot("Dark history", from: app)

        app.tabBars.buttons["Analytics"].tap()
        XCTAssertTrue(app.staticTexts["analytics-total"].waitForExistence(timeout: 5))
        attachScreenshot("Dark analytics", from: app)

        settings.tap()
        picker.tap()
        app.buttons["System"].tap()
        XCTAssertEqual(picker.value as? String, "System")
        app.tabBars.buttons["History"].tap()
        attachScreenshot("System history", from: app)
    }

    private func attachScreenshot(_ name: String, from app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension FinstonUITests {
    func testEmptyHistoryEnablesDemoAndRevealsSettingsSwitch() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let tryDemo = app.buttons["try-demo-mode"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 5))
        XCTAssertEqual(tryDemo.label, "Try demo mode")
        XCTAssertGreaterThanOrEqual(tryDemo.frame.height, 44)
        attachScreenshot("Empty History with Demo mode action", from: app)

        tryDemo.tap()
        let demo = app.switches["demo-mode"]
        assertDemoSwitchVisible(demo, isOn: true)
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected)
        attachScreenshot("Settings reveals enabled Demo mode", from: app)

        app.tabBars.buttons["History"].tap()
        let chip = app.buttons["demo-indicator"]
        let search = app.buttons["history-search"]
        let filters = app.buttons["Filters"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(chip.label, "Demo mode")
        XCTAssertGreaterThanOrEqual(chip.frame.height, 44)
        XCTAssertTrue(search.isHittable)
        XCTAssertTrue(filters.isHittable)
        XCTAssertGreaterThanOrEqual(chip.frame.minY, search.frame.maxY - 1)
        XCTAssertTrue(app.navigationBars.staticTexts["History"].exists)
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.exists)
        XCTAssertFalse(tryDemo.exists)
        attachScreenshot("Demo chip in the History summary", from: app)

        chip.tap()
        assertDemoSwitchVisible(demo, isOn: true)
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected)

        app.tabBars.buttons["Analytics"].tap()
        let badge = app.buttons["demo-indicator"]
        let actions = app.buttons["Report actions"]
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        XCTAssertTrue(actions.isHittable)
        XCTAssertGreaterThanOrEqual(badge.frame.minY, actions.frame.maxY - 1)
        attachScreenshot("Demo badge below Analytics navigation", from: app)

        badge.tap()
        assertDemoSwitchVisible(demo, isOn: true)
        demo.switches.firstMatch.tap()
        let demoOff = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: demo)
        XCTAssertEqual(XCTWaiter.wait(for: [demoOff], timeout: 5), .completed)
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 5))
        XCTAssertFalse(chip.exists)
        XCTAssertTrue(app.navigationBars["History"].exists)
    }

    func testTryDemoInRussianWithAccessibilityText() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += [
            "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let tryDemo = app.buttons["try-demo-mode"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 5))
        XCTAssertEqual(tryDemo.label, "Попробовать деморежим")
        for _ in 0..<4 where !tryDemo.isHittable { app.swipeUp() }
        XCTAssertTrue(tryDemo.isHittable)
        attachScreenshot("Russian empty History at accessibility text size", from: app)
        tryDemo.tap()

        let demo = app.switches["demo-mode"]
        assertDemoSwitchVisible(demo, isOn: true)
        XCTAssertTrue(demo.label.contains("Деморежим"))
        attachScreenshot("Russian Settings reveals Demo mode at accessibility text size", from: app)

        demo.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        assertDemoSwitchVisible(demo, isOn: false)
        attachScreenshot("Russian Settings after leaving Demo at maximum text size", from: app)
    }

    private func assertDemoSwitchVisible(_ demo: XCUIElement, isOn: Bool) {
        let visible = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == TRUE AND value == %@", isOn ? "1" : "0"), object: demo
        )
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 8), .completed, demo.debugDescription)
    }

    func testDemoModeKeepsTheCurrentAppIconVisible() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        settings.tap()
        let picker = app.buttons["app-icon-settings"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        guard let selectedIcon = picker.value as? String, !selectedIcon.isEmpty else {
            XCTFail("Expected the current app icon in Settings: \(picker.debugDescription)")
            return
        }

        app.tabBars.buttons["History"].tap()
        app.buttons["try-demo-mode"].tap()
        assertDemoSwitchVisible(app.switches["demo-mode"], isOn: true)
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        for _ in 0..<3 where !picker.isHittable { app.swipeDown() }
        XCTAssertTrue(picker.isHittable)
        XCTAssertEqual(picker.value as? String, selectedIcon)
        picker.tap()
        XCTAssertTrue(app.navigationBars["App icon"].waitForExistence(timeout: 5))
        let currentIcon = app.buttons["app-icon-" + selectedIcon.lowercased()]
        for _ in 0..<3 where !currentIcon.isHittable { app.swipeUp() }
        XCTAssertTrue(currentIcon.exists)
        XCTAssertTrue(currentIcon.isSelected)
        XCTAssertFalse(currentIcon.isEnabled)
        attachScreenshot("Current app icon gallery in Demo mode", from: app)

        app.terminate()
        app.launch()
        settings.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, selectedIcon)
    }

    func testDemoModeKeepsPersonalExpensesAndSettingsSeparate() throws {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let settings = app.tabBars.buttons["Settings"]
        let history = app.tabBars.buttons["History"]
        let toggle = app.switches["demo-mode"]
        let month = app.descendants(matching: .any)["history-month-total"].firstMatch
        let banner = app.descendants(matching: .any)["demo-indicator"].firstMatch

        func addExpense(_ value: String) {
            app.buttons["add-expense"].tap()
            let currency = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Currency,")).firstMatch
            XCTAssertTrue(currency.waitForExistence(timeout: 5))
            if !currency.label.hasPrefix("Currency, USD") {
                currency.tap()
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "USD ·")).firstMatch.tap()
            }
            let amount = app.textFields["expense-amount"]
            XCTAssertTrue(amount.waitForExistence(timeout: 5))
            amount.tap()
            amount.typeText(value)
            app.buttons["expense-save"].tap()
        }

        func showDemo(_ value: Bool) {
            settings.tap()
            for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
            XCTAssertTrue(toggle.isHittable)
            XCTAssertEqual(toggle.value as? String, value ? "0" : "1")
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            let option = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value ? "1" : "0"), object: toggle)
            XCTAssertEqual(XCTWaiter.wait(for: [option], timeout: 5), .completed, toggle.debugDescription)
        }

        addExpense("47")
        XCTAssertTrue(month.label.contains("47.00"))
        XCTAssertFalse(app.buttons["try-demo-mode"].exists)
        showDemo(true)
        XCTAssertTrue(app.buttons["app-icon-settings"].exists)
        XCTAssertFalse(app.buttons["iCloud sync"].exists)
        history.tap()
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        let startingExpenses = try historyFigure("Expenses", currency: "USD", in: month)
        XCTAssertGreaterThan(startingExpenses, 0)
        addExpense("555")
        XCTAssertEqual(try historyFigure("Expenses", currency: "USD", in: month), startingExpenses + 555)
        settings.tap()
        let currency = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Report currency")).firstMatch
        if !currency.isHittable { app.swipeDown() }
        currency.tap()
        let euro = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "EUR ·")).firstMatch
        for _ in 0..<10 where !euro.isHittable { app.swipeUp() }
        XCTAssertTrue(euro.isHittable)
        euro.tap()
        history.tap()
        let demoExpenses = try historyFigure("Expenses", currency: "EUR", in: month)
        XCTAssertGreaterThan(demoExpenses, 0)

        showDemo(false)
        history.tap()
        XCTAssertFalse(banner.exists)
        XCTAssertTrue(month.label.contains("USD") && month.label.contains("47.00"), month.label)
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 1)

        showDemo(true)
        app.terminate()
        app.launch()
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertEqual(try historyFigure("Expenses", currency: "EUR", in: month), demoExpenses)
        showDemo(false)
        history.tap()
        XCTAssertTrue(month.label.contains("47.00"))
        addExpense("63")
        XCTAssertTrue(app.buttons["expense-save"].waitForNonExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertEqual(try historyFigure("Expenses", currency: "USD", in: month), 110)
        XCTAssertEqual(app.buttons.matching(identifier: "expense-row").count, 2)
    }

    func testDemoModeConvertsCurrentAndHistoricalIncomeToRupiah() throws {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let tryDemo = app.buttons["try-demo-mode"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 5))
        tryDemo.tap()
        assertDemoSwitchVisible(app.switches["demo-mode"], isOn: true)
        let history = app.tabBars.buttons["History"]
        history.tap()
        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let currentIncome = try historyFigure("Income", currency: "USD", in: summary)
        app.buttons["history-previous-month"].tap()
        let previousIncome = try historyFigure("Income", currency: "USD", in: summary)
        XCTAssertGreaterThan(currentIncome, 0)
        XCTAssertGreaterThan(previousIncome, 0)
        app.buttons["history-next-month"].tap()
        app.tabBars.buttons["Settings"].tap()

        let currency = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Report currency")).firstMatch
        for _ in 0..<3 where !currency.isHittable { app.swipeDown() }
        XCTAssertTrue(currency.isHittable)
        currency.tap()
        let search = app.textFields["currency-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("IDR")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "IDR ·")).firstMatch.tap()

        history.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        attachScreenshot("Current month using IDR in Demo mode", from: app)
        XCTAssertEqual(try historyFigure("Income", currency: "IDR", in: summary), currentIncome * 18_000)
        XCTAssertFalse(summary.label.contains("Rate unavailable"), summary.label)

        app.buttons["history-previous-month"].tap()
        attachScreenshot("Previous month using IDR in Demo mode", from: app)
        XCTAssertEqual(try historyFigure("Income", currency: "IDR", in: summary), previousIncome * 18_000)
        XCTAssertFalse(summary.label.contains("Rate unavailable"), summary.label)

        app.terminate()
        app.launch()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(try historyFigure("Income", currency: "IDR", in: summary), currentIncome * 18_000)
    }

    private func historyFigure(_ title: String, currency: String, in summary: XCUIElement) throws -> Decimal {
        let label = summary.label
        let pattern = try NSRegularExpression(pattern: "\(title), \(currency)\\s+([0-9,.]+)")
        let result = try XCTUnwrap(pattern.firstMatch(in: label, range: NSRange(label.startIndex..<label.endIndex, in: label)), label)
        let range = try XCTUnwrap(Range(result.range(at: 1), in: label))
        let amount = label[range].replacingOccurrences(of: ",", with: "")
        return try XCTUnwrap(Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")))
    }

    func testWidgetLinkOpensNewExpenseFromAnotherTab() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        app.open(URL(string: "expenses-tracker://expense/new")!)
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        amount.typeText("13")
        app.buttons["expense-save"].tap()
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("13.00"))
        let day = app.descendants(matching: .any)["history-day-total"].firstMatch
        XCTAssertTrue(day.label.contains("13.00"))
        app.terminate()
        app.open(URL(string: "expenses-tracker://expense/new")!)
        XCTAssertTrue(amount.waitForExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        amount.typeText("21")
        app.buttons["expense-save"].tap()
        let savedFromColdLaunch = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "21.00")).firstMatch
        XCTAssertTrue(savedFromColdLaunch.waitForExistence(timeout: 5))
    }

    func testIncomeWidgetLinkResumesIncomeAndFreshLaunchShowsAll() {
        let app = XCUIApplication()
        let store = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_STORE"] = store
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                                "-launchHistoryType.personal.\(store)", "expense"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["history-launch"].exists)
        app.terminate()

        app.open(URL(string: "expenses-tracker://income/new")!)
        XCTAssertTrue(app.navigationBars["New Income"].waitForExistence(timeout: 8))
        let amount = app.textFields["expense-amount"]
        amount.tap()
        amount.typeText("44")
        app.buttons["expense-save"].tap()

        let add = app.buttons["add-expense"]
        let row = app.buttons["expense-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("44.00"), row.label)
        XCTAssertEqual(add.label, "New Income")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(add.label, "New Income")
        app.terminate()
        app.launch()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.label, "Add expense")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("44.00"), row.label)
        let summary = app.descendants(matching: .any)["history-month-total"].firstMatch
        XCTAssertTrue(summary.label.contains("Difference"), summary.label)
    }

    func testAnalyticsChartKeepsItsPositionWhileRefreshingOnEntry() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "analytics-rate-refresh"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()

        let chart = app.staticTexts["Spending by category"]
        let observation = app.descendants(matching: .any)["analytics-rate-observation"].firstMatch
        XCTAssertTrue(observation.waitForExistence(timeout: 5))
        let cachedObservation = observation.label
        XCTAssertFalse(cachedObservation.isEmpty)
        XCTAssertTrue(chart.exists)
        XCTAssertTrue(app.staticTexts["analytics-total"].label.contains("10.00"))
        XCTAssertFalse(app.activityIndicators.firstMatch.exists)
        let refreshingY = chart.frame.minY
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Analytics during rate refresh"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let updated = NSPredicate(format: "label != %@", cachedObservation)
        let expectation = XCTNSPredicateExpectation(predicate: updated, object: observation)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed)
        XCTAssertTrue(chart.exists)
        XCTAssertEqual(chart.frame.minY, refreshingY, accuracy: 1)
        let total = app.staticTexts["analytics-total"].label
        XCTAssertTrue(total.contains("10.00"), total)
    }

    func testAnalyticsShowsSkeletonUntilFirstRateArrives() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "analytics-cold-rates"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()

        let placeholder = app.descendants(matching: .any)["analytics-total-placeholder"].firstMatch
        let chart = app.staticTexts["Spending by category"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5))
        XCTAssertEqual(placeholder.label, "Refreshing rates")
        XCTAssertTrue(chart.exists)
        XCTAssertFalse(app.activityIndicators.firstMatch.exists)
        let placeholderY = chart.frame.minY
        attachScreenshot("Analytics first-rate skeleton", from: app)

        let converted = app.staticTexts.matching(identifier: "analytics-total")
            .matching(NSPredicate(format: "label CONTAINS %@", "10.00")).firstMatch
        XCTAssertTrue(converted.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["spending-category-chart"].firstMatch.exists)
        XCTAssertEqual(chart.frame.minY, placeholderY, accuracy: 1)
    }

    func testAnalyticsYearFilterCanSelectAFormerJapaneseEra() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "japanese-era-boundary"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US@calendar=japanese"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()
        app.buttons["Year"].tap()
        app.buttons["analytics-filters"].tap()
        let year = app.buttons["analytics-report-year"]
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        year.tap()
        let previousEra = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Heisei")).firstMatch
        XCTAssertTrue(previousEra.waitForExistence(timeout: 5))
        previousEra.tap()
        app.navigationBars["Filters"].buttons["Done"].tap()

        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("20.00"), total.label)
        app.buttons["analytics-next-year"].tap()
        XCTAssertTrue(total.label.contains("42.00"), total.label)
    }

    func testYearlyAnalyticsChartModeKeepsTheSelectedReport() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
        app.launchEnvironment["EXPENSES_TEST_REPORT_TRACE"] = "1"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()

        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        app.buttons["Year"].tap()
        app.buttons["analytics-previous-year"].tap()
        let previousYear = String(Calendar.current.component(.year, from: .now) - 1)
        let filter = app.buttons["analytics-filters"]
        XCTAssertTrue(filter.label.contains(previousYear), filter.label)

        let categories = app.descendants(matching: .any)["spending-category-chart"].firstMatch
        let trend = app.descendants(matching: .any)["spending-trend-chart"].firstMatch
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        let yearlyTotal = total.label
        XCTAssertFalse(yearlyTotal.isEmpty)

        for _ in 0..<5 {
            app.buttons["Trend"].tap()
            XCTAssertTrue(trend.waitForExistence(timeout: 5))
            XCTAssertEqual(total.label, yearlyTotal)
            app.buttons["Categories"].tap()
            XCTAssertTrue(categories.waitForExistence(timeout: 5))
            XCTAssertEqual(total.label, yearlyTotal)
        }

        app.buttons["Report actions"].tap()
        let export = app.buttons["Export PDF"]
        XCTAssertTrue(export.wait(for: \.isHittable, toEqual: true, timeout: 5))
        export.tap()
        let saveToFiles = app.cells.matching(NSPredicate(format: "label == %@", "Save to Files")).firstMatch
        XCTAssertTrue(saveToFiles.waitForExistence(timeout: 20), app.debugDescription)
    }

    func testAnalyticsPieUsesSpaceBesideShortLabels() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "analytics-short-labels"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()
        let chart = app.descendants(matching: .any)["spending-category-chart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
        let food = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'analytics-slice-' AND label == 'Food'")).firstMatch
        XCTAssertTrue(food.isSelected)
        let id = String(food.identifier.dropFirst("analytics-slice-".count))
        let foodRow = app.buttons["analytics-category-" + id]
        XCTAssertTrue(foodRow.isSelected)
        attachScreenshot("Category emoji and percentage callouts", from: app)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        XCTAssertFalse(foodRow.isSelected)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        XCTAssertTrue(foodRow.isSelected)
    }

    func testAnalyticsKeepsLongCurrencyAmountsTogether() throws {
        for currency in ["THB", "IDR"] {
            let app = XCUIApplication()
            app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
            app.launchEnvironment["EXPENSES_TEST_SEED"] = "analytics-" + currency.lowercased()
            app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            app.tabBars.buttons["Analytics"].tap()
            let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'analytics-category-' AND label CONTAINS 'Entertainment'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 8))
            if !row.isHittable { app.swipeUp() }
            let amount = row.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", currency)).firstMatch
            let name = row.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Entertainment'")).firstMatch
            XCTAssertTrue(amount.exists && name.exists, row.debugDescription)
            XCTAssertLessThan(amount.frame.height, 28)
            XCTAssertLessThan(name.frame.height, 28)
            XCTAssertTrue(row.frame.contains(amount.frame))
            attachScreenshot("Analytics category " + currency, from: app)
            app.terminate()
        }
    }

    func testYearlyAnalyticsAndInteractiveCharts() throws {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()

        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("900.00"))
        let period = app.buttons["analytics-filters"]
        let year = Calendar.current.component(.year, from: .now)
        let month = Calendar.current.component(.month, from: .now)
        let fixtureTotals = [900, 1_100, 1_300, 1_500, 1_800]
        func assertFixedTotal(_ offsets: Range<Int>) {
            let value = offsets.reduce(0) { $0 + fixtureTotals[$1 % fixtureTotals.count] }
            let formatted = value.formatted(.number.locale(Locale(identifier: "en_US")))
            XCTAssertTrue(total.label.contains(formatted + ".00"), total.label)
        }
        app.buttons["Year"].tap()
        XCTAssertTrue(period.label.contains(String(year)))
        assertFixedTotal(0..<month)
        app.buttons["analytics-previous-year"].tap()
        XCTAssertTrue(period.label.contains(String(year - 1)))
        assertFixedTotal(month..<(month + 12))
        app.buttons["analytics-next-year"].tap()
        assertFixedTotal(0..<month)
        app.buttons["Month"].tap()
        XCTAssertTrue(total.label.contains("900.00"))

        let chart = app.descendants(matching: .any)["spending-category-chart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        let sectorPrefix = "analytics-slice-"
        let sectors = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", sectorPrefix))
        XCTAssertGreaterThan(sectors.count, 1)
        let samplePoint = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.30))
        samplePoint.tap()

        let selectedSectors = sectors.allElementsBoundByIndex.filter(\.isSelected)
        XCTAssertEqual(selectedSectors.count, 1)
        let selectedSector = try XCTUnwrap(selectedSectors.first)
        let categoryID = selectedSector.identifier.dropFirst(sectorPrefix.count)
        let legendRow = app.buttons["analytics-category-" + categoryID]
        XCTAssertTrue((selectedSector.value as? String)?.hasSuffix("%") == true)
        XCTAssertTrue(legendRow.isSelected)
        XCTAssertTrue(app.navigationBars["Analytics"].exists)
        attachScreenshot("Selected category and attached annotations", from: app)

        samplePoint.tap()
        XCTAssertTrue(sectors.allElementsBoundByIndex.allSatisfy { !$0.isSelected })

        for _ in 0..<3 where !legendRow.isHittable { app.swipeUp() }
        XCTAssertTrue(legendRow.isHittable)
        legendRow.tap()
        XCTAssertTrue(legendRow.isSelected)
        XCTAssertTrue(selectedSector.isSelected)
        XCTAssertEqual(sectors.allElementsBoundByIndex.filter(\.isSelected).count, 1)

        legendRow.tap()
        XCTAssertFalse(legendRow.isSelected)
        XCTAssertTrue(sectors.allElementsBoundByIndex.allSatisfy { !$0.isSelected })

        app.buttons["analytics-category-details-" + categoryID].tap()
        XCTAssertTrue(app.buttons["View category expenses"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        for _ in 0..<3 where !app.buttons["Year"].isHittable { app.swipeDown() }
        app.buttons["Year"].tap()
        app.buttons["Trend"].tap()
        let trend = app.descendants(matching: .any)["spending-trend-chart"].firstMatch
        XCTAssertTrue(trend.waitForExistence(timeout: 5))
        let start = trend.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.45))
        start.tap()
        let detail = app.buttons["analytics-trend-expenses"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        let selection = app.descendants(matching: .any)["analytics-trend-selection"].firstMatch
        XCTAssertTrue(selection.exists)
        let first = selection.label
        let end = trend.coordinate(withNormalizedOffset: CGVector(dx: 0.56, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertNotEqual(selection.label, first)
        assertFixedTotal(0..<month)
        attachScreenshot("Yearly Trend selection", from: app)
        if !detail.isHittable { app.swipeUp() }
        detail.tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
    }

    func testAnalyticsAccessibilityListsOpenDetailsAndRestoreTrend() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "timeline-months"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Analytics"].tap()

        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("36.00"), total.label)
        let category = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "analytics-category-")).firstMatch
        for _ in 0..<4 where !category.isHittable { app.swipeUp() }
        XCTAssertTrue(category.isHittable)
        XCTAssertTrue(category.label.contains("36.00") && category.label.contains("100%"), category.label)
        category.tap()
        XCTAssertTrue(app.buttons["View category expenses"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        let trend = app.buttons["Trend"]
        for _ in 0..<4 where !trend.isHittable { app.swipeDown() }
        trend.tap()
        let firstInterval = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "analytics-interval-")).firstMatch
        for _ in 0..<4 where !firstInterval.isHittable { app.swipeUp() }
        XCTAssertTrue(firstInterval.isHittable)
        XCTAssertTrue(firstInterval.label.contains("USD"), firstInterval.label)
        let row = app.buttons[firstInterval.identifier]
        attachScreenshot("Trend exact-value rows at maximum Dynamic Type", from: app)
        row.tap()
        XCTAssertTrue(app.buttons["expense-row"].firstMatch.waitForExistence(timeout: 5))
        let done = app.navigationBars.buttons["Done"]
        XCTAssertTrue(done.isHittable)
        done.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isHittable)
    }

    func testPurpleAndNotesApplyAndPersist() {
        checkThemePersistence(["Purple", "Notes"])
    }

    func testNewColorThemesApplyAndPersist() {
        checkThemePersistence(["Sage", "Sakura", "Lagoon", "Graphite"])
    }

    func testLocalizedThemeMenuAtMaximumTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Einstellungen"].tap()
        let picker = app.buttons["appearance-picker"]
        for _ in 0..<6 where !picker.exists || !picker.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(picker.isHittable)
        for name in ["Kirschblüte", "Graphit"] {
            picker.tap()
            let option = app.buttons[name]
            for _ in 0..<3 where !option.exists || !option.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            attachScreenshot("Theme menu before selecting \(name)", from: app)
            option.tap()
            XCTAssertEqual(picker.value as? String, name)
            attachScreenshot("\(name) at maximum text size", from: app)
        }
    }

    private func checkThemePersistence(_ themes: [String]) {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        let picker = app.buttons["appearance-picker"]
        for theme in themes {
            settings.tap()
            for _ in 0..<4 where !picker.isHittable { app.swipeUp() }
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.tap()
            app.buttons[theme].tap()
            XCTAssertEqual(picker.value as? String, theme)
            attachScreenshot("\(theme) Settings", from: app)

            app.terminate()
            app.launch()
            settings.tap()
            for _ in 0..<4 where !picker.isHittable { app.swipeUp() }
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            XCTAssertEqual(picker.value as? String, theme)

            app.tabBars.buttons["History"].tap()
            let row = app.buttons["expense-row"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            attachScreenshot("\(theme) History", from: app)
            app.buttons["add-expense"].tap()
            let amount = app.textFields["expense-amount"]
            XCTAssertTrue(amount.waitForExistence(timeout: 5))
            XCTAssertEqual(amount.label, "Amount")
            attachScreenshot("\(theme) expense form", from: app)
            app.buttons["Cancel"].tap()

            app.tabBars.buttons["Analytics"].tap()
            let total = app.staticTexts["analytics-total"]
            XCTAssertTrue(total.waitForExistence(timeout: 5))
            XCTAssertTrue(total.label.contains("900.00"), total.label)
            attachScreenshot("\(theme) Analytics", from: app)
        }
        settings.tap()
        for _ in 0..<4 where !picker.isHittable { app.swipeUp() }
        picker.tap()
        app.buttons["System"].tap()
        XCTAssertEqual(picker.value as? String, "System")
    }

    func testAlternateAppIconsAreSelectableAndPersist() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launch()

        openAppIcons(in: app)
        if !app.buttons["app-icon-blue"].isSelected { selectAppIcon("blue", in: app, springboard: springboard) }
        for (id, name) in [("blue", "Blue"), ("yellow", "Yellow"), ("red", "Red"),
                           ("green", "Green"), ("orange", "Orange"), ("black", "Black"), ("purple", "Purple")] {
            let row = app.buttons["app-icon-" + id]
            for _ in 0..<3 where !row.isHittable { app.swipeUp() }
            XCTAssertTrue(row.exists)
            XCTAssertEqual(row.label, name)
            if id != "blue" { selectAppIcon(id, in: app, springboard: springboard) }
        }
        let purple = app.buttons["app-icon-purple"]
        captureLauncherIcon("Purple icon immediately after selection in personal mode", in: app, springboard: springboard)
        for _ in 0..<3 where !app.buttons["app-icon-blue"].isHittable { app.swipeDown() }
        selectAppIcon("blue", in: app, springboard: springboard)
        selectAppIcon("purple", in: app, springboard: springboard)

        // Check the Demo mode transition after a fresh native icon change.
        app.navigationBars.buttons["Settings"].tap()
        let demo = app.switches["demo-mode"]
        for _ in 0..<4 where !demo.isHittable { app.swipeUp() }
        demo.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        assertDemoSwitchVisible(demo, isOn: true)
        let preview = app.buttons["app-icon-settings"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "Purple")
        captureLauncherIcon("Purple icon immediately after enabling Demo mode", in: app, springboard: springboard)
        app.terminate()
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "Purple")
        for _ in 0..<4 where !demo.isHittable { app.swipeUp() }
        assertDemoSwitchVisible(demo, isOn: true)
        captureLauncherIcon("Purple icon after relaunch in Demo mode", in: app, springboard: springboard)
        for _ in 0..<4 where !demo.isHittable { app.swipeUp() }
        demo.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let demoOff = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: demo)
        XCTAssertEqual(XCTWaiter.wait(for: [demoOff], timeout: 5), .completed)
        openAppIcons(in: app)
        for _ in 0..<3 where !purple.isHittable { app.swipeUp() }
        XCTAssertTrue(purple.isSelected)
        captureLauncherIcon("Purple icon after returning to personal mode", in: app, springboard: springboard)
        for _ in 0..<3 where !app.buttons["app-icon-blue"].isHittable { app.swipeDown() }
        selectAppIcon("blue", in: app, springboard: springboard)
    }

    func testLegacyAppearancePreferenceDisplaysPurple() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                                "-appearancePreference", "dracula"]
        app.launch()

        app.tabBars.buttons["Settings"].tap()
        let picker = app.buttons["appearance-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, "Purple")
    }

    private func openAppIcons(in app: XCUIApplication) {
        app.tabBars.buttons["Settings"].tap()
        let navigation = app.buttons["app-icon-settings"]
        XCTAssertTrue(navigation.waitForExistence(timeout: 5))
        if !navigation.isHittable { app.swipeUp() }
        navigation.tap()
        XCTAssertTrue(app.navigationBars["App icon"].waitForExistence(timeout: 5))
    }

    private func selectAppIcon(_ color: String, in app: XCUIApplication, springboard: XCUIApplication) {
        let row = app.buttons["app-icon-" + color]
        for _ in 0..<3 where !row.isHittable { app.swipeUp() }
        row.tap()
        dismissAppIconConfirmation(in: app, springboard: springboard)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed, color)
    }

    private func dismissAppIconConfirmation(in app: XCUIApplication, springboard: XCUIApplication) {
        let confirmations = [springboard.alerts.buttons["OK"].firstMatch, app.alerts.buttons["OK"].firstMatch]
        let iconError = app.alerts["Couldn’t change the app icon"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            confirmations.contains(where: \.isHittable) || iconError.exists
        }, object: nil)
        _ = XCTWaiter.wait(for: [ready], timeout: 5)
        XCTAssertFalse(iconError.exists)
        if let confirmation = confirmations.first(where: \.isHittable), !iconError.exists {
            confirmation.tap()
            if !confirmation.waitForNonExistence(timeout: 2), confirmation.isHittable {
                confirmation.tap()
                XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
            }
        }
    }

    private func captureLauncherIcon(_ name: String, in app: XCUIApplication, springboard: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        let icons = springboard.icons.matching(identifier: "Finston")
        func visibleIcon() -> XCUIElement? {
            icons.allElementsBoundByIndex.first { icon in
                let frame = icon.frame
                return frame.width >= 44 && springboard.frame.contains(frame)
            }
        }
        var icon = visibleIcon()
        for _ in 0..<3 where icon == nil {
            springboard.swipeLeft()
            icon = visibleIcon()
        }
        XCTAssertNotNil(icon, name)
        if let icon {
            let attachment = XCTAttachment(screenshot: icon.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        app.activate()
    }

    func testLegalDocumentsAreAccessibleInPersonalAndDemoSettings() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()

        let browser = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        func checkDocuments() {
            for title in ["Privacy Policy", "Terms of Use", "Source Code"] {
                let row = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
                for _ in 0..<3 where !row.isHittable { app.swipeUp() }
                XCTAssertTrue(row.isHittable, title)
                if title == "Source Code" {
                    XCTAssertEqual(row.value as? String, "GitHub")
                    attachScreenshot("GitHub link in Settings", from: app)
                }
                row.tap()
                XCTAssertTrue(browser.wait(for: .runningForeground, timeout: 10), title)
                app.activate()
                // Safari can still be animating away when the app becomes active.
                XCTAssertTrue(row.wait(for: \.isHittable, toEqual: true, timeout: 5), title)
            }
        }

        checkDocuments()
        let demo = app.switches["demo-mode"]
        for _ in 0..<3 where !demo.isHittable { app.swipeDown(velocity: .slow) }
        XCTAssertEqual(demo.value as? String, "0")
        demo.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        assertDemoSwitchVisible(demo, isOn: true)
        attachScreenshot("Settings after switching to Demo mode", from: app)
        checkDocuments()
    }

    func testSourceCodeLinkInPurpleAndAtMaximumTextSize() {
        continueAfterFailure = false
        for russian in [false, true] {
            let app = XCUIApplication()
            app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
            app.launchArguments += ["-AppleLanguages", russian ? "(ru)" : "(en)",
                                    "-AppleLocale", russian ? "ru_RU" : "en_US"]
            if russian {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.tabBars.buttons[russian ? "Настройки" : "Settings"].tap()
            if !russian {
                let picker = app.buttons["appearance-picker"]
                for _ in 0..<3 where !picker.exists || !picker.isHittable { app.swipeUp(velocity: .slow) }
                picker.tap()
                app.buttons["Purple"].tap()
                XCTAssertEqual(picker.value as? String, "Purple")
            }
            let source = app.buttons["source-code"]
            for _ in 0..<12 where !source.exists || !source.isHittable || source.frame.maxY > app.tabBars.firstMatch.frame.minY {
                app.swipeUp()
            }
            XCTAssertTrue(source.isHittable)
            XCTAssertEqual(source.label, russian ? "Исходный код" : "Source Code")
            XCTAssertGreaterThanOrEqual(source.frame.height, 44)
            XCTAssertLessThanOrEqual(source.frame.maxY, app.tabBars.firstMatch.frame.minY)
            attachScreenshot(russian ? "GitHub in Russian at maximum text size" : "GitHub in Purple", from: app)
            app.terminate()
        }
    }

    func testSettingsExportsAllFormats() {
        continueAfterFailure = false
        for russian in [false, true] {
            let app = XCUIApplication()
            app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
            app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
            app.launchArguments += ["-AppleLanguages", russian ? "(ru)" : "(en)", "-AppleLocale", russian ? "ru_RU" : "en_US"]
            if russian {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.tabBars.buttons[russian ? "Настройки" : "Settings"].tap()
            let link = app.buttons[russian ? "Экспорт данных" : "Export data"]
            for _ in 0..<6 where !link.exists || !link.isHittable || link.frame.maxY > app.tabBars.firstMatch.frame.minY {
                app.swipeUp()
            }
            attachScreenshot("Data settings", from: app)
            link.tap()
            let formats = russian ? ["Экспорт в CSV", "Экспорт в Excel", "Экспорт в PDF"] : ["Export CSV", "Export Excel", "Export PDF"]
            XCTAssertTrue(app.buttons[formats[0]].waitForExistence(timeout: 5))
            attachScreenshot("Export data", from: app)
            for title in formats {
                let button = app.buttons[title]
                if !button.isHittable { app.swipeUp() }
                XCTAssertTrue(button.isHittable)
                if russian { continue }
                button.tap()
                XCTAssertTrue(app.cells["Save to Files"].waitForExistence(timeout: 15))
                let close = app.buttons["header.closeButton"]
                close.tap()
                XCTAssertTrue(close.waitForNonExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testImportDataAndExcelExport() {
        for russian in [false, true] {
            let app = XCUIApplication()
            app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
            app.launchEnvironment["EXPENSES_TEST_SEED"] = "money-manager-periods"
            app.launchArguments += ["-AppleLanguages", russian ? "(ru)" : "(en)", "-AppleLocale", russian ? "ru_RU" : "en_US"]
            if russian {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.tabBars.buttons[russian ? "Настройки" : "Settings"].tap()
            let link = app.buttons[russian ? "Импорт данных" : "Import data"]
            for _ in 0..<5 where !link.exists || !link.isHittable { app.swipeUp() }
            if link.frame.maxY > app.tabBars.firstMatch.frame.minY {
                app.swipeUp(velocity: .slow)
            }
            attachScreenshot("Settings import link", from: app)
            link.tap()
            XCTAssertTrue(app.buttons["import-choose"].wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Finston' AND label CONTAINS 'Money Manager'")).firstMatch.exists)
            attachScreenshot("Excel sources", from: app)
            app.tabBars.buttons[russian ? "Аналитика" : "Analytics"].tap()
            app.buttons[russian ? "Действия с отчётом" : "Report actions"].tap()
            XCTAssertTrue(app.buttons[russian ? "Экспорт в Excel" : "Export Excel"].waitForExistence(timeout: 5))
            attachScreenshot("Excel menu", from: app)
            if !russian {
                app.buttons["Export Excel"].tap()
                XCTAssertTrue(app.cells["Save to Files"].waitForExistence(timeout: 15))
            }
            app.terminate()
        }
    }

    func testGlassSettingsScreensStayNavigable() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["appearance-picker"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Rate source"].exists)
        attachScreenshot("Shared Settings appearance", from: app)

        for destination in ["Exchange rates", "Categories", "Import data", "Export data"] {
            let link = app.buttons[destination]
            if !link.isHittable { app.swipeUp() }
            XCTAssertTrue(link.waitForExistence(timeout: 5), destination)
            link.tap()
            let screenTitle = destination == "Import data" ? "Excel import" : destination
            let navigation = app.navigationBars[screenTitle]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5), screenTitle)
            if destination == "Import data" {
                XCTAssertTrue(app.buttons["import-choose"].isHittable)
                attachScreenshot("Excel import appearance", from: app)
            }
            navigation.buttons["Settings"].tap()
        }

        // Isolated ledgers have no CloudKit service. Check the entire Data section.
        app.swipeUp()
        XCTAssertTrue(app.buttons["clear-history"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["iCloud sync"].exists)
        attachScreenshot("Personal Settings without CloudKit", from: app)

        app.tabBars.buttons["Analytics"].tap()
        let filter = app.buttons["analytics-filters"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.tap()
        XCTAssertTrue(app.navigationBars["Filters"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Done"].isEnabled)
    }

    func testAnalyticsDisplaysExpenseAndSharesBothFormats() {
        let app = XCUIApplication()
        app.launchEnvironment["EXPENSES_TEST_STORE"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons["add-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("13")
        app.buttons["expense-save"].tap()
        XCTAssertTrue(app.buttons["expense-row"].waitForExistence(timeout: 5))
        app.buttons["add-expense"].tap()
        let category = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Category")).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        app.buttons["🩺 Health"].tap()
        XCTAssertTrue(app.buttons["Category, 🩺 Health"].waitForExistence(timeout: 5))
        XCTAssertTrue(amount.wait(for: \.isHittable, toEqual: true, timeout: 5))
        amount.tap()
        amount.typeText("7")
        app.buttons["expense-save"].tap()
        let healthRow = app.buttons.matching(identifier: "expense-row")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Health")).firstMatch
        XCTAssertTrue(healthRow.waitForExistence(timeout: 5))
        app.tabBars.buttons["Analytics"].tap()
        let total = app.staticTexts["analytics-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        XCTAssertTrue(total.label.contains("20.00"))
        XCTAssertTrue(app.staticTexts["Spending by category"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Compact category analytics"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Trend"].tap()
        XCTAssertTrue(app.staticTexts["Spending over time"].exists)
        XCTAssertTrue(total.label.contains("20.00"))
        app.buttons["analytics-previous-month"].tap()
        XCTAssertTrue(total.label.contains("0.00"))
        app.buttons["analytics-next-month"].tap()
        XCTAssertTrue(total.label.contains("20.00"))
        let reportActions = app.buttons["Report actions"]
        reportActions.tap()
        app.buttons["Export PDF"].tap()
        let saveToFiles = app.cells.matching(NSPredicate(format: "label == %@", "Save to Files")).firstMatch
        XCTAssertTrue(saveToFiles.waitForExistence(timeout: 15))
        let closeShareSheet = app.buttons["header.closeButton"]
        XCTAssertTrue(closeShareSheet.wait(for: \.isHittable, toEqual: true, timeout: 5))
        closeShareSheet.tap()
        XCTAssertTrue(closeShareSheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(reportActions.wait(for: \.isHittable, toEqual: true, timeout: 5))
        reportActions.tap()
        app.buttons["Export CSV"].tap()
        XCTAssertTrue(saveToFiles.waitForExistence(timeout: 15))
    }
}
