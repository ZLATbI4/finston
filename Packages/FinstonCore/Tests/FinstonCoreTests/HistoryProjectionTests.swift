import FinstonCore
import Foundation
import XCTest

final class HistoryProjectionTests: XCTestCase {
    func testSearchReusesRoundedRowsAndPreservesFilteredPeriodTotals() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 2, day: 29)))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 3, day: 1)))
        let category = UUID()
        let matched = Expense(date: day.addingTimeInterval(300), amount: 1, currency: "THB",
                              category: category, note: "Cafe", tags: ["Wórk"])
        let other = Expense(date: day.addingTimeInterval(200), amount: 1, currency: "THB", category: category)
        let missing = Expense(date: day.addingTimeInterval(100), amount: 10, currency: "XTS", category: category)
        let income = Expense(date: day, amount: 2, currency: "USD", category: category, operationType: .income)
        let excluded = Expense(date: day, amount: 10, currency: "USD", category: UUID())
        let key = RateKey(month: Month(day, calendar: calendar), source: "THB", target: "USD")
        var ledger = Ledger()
        ledger.averages[key] = Revision(Decimal(9) / 100)
        ledger.overrides[key] = Revision(Decimal(5) / 1_000)
        for expense in [excluded, other, matched, missing, income] { ledger.put(expense) }
        let entries = LedgerEntries(ledger)
        let rates = RateBook(ledger: ledger, quotes: [:], now: now, calendar: calendar)
        let history = try XCTUnwrap(HistoryProjection(candidates: entries.between(day, and: now),
                                                      filter: ExpenseFilter(category: category), rates: rates))

        XCTAssertEqual(history.days.map(\.id), [day])
        XCTAssertEqual(history.days.flatMap(\.rows).map(\.id), [matched.id, other.id, missing.id, income.id])
        XCTAssertEqual(history.totals.expenses.amount, Decimal(2) / 100)
        XCTAssertEqual(history.totals.expenses.converted, 2)
        XCTAssertEqual(history.totals.expenses.missing, 1)
        XCTAssertEqual(history.totals.income.amount, 2)
        XCTAssertEqual(history.rateKeys, [key, RateKey(month: key.month, source: "XTS", target: "USD")])

        let result = try XCTUnwrap(history.days(matching: "#work CAFÉ"))
        XCTAssertEqual(result.flatMap(\.rows).map(\.id), [matched.id])
        XCTAssertEqual(result.first?.totals.expenses.amount, Decimal(1) / 100)
        XCTAssertEqual(result.first?.totals.expenses.missing, 0)
        XCTAssertEqual(history.totals.expenses.amount, Decimal(2) / 100)
    }
}
