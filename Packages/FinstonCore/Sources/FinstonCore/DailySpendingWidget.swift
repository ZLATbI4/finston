import Foundation

public struct DailySpendingSnapshot: Codable, Equatable, Sendable {
    public let day: Date
    public let currency: String
    public let amount: Decimal?
    public let missing: Int

    public init(day: Date, currency: String, amount: Decimal?, missing: Int = 0) {
        self.day = day
        self.currency = currency
        self.amount = amount
        self.missing = missing
    }

    public init(rates: RateBook, operationType: OperationType = .expense, entries: LedgerEntries? = nil) {
        let day = rates.calendar.startOfDay(for: rates.now)
        let currency = rates.ledger.currency
        let end = rates.calendar.dateInterval(of: .day, for: day)?.end
        let today = (entries ?? LedgerEntries(rates.ledger)).between(day, and: end).filter {
            $0.operationType == operationType && rates.calendar.isDate($0.date, inSameDayAs: day)
        }
        let total = rates.total(for: today, in: currency)
        self.init(day: day, currency: currency, amount: total.converted == 0 && total.missing > 0 ? nil : total.amount,
                  missing: total.missing)
    }

    public func forDate(_ date: Date, calendar: Calendar = .current) -> Self {
        let start = calendar.startOfDay(for: date)
        guard start != day else { return self }
        return Self(day: start, currency: currency, amount: 0)
    }
}

public enum DailySpendingWidget {
    public static let kind = "DailySpending"
    public static let addExpenseURL = URL(string: "expenses-tracker://expense/new")!
    public static let incomeKind = "DailyIncome"
    public static let addIncomeURL = URL(string: "expenses-tracker://income/new")!

    public static func storageURL(demo: Bool = false, bundle: Bundle = .main,
                                  operationType: OperationType = .expense) -> URL? {
        let prefix = demo ? "demo-" : ""
        let name = operationType == .expense ? "daily-spending.json" : "daily-income.json"
        return groupURL(bundle: bundle)?.appending(path: prefix + name)
    }

    public static func profileURL(bundle: Bundle = .main) -> URL? {
        groupURL(bundle: bundle)?.appending(path: "widget-demo-mode")
    }

    private static func groupURL(bundle: Bundle) -> URL? {
        guard let group = bundle.object(forInfoDictionaryKey: "ExpensesAppGroup") as? String,
              let shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return shared
    }

    public static func isDemo(profileURL: URL?) -> Bool {
        guard let url = profileURL else { return false }
        return (try? String(contentsOf: url, encoding: .utf8)) == "demo"
    }

    public static func readActive(profileURL: URL?, personalURL: URL?, demoURL: URL?) -> (DailySpendingSnapshot?, Bool) {
        let demo = isDemo(profileURL: profileURL)
        return (read(at: demo ? demoURL : personalURL), demo)
    }

    public static func read(at url: URL?) -> DailySpendingSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DailySpendingSnapshot.self, from: data)
    }
}
