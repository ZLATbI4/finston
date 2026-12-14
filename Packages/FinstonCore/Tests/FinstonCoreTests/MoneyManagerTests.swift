import FinstonCore
import Foundation
import XCTest

final class MoneyManagerTests: XCTestCase {
    func testClearHistorySurvivesMergeAndAllowsExplicitReimport() throws {
        let source = try MoneyManagerFile(data: workbook("money-manager-mixed", override: "MONEY_MANAGER_MIXED_FIXTURE"))
        var ledger = Ledger()
        XCTAssertEqual(source.apply(to: &ledger), 4)
        let entry = try XCTUnwrap(ledger.entries.first)
        let receipt = ReceiptAttachment(expenseID: entry.id)
        ledger.put(receipt)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = LedgerFile(url: directory.appending(path: "ledger.json"))
        let receipts = ReceiptFileStore(directory: directory.appending(path: "receipts"))
        try receipts.write(Data([1, 2, 3]), for: receipt.id)
        let previous = ledger
        _ = try file.commit(to: previous, receiptFiles: receipts) { $0.clearHistory() }
        ledger = try file.read()
        XCTAssertFalse(receipts.contains(receipt.id))
        ledger.merge(previous)
        XCTAssertTrue(ledger.entries.isEmpty)
        XCTAssertTrue(ledger.receipts(for: entry.id).isEmpty)
        XCTAssertEqual(ledger.choices, previous.choices)
        XCTAssertEqual(source.apply(to: &ledger), 4)
        XCTAssertEqual(source.apply(to: &ledger), 0)
    }

    func testMixedWorkbookAndLegacyExpenseOnlyImport() throws {
        let data = try workbook("money-manager-mixed", override: "MONEY_MANAGER_MIXED_FIXTURE")
        let source = try MoneyManagerFile(data: data)
        let income = try XCTUnwrap(source.rows.first { $0.operationType == .income })
        let expenses = source.rows.filter { $0.operationType == .expense }
        XCTAssertEqual(expenses.count, 3)
        XCTAssertEqual(source.rows.count, 4)

        var fresh = Ledger()
        XCTAssertEqual(source.apply(to: &fresh), 4)
        XCTAssertEqual(source.apply(to: &fresh), 0)
        XCTAssertEqual(fresh.entries.filter { $0.operationType == .expense }.count, 3)
        let newIncome = try XCTUnwrap(fresh.entries.first { $0.operationType == .income })
        XCTAssertTrue(newIncome.amount == income.amount && newIncome.currency == income.currency && newIncome.date == income.date)
        XCTAssertEqual(fresh.choices[newIncome.category]?.value?.operationType, .income)

        for entry in fresh.entries {
            let choice = try XCTUnwrap(fresh.choices[entry.category]?.value)
            let row = try XCTUnwrap(source.rows.first { $0.fingerprint == entry.importFingerprint })
            XCTAssertEqual(choice.emoji, Choice.splitLabel(row.category).emoji ?? Choice.defaultCategoryEmoji)
            if let name = row.subcategory {
                let childID = try XCTUnwrap(entry.subcategory)
                let child = try XCTUnwrap(fresh.choices[childID]?.value)
                XCTAssertEqual(child.emoji, Choice.splitLabel(name).emoji ?? Choice.defaultCategoryEmoji)
                XCTAssertEqual(child.parent, choice.id)
            }
        }

        var legacy = Ledger()
        let category = try XCTUnwrap(legacy.options(.category).first)
        for row in expenses {
            legacy.put(Expense(date: row.date, amount: row.amount, currency: row.currency,
                               category: category.id, importFingerprint: row.fingerprint))
        }
        legacy.imports[source.fingerprint] = Revision(true)
        XCTAssertEqual(source.matchingRows(in: legacy).count, 3)
        XCTAssertEqual(source.pendingRows(in: legacy).map(\.id), [income.id])
        XCTAssertEqual(source.apply(to: &legacy), 1)
        XCTAssertEqual(legacy.entries.count, 4)
        XCTAssertEqual(source.apply(to: &legacy), 0)
    }

