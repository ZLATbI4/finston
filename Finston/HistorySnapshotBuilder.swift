import FinstonCore
import Foundation
import os

struct HistoryRequest: Equatable, Sendable {
    enum Period: Equatable, Sendable {
        case month(DateInterval?)
        case drilldown

        var monthStart: Date? {
            if case .month(let interval) = self { interval?.start } else { nil }
        }
    }

    let entries: LedgerEntries
    let period: Period
    let filter: ExpenseFilter
    let rates: RateBook
    let query: String

    var currency: String { rates.ledger.currency }

    var candidates: ArraySlice<Expense> {
        switch period {
        case .month(let interval):
            return interval.map { entries.between($0.start, and: $0.end) } ?? []
        case .drilldown:
            return entries.candidates(for: filter, calendar: rates.calendar)
        }
    }

    private func samePeriod(as other: Self) -> Bool {
        entries.id == other.entries.id && period == other.period && filter == other.filter
            && currency == other.currency && rates.calendar == other.rates.calendar
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.query == rhs.query && lhs.samePeriod(as: rhs) && lhs.rates.hasSameConversionInputs(as: rhs.rates)
    }

    func canReuse(_ snapshot: HistorySnapshot) -> Bool {
        guard samePeriod(as: snapshot.request) else { return false }
        return rates.hasSameConversionInputs(as: snapshot.request.rates) || snapshot.period.rateKeys.allSatisfy { key in
            rates.rate(for: key) == snapshot.request.rates.rate(for: key)
        }
    }
}

struct HistorySnapshot: Sendable {
    let request: HistoryRequest
    let period: HistoryProjection
    let timeline: HistoryTimelineContent
}

actor HistorySnapshotBuilder {
    private static let signposter = OSSignposter(subsystem: "dev.expenses.tracker", category: "History")

    func build(_ request: HistoryRequest, previous: HistorySnapshot?) -> HistorySnapshot? {
        guard !Task.isCancelled else { return nil }
        if let previous, request.canReuse(previous) {
            let timeline = request.query == previous.request.query
                ? previous.timeline : prepareTimeline(query: request.query, in: previous.period)
            guard let timeline else { return nil }
            return HistorySnapshot(request: request, period: previous.period, timeline: timeline)
        }
        guard let period = preparePeriod(request),
              let timeline = prepareTimeline(query: request.query, in: period) else { return nil }
        return HistorySnapshot(request: request, period: period, timeline: timeline)
    }

    private func preparePeriod(_ request: HistoryRequest) -> HistoryProjection? {
        let interval = Self.signposter.beginInterval("Prepare History Period")
        defer { Self.signposter.endInterval("Prepare History Period", interval) }
        return HistoryProjection(candidates: request.candidates, filter: request.filter, rates: request.rates)
    }

    private func prepareTimeline(query: String, in period: HistoryProjection) -> HistoryTimelineContent? {
        guard !Task.isCancelled else { return nil }
        guard !query.isEmpty else { return HistoryTimelineContent(days: period.days) }
        let interval = Self.signposter.beginInterval("Search History")
        defer { Self.signposter.endInterval("Search History", interval) }
        return period.days(matching: query).map(HistoryTimelineContent.init(days:))
    }
}
