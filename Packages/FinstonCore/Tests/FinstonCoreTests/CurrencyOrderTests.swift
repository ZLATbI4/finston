@testable import FinstonCore
import Foundation
import XCTest

final class CurrencyOrderTests: XCTestCase {
    func testGlobalOrderUsesCurrentCurrenciesAndSortsUnrankedCodes() {
        let codes = Currencies.codes
        XCTAssertEqual(codes.count, Set(codes).count)
        XCTAssertTrue(Set(["IDR", "XCG", "SLE", "TWD", "XAF", "XOF"]).isSubset(of: codes))
        XCTAssertTrue(Set(["BGN", "ANG", "HRK", "SLL", "ZWL", "XTS", "XAU"]).isDisjoint(with: codes))
        XCTAssertTrue(Set(["BGN", "HRK", "XCG"]).isSubset(of: Currencies.importCodes))
        XCTAssertEqual(Array(codes.prefix(8)), ["USD", "EUR", "JPY", "GBP", "CNY", "CHF", "AUD", "CAD"])
        let unranked = Set(["UAH", "VND", "ZMW", "BAM"])
        let unrankedInOrder = codes.filter(unranked.contains)
        XCTAssertEqual(unrankedInOrder, unrankedInOrder.sorted())
        XCTAssertEqual(Ledger().purchaseCurrencyOrder, codes)
    }

    func testLegacyCurrencyUsageKeepsLedgerValuesWithoutPromotingThemInNewEntry() throws {
        var ledger = Ledger()
        let category = try XCTUnwrap(ledger.options(.category).first?.id)
        ledger.reportCurrency = Revision("BGN")
        ledger.put(Expense(amount: 25, currency: "BGN", category: category))
        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(restored.entries.first?.currency, "BGN")
        XCTAssertEqual(restored.currency, "BGN")
        XCTAssertFalse(restored.purchaseCurrencyOrder.contains("BGN"))
    }

    func testPurchaseOrderCountsIndividualLiveExpensesAndUsesGlobalOrderToBreakTies() throws {
        var ledger = Ledger()
        let category = try XCTUnwrap(ledger.options(.category).first?.id)
        let firstBaht = Expense(amount: 2, currency: "THB", category: category)
        let secondBaht = Expense(amount: 3, currency: "THB", category: category)
        let usd = Expense(amount: 100_000, currency: "USD", category: category)
        var euro = Expense(amount: 5, currency: "EUR", category: category)
        let hryvnia = Expense(amount: 6, currency: "UAH", category: category)

        for expense in [firstBaht, secondBaht, usd, euro, hryvnia] { ledger.put(expense) }
        let incomeCategory = try XCTUnwrap(ledger.options(.category, operationType: .income).first?.id)
        for amount in [4, 6, 8] {
            ledger.put(Expense(amount: Decimal(amount), currency: "GBP", category: incomeCategory, operationType: .income))
        }
        XCTAssertEqual(Array(ledger.purchaseCurrencyOrder.prefix(5)), ["THB", "USD", "EUR", "UAH", "JPY"])
        XCTAssertEqual(Array(ledger.currencyOrder(for: .income).prefix(3)), ["GBP", "USD", "EUR"])

        ledger.deleteExpense(secondBaht.id)
        euro.currency = "UAH"
        ledger.put(euro)
        XCTAssertEqual(Array(ledger.purchaseCurrencyOrder.prefix(5)), ["UAH", "USD", "THB", "EUR", "JPY"])
    }
}
