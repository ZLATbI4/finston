import Foundation

public enum SavedManualRateApplication: Equatable, Sendable {
    case applied
    case sourceChanged
    case destinationHasDifferentRate
}

public extension Ledger {
    @discardableResult
    mutating func applySavedManualRate(
        from source: RateKey, revision: Revision<Decimal>, to month: Month
    ) -> SavedManualRateApplication {
        guard overrides[source] == revision, let value = revision.value, value > 0 else { return .sourceChanged }
        let destination = RateKey(month: month, source: source.source, target: source.target)
        if let existing = overrides[destination]?.value {
            return existing == value ? .applied : .destinationHasDifferentRate
        }
        overrides[destination] = Revision(value)
        return .applied
    }
}

public struct RateObservation: Comparable, Sendable {
    public let date: Date
    public let isDayOnly: Bool

    public init(date: Date, isDayOnly: Bool = false) {
        self.date = date
        self.isDayOnly = isDayOnly
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.date == rhs.date { return lhs.isDayOnly && !rhs.isDayOnly }
        return lhs.date < rhs.date
    }

    public func formatted(includingTime: Bool = false, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        var format = Date.FormatStyle(date: .abbreviated, time: includingTime && !isDayOnly ? .shortened : .omitted)
        format.locale = locale
        format.timeZone = isDayOnly ? .gmt : timeZone
        return date.formatted(format)
    }
}

public struct Quote: Codable, Equatable, Sendable {
    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    public let unitsPerDollar: Decimal
    public let date: Date
    private let isDayOnly: Bool?

    public init(_ unitsPerDollar: Decimal, date: Date, isDayOnly: Bool = false) {
        self.unitsPerDollar = unitsPerDollar
        self.date = date
        self.isDayOnly = isDayOnly
    }

    public var observation: RateObservation {
        // Previous caches represented published days as midnight UTC without saving their precision.
        let dayOnly = isDayOnly ?? (Self.utcCalendar.startOfDay(for: date) == date)
        return RateObservation(date: date, isDayOnly: dayOnly)
    }
}

public struct AppliedRate: Equatable, Sendable {
    public enum Kind: String, Sendable { case sameCurrency, latest, monthlyAverage, manual }

    public let value: Decimal
    public let kind: Kind
    public let observation: RateObservation?
    public var date: Date? { observation?.date }

    public func convert(_ amount: Decimal, to currency: String) -> Decimal {
        convert(amount, fractionDigits: Currencies.precision(currency))
    }

    func convert(_ amount: Decimal, fractionDigits: Int) -> Decimal {
        Currencies.rounded(amount * value, fractionDigits: fractionDigits)
    }
}

public struct SpendingTotal: Equatable, Sendable {
    public fileprivate(set) var amount: Decimal = 0
    public fileprivate(set) var converted = 0
    public fileprivate(set) var missing = 0

    mutating func include(_ value: Decimal?) {
        if let value {
            amount += value
            converted += 1
        } else {
            missing += 1
        }
    }
}

public struct RateBook: Sendable {
    public let ledger: Ledger
    public var quotes: [String: Quote]
    public var now: Date
    public var calendar: Calendar
    private let historicalFallbackQuotes: [String: Quote]

    public init(ledger: Ledger, quotes: [String: Quote], now: Date = .now, calendar: Calendar = .current,
                historicalFallbackQuotes: [String: Quote] = [:]) {
        self.ledger = ledger
        self.quotes = quotes
        self.now = now
        self.calendar = calendar
        self.historicalFallbackQuotes = historicalFallbackQuotes
    }

    public func hasSameConversionInputs(as other: Self) -> Bool {
        calendar == other.calendar && Month(now, calendar: calendar) == Month(other.now, calendar: other.calendar)
            && quotes == other.quotes && historicalFallbackQuotes == other.historicalFallbackQuotes
            && ledger.overrides == other.ledger.overrides && ledger.averages == other.ledger.averages
    }

    public func rate(for key: RateKey, includeOverride: Bool = true) -> AppliedRate? {
        if key.source == key.target { return AppliedRate(value: 1, kind: .sameCurrency, observation: nil) }
        if includeOverride, let value = ledger.overrides[key]?.value {
            return AppliedRate(value: value, kind: .manual, observation: nil)
        }
        let isClosedMonth = key.month < Month(now, calendar: calendar)
        if isClosedMonth, let value = ledger.averages[key]?.value {
            return AppliedRate(value: value, kind: .monthlyAverage, observation: nil)
        }
        let applicableQuotes = isClosedMonth ? historicalFallbackQuotes : quotes
        guard let rate = Self.latestRate(from: key.source, to: key.target, quotes: applicableQuotes) else { return nil }
        if isClosedMonth { return AppliedRate(value: rate.value, kind: .monthlyAverage, observation: nil) }
        return rate
    }

    public static func latestRate(from sourceCode: String, to targetCode: String, quotes: [String: Quote]) -> AppliedRate? {
        if sourceCode == targetCode { return AppliedRate(value: 1, kind: .sameCurrency, observation: nil) }
        let source = quotes[sourceCode]
        let target = quotes[targetCode]
        guard let value = Self.crossRate(
            source: sourceCode, target: targetCode,
            sourceUnits: source?.unitsPerDollar, targetUnits: target?.unitsPerDollar
        ) else { return nil }
        let observation = [source?.observation, target?.observation].compactMap { $0 }.min()
        return AppliedRate(value: value, kind: .latest, observation: observation)
    }

