import FinstonCore
import Foundation
import os

struct AnalyticsReportRequest: Equatable, Sendable {
    let entries: LedgerEntries
    let filter: ExpenseFilter
    let rates: RateBook

    var currency: String { rates.ledger.currency }
    var month: Month { Month(rates.now, calendar: rates.calendar) }

    func matchesSelection(_ other: Self) -> Bool {
        filter == other.filter && currency == other.currency && rates.calendar == other.rates.calendar
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.matchesSelection(rhs), lhs.entries.id == rhs.entries.id,
              lhs.rates.hasSameConversionInputs(as: rhs.rates) else { return false }
        return (lhs.filter.from != nil && lhs.filter.through != nil) || lhs.rates.calendar.isDate(lhs.rates.now, inSameDayAs: rhs.rates.now)
    }
}

struct PreparedAnalyticsReport: Sendable {
    let request: AnalyticsReportRequest
    let report: ExpenseReport
    let rateKeys: Set<RateKey>
    let slices: [ExpenseReport.Slice]
    let usesManualRates: Bool
}

actor AnalyticsReportBuilder {
    func build(_ request: AnalyticsReportRequest) -> PreparedAnalyticsReport? {
        guard !Task.isCancelled else { return nil }
        let rates = request.rates
        let report = AnalyticsReportTrace.measure {
            ExpenseReport(
                expenses: Array(request.entries.candidates(for: request.filter, calendar: rates.calendar)),
                filter: request.filter, currency: request.currency, rates: rates
            )
        }
        guard !Task.isCancelled else { return nil }
        let rateKeys = Set(report.rows.lazy.filter { $0.expense.currency != report.currency }
            .map { rates.key(for: $0.expense, target: report.currency) })
        return PreparedAnalyticsReport(
            request: request, report: report, rateKeys: rateKeys, slices: report.slices(),
            usesManualRates: report.rows.contains { $0.rate?.kind == .manual }
        )
    }
}

enum AnalyticsReportTrace {
    private static let signposter = OSSignposter(subsystem: "dev.expenses.tracker", category: "Analytics")
    #if DEBUG
    private static let logger = Logger(subsystem: "dev.expenses.tracker", category: "Analytics")
    private static let traceEnabled = ProcessInfo.processInfo.environment["EXPENSES_TEST_REPORT_TRACE"] == "1"

    static func chartChanged() {
        if traceEnabled { logger.notice("Analytics chart mode changed") }
    }
    #endif

    static func measure<T>(_ build: () -> T) -> T {
        let interval = signposter.beginInterval("Build Analytics Report")
        #if DEBUG
        let start = ContinuousClock.now
        #endif
        defer {
            signposter.endInterval("Build Analytics Report", interval)
            #if DEBUG
            if traceEnabled {
                let elapsed = start.duration(to: .now).components
                let milliseconds = Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15
                logger.notice("Analytics report built in \(milliseconds, privacy: .public) ms, main thread: \(Thread.isMainThread, privacy: .public)")
            }
            #endif
        }
        return build()
    }
}
