import FinstonCore
import Foundation

struct LedgerTestFixture: Sendable {
    private let seed: String?

    init(enabled: Bool) {
        #if DEBUG
        seed = enabled ? ProcessInfo.processInfo.environment["EXPENSES_TEST_SEED"] : nil
        #else
        seed = nil
        #endif
    }

    var allowsRemoteRates: Bool {
        guard let seed else { return true }
        return !["money-manager-periods", "converter", "converter-long", "analytics-thb", "analytics-idr", "analytics-short-labels", "legacy-manual-rate"].contains(seed)
    }

    @MainActor func configure(_ rates: RatesModel) {
        #if DEBUG
        configureTestQuotes(rates)
        #endif
    }

    func populate(_ ledger: inout Ledger) throws {
        #if DEBUG
        guard let seed, ledger.expenses.isEmpty else { return }
        try Self.seedTestHistory(seed, ledger: &ledger)
        #endif
    }

    #if DEBUG
    @MainActor private func configureTestQuotes(_ rates: RatesModel) {
        rates.simulateRefresh = seed == "analytics-rate-refresh" || seed == "analytics-cold-rates"
        rates.simulateConverterRefresh = seed == "converter-cold-rates"
        if seed == "analytics-rate-refresh" {
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .distantPast
            rates.quotes["THB"] = Quote(10, date: yesterday)
        }
        if seed == "converter" {
            let date = Date(timeIntervalSince1970: 1_791_158_400)
            rates.quotes = ["EUR": Quote(Decimal(8) / 10, date: date, isDayOnly: true),
                            "JPY": Quote(150, date: date, isDayOnly: true), "THB": Quote(35, date: date, isDayOnly: true)]
        }
    }

