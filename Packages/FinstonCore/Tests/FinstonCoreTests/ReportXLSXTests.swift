import FinstonCore
import Foundation
import XCTest

final class ReportXLSXTests: XCTestCase {
    func testAllHistoryKeepsBothTypesAcrossPeriods() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let old = Expense(date: Date(timeIntervalSince1970: 1_700_000_000), amount: 9, currency: "USD", category: UUID())
        let income = Expense(date: now, amount: 20, currency: "USD", category: UUID(), operationType: .income)
        let rates = RateBook(ledger: Ledger(), quotes: [:], now: now, calendar: .current)
        let report = ExpenseReport(expenses: [income, old], filter: ExpenseFilter(), currency: "USD", rates: rates)
        let data = try ReportXLSX.build(report) { _ in "Other" }
        let source = try MoneyManagerFile(data: data)
        var ledger = Ledger()
        XCTAssertEqual(source.apply(to: &ledger), 2)
        XCTAssertEqual(ledger.entries.map(\.operationType), [.income, .expense])
        XCTAssertEqual(ledger.entries.map(\.amount), [20, 9])
        XCTAssertEqual(source.apply(to: &ledger), 0)
        let csv = String(decoding: ReportCSV.build(report) { _ in "Other" }, as: UTF8.self)
        XCTAssertTrue(csv.contains(",income\r\n"))
        XCTAssertTrue(csv.contains(",expense\r\n"))
    }

    func testFilteredExcelRoundTripAndRepeatImport() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let category = UUID(), child = UUID(), payment = UUID()
        let names = [category: "🍽 Food & drinks", child: "Coffee <tea>", payment: "Card"]
        let note = "=1+2 & <literal>\nПривет ☕️"
        let expense = Expense(date: date, amount: 123.45, currency: "THB", category: category,
                              subcategory: child, payment: payment, note: note, account: "Main")
        let income = Expense(date: date, amount: 50, currency: "EUR", category: UUID(), operationType: .income)
        let rates = RateBook(ledger: Ledger(), quotes: [:], now: date, calendar: .current)
        for item in [expense, income] {
            let report = ExpenseReport(expenses: [expense, income], filter: ExpenseFilter(operationType: item.operationType),
                                       currency: "USD", rates: rates)
            let data = try ReportXLSX.build(report) { $0.flatMap { names[$0] } ?? "Salary" }
            let source = try MoneyManagerFile(data: data)
            XCTAssertTrue(source.isFinston)
            XCTAssertEqual(source.rows.count, 1)
            XCTAssertTrue(source.skipped.isEmpty)
            let row = try XCTUnwrap(source.rows.first)
            XCTAssertEqual(row.date, date)
            XCTAssertEqual(row.amount, item.amount)
            XCTAssertEqual(row.currency, item.currency)
            XCTAssertEqual(row.operationType, item.operationType)
            XCTAssertEqual(row.category, names[item.category] ?? "Salary")
            XCTAssertEqual(row.subcategory, item.subcategory.flatMap { names[$0] })
            XCTAssertEqual(row.note, item.note)
            XCTAssertEqual(row.account, item.account ?? "")
            var original = Ledger()
            original.put(item)
            XCTAssertEqual(source.matchingRows(in: original).count, 1)
            XCTAssertEqual(source.apply(to: &original), 0)
            var target = Ledger()
            XCTAssertEqual(source.apply(to: &target, payments: ["Card": payment]), 1)
            XCTAssertEqual(target.entries.first?.payment, item.payment)
            XCTAssertEqual(source.apply(to: &target), 0)
        }
    }
}
