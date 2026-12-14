import FinstonCore
import Foundation
import XCTest

final class LedgerTests: XCTestCase {
    func testMoveCategoryAndSubcategoryPreservesOperationsAndValidatesTheWholeDestination() throws {
        var ledger = Ledger()
        let source = Choice(kind: .category, name: "Office")
        let child = Choice(kind: .subcategory, parent: source.id, name: "Supplies")
        let target = Choice(kind: .category, name: "Work")
        let destination = Choice(kind: .subcategory, parent: target.id, name: "Purchases")
        ledger.put(source)
        ledger.put(child)
        var direct = Expense(amount: 3, currency: "THB", category: source.id)
        var nested = Expense(amount: 2, currency: "EUR", category: source.id, subcategory: child.id,
                             note: "Paper", importFingerprint: "original", tags: ["Reimburse"])
        ledger.put(direct)
        ledger.put(nested)
        let receipt = ReceiptAttachment(expenseID: nested.id)
        ledger.put(receipt)
        XCTAssertEqual(LedgerEntries(ledger).categoryCounts, [source.id: 2, child.id: 1])
        let before = ledger
        let income = try XCTUnwrap(ledger.options(.category, operationType: .income).first)
        XCTAssertFalse(ledger.moveAndRemove(source.id, to: income.id, child: nil))
        XCTAssertFalse(ledger.moveAndRemove(source.id, to: target.id, child: child.id, creating: [target]))
        XCTAssertEqual(ledger, before)
        XCTAssertTrue(ledger.moveAndRemove(child.id, to: source.id, child: nil))
        nested.subcategory = nil
        XCTAssertEqual(ledger.expenses[nested.id]?.value, nested)
        XCTAssertNil(ledger.choices[child.id]?.value)
        XCTAssertTrue(ledger.moveAndRemove(source.id, to: target.id, child: destination.id, creating: [target, destination]))
        direct.category = target.id
        direct.subcategory = destination.id
        nested.category = target.id
        nested.subcategory = destination.id
        XCTAssertEqual(ledger.expenses[nested.id]?.value, nested)
        XCTAssertEqual(ledger.expenses[direct.id]?.value, direct)
        XCTAssertNil(ledger.choices[source.id]?.value)
        let reopened = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(reopened.receipts(for: nested.id), [receipt])
        XCTAssertEqual(LedgerEntries(reopened).categoryCounts, [target.id: 2, destination.id: 2])
    }

