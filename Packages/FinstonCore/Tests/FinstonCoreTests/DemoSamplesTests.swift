@testable import FinstonCore
import Foundation
import XCTest

final class DemoSamplesTests: XCTestCase {
    private let timeZone = TimeZone(secondsFromGMT: 0)!

    func testFreshDemoHasVariedPurchasesAndFractionalIncomeThroughToday() throws {
        let now = date(2026, 12, 12)
        var ledger = Ledger()
        XCTAssertTrue(DemoSamples.refresh(&ledger, now: now, timeZone: timeZone))
        let entries = ledger.entries
        let oldest = try XCTUnwrap(entries.last?.date)
        XCTAssertGreaterThanOrEqual(oldest, date(2024, 12, 12))
        XCTAssertLessThan(oldest, date(2024, 12, 13))
        XCTAssertTrue(entries.allSatisfy { $0.date <= now })
        let expenses = entries.filter { $0.operationType == .expense }
        let income = entries.filter { $0.operationType == .income }
        XCTAssertGreaterThan(Set(expenses.map(\.currency)).count, 3)
        XCTAssertGreaterThan(Set(income.map(\.category)).count, 2)
        XCTAssertTrue(income.contains { $0.date >= date(2026, 11, 1) && $0.date < date(2026, 12, 1) })
        XCTAssertTrue(income.allSatisfy { $0.amount != Currencies.rounded($0.amount, currency: "JPY") })
        XCTAssertTrue(income.contains { $0.date == now })
        XCTAssertTrue(expenses.contains { $0.date == now })
        let snapshot = ledger
        XCTAssertFalse(DemoSamples.refresh(&ledger, now: now.addingTimeInterval(60), timeZone: timeZone))
        XCTAssertEqual(ledger, snapshot)
    }

    func testCatchupAfterInactivityPreservesEditsAndDeletions() throws {
        var ledger = Ledger()
        let initial = date(2026, 10, 28)
        XCTAssertTrue(DemoSamples.refresh(&ledger, now: initial, timeZone: timeZone))
        var edited = try XCTUnwrap(ledger.entries.first)
        let deleted = try XCTUnwrap(ledger.entries.dropFirst().first)
        edited.amount = 42.75
        ledger.put(edited)
        ledger.deleteExpense(deleted.id)
        let previous = ledger.expenses
        let resumed = date(2026, 12, 3)
        let encoded = try JSONEncoder().encode(ledger)
        ledger = try JSONDecoder().decode(Ledger.self, from: encoded)
        XCTAssertTrue(DemoSamples.refresh(&ledger, now: resumed, timeZone: timeZone))
        XCTAssertTrue(previous.allSatisfy { ledger.expenses[$0.key] == $0.value })
        let additions = ledger.entries.filter { previous[$0.id] == nil }
        XCTAssertTrue(additions.allSatisfy { $0.date > initial && $0.date <= resumed })
        XCTAssertTrue(additions.contains { $0.operationType == .income && $0.date >= date(2026, 11, 1) && $0.date < date(2026, 12, 1) })
        XCTAssertTrue(additions.contains { $0.operationType == .income && $0.date == resumed })
        XCTAssertFalse(DemoSamples.refresh(&ledger, now: resumed, timeZone: timeZone))
    }

    func testLegacyLedgerKeepsItsRecordsAndGainsPreviousMonthIncome() throws {
        var ledger = Ledger()
        let purchase = UUID(uuidString: "00000000-0000-4000-9000-000000000001")!
        let salary = UUID(uuidString: "00000000-0000-4000-9100-000000000001")!
        let category = try XCTUnwrap(ledger.options(.category).first)
        let incomeCategory = try XCTUnwrap(ledger.options(.category, operationType: .income).first)
        let seededOn = date(2026, 11, 25)
        ledger.expenses[purchase] = Revision(Expense(id: purchase, date: date(2026, 11, 22), amount: 27, currency: "USD",
                                                     category: category.id, note: "Keep this"), timestamp: seededOn)
        ledger.expenses[salary] = Revision(Expense(id: salary, date: date(2026, 11, 1), amount: 2900, currency: "USD",
                                                   category: incomeCategory.id, operationType: .income), timestamp: seededOn)
        ledger.reportCurrency = Revision("IDR")
        let stored = ledger.expenses
        XCTAssertTrue(DemoSamples.refresh(&ledger, now: date(2026, 12, 2), timeZone: timeZone))
        XCTAssertEqual(ledger.currency, "IDR")
        XCTAssertTrue(stored.allSatisfy { ledger.expenses[$0.key] == $0.value })
        let newIncome = ledger.entries.filter { stored[$0.id] == nil && $0.operationType == .income }
        XCTAssertTrue(newIncome.contains { $0.date >= date(2026, 11, 1) && $0.date < seededOn })
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
}
