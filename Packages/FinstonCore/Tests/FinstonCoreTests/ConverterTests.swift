import Foundation
import XCTest
@testable import FinstonCore

final class ConverterTests: XCTestCase {
    func testConverterFavoritesRestoreAndMergeExplicitlyEmptyList() throws {
        var device = Ledger()
        let oldLedger = try JSONEncoder().encode(device)
        XCTAssertNil(try JSONDecoder().decode(Ledger.self, from: oldLedger).converterFavorites)

        device.converterFavorites = Revision(["THB", "EUR"], timestamp: Date(timeIntervalSince1970: 100))
        var restored = Ledger()
        let encoded = try JSONEncoder().encode(device.cloudItems)
        restored.merge(cloudItems: try JSONDecoder().decode([CloudItem].self, from: encoded))
        XCTAssertEqual(restored.converterFavorites?.value, ["THB", "EUR"])

        restored.converterFavorites = Revision([], timestamp: Date(timeIntervalSince1970: 200))
        device.merge(cloudItems: restored.cloudItems)
        device.merge(cloudItems: try JSONDecoder().decode([CloudItem].self, from: encoded))
        XCTAssertEqual(device.converterFavorites?.value, [])
        XCTAssertEqual(try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(device)).converterFavorites?.value, [])
    }

    func testLatestCrossRateUsesPreciseProviderQuotesAndOldestObservation() throws {
        let first = Date(timeIntervalSince1970: 100)
        let second = Date(timeIntervalSince1970: 200)
        let quotes = ["EUR": Quote(Decimal(8) / 10, date: first), "JPY": Quote(150, date: second)]
        let rate = try XCTUnwrap(RateBook.latestRate(from: "EUR", to: "JPY", quotes: quotes))
        XCTAssertEqual(rate.convert(Decimal(2007) / 100, to: "JPY"), 3763)
        XCTAssertEqual(rate.date, first)
        XCTAssertNil(RateBook.latestRate(from: "THB", to: "EUR", quotes: quotes))
        XCTAssertEqual(Currencies.input("0", allowsZero: true), 0)
        XCTAssertNil(Currencies.input("0"))
    }
}