    func testExpenseSurvivesReopeningTheLedger() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "ledger.json")
        let file = LedgerFile(url: url)
        var ledger = try file.read()
        let entry = Expense(amount: Decimal(string: "17.82")!, currency: "THB", category: ledger.options(.category)[0].id)
        ledger.put(entry)
        try file.write(ledger)
        XCTAssertEqual(try LedgerFile(url: url).read().entries, [entry])
    }

    func testDateIndexMatchesDayFilterAndPreservesLedgerOrder() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2025, month: 3, day: 9)))
        let day = try XCTUnwrap(calendar.dateInterval(of: .day, for: date))
        var ledger = Ledger()
        let category = try XCTUnwrap(ledger.options(.category).first).id
        let firstID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-00000000000A"))
        let secondID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-00000000000B"))
        let first = Expense(id: firstID, date: day.start, amount: 1, currency: "USD", category: category)
        let second = Expense(id: secondID, date: day.start, amount: 2, currency: "USD", category: category)
        let latest = Expense(date: day.end.addingTimeInterval(-1), amount: 3, currency: "USD", category: category)
        let next = Expense(date: day.end, amount: 4, currency: "USD", category: category)
        let previous = Expense(date: day.start.addingTimeInterval(-1), amount: 5, currency: "USD", category: category)
        let deleted = Expense(date: day.start, amount: 6, currency: "USD", category: category)
        for expense in [next, second, first, deleted, latest, previous] { ledger.put(expense) }
        ledger.deleteExpense(deleted.id)

        let index = LedgerEntries(ledger)
        let filter = ExpenseFilter(from: day.start, through: day.start)
        XCTAssertEqual(Array(index.between(day.start, and: day.end)), [latest, first, second])
        XCTAssertEqual(Array(index.candidates(for: filter, calendar: calendar)), ledger.entries.filter {
            filter.contains($0, calendar: calendar)
        })
        XCTAssertEqual(Array(index.between(day.end)), [next])
        XCTAssertEqual(Array(index.between(nil, and: day.start)), [previous])
        XCTAssertTrue(index.between(day.end, and: day.start).isEmpty)
    }

    func testFailedCommitRollsBackNewReceiptAndCanBeRetried() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = LedgerFile(url: directory.appending(path: "ledger.json"))
        let receipts = ReceiptFileStore(directory: directory.appending(path: "receipts"))
        var initial = Ledger()
        let category = try XCTUnwrap(initial.options(.category).first).id
        let existing = Expense(amount: 5, currency: "USD", category: category)
        initial.put(existing)
        try file.write(initial)
        let invalidFile = LedgerFile(url: file.url.appending(path: "ledger.json"))
        let expense = Expense(amount: 10, currency: "USD", category: category)
        let receipt = ReceiptAttachment(expenseID: expense.id)
        let images = [receipt.id: Data([1, 2, 3])]
        let addExpense: (inout Ledger) -> UUID = {
            $0.put(expense)
            $0.put(receipt)
            return expense.id
        }

        XCTAssertThrowsError(try invalidFile.commit(to: initial, receiptFiles: receipts, images: images, addExpense))
        XCTAssertFalse(receipts.contains(receipt.id))
        XCTAssertEqual(try file.read(), initial)

        let added = try file.commit(to: initial, receiptFiles: receipts, images: images, addExpense)
        let saved = try XCTUnwrap(added.ledger)
        XCTAssertEqual(added.value, expense.id)
        XCTAssertEqual(Set(try XCTUnwrap(added.entries).all.map(\.id)), [existing.id, expense.id])
        XCTAssertEqual(try file.read(), saved)
        XCTAssertTrue(receipts.contains(receipt.id))

        let updated = try file.commit(to: saved, receiptFiles: receipts) { $0.reportCurrency = Revision("EUR") }
        XCTAssertNil(updated.entries)
        XCTAssertEqual(try file.read().currency, "EUR")
        XCTAssertEqual(try file.read().receipts(for: expense.id), [receipt])
    }

    func testCommitRejectsAnExistingReceiptIDAndKeepsItsFile() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = LedgerFile(url: directory.appending(path: "ledger.json"))
        let receipts = ReceiptFileStore(directory: directory.appending(path: "receipts"))
        var ledger = Ledger()
        let expense = Expense(amount: 5, currency: "USD", category: try XCTUnwrap(ledger.options(.category).first).id)
        let receipt = ReceiptAttachment(expenseID: expense.id)
        ledger.put(expense)
        ledger.put(receipt)
        let original = Data([1, 2, 3])
        try receipts.write(original, for: receipt.id)
        try file.write(ledger)

        let invalidFile = LedgerFile(url: file.url.appending(path: "ledger.json"))
        XCTAssertThrowsError(try invalidFile.commit(to: ledger, receiptFiles: receipts, images: [receipt.id: Data([4])]) {
            $0.reportCurrency = Revision("EUR")
        })
        XCTAssertEqual(try Data(contentsOf: receipts.url(for: receipt.id)), original)
        XCTAssertEqual(try file.read(), ledger)

        XCTAssertThrowsError(try file.commit(to: ledger, receiptFiles: receipts, images: [receipt.id: Data([4])]) {
            $0.reportCurrency = Revision("EUR")
        })
        XCTAssertEqual(try Data(contentsOf: receipts.url(for: receipt.id)), original)
        XCTAssertEqual(try file.read(), ledger)
    }
}