    func testMappedImportValidatesAllPathsBeforeWritingAndReusesDestinations() throws {
        let source = try MoneyManagerFile(data: workbook("money-manager-mixed", override: "MONEY_MANAGER_MIXED_FIXTURE"))
        var ledger = Ledger()
        let parent = try XCTUnwrap(ledger.options(.category).first)
        let moved = Choice(kind: .category, name: "Imported travel")
        let child = Choice(kind: .subcategory, parent: moved.id, name: "Tickets")
        let income = try XCTUnwrap(ledger.options(.category, operationType: .income).first)
        var routes: [MoneyManagerFile.GroupKey: MoneyManagerFile.Destination] = [:]
        let groups = source.rows.map { MoneyManagerFile.GroupKey(category: $0.categoryKey, child: $0.subcategory) }
        for group in groups {
            let route: MoneyManagerFile.Destination
            if group.category.operationType == .income {
                route = .init(parent: income.id, child: nil)
            } else if group.child == nil {
                route = .init(parent: parent.id, child: nil)
            } else {
                route = .init(parent: moved.id, child: child.id)
            }
            routes[group] = route
        }
        let unused = Choice(kind: .category, name: "Mapped away")
        let unusedChild = Choice(kind: .subcategory, parent: unused.id, name: "Mapped away child")
        let planned = [moved.id: moved, child.id: child, unused.id: unused, unusedChild.id: unusedChild]
        let original = ledger
        guard case .selectionChanged = source.apply(to: &ledger, destinations: routes, planned: planned, payments: [:],
                                                    keepingMatches: [], expectedRowIDs: []) else {
            return XCTFail("Concurrent row changes must return to preview")
        }
        XCTAssertEqual(ledger, original)
        let changed = try XCTUnwrap(groups.first(where: { $0.category.operationType == .expense }))
        var invalid = routes
        invalid[changed] = .init(parent: parent.id, child: child.id)
        guard case .review(changed) = source.apply(to: &ledger, destinations: invalid, planned: planned, payments: [:], keepingMatches: []) else {
            return XCTFail("Stale or unrelated child must return its source group for review")
        }
        XCTAssertEqual(ledger, original)
        guard case .saved(4) = source.apply(to: &ledger, destinations: routes, planned: planned, payments: [:], keepingMatches: []) else {
            return XCTFail("Expected all four original rows")
        }
        XCTAssertEqual(ledger.choices.count, original.choices.count + 2)
        for (row, key) in zip(source.rows, groups) {
            let entry = try XCTUnwrap(ledger.entries.first { $0.importFingerprint == row.fingerprint })
            XCTAssertEqual(entry.category, routes[key]?.parent)
            XCTAssertEqual(entry.subcategory, routes[key]?.child)
            XCTAssertEqual(entry.amount, row.amount)
            XCTAssertEqual(entry.currency, row.currency)
            XCTAssertEqual(entry.note, row.note)
        }
        guard case .saved(0) = source.apply(to: &ledger, destinations: routes, planned: planned, payments: [:], keepingMatches: []) else {
            return XCTFail("Mapped rows must retain their original repeat-import identity")
        }
    }

    func testMappedWorkbookCreatesChoicesOnlyForInsertedOperations() throws {
        let source = try MoneyManagerFile(data: workbook("money-manager-mixed", override: "MONEY_MANAGER_MIXED_FIXTURE"))
        var ledger = Ledger()
        let food = try XCTUnwrap(ledger.options(.category).first { $0.localizationKey == "choice.food" })
        let groceries = try XCTUnwrap(ledger.options(.subcategory, parent: food.id).first { $0.localizationKey == "choice.groceries" })
        let income = try XCTUnwrap(ledger.options(.category, operationType: .income).first)
        let unused = Choice(kind: .category, name: "Market")
        let unusedChild = Choice(kind: .subcategory, parent: unused.id, name: "Supermarket")
        let planned = [unused.id: unused, unusedChild.id: unusedChild]
        let originalChoices = ledger.choices
        var routes: [MoneyManagerFile.GroupKey: MoneyManagerFile.Destination] = [:]
        for row in source.rows {
            let key = MoneyManagerFile.GroupKey(category: row.categoryKey, child: row.subcategory)
            routes[key] = .init(parent: row.operationType == .expense ? food.id : income.id,
                                child: row.operationType == .expense && row.subcategory != nil ? groceries.id : nil)
        }
        guard case .saved(4) = source.apply(to: &ledger, destinations: routes, planned: planned, payments: [:], keepingMatches: []) else {
            return XCTFail("Expected four operations mapped to existing choices")
        }
        XCTAssertEqual(ledger.choices, originalChoices)
        for row in source.rows {
            let entry = try XCTUnwrap(ledger.entries.first { $0.importFingerprint == row.fingerprint })
            XCTAssertEqual(entry.subcategory, routes[.init(category: row.categoryKey, child: row.subcategory)]?.child)
        }

        // A partially restored ledger can contain row IDs before the file marker arrives.
        ledger.imports.removeAll()
        let existing = ledger.entries
        ledger.deleteExpense(try XCTUnwrap(existing.first).id)
        let remaining = ledger.expenses
        for key in Array(routes.keys) where key.category.operationType == .expense {
            routes[key] = .init(parent: unused.id, child: unusedChild.id)
        }
        XCTAssertTrue(source.pendingRows(in: ledger).isEmpty)
        guard case .saved(0) = source.apply(to: &ledger, destinations: routes, planned: planned, payments: [:],
                                           keepingMatches: Set(source.rows.map(\.id))) else {
            return XCTFail("Previously recorded row IDs cannot create categories")
        }
        XCTAssertEqual(ledger.choices, originalChoices)
        XCTAssertEqual(ledger.expenses, remaining)
    }

