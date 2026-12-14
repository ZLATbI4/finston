import FinstonCore
import Foundation
import WidgetKit

struct WidgetSnapshotPublisher: Sendable {
    private static let widgetWrites = DispatchQueue(label: "dev.expenses.tracker.widget-snapshots", qos: .utility)
    private let isDemo: Bool
    private let widgetFile: URL?
    private let incomeWidgetFile: URL?
    private let widgetProfileFile: URL?

    init(demo: Bool) {
        isDemo = demo
        widgetFile = DailySpendingWidget.storageURL(demo: demo)
        incomeWidgetFile = DailySpendingWidget.storageURL(demo: demo, operationType: .income)
        widgetProfileFile = DailySpendingWidget.profileURL()
    }

    func publish(book: RateBook?, entries: LedgerEntries, activate: Bool) {
        guard let widgetFile else { return }
        let profileFile = activate ? widgetProfileFile : nil
        let widgets: [(OperationType, URL?, String)] = [
            (.expense, widgetFile, DailySpendingWidget.kind), (.income, incomeWidgetFile, DailySpendingWidget.incomeKind)
        ]
        // Submit snapshots in ledger order, including when switching profiles.
        Self.widgetWrites.async { [isDemo, entries] in
            var changedKinds: Set<String> = []
            do {
                let protection: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
                if let profileFile, DailySpendingWidget.isDemo(profileURL: profileFile) != isDemo {
                    try Data((isDemo ? "demo" : "personal").utf8).write(to: profileFile, options: protection)
                    changedKinds.formUnion([DailySpendingWidget.kind, DailySpendingWidget.incomeKind])
                }
                if let book {
                    for (type, url, kind) in widgets {
                        guard let url else { continue }
                        let snapshot = DailySpendingSnapshot(rates: book, operationType: type, entries: entries)
                        if snapshot != DailySpendingWidget.read(at: url) {
                            try JSONEncoder().encode(snapshot).write(to: url, options: protection)
                            changedKinds.insert(kind)
                        }
                    }
                }
            } catch {
                // Retry the shared snapshot on the next foreground update.
            }
            for kind in changedKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        }
    }
}