extension LedgerTests {
    func testLegacyCategoryEmojiCanBeReplacedOrRemovedWithoutChangingIdentity() throws {
        let categoryID = UUID()
        let categoryJSON = """
        {"id":"\(categoryID.uuidString)","kind":"category","name":"👩🏽‍🍳 Meals","archived":false}
        """
        var category = try JSONDecoder().decode(Choice.self, from: Data(categoryJSON.utf8))
        XCTAssertEqual(category.name, "Meals")
        XCTAssertEqual(category.emoji, "👩🏽‍🍳")
        XCTAssertEqual(Choice.splitLabel("Coffee ☕️").name, "Coffee")
        XCTAssertEqual(Choice.splitLabel("Coffee ☕️").emoji, "☕️")
        XCTAssertEqual(Choice.splitLabel("👯").emoji, "👯")
        XCTAssertEqual(Choice.splitLabel("24/7").name, "24/7")
        XCTAssertTrue(Choice.isEmoji("1️⃣"))
        XCTAssertTrue(Choice.isEmoji("✌🏽"))
        XCTAssertFalse(Choice.isEmoji("1"))

        var ledger = Ledger()
        let child = Choice(kind: .subcategory, parent: category.id, name: "Coffee ☕️")
        let expense = Expense(amount: 12, currency: "USD", category: category.id, subcategory: child.id)
        ledger.put(child)
        ledger.put(expense)
        category.name = "Dining"
        category.emoji = "🍽️"
        ledger.put(category)

        let payload = try JSONEncoder().encode(ledger.cloudItems)
        var other = Ledger()
        other.merge(cloudItems: try JSONDecoder().decode([CloudItem].self, from: payload))
        XCTAssertEqual(other.choices[categoryID]?.value, category)
        XCTAssertEqual(other.options(.subcategory, parent: categoryID), [child])
        XCTAssertEqual(other.entries, [expense])

        category.emoji = nil
        ledger.put(category)
        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(restored.choices[categoryID]?.value?.name, "Dining")
        XCTAssertEqual(restored.choices[categoryID]?.value?.emoji, Choice.defaultCategoryEmoji)
        XCTAssertEqual(restored.entries, [expense])
    }

    func testNeutralEmojiForNewAndLegacyCategories() throws {
        for type in [OperationType.expense, .income] {
            let category = Choice(kind: .category, name: "Personal", operationType: type)
            var child = Choice(kind: .subcategory, parent: category.id, name: "Books", emoji: " ", operationType: type)
            XCTAssertEqual(category.emoji, "🔵")
            XCTAssertEqual(child.emoji, "🔵")
            child.emoji = "📚"
            XCTAssertEqual(child.emoji, "📚")
            child.emoji = nil
            XCTAssertEqual(child.emoji, "🔵")
        }
        let legacy = #"{"id":"00000000-0000-4000-8000-000000000088","kind":"category","name":"Books","archived":true}"#
        let decoded = try JSONDecoder().decode(Choice.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded.emoji, "🔵")
        XCTAssertTrue(decoded.archived)
        XCTAssertNil(Choice(kind: .payment, name: "Cash").emoji)
    }

    func testLegacyPictureWithoutPresentationSelectorIsAnIndependentEmoji() throws {
        let id = UUID()
        let picture = "\u{1F5BC}"
        let json = """
        {"id":"\(id.uuidString)","kind":"category","name":"\(picture) Culture","archived":false}
        """
        let legacy = try JSONDecoder().decode(Choice.self, from: Data(json.utf8))
        XCTAssertEqual(legacy.name, "Culture")
        XCTAssertEqual(legacy.emoji, picture)
        XCTAssertEqual(legacy.id, id)
        XCTAssertEqual(Choice.splitLabel("24/7").name, "24/7")
        XCTAssertNil(Choice.splitLabel("24/7").emoji)
    }

    func testArchiveRetainsExpenseAndHidesChoice() throws {
        var ledger = Ledger()
        let category = try XCTUnwrap(ledger.options(.category).first)
        let method = Choice(kind: .payment, name: "Apple Pay")
        ledger.put(method)
        let expense = Expense(amount: 100, currency: "THB", category: category.id, payment: method.id)
        ledger.put(expense)
        ledger.remove(method)
        XCTAssertFalse(ledger.options(.payment).contains { $0.id == method.id })
        XCTAssertEqual(ledger.choices[method.id]?.value?.name, "Apple Pay")
        XCTAssertEqual(ledger.entries, [expense])
        XCTAssertEqual(ledger.entries.filter { ExpenseFilter(payment: method.id).contains($0) }, [expense])
    }