    func testWorkbookDatesAndImportFingerprintsIgnoreTheLocalCalendar() throws {
        let data = try workbook("money-manager-expenses", override: "MONEY_MANAGER_FIXTURE")
        let timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        let reference = try MoneyManagerFile(data: data, calendar: gregorian)
        var ledger = Ledger()
        XCTAssertEqual(reference.apply(to: &ledger), 3168)

        for identifier in [Calendar.Identifier.buddhist, .japanese] {
            var local = Calendar(identifier: identifier)
            local.timeZone = timeZone
            let parsed = try MoneyManagerFile(data: data, calendar: local)
            XCTAssertEqual(parsed.rows.count, reference.rows.count, "\(identifier)")
            XCTAssertEqual(parsed.skipped.count, 0, "\(identifier)")
            XCTAssertTrue(parsed.rows.map(\.date) == reference.rows.map(\.date), "\(identifier)")
            XCTAssertTrue(parsed.rows.map(\.fingerprint) == reference.rows.map(\.fingerprint), "\(identifier)")
            XCTAssertEqual(parsed.matchingRows(in: ledger).count, 3168, "\(identifier)")
            XCTAssertEqual(parsed.apply(to: &ledger), 0, "\(identifier)")
        }
    }

    func testExpenseWorkbookAndRepeatedImport() throws {
        let data = try workbook("money-manager-expenses", override: "MONEY_MANAGER_FIXTURE")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        let source = try MoneyManagerFile(data: data, calendar: calendar)
        XCTAssertEqual(source.rows.count, 3168)
        XCTAssertEqual(source.skipped.count, 0)
        XCTAssertEqual(Set(source.rows.map(\.currency)), Set(["RON", "THB", "UAH", "USD", "JPY", "EUR"]))
        XCTAssertEqual(source.rows.count { $0.subcategory != nil }, 2450)

        var ledger = Ledger()
        XCTAssertEqual(source.apply(to: &ledger), 3168)
        let decorated = try XCTUnwrap(source.rows.first { row in
            Choice.splitLabel(row.category).emoji != nil && row.subcategory.flatMap { Choice.splitLabel($0).emoji } != nil
        })
        let expense = try XCTUnwrap(ledger.entries.first { $0.importFingerprint == decorated.fingerprint })
        let category = try XCTUnwrap(ledger.choices[expense.category]?.value)
        let subcategoryID = try XCTUnwrap(expense.subcategory)
        let subcategory = try XCTUnwrap(ledger.choices[subcategoryID]?.value)
        XCTAssertEqual(category.name, Choice.splitLabel(decorated.category).name)
        XCTAssertEqual(category.emoji, Choice.splitLabel(decorated.category).emoji)
        let childLabel = Choice.splitLabel(try XCTUnwrap(decorated.subcategory))
        XCTAssertEqual(subcategory.name, childLabel.name)
        XCTAssertEqual(subcategory.emoji, childLabel.emoji)
        XCTAssertEqual(subcategory.parent, category.id)
        XCTAssertEqual(source.matchingRows(in: ledger).count, 3168)
        XCTAssertEqual(source.apply(to: &ledger), 0)
        let roundTrip = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(roundTrip.entries.count, 3168)
        XCTAssertEqual(roundTrip.entries.compactMap(\.importFingerprint).count, 3168)
        var restored = roundTrip
        XCTAssertEqual(source.apply(to: &restored), 0)
    }

    private func workbook(_ name: String, override variable: String) throws -> Data {
        if let path = ProcessInfo.processInfo.environment[variable] {
            return try Data(contentsOf: URL(fileURLWithPath: path))
        }
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "xlsx", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }
}