    private static func seedTestHistory(_ seed: String, ledger: inout Ledger) throws {
        let categories = ledger.options(.category)
        guard let category = (categories.first { $0.localizationKey == "choice.food" } ?? categories.first)?.id else { return }
        let now = Date.now
        switch seed {
        case "analytics-short-labels":
            ledger.reportCurrency = Revision("USD")
            let entries: [(String, Int, String?)] = [("Food", 54, "🍜"), ("Rent", 18, "🏠"),
                                                    ("Health", 16, "🩺"), ("Car/bike", 12, nil)]
            for (name, amount, emoji) in entries {
                let choice = Choice(kind: .category, name: name, emoji: emoji)
                ledger.put(choice)
                ledger.put(Expense(date: now, amount: Decimal(amount), currency: "USD", category: choice.id))
            }
        case "analytics-thb", "analytics-idr":
            guard let entertainment = categories.first(where: { $0.localizationKey == "choice.entertainment" }) else { return }
            let currency = seed == "analytics-thb" ? "THB" : "IDR"
            let amount = currency == "THB" ? Decimal(430_596) / 100 : Decimal(12_345_678)
            ledger.reportCurrency = Revision(currency)
            ledger.put(Expense(date: now, amount: amount, currency: currency, category: entertainment.id))
        case "converter-long":
            if ledger.converterFavorites == nil {
                ledger.converterFavorites = Revision(["USD", "EUR", "JPY", "GBP", "CAD", "AUD", "CHF", "CNY", "THB"])
            }
        case "analytics-rate-refresh", "analytics-cold-rates":
            ledger.put(Expense(date: now, amount: 100, currency: "THB", category: category))
        case "large-history":
            for index in 0..<3_168 {
                let date = now.addingTimeInterval(-Double(index) * 3_600)
                ledger.put(Expense(date: date, amount: Decimal(index % 100 + 1), currency: "USD", category: category))
            }
        case "timeline-months":
            let calendar = Calendar.current
            let current = Month(now, calendar: calendar)
            for (offset, amount, currency) in [(0, 2, "USD"), (-1, 30, "THB"), (-3, 5, "USD")] {
                guard let start = calendar.date(byAdding: .month, value: offset, to: current.start(calendar: calendar)) else { continue }
                let month = Month(start, calendar: calendar)
                let last = min(calendar.startOfDay(for: now), month.end(calendar: calendar))
                let days = (calendar.dateComponents([.day], from: start, to: last).day ?? 0) + 1
                for index in 0..<18 {
                    guard let date = calendar.date(byAdding: .day, value: index % days, to: start) else { continue }
                    ledger.put(Expense(date: date, amount: Decimal(amount), currency: currency, category: category))
                }
                if currency == "THB" {
                    ledger.overrides[RateKey(month: month, source: currency, target: "USD")] = Revision(Decimal(string: "0.1"))
                }
            }
        case "history-row-conversion":
            let calendar = Calendar.current
            let start = Month(now, calendar: calendar).start(calendar: calendar)
            guard let date = calendar.date(byAdding: .day, value: -1, to: start) else { return }
            let month = Month(date, calendar: calendar)
            let purchases = [(60, "THB", "First purchase"), (360, "THB", "Second purchase"),
                             (10, "USD", "Same currency"), (2, "XTS", "Missing quote")]
            for (index, (amount, currency, note)) in purchases.enumerated() {
                let purchaseTime = date.addingTimeInterval(TimeInterval(purchases.count - index))
                ledger.put(Expense(date: purchaseTime, amount: Decimal(amount), currency: currency, category: category, note: note))
            }
            for (from, to, rate) in [("THB", "USD", Decimal(3) / 100), ("THB", "EUR", Decimal(25) / 1_000),
                                     ("USD", "EUR", Decimal(9) / 10)] {
                ledger.overrides[RateKey(month: month, source: from, target: to)] = Revision(rate)
            }
        case "japanese-era-boundary":
            let calendar = Calendar(identifier: .gregorian)
            for (year, month, day, amount) in [(2019, 4, 30, 13), (2019, 5, 1, 7), (2020, 5, 1, 42)] {
                guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { continue }
                ledger.put(Expense(date: date, amount: Decimal(amount), currency: "USD", category: category))
            }
        case "legacy-manual-rate":
            let calendar = Calendar.current
            let current = Month(now, calendar: calendar)
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: current.start(calendar: calendar)) else { return }
            ledger.put(Expense(date: previousDay, amount: 1500, currency: "THB", category: category, note: "Legacy rate purchase"))
            let oldMonth = try JSONDecoder().decode(Month.self, from: Data(#"{"year":6,"month":3}"#.utf8))
            ledger.overrides[RateKey(month: oldMonth, source: "THB", target: "USD")] = Revision(Decimal(32) / 1_000)
            ledger.overrides[RateKey(month: current, source: "THB", target: "USD")] = Revision(Decimal(29) / 1_000)
        case "future-dated-income":
            let calendar = Calendar.current
            guard let nextMonth = calendar.dateInterval(of: .month, for: now)?.end,
                  let incomeCategory = ledger.options(.category, operationType: .income).first?.id else { return }
            ledger.put(Expense(date: now, amount: 20, currency: "USD", category: category))
            ledger.put(Expense(date: nextMonth, amount: Decimal(12_345) / 100, currency: "USD",
                               category: incomeCategory, note: "Future QA income", operationType: .income))
        case "backdated-reveal":
            let calendar = Calendar.current
            guard let current = calendar.dateInterval(of: .month, for: now)?.start else { return }
            ledger.put(Expense(date: now, amount: 20, currency: "USD", category: category))
            for offset in 1...18 {
                guard let date = calendar.date(byAdding: .day, value: -offset, to: current) else { continue }
                ledger.put(Expense(date: date, amount: 1, currency: "USD", category: category))
            }
        case "accessibility-history":
            guard let incomeCategory = ledger.options(.category, operationType: .income).first?.id else { return }
            ledger.put(Expense(date: now, amount: 50, currency: "USD", category: incomeCategory, operationType: .income))
            for index in 1...18 {
                ledger.put(Expense(date: now.addingTimeInterval(-Double(index)), amount: 2,
                                   currency: "USD", category: category))
            }
        case "legacy-currency":
            ledger.reportCurrency = Revision("BGN")
            ledger.put(Expense(date: now, amount: 25, currency: "BGN", category: category))
        case "money-manager-periods":
            SampleExpenses.populate(&ledger, now: now)
        default:
            return
        }
    }
    #endif
}
