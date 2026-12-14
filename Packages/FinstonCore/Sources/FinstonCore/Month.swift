import Foundation

/// A Gregorian civil month for exchange rates, using the ledger's local time zone.
public struct Month: Codable, Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int

    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = Self.gregorian(in: calendar.timeZone).dateComponents([.year, .month], from: date)
        year = parts.year!
        month = parts.month!
    }

    public static func < (lhs: Month, rhs: Month) -> Bool { (lhs.year, lhs.month) < (rhs.year, rhs.month) }

    public func start(calendar: Calendar = .current) -> Date {
        Self.gregorian(in: calendar.timeZone).date(from: DateComponents(year: year, month: month, day: 1))!
    }

    public func end(calendar: Calendar = .current) -> Date {
        Self.gregorian(in: calendar.timeZone).date(
            byAdding: DateComponents(month: 1, day: -1), to: start(calendar: calendar)
        )!
    }

    public var identifier: String { String(format: "%04d-%02d", year, month) }

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

public struct RateKey: Codable, Hashable, Sendable {
    public let month: Month
    public let source: String
    public let target: String

    public init(month: Month, source: String, target: String) {
        self.month = month
        self.source = source
        self.target = target
    }
}
