import Foundation

/// The filtered period. Search reuses its conversions and leaves the period totals independent of the query.
public struct HistoryProjection: Sendable {
    public struct Totals: Equatable, Sendable {
        public private(set) var income = SpendingTotal()
        public private(set) var expenses = SpendingTotal()

        public init() {}

        fileprivate mutating func include(_ row: Row) {
            switch row.expense.operationType {
            case .income: income.include(row.converted)
            case .expense: expenses.include(row.converted)
            }
        }
    }

    public struct Row: Identifiable, Sendable {
        public let expense: Expense
        public let converted: Decimal?
        public var id: UUID { expense.id }
    }

    public struct Day: Identifiable, Sendable {
        public let id: Date
        public private(set) var rows: [Row] = []
        public private(set) var totals = Totals()

        fileprivate init(id: Date) { self.id = id }

        fileprivate mutating func append(_ row: Row) {
            rows.append(row)
            totals.include(row)
        }
    }

    public let totals: Totals
    public let days: [Day]
    public let rateKeys: Set<RateKey>

    /// Candidates arrive newest first from the ledger's date index.
    public init?(candidates: ArraySlice<Expense>, filter: ExpenseFilter, rates: RateBook) {
        let calendar = rates.calendar
        var batch = RateBook.ConversionBatch(book: rates, currency: rates.ledger.currency)
        var totals = Totals()
        var days: [Day] = []
        var rateKeys: Set<RateKey> = []

        for expense in candidates {
            guard !Task.isCancelled else { return nil }
            guard filter.contains(expense, calendar: calendar) else { continue }
            let conversion = batch.convert(expense)
            let row = Row(expense: expense, converted: conversion.amount)
            let date = calendar.startOfDay(for: expense.date)
            if days.last?.id != date { days.append(Day(id: date)) }
            days[days.count - 1].append(row)
            totals.include(row)
            if conversion.key.source != conversion.key.target { rateKeys.insert(conversion.key) }
        }
        self.totals = totals
        self.days = days
        self.rateKeys = rateKeys
    }

    public func days(matching text: String) -> [Day]? {
        let query = ExpenseSearch.Query(text)
        if query.isEmpty { return days }
        var result: [Day] = []
        for day in days {
            var matches = Day(id: day.id)
            for row in day.rows {
                guard !Task.isCancelled else { return nil }
                if query.matches(row.expense) { matches.append(row) }
            }
            if !matches.rows.isEmpty { result.append(matches) }
        }
        return result
    }
}