    public func key(for expense: Expense, target: String) -> RateKey {
        RateKey(month: Month(expense.date, calendar: calendar), source: expense.currency, target: target)
    }

    public func total(for expenses: [Expense], in currency: String) -> SpendingTotal {
        var batch = ConversionBatch(book: self, currency: currency)
        return expenses.reduce(into: SpendingTotal()) { $0.include(batch.convert($1).amount) }
    }

    struct ConversionBatch {
        let book: RateBook
        let currency: String
        private lazy var precision = Currencies.precision(currency)
        private var rates: [RateKey: AppliedRate?] = [:]

        init(book: RateBook, currency: String) {
            self.book = book
            self.currency = currency
        }

        mutating func convert(_ expense: Expense) -> (key: RateKey, rate: AppliedRate?, amount: Decimal?) {
            let key = book.key(for: expense, target: currency)
            let rate: AppliedRate?
            if let cached = rates[key] {
                rate = cached
            } else {
                rate = book.rate(for: key)
                // A missing quote is also a result for this batch.
                rates[key] = .some(rate)
            }
            let amount = rate.map { $0.convert(expense.amount, fractionDigits: precision) }
            return (key, rate, amount)
        }
    }

    public static func average(key: RateKey, observations: [String: [String: Decimal]]) -> Decimal? {
        let rates = observations.keys.sorted().compactMap { day in
            let quotes = observations[day, default: [:]]
            return crossRate(source: key.source, target: key.target, sourceUnits: quotes[key.source], targetUnits: quotes[key.target])
        }
        guard !rates.isEmpty else { return nil }
        return rates.reduce(0, +) / Decimal(rates.count)
    }

    private static func crossRate(source: String, target: String, sourceUnits: Decimal?, targetUnits: Decimal?) -> Decimal? {
        let sourceUnits = source == "USD" ? 1 : sourceUnits
        let targetUnits = target == "USD" ? 1 : targetUnits
        guard let sourceUnits, let targetUnits, sourceUnits > 0, targetUnits > 0 else { return nil }
        return targetUnits / sourceUnits
    }
}

public struct ExpenseReport: Sendable {
    public struct Row: Sendable {
        public let expense: Expense
        public let rate: AppliedRate?
        public let converted: Decimal?
    }

    public struct Slice: Identifiable, Sendable {
        public let id: UUID?
        public let amount: Decimal
    }

    public struct Bucket: Identifiable, Sendable {
        public let id: Date
        public let amount: Decimal
    }

    public let currency: String
    public let filter: ExpenseFilter
    public let rows: [Row]
    public let total: Decimal
    public let missing: Int
    public let daily: Bool
    public let buckets: [Bucket]
    public let rateObservation: RateObservation?
    public var latestObservation: Date? { rateObservation?.date }

    public init(expenses: [Expense], filter: ExpenseFilter, currency: String, rates: RateBook) {
        self.currency = currency
        self.filter = filter
        let calendar = rates.calendar
        var batch = RateBook.ConversionBatch(book: rates, currency: currency)
        rows = expenses.filter { filter.contains($0, calendar: calendar) }.map { expense in
            let conversion = batch.convert(expense)
            return Row(expense: expense, rate: conversion.rate, converted: conversion.amount)
        }
        total = rows.compactMap(\.converted).reduce(0, +)
        missing = rows.count { $0.converted == nil }
        rateObservation = rows.compactMap { $0.rate?.observation }.min()
        let from = calendar.startOfDay(for: filter.from ?? rates.now)
        let through = calendar.startOfDay(for: filter.through ?? rates.now)
        daily = through < (calendar.date(byAdding: .day, value: 31, to: from) ?? from)
        let daily = daily
        var amounts: [Date: Decimal] = [:]
        for row in rows {
            guard let converted = row.converted else { continue }
            let date = row.expense.date
            let day = daily ? calendar.startOfDay(for: date) : (calendar.dateInterval(of: .month, for: date)?.start ?? date)
            amounts[day, default: 0] += converted
        }
        var day = daily ? from : (calendar.dateInterval(of: .month, for: from)?.start ?? from)
        var values: [Bucket] = []
        while day <= through {
            values.append(Bucket(id: day, amount: amounts[day, default: 0]))
            let interval = calendar.dateInterval(of: daily ? .day : .month, for: day)
            guard let next = interval?.end, next > day else { break }
            day = next
        }
        buckets = values
    }

    public func slices(subcategoriesOf category: UUID? = nil) -> [Slice] {
        var amounts: [UUID?: Decimal] = [:]
        for row in rows {
            guard let amount = row.converted, amount > 0 else { continue }
            if let category, row.expense.category != category { continue }
            let id = category == nil ? row.expense.category : row.expense.subcategory
            amounts[id, default: 0] += amount
        }
        return amounts.map { Slice(id: $0.key, amount: $0.value) }.sorted {
            if $0.amount == $1.amount { return ($0.id?.uuidString ?? "") < ($1.id?.uuidString ?? "") }
            return $0.amount > $1.amount
        }
    }

    public func percentage(_ part: Decimal, of sum: Decimal? = nil) -> Double {
        let sum = sum ?? total
        guard sum > 0 else { return 0 }
        return NSDecimalNumber(decimal: part / sum).doubleValue
    }
}
