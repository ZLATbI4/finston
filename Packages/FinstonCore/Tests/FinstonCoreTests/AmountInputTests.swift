import Foundation
import FinstonCore
import XCTest

final class AmountInputTests: XCTestCase {
    func testExpenseAmountsReadLocalizedDigitsAndGroups() {
        let examples = [
            ("de_DE", "1.234", "1234"),
            ("de_DE", "1.234,56", "1234.56"),
            ("id_ID", "12.345,50", "12345.5"),
            ("en_US", "1,234.50", "1234.5"),
            ("th_TH@numbers=thai", "๑๒๓๔.๕๐", "1234.5")
        ]

        for (locale, input, expected) in examples {
            XCTAssertEqual(
                Currencies.input(input, locale: Locale(identifier: locale), allowsGrouping: true),
                Decimal(string: expected, locale: Locale(identifier: "en_US_POSIX")),
                input
            )
        }
    }

    func testExpenseEntryRejectsMalformedGroupsAndPartialValues() {
        let german = Locale(identifier: "de_DE")
        XCTAssertNil(Currencies.input("12.34,56", locale: german, allowsGrouping: true))
        XCTAssertNil(Currencies.input("1.234,56xyz", locale: german, allowsGrouping: true))
        XCTAssertNil(Currencies.input("²", locale: german, allowsGrouping: true))
    }

    func testManualRatesKeepTheDecimalPointInACommaLocale() {
        let german = Locale(identifier: "de_DE")
        XCTAssertEqual(Currencies.input("0.032", locale: german), Decimal(string: "0.032"))
        XCTAssertEqual(Currencies.input("1.234", locale: german), Decimal(string: "1.234"))
        XCTAssertEqual(Currencies.input("1,234", locale: german), Decimal(string: "1.234"))
    }
}
