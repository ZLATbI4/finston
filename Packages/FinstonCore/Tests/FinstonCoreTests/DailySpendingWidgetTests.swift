import Foundation
import XCTest
@testable import FinstonCore

final class DailySpendingWidgetTests: XCTestCase {
    func testIncomeAndExpensesHaveSeparateDailyTotals() throws {
        let now = Date.now
        var ledger = Ledger()
        let expense = try XCTUnwrap(ledger.options(.category).first)
        let income = try XCTUnwrap(ledger.options(.category, operationType: .income).first)
        ledger.put(Expense(date: now, amount: 15, currency: "USD", category: expense.id))
        ledger.put(Expense(date: now, amount: 50, currency: "USD", category: income.id, operationType: .income))
        let rates = RateBook(ledger: ledger, quotes: [:], now: now)
        XCTAssertEqual(DailySpendingSnapshot(rates: rates).amount, 15)
        XCTAssertEqual(DailySpendingSnapshot(rates: rates, operationType: .income).amount, 50)
    }

    func testDemoWidgetNeverFallsBackToPersonalSpending() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let mode = directory.appending(path: "profile")
        let personal = directory.appending(path: "personal")
        let demo = directory.appending(path: "demo")
        let sample = DailySpendingSnapshot(day: .now, currency: "USD", amount: 47)
        let original = try JSONEncoder().encode(sample)
        try original.write(to: personal)
        XCTAssertEqual(DailySpendingWidget.readActive(profileURL: mode, personalURL: personal, demoURL: demo).0, sample)

        try Data("demo".utf8).write(to: mode)
        XCTAssertTrue(DailySpendingWidget.readActive(profileURL: mode, personalURL: personal, demoURL: demo).1)
        XCTAssertNil(DailySpendingWidget.readActive(profileURL: mode, personalURL: personal, demoURL: demo).0)
        let mock = DailySpendingSnapshot(day: .now, currency: "EUR", amount: 13)
        try JSONEncoder().encode(mock).write(to: demo)
        XCTAssertEqual(DailySpendingWidget.readActive(profileURL: mode, personalURL: personal, demoURL: demo).0, mock)

        try Data("personal".utf8).write(to: mode)
        XCTAssertEqual(DailySpendingWidget.readActive(profileURL: mode, personalURL: personal, demoURL: demo).0, sample)
        XCTAssertEqual(try Data(contentsOf: personal), original)
    }

    func testSnapshotUsesReportCurrencyAndManualRatesAndExpiresAfterMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2025, month: 4, day: 5)))
        let now = try XCTUnwrap(calendar.date(byAdding: .hour, value: 18, to: day))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))
        var ledger = Ledger()
        ledger.reportCurrency = Revision("EUR")
        let category = try XCTUnwrap(ledger.options(.category).first?.id)
        ledger.put(Expense(date: day, amount: 60, currency: "THB", category: category))
        ledger.put(Expense(date: now, amount: 2, currency: "EUR", category: category))
        ledger.put(Expense(date: day.addingTimeInterval(-1), amount: 100, currency: "EUR", category: category))
        ledger.put(Expense(date: tomorrow, amount: 100, currency: "EUR", category: category))
        ledger.put(Expense(date: now, amount: 1, currency: "XTS", category: category))
        ledger.overrides[RateKey(month: Month(day, calendar: calendar), source: "THB", target: "EUR")] = Revision(Decimal(3) / 100)
        let snapshot = DailySpendingSnapshot(rates: RateBook(ledger: ledger, quotes: [:], now: now, calendar: calendar))
        XCTAssertEqual(snapshot.amount, Decimal(38) / 10)
        XCTAssertEqual(snapshot.missing, 1)
        XCTAssertEqual(snapshot.currency, "EUR")
        XCTAssertEqual(snapshot.forDate(tomorrow, calendar: calendar).amount, 0)
        XCTAssertEqual(snapshot.forDate(tomorrow, calendar: calendar).missing, 0)
        XCTAssertEqual(try JSONDecoder().decode(DailySpendingSnapshot.self, from: JSONEncoder().encode(snapshot)), snapshot)
    }

    func testUnconvertedDayIsDistinguishedFromAnEmptyDay() throws {
        var ledger = Ledger()
        let date = Date.now
        let category = try XCTUnwrap(ledger.options(.category).first?.id)
        XCTAssertEqual(DailySpendingSnapshot(rates: RateBook(ledger: ledger, quotes: [:], now: date)).amount, 0)
        ledger.put(Expense(date: date, amount: 1, currency: "XTS", category: category))
        let snapshot = DailySpendingSnapshot(rates: RateBook(ledger: ledger, quotes: [:], now: date))
        XCTAssertNil(snapshot.amount)
        XCTAssertEqual(snapshot.missing, 1)
    }
}
