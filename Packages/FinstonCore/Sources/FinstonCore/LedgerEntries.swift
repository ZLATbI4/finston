import Foundation

/// Live operations ordered newest first, with bounded lookups that preserve ledger order.
public struct LedgerEntries: Identifiable, Sendable {
    public let id = UUID()
    public let all: [Expense]

    public let categoryCounts: [UUID: Int]

    public init(_ ledger: Ledger) {
        all = ledger.entries
        var counts: [UUID: Int] = [:]
        for entry in all {
            counts[entry.category, default: 0] += 1
            if let child = entry.subcategory { counts[child, default: 0] += 1 }
        }
        categoryCounts = counts
    }

    public func between(_ start: Date? = nil, and end: Date? = nil) -> ArraySlice<Expense> {
        let first = end.map(firstIndex(before:)) ?? all.startIndex
        let last = start.map(firstIndex(before:)) ?? all.endIndex
        return all[first..<max(first, last)]
    }

    public func candidates(for filter: ExpenseFilter, calendar: Calendar) -> ArraySlice<Expense> {
        let start = filter.from.map { calendar.startOfDay(for: $0) }
        let end = filter.through.flatMap { calendar.dateInterval(of: .day, for: $0)?.end }
        return between(start, and: end)
    }

    private func firstIndex(before boundary: Date) -> Int {
        var lower = all.startIndex
        var upper = all.endIndex
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if all[middle].date >= boundary {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }
}
