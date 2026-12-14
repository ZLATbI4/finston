@testable import FinstonCore
import Foundation
import XCTest

final class RatesTests: XCTestCase {
    let calendar = Calendar(identifier: .gregorian)

    func testHistoricalRateRequestsUseGregorianDatesForABuddhistMonth() throws {
        let bangkok = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = bangkok
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = bangkok
        let date = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2024, month: 2, day: 10)))
        let gregorianMonth = Month(date, calendar: gregorian)
        let buddhistMonth = Month(date, calendar: buddhist)

        XCTAssertEqual(buddhistMonth, gregorianMonth)
        let expected = "2024-02-01"..."2024-02-29"
        XCTAssertEqual(ExchangeRatesClient.historyDateRange(for: gregorianMonth, calendar: gregorian), expected)
        XCTAssertEqual(ExchangeRatesClient.historyDateRange(for: buddhistMonth, calendar: buddhist), expected)
    }

    func testStoredRatesSurviveCalendarChangesAndKeepLocalMonthBoundaries() throws {
        let bangkok = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = bangkok
        // UTC February 29, but already March in Bangkok.
        let purchase = try XCTUnwrap(ISO8601DateFormatter().date(from: "2024-02-29T17:30:00Z"))
        let now = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2024, month: 4, day: 1)))
        let expense = Expense(date: purchase, amount: 1500, currency: "THB", category: UUID())
        let month = try JSONDecoder().decode(Month.self, from: Data(#"{"year":2024,"month":3}"#.utf8))
        let key = RateKey(month: month, source: "THB", target: "USD")
        var ledger = Ledger()
        ledger.averages[key] = Revision(Decimal(string: "0.03"))
        ledger.overrides[key] = Revision(Decimal(string: "0.032"))
        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))

        for identifier in [Calendar.Identifier.gregorian, .buddhist, .japanese, .hebrew] {
            var displayCalendar = Calendar(identifier: identifier)
            displayCalendar.timeZone = bangkok
            let book = RateBook(ledger: restored, quotes: [:], now: now, calendar: displayCalendar)
            let usedKey = book.key(for: expense, target: "USD")
            XCTAssertEqual(usedKey, key, "\(identifier)")
            XCTAssertEqual(book.rate(for: usedKey)?.kind, .manual)
            XCTAssertEqual(book.total(for: [expense], in: "USD").amount, 48)
            XCTAssertEqual(book.rate(for: usedKey, includeOverride: false)?.kind, .monthlyAverage)
            XCTAssertEqual(book.rate(for: usedKey, includeOverride: false)?.convert(expense.amount, to: "USD"), 45)
        }
    }

    func testJapaneseEraBoundaryPreservesHistoricalPeriodsAndTrendBuckets() throws {
        var gregorian = Calendar(identifier: .gregorian)
        let bangkok = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        gregorian.timeZone = bangkok
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = bangkok
        let aprilStart = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2019, month: 4, day: 1)))
        let april = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2019, month: 4, day: 30)))
        let may = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2019, month: 5, day: 1)))
        let mayEnd = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2019, month: 5, day: 31)))
        let before = Month(april, calendar: japanese)
        let after = Month(may, calendar: japanese)

        XCTAssertEqual(before.start(calendar: japanese), aprilStart)
        XCTAssertEqual(before.end(calendar: japanese), april)
        XCTAssertEqual(after.start(calendar: japanese), may)
        XCTAssertLessThan(before, after)
        XCTAssertEqual(ExchangeRatesClient.historyDateRange(for: before, calendar: japanese), "2019-04-01"..."2019-04-30")

        let entries = [Expense(date: april, amount: 13, currency: "USD", category: UUID()),
                       Expense(date: may, amount: 7, currency: "USD", category: UUID())]
        let book = RateBook(ledger: Ledger(), quotes: [:], now: mayEnd, calendar: japanese)
        let report = ExpenseReport(expenses: entries, filter: ExpenseFilter(from: aprilStart, through: mayEnd),
                                   currency: "USD", rates: book)
        XCTAssertEqual(report.buckets.map(\.id), [aprilStart, may])
        XCTAssertEqual(report.buckets.map(\.amount), [13, 7])
    }

    func testCopyingAnAmbiguousLegacyOverrideKeepsTheOriginalAndSyncsTheChosenRate() throws {
        let legacyMonth = try JSONDecoder().decode(Month.self, from: Data(#"{"year":6,"month":3}"#.utf8))
        let source = RateKey(month: legacyMonth, source: "THB", target: "USD")
        let purchaseDate = date(2024, 3, 12)
        let month = Month(purchaseDate, calendar: calendar)
        let destination = RateKey(month: month, source: "THB", target: "USD")
        let rate = try XCTUnwrap(Decimal(string: "0.032000000000000000001"))
        let saved = Revision(rate, timestamp: date(2024, 3, 15))
        let expense = Expense(date: purchaseDate, amount: 1500, currency: "THB", category: UUID())
        var ledger = Ledger()
        ledger.overrides[source] = saved
        let oldBook = RateBook(ledger: ledger, quotes: [:], now: date(2024, 4, 1), calendar: calendar)
        XCTAssertNil(oldBook.rate(for: destination))

        XCTAssertEqual(ledger.applySavedManualRate(from: source, revision: saved, to: month), .applied)
        XCTAssertEqual(ledger.overrides[source], saved)
        let applied = try XCTUnwrap(ledger.overrides[destination])
        XCTAssertEqual(applied.value, rate)
        XCTAssertEqual(ledger.applySavedManualRate(from: source, revision: saved, to: month), .applied)
        XCTAssertEqual(ledger.overrides[destination], applied)

        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        var secondDevice = Ledger()
        secondDevice.merge(cloudItems: restored.cloudItems)
        let book = RateBook(ledger: secondDevice, quotes: [:], now: date(2024, 4, 1), calendar: calendar)
        XCTAssertEqual(book.rate(for: destination)?.kind, .manual)
        XCTAssertEqual(book.rate(for: destination)?.value, rate)
        XCTAssertEqual(book.total(for: [expense], in: "USD").amount, 48)
        XCTAssertEqual(secondDevice.overrides[source], saved)
    }

    func testCopyingASavedRateRejectsConflictsAndAStaleSource() throws {
        let legacyMonth = try JSONDecoder().decode(Month.self, from: Data(#"{"year":2567,"month":3}"#.utf8))
        let source = RateKey(month: legacyMonth, source: "THB", target: "USD")
        let month = Month(date(2024, 3, 1), calendar: calendar)
        let destination = RateKey(month: month, source: "THB", target: "USD")
        let saved = Revision(Decimal(32) / 1_000)
        var ledger = Ledger()
        ledger.overrides[source] = saved
        ledger.overrides[destination] = Revision(Decimal(29) / 1_000)
        let withConflict = ledger
        XCTAssertEqual(ledger.applySavedManualRate(from: source, revision: saved, to: month), .destinationHasDifferentRate)
        XCTAssertEqual(ledger, withConflict)

        ledger.overrides[destination] = Revision(nil)
        ledger.overrides[source] = Revision(Decimal(33) / 1_000)
        let withUpdatedSource = ledger
        XCTAssertEqual(ledger.applySavedManualRate(from: source, revision: saved, to: month), .sourceChanged)
        XCTAssertEqual(ledger, withUpdatedSource)
        let updated = try XCTUnwrap(ledger.overrides[source])
        XCTAssertEqual(ledger.applySavedManualRate(from: source, revision: updated, to: month), .applied)
        XCTAssertEqual(ledger.overrides[destination]?.value, updated.value)
    }

    func testLatestFallsBackAfterTimeoutAndKeepsObservationDate() async throws {
        let client = ExchangeRatesClient { request in
            let url = try XCTUnwrap(request.url)
            switch url.host {
            case "openexchangerates.org": return try Self.response(request, status: 401)
            case "api.frankfurter.dev": throw URLError(.timedOut)
            case "data-api.ecb.europa.eu":
                XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
                XCTAssertEqual(url.path, "/service/data/EXR/D.IDR+USD.EUR.SP00.A")
                return try Self.response(request, body: Self.ecbData)
            default: throw URLError(.unsupportedURL)
            }
        }
        let quotes = try await client.latest(currencies: ["USD", "IDR"], appID: "test-credential")
        XCTAssertEqual(quotes["IDR"]?.unitsPerDollar, 18_000)
        XCTAssertEqual(quotes["IDR"]?.date, ISO8601DateFormatter().date(from: "2026-11-03T00:00:00Z"))
        XCTAssertEqual(quotes["IDR"]?.observation.isDayOnly, true)
    }

    func testLatestFillsMissingRupiahWithoutReplacingPrimaryQuote() async throws {
        let client = ExchangeRatesClient { request in
            switch request.url?.host {
            case "api.frankfurter.dev":
                return try Self.response(request, body: #"[{"date":"2026-11-03","quote":"THB","rate":30}]"#)
            case "data-api.ecb.europa.eu":
                XCTAssertEqual(request.url?.path, "/service/data/EXR/D.IDR+USD.EUR.SP00.A")
                return try Self.response(request, body: Self.ecbData)
            default: throw URLError(.unsupportedURL)
            }
        }
        let quotes = try await client.latest(currencies: ["THB", "IDR"])
        XCTAssertEqual(quotes["THB"]?.unitsPerDollar, 30)
        XCTAssertEqual(quotes["IDR"]?.unitsPerDollar, 18_000)
        XCTAssertEqual(quotes["THB"]?.observation.isDayOnly, true)
    }

    func testPublishedDaySurvivesLegacyCacheAndExportsWithoutATimeZoneShift() throws {
        let published = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-03T00:00:00Z"))
        let cached = Data("""
            {"THB":{"unitsPerDollar":30,"date":\(published.timeIntervalSinceReferenceDate)}}
            """.utf8)
        let quotes = try JSONDecoder().decode([String: Quote].self, from: cached)
        let americanZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let asianZone = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
        let locale = Locale(identifier: "en_US")

        let today = date(2026, 11, 16)
        let expense = Expense(date: today, amount: 600, currency: "THB", category: UUID())
        let rates = RateBook(ledger: Ledger(), quotes: quotes, now: today, calendar: calendar)
        let report = ExpenseReport(expenses: [expense], filter: ExpenseFilter(), currency: "USD", rates: rates)
        let observation = try XCTUnwrap(report.rateObservation)
        XCTAssertEqual(observation.formatted(includingTime: true, locale: locale, timeZone: americanZone), "Nov 3, 2026")
        XCTAssertEqual(observation.formatted(locale: locale, timeZone: asianZone), "Nov 3, 2026")
        XCTAssertEqual(report.total, 20)

        let csv = String(decoding: ReportCSV.build(report) { _ in "Food" }, as: UTF8.self)
        XCTAssertTrue(csv.contains(",latest,2026-11-03,20,USD,expense"), csv)

        // An explicitly timestamped quote at midnight still represents an instant after a cache round trip.
        let timed = Quote(30, date: published)
        let restored = try JSONDecoder().decode(Quote.self, from: JSONEncoder().encode(timed))
        XCTAssertFalse(restored.observation.isDayOnly)
        XCTAssertEqual(restored.observation.formatted(locale: locale, timeZone: americanZone), "Nov 2, 2026")
    }

    func testCSVKeepsSpreadsheetTextLiteralAndAmountsNumeric() {
        let today = date(2026, 11, 16)
        let category = UUID()
        let subcategory = UUID()
        let payment = UUID()
        let expense = Expense(date: today, amount: 12, currency: "USD", category: category, subcategory: subcategory,
                              payment: payment, note: " \t@Home, \"after work\"", account: "－ Savings")
        let names = [category: "+ Weekend", subcategory: "Coffee, home", payment: "Cash"]
        let rates = RateBook(ledger: Ledger(), quotes: [:], now: today, calendar: calendar)
        let report = ExpenseReport(expenses: [expense], filter: ExpenseFilter(), currency: "USD", rates: rates)
        let csv = String(decoding: ReportCSV.build(report) { $0.flatMap { names[$0] } ?? "" }, as: UTF8.self)
        XCTAssertTrue(csv.contains(",'+ Weekend,"), csv)
        XCTAssertTrue(csv.contains(",\"Coffee, home\",Cash,\"' \t@Home, \"\"after work\"\"\",'－ Savings,12,USD,1,sameCurrency,,12,USD,expense"), csv)
    }

    func testHistoricalFallbackUsesOnlyMatchingDaysAndRequestedMonth() async throws {
        let client = ExchangeRatesClient { request in
            switch request.url?.host {
            case "api.frankfurter.dev": return try Self.response(request, status: 503)
            case "data-api.ecb.europa.eu":
                let url = try XCTUnwrap(request.url)
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                XCTAssertTrue(query?.contains(URLQueryItem(name: "startPeriod", value: "2026-11-01")) == true)
                XCTAssertTrue(query?.contains(URLQueryItem(name: "endPeriod", value: "2026-11-30")) == true)
                return try Self.response(request, body: Self.ecbData)
            default: throw URLError(.unsupportedURL)
            }
        }
        let month = Month(date(2026, 11, 15), calendar: calendar)
        let history = try await client.history(month: month, currencies: ["IDR", "THB"], calendar: calendar)
        XCTAssertEqual(history["2026-11-03"], ["IDR": 18_000, "THB": 36])
        XCTAssertNil(history["2026-11-04"])
        XCTAssertNil(history["2026-10-30"])
        let key = RateKey(month: month, source: "IDR", target: "THB")
        XCTAssertEqual(RateBook.average(key: key, observations: history), Decimal(string: "0.002"))
    }

    func testHistoricalFallbackFillsAPairWithoutSharedPrimaryDates() async throws {
        let client = ExchangeRatesClient { request in
            switch request.url?.host {
            case "api.frankfurter.dev":
                return try Self.response(request, body: """
                    [{"date":"2026-11-03","quote":"THB","rate":40},
                     {"date":"2026-11-04","quote":"EUR","rate":0.9}]
                    """)
            case "data-api.ecb.europa.eu":
                return try Self.response(request, body: """
                    CURRENCY,TIME_PERIOD,OBS_VALUE
                    USD,2026-11-03,1.25
                    THB,2026-11-03,51
                    """)
            default: throw URLError(.unsupportedURL)
            }
        }
        let month = Month(date(2026, 11, 15), calendar: calendar)
        let history = try await client.history(month: month, currencies: ["THB", "EUR"], calendar: calendar)
        let key = RateKey(month: month, source: "THB", target: "EUR")
        XCTAssertEqual(RateBook.average(key: key, observations: history), Decimal(string: "0.02"))
        XCTAssertEqual(history["2026-11-03"]?["THB"], 40)
        XCTAssertEqual(history["2026-11-04"]?["EUR"], Decimal(string: "0.9"))
    }

    func testClosedMonthManualOverrideReportAndReset() {
        let september = date(2026, 9, 2)
        let october = date(2026, 10, 2)
        var ledger = Ledger()
        let key = RateKey(month: Month(september, calendar: calendar), source: "THB", target: "USD")
        let expense = Expense(date: september, amount: 1500, currency: "THB", category: UUID())
        ledger.averages[key] = Revision(Decimal(string: "0.03"))
        func report() -> ExpenseReport {
            let book = RateBook(ledger: ledger, quotes: ["THB": Quote(30, date: october)], now: october, calendar: calendar)
            return ExpenseReport(expenses: [expense], filter: ExpenseFilter(from: september, through: september), currency: "USD", rates: book)
        }
        XCTAssertEqual(report().total, 45)
        ledger.overrides[key] = Revision(Decimal(string: "0.032"))
        XCTAssertEqual(report().total, 48)
        XCTAssertEqual(report().rows[0].rate?.kind, .manual)
        let csv = String(decoding: ReportCSV.build(report()) { _ in "Food, home" }, as: UTF8.self)
        XCTAssertTrue(csv.contains(#""Food, home""#))
        XCTAssertTrue(csv.contains(",1500,THB,0.032,manual,,48,USD"))
        XCTAssertEqual(report().buckets.map(\.amount), [48])
        ledger.overrides[key] = Revision(nil)
        XCTAssertEqual(report().total, 45)
        XCTAssertEqual(report().rows[0].rate?.kind, .monthlyAverage)
    }

    func testMonthlyRateAveragesDailyCrossRates() {
        let key = RateKey(month: Month(date(2026, 9, 2), calendar: calendar), source: "THB", target: "EUR")
        let observations: [String: [String: Decimal]] = [
            "2026-09-01": ["THB": 25, "EUR": 1],
            "2026-09-02": ["THB": 40, "EUR": Decimal(string: "0.8")!],
            "2026-09-03": ["THB": 35]
        ]
        XCTAssertEqual(RateBook.average(key: key, observations: observations), Decimal(string: "0.03"))
    }

    func testSyntheticHistoricalRatesFillMissingValuesWithoutReplacingSavedRates() {
        let now = date(2026, 12, 1)
        let key = RateKey(month: Month(date(2026, 11, 15), calendar: calendar), source: "USD", target: "IDR")
        let quotes = ["IDR": Quote(18_000, date: now)]
        var ledger = Ledger()
        let personal = RateBook(ledger: ledger, quotes: quotes, now: now, calendar: calendar)
        XCTAssertNil(personal.rate(for: key))

        func demoRate(includeOverride: Bool = true) -> AppliedRate? {
            let book = RateBook(ledger: ledger, quotes: quotes, now: now, calendar: calendar,
                                historicalFallbackQuotes: quotes)
            return book.rate(for: key, includeOverride: includeOverride)
        }

        XCTAssertEqual(demoRate(), AppliedRate(value: 18_000, kind: .monthlyAverage, observation: nil))
        ledger.overrides[key] = Revision(19_000)
        XCTAssertEqual(demoRate(), AppliedRate(value: 19_000, kind: .manual, observation: nil))
        ledger.averages[key] = Revision(17_000)
        XCTAssertEqual(demoRate(includeOverride: false), AppliedRate(value: 17_000, kind: .monthlyAverage, observation: nil))
    }

    func testConversionInputsChangeWhenTheHistoricalFallbackChanges() {
        let now = date(2026, 12, 7)
        let expense = Expense(date: date(2026, 11, 3), amount: 300, currency: "THB", category: UUID())
        let ledger = Ledger()
        let first = RateBook(ledger: ledger, quotes: [:], now: now, calendar: calendar,
                             historicalFallbackQuotes: ["THB": Quote(30, date: now)])
        let second = RateBook(ledger: ledger, quotes: [:], now: now, calendar: calendar,
                              historicalFallbackQuotes: ["THB": Quote(40, date: now)])

        XCTAssertTrue(first.hasSameConversionInputs(as: first))
        XCTAssertFalse(first.hasSameConversionInputs(as: second))
        XCTAssertEqual(first.total(for: [expense], in: "USD").amount, 10)
        XCTAssertEqual(second.total(for: [expense], in: "USD").amount, Decimal(string: "7.5"))
    }

    func testFilterShowsCardSpendAndPreservesMissingRateRow() {
        let today = date(2026, 9, 17)
        let category = UUID()
        let card = UUID()
        let groceries = Expense(date: today, amount: 600, currency: "THB", category: category, payment: card)
        let cafe = Expense(date: today, amount: 400, currency: "THB", category: category)
        let missingRate = Expense(date: today, amount: 20, currency: "EUR", category: category, payment: card)
        let book = RateBook(ledger: Ledger(), quotes: [:], now: today, calendar: calendar)
        let report = ExpenseReport(expenses: [groceries, cafe, missingRate], filter: ExpenseFilter(payment: card), currency: "THB", rates: book)
        XCTAssertEqual(report.total, 600)
        XCTAssertEqual(report.rows.count, 2)
        XCTAssertEqual(report.missing, 1)
        XCTAssertEqual(report.slices().map(\.amount), [600])
    }

    func testSpendingTotalSharesReportConversionAndCountsMissingRates() {
        let today = date(2026, 11, 29)
        let earlier = date(2026, 11, 28)
        let category = UUID()
        let todayExpenses = [
            Expense(date: today, amount: 10, currency: "USD", category: category),
            Expense(date: today, amount: 600, currency: "THB", category: category)
        ]
        let monthExpenses = todayExpenses + [Expense(date: earlier, amount: 40, currency: "USD", category: category)]
        var ledger = Ledger()
        let key = RateKey(month: Month(today, calendar: calendar), source: "THB", target: "USD")
        let unavailable = RateBook(ledger: ledger, quotes: [:], now: today, calendar: calendar)
        XCTAssertEqual(unavailable.total(for: todayExpenses, in: "USD").amount, 10)
        XCTAssertEqual(unavailable.total(for: todayExpenses, in: "USD").missing, 1)

        ledger.overrides[key] = Revision(Decimal(string: "0.03"))
        let rates = RateBook(ledger: ledger, quotes: [:], now: today, calendar: calendar)
        XCTAssertEqual(rates.total(for: todayExpenses, in: "USD").amount, 28)
        let monthly = rates.total(for: monthExpenses, in: "USD")
        let report = ExpenseReport(expenses: monthExpenses, filter: ExpenseFilter(from: earlier, through: today), currency: "USD", rates: rates)
        XCTAssertEqual(monthly.amount, 68)
        XCTAssertEqual(monthly.amount, report.total)
        XCTAssertEqual(monthly.missing, report.missing)
    }

    private static func response(_ request: URLRequest, status: Int = 200, body: String = "") throws -> (Data, URLResponse) {
        let url = try XCTUnwrap(request.url)
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return (Data(body.utf8), response)
    }

    private static let ecbData = """
        KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE
        EXR.D.IDR.EUR.SP00.A,D,IDR,EUR,SP00,A,2026-10-30,20000
        EXR.D.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2026-10-30,1
        EXR.D.IDR.EUR.SP00.A,D,IDR,EUR,SP00,A,2026-11-03,22500
        EXR.D.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2026-11-03,1.25
        EXR.D.THB.EUR.SP00.A,D,THB,EUR,SP00,A,2026-11-03,45
        EXR.D.IDR.EUR.SP00.A,D,IDR,EUR,SP00,A,2026-11-04,23000
        """

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
}
