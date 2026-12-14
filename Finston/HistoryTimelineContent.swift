import FinstonCore
import Foundation

struct HistoryTimelineContent: Sendable {
    enum Target: Hashable, Sendable {
        case day(Date)
        case operation(UUID)
    }

    enum Item: Identifiable, Sendable {
        case header(HistoryProjection.Day)
        case row(HistoryProjection.Row)

        var id: Target {
            switch self {
            case .header(let day): .day(day.id)
            case .row(let row): .operation(row.id)
            }
        }
    }

    static let empty = Self(days: [])
    let items: [Item]
    private let firstDay: HistoryProjection.Day?
    private let sections: [Date: HistoryProjection.Day]
    private let operationDays: [UUID: Date]

    init(days: [HistoryProjection.Day]) {
        var items: [Item] = []
        var sections: [Date: HistoryProjection.Day] = [:]
        var operationDays: [UUID: Date] = [:]
        for day in days {
            items.append(.header(day))
            sections[day.id] = day
            for row in day.rows {
                items.append(.row(row))
                operationDays[row.id] = day.id
            }
        }
        self.items = items
        self.sections = sections
        self.operationDays = operationDays
        firstDay = days.first
    }

    func section(on date: Date?) -> HistoryProjection.Day? {
        date.flatMap { sections[$0] } ?? firstDay
    }

    func date(for target: Target) -> Date? {
        switch target {
        case .day(let date): sections[date]?.id
        case .operation(let id): operationDays[id]
        }
    }
}
