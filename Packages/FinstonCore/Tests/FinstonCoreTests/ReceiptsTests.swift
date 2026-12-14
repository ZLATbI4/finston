import FinstonCore
import Foundation
import XCTest

final class ReceiptsTests: XCTestCase {
    func testReceiptFilesAndMetadataPersistAndRemoveIndependently() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let index = LedgerFile(url: directory.appending(path: "ledger.json"))
        let assets = ReceiptFileStore(directory: directory.appending(path: "receipts"))
        var ledger = Ledger()
        let expense = Expense(amount: 25, currency: "USD", category: UUID(), tags: ["work"])
        let first = ReceiptAttachment(expenseID: expense.id)
        let second = ReceiptAttachment(expenseID: expense.id)
        let firstBytes = Data([0xff, 0xd8, 1, 0xff, 0xd9])
        let secondBytes = Data([0xff, 0xd8, 2, 0xff, 0xd9])
        ledger.put(expense)
        ledger.put(first)
        ledger.put(second)
        try assets.write(firstBytes, for: first.id)
        try assets.write(secondBytes, for: second.id)
        try index.write(ledger)

        var reloaded = try index.read()
        XCTAssertEqual(Set(reloaded.receipts(for: expense.id).map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(reloaded.entries.first?.tags, ["work"])
        XCTAssertEqual(try Data(contentsOf: assets.url(for: first.id)), firstBytes)
        reloaded.removeReceipt(first.id)
        try index.write(reloaded)
        try assets.remove(first.id)
        XCTAssertFalse(assets.contains(first.id))
        XCTAssertEqual(try index.read().receipts(for: expense.id), [second])
        XCTAssertEqual(try Data(contentsOf: assets.url(for: second.id)), secondBytes)

        var downloaded = Ledger()
        downloaded.merge(cloudItems: try JSONDecoder().decode([CloudItem].self, from: JSONEncoder().encode(reloaded.cloudItems)))
        XCTAssertEqual(downloaded.receipts(for: expense.id), [second])
        downloaded.deleteExpense(expense.id)
        downloaded.merge(reloaded)
        XCTAssertTrue(downloaded.receipts(for: expense.id).isEmpty)
    }

    func testSearchMatchesNotesAndTagsAndSupportsLegacyData() throws {
        let legacy = Expense(amount: 7, currency: "USD", category: UUID(), note: "Café on the way")
        let roundTrip = try JSONDecoder().decode(Expense.self, from: JSONEncoder().encode(legacy))
        XCTAssertNil(roundTrip.tags)
        XCTAssertTrue(ExpenseSearch.matches("CAFE", expense: roundTrip))
        XCTAssertFalse(ExpenseSearch.matches("#cafe", expense: roundTrip))

        let tags = ExpenseSearch.tags(from: " Travel, #кофе, travel,\n Work lunch ")
        XCTAssertEqual(tags, ["Travel", "кофе", "Work lunch"])
        let expense = Expense(amount: 7, currency: "USD", category: UUID(), note: "Train ticket", tags: tags)
        XCTAssertTrue(ExpenseSearch.matches("TICKET #travel", expense: expense))
        XCTAssertTrue(ExpenseSearch.matches("КОФЕ", expense: expense))
        XCTAssertTrue(ExpenseSearch.matches("   ", expense: expense))
        XCTAssertFalse(ExpenseSearch.matches("flight", expense: expense))
    }

    func testNoteSuggestionsUseRecentDistinctSavedNotes() {
        var ledger = Ledger()
        let category = UUID()
        let notes = ["Old café", "Train ticket", "cafe stop", "Café at work", "  Café stop ", "", "Deleted café"]
        let entries = notes.enumerated().map { index, note in
            Expense(date: Date(timeIntervalSince1970: TimeInterval(index)), amount: 5, currency: "USD",
                    category: category, note: note, operationType: index == 3 ? .income : .expense)
        }
        for entry in entries { ledger.put(entry) }
        ledger.deleteExpense(entries[6].id)

        XCTAssertEqual(ExpenseSearch.noteSuggestions(for: " ", in: ledger), ["Café stop", "Café at work", "Train ticket"])
        XCTAssertEqual(ExpenseSearch.noteSuggestions(for: " CAFE ", in: ledger), ["Café stop", "Café at work", "Old café"])
        XCTAssertEqual(ExpenseSearch.noteSuggestions(for: "cafe stop", in: ledger), [])
        XCTAssertEqual(ExpenseSearch.noteSuggestions(for: "train", in: ledger, excluding: entries[1].id), [])
    }
}