    func testOfflineChoiceDeletionKeepsReferencedCatalogEntriesAfterMerge() throws {
        var base = Ledger()
        let category = Choice(kind: .category, name: "Custom dining", emoji: "🥗")
        let child = Choice(kind: .subcategory, parent: category.id, name: "Lunch")
        let unused = Choice(kind: .subcategory, parent: category.id, name: "Breakfast")
        let payment = Choice(kind: .payment, name: "Voucher")
        for choice in [category, child, unused, payment] { base.put(choice) }

        var deleting = base
        deleting.remove(category)
        deleting.remove(payment)
        var adding = base
        let expense = Expense(amount: 12, currency: "USD", category: category.id, subcategory: child.id, payment: payment.id)
        adding.put(expense)

        let deletions = try JSONDecoder().decode([CloudItem].self, from: JSONEncoder().encode(deleting.cloudItems))
        var restoredFirst = Ledger()
        restoredFirst.merge(cloudItems: deletions)
        XCTAssertNil(restoredFirst.choices[category.id]?.value)
        restoredFirst.merge(cloudItems: [.expense(expense.id, try XCTUnwrap(adding.expenses[expense.id]))])

        var mergedOnDeleting = deleting
        mergedOnDeleting.merge(cloudItems: adding.cloudItems)
        adding.merge(cloudItems: deletions)
        for ledger in [mergedOnDeleting, adding, restoredFirst] {
            XCTAssertEqual(ledger.entries, [expense])
            for choice in [category, child, payment] {
                var archived = choice
                archived.archived = true
                XCTAssertEqual(ledger.choices[choice.id]?.value, archived)
            }
            XCTAssertNil(ledger.choices[unused.id]?.value)
        }
        XCTAssertEqual(mergedOnDeleting, adding)
        let merged = adding
        adding.merge(cloudItems: deletions)
        XCTAssertEqual(adding, merged)
    }

    func testLegacyChoiceDeletionRecoversTheLabelFromAnotherLedger() throws {
        let category = Choice(kind: .category, name: "Renamed category", emoji: "🍜")
        let expense = Expense(amount: 12, currency: "USD", category: category.id)
        let created = Date(timeIntervalSince1970: 1_800_000_000)
        var ledger = Ledger()
        ledger.choices[category.id] = Revision(category, timestamp: created)
        ledger.put(expense)
        let deletion = CloudItem.choice(category.id, Revision(nil, timestamp: created.addingTimeInterval(1)))
        let payload = try JSONEncoder().encode([deletion])

        ledger.merge(cloudItems: try JSONDecoder().decode([CloudItem].self, from: payload))
        let retained = try XCTUnwrap(ledger.choices[category.id]?.value)
        XCTAssertTrue(retained.archived)
        XCTAssertEqual(retained.name, category.name)
        XCTAssertEqual(retained.emoji, category.emoji)
        XCTAssertEqual(ledger.entries, [expense])
    }

    func testSyncMergesSeparateEditsAndNeverResurrectsOlderDeletedExpense() throws {
        var first = Ledger()
        var second = Ledger()
        let category = try XCTUnwrap(first.options(.category).first)
        let expense = Expense(amount: 15, currency: "USD", category: category.id)
        first.expenses[expense.id] = Revision(expense, timestamp: Date(timeIntervalSince1970: 1))
        let offline = Expense(amount: 25, currency: "THB", category: category.id)
        second.put(offline)
        let manual = RateKey(month: Month(.now), source: "THB", target: "USD")
        second.overrides[manual] = Revision(Decimal(string: "0.032"))
        let payload = try JSONEncoder().encode(second.cloudItems)
        first.merge(cloudItems: try JSONDecoder().decode([CloudItem].self, from: payload))
        let received = first
        first.merge(cloudItems: second.cloudItems)
        XCTAssertEqual(first, received)
        XCTAssertEqual(first.entries.count, 2)
        XCTAssertEqual(first.overrides[manual]?.value, Decimal(string: "0.032"))

        second.merge(first)
        second.expenses[expense.id] = Revision(nil, timestamp: Date(timeIntervalSince1970: 2))
        first.merge(second)
        first.merge(received)
        XCTAssertEqual(first.entries, [offline])
    }
}
