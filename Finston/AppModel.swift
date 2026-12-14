import FinstonCore
import SwiftUI
import os

@MainActor @Observable
final class AppModel {
    private struct UnreadableLedger: Error {}

    private nonisolated static let startupSignposter = OSSignposter(subsystem: "dev.expenses.tracker", category: "Startup")
    private(set) var ledger = Ledger()
    private(set) var entries: LedgerEntries
    private(set) var isReady = false
    var error: String?
    let rates: RatesModel
    let cloud: CloudSync
    let receiptFiles: ReceiptFileStore
    let isDemo: Bool
    @ObservationIgnored private let file: LedgerFile
    @ObservationIgnored private let widgetPublisher: WidgetSnapshotPublisher?
    @ObservationIgnored private let fixture: LedgerTestFixture
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var pendingWrite: Task<Void, Never>?
    private var canWrite = false

    init(demo: Bool = false) {
        isDemo = demo
        entries = LedgerEntries(Ledger())
        let testID = LedgerSession.testID
        let testStore = testID != nil
        let directory = URL.applicationSupportDirectory.appending(path: "ExpensesTracker", directoryHint: .isDirectory)
        let store = demo ? directory.appending(path: "demo", directoryHint: .isDirectory) : directory
        file = LedgerFile(url: store.appending(path: (testID ?? "ledger") + ".json"))
        widgetPublisher = testStore ? nil : WidgetSnapshotPublisher(demo: demo)
        receiptFiles = ReceiptFileStore(directory: file.url.deletingPathExtension().appendingPathExtension("receipts"))
        cloud = CloudSync(service: CloudKitLedger.configured(ledgerURL: file.url, receiptFiles: receiptFiles,
                                                            isolated: demo || testStore))
        fixture = LedgerTestFixture(enabled: testStore && !demo)
        rates = RatesModel(cache: file.url.deletingPathExtension().appendingPathExtension("quotes.json"),
                           allowRemoteRefresh: !demo && fixture.allowsRemoteRates,
                           sampleQuotes: demo ? SampleExpenses.demoQuotes() : nil)
    }

    func load() async {
        guard !isReady else { return }
        if let loading {
            await loading.value
            return
        }
        let task = Task {
            let store = Task.detached(priority: .userInitiated) { [file, isDemo, fixture] in
                Self.restoreLedger(file, demo: isDemo, fixture: fixture)
            }
            await rates.restoreCache()
            fixture.configure(rates)
            let restored = await store.value
            ledger = restored.ledger
            entries = restored.entries
            canWrite = restored.canWrite
            if !canWrite { error = L.text("error.read") }
            isReady = true
            loading = nil
        }
        loading = task
        await task.value
    }

    private nonisolated static func restoreLedger(_ file: LedgerFile, demo: Bool, fixture: LedgerTestFixture)
        -> (ledger: Ledger, entries: LedgerEntries, canWrite: Bool) {
        let interval = startupSignposter.beginInterval("Load Local Ledger")
        defer { startupSignposter.endInterval("Load Local Ledger", interval) }
        var stored = Ledger()
        var canWrite = true
        do {
            stored = try file.read()
            var candidate = stored
            if demo { _ = DemoSamples.refresh(&candidate) }
            try fixture.populate(&candidate)
            if candidate != stored { try file.write(candidate) }
            stored = candidate
        } catch {
            canWrite = false
        }
        return (stored, LedgerEntries(stored), canWrite)
    }

    func update(notifyCloud: Bool = true, _ change: @escaping @Sendable (inout Ledger) -> Void) {
        _ = enqueueWrite(notifyCloud: notifyCloud, change)
    }

    @discardableResult
    func commit(notifyCloud: Bool = true, _ change: @escaping @Sendable (inout Ledger) -> Void) async -> Bool {
        await transact(notifyCloud: notifyCloud) { ledger in
            change(&ledger)
            return true
        } ?? false
    }

    func transact<Value: Sendable>(
        notifyCloud: Bool = true, images: [UUID: Data] = [:], _ change: @escaping @Sendable (inout Ledger) -> Value
    ) async -> Value? {
        await enqueueWrite(notifyCloud: notifyCloud, images: images, change).value
    }

    private func enqueueWrite<Value: Sendable>(
        notifyCloud: Bool, images: [UUID: Data] = [:], _ change: @escaping @Sendable (inout Ledger) -> Value
    ) -> Task<Value?, Never> {
        let write = enqueueCommit(notifyCloud: notifyCloud) { [file, receiptFiles] ledger in
            try file.commit(to: ledger, receiptFiles: receiptFiles, images: images, change)
        }
        return Task {
            do { return try await write.value }
            catch is UnreadableLedger { self.error = L.text("error.read") }
            catch LedgerFile.CommitError.receiptWrite { self.error = L.text("receipt.save.error") }
            catch { self.error = L.text("error.save") }
            return nil
        }
    }

    private func enqueueCommit<Value: Sendable>(
        notifyCloud: Bool,
        _ commit: @escaping @Sendable (Ledger) throws -> (ledger: Ledger?, entries: LedgerEntries?, value: Value)
    ) -> Task<Value, Error> {
        let pending = pendingWrite
        let write = Task { () throws -> Value in
            await load()
            // Read the current snapshot after the prior write has been published.
            await pending?.value
            guard canWrite else { throw UnreadableLedger() }
            let committed = try await Task.detached(priority: .userInitiated) { [ledger] in
                try commit(ledger)
            }.value
            if let ledger = committed.ledger {
                self.ledger = ledger
                if let entries = committed.entries { self.entries = entries }
                publishDailySpending()
                if notifyCloud { cloud.markChanged() }
            }
            return committed.value
        }
        pendingWrite = Task { _ = await write.result }
        return write
    }

    func syncCloud() async {
        await cloud.sync(readLedger: { await self.ledger }, applyDownload: { try await self.applyDownload($0) })
    }

    private func applyDownload(_ download: LedgerDownload) async throws {
        _ = try await enqueueCommit(notifyCloud: false) { [file, receiptFiles] ledger in
            let persisted = try file.apply(download, to: ledger, receiptFiles: receiptFiles)
            return (persisted.ledger, persisted.entries, true)
        }.value
    }

    func refreshRates(_ keys: Set<RateKey>, force: Bool = false) async {
        await rates.refresh(keys, force: force, ledger: RatesModel.LedgerAccess(
            savedAverages: { self.ledger.averages },
            saveAverages: { rates in
                await self.commit { ledger in
                    for (key, value) in rates where ledger.averages[key]?.value == nil {
                        ledger.averages[key] = Revision(value)
                    }
                }
            },
            quotesChanged: { self.publishDailySpending() }
        ))
    }

    func refreshDemoSamples() {
        guard isDemo, canWrite else { return }
        update(notifyCloud: false) { _ = DemoSamples.refresh(&$0) }
    }

    func publishDailySpending(activate: Bool = false) {
        guard isReady else { return }
        widgetPublisher?.publish(book: canWrite ? rates.book(ledger) : nil, entries: entries, activate: activate)
    }

    func saveExpense(_ expense: Expense, additions: [ReceiptDraft], removals: Set<UUID>) async -> Bool {
        let images = Dictionary(uniqueKeysWithValues: additions.map { ($0.id, $0.jpeg) })
        return await transact(images: images) { ledger in
            if expense.operationType == .expense, ledger.expenses[expense.id] == nil {
                ledger.lastEnteredExpenseCurrency = expense.currency
                ledger.lastEnteredExpensePayment = expense.payment.map(Ledger.PaymentSelection.method) ?? .unspecified
            }
            ledger.put(expense)
            for id in removals { ledger.removeReceipt(id) }
            for draft in additions { ledger.put(ReceiptAttachment(id: draft.id, expenseID: expense.id)) }
            return true
        } ?? false
    }

    func name(_ id: UUID?) -> String {
        guard let id, let choice = ledger.choices[id]?.value else { return L.text("unspecified") }
        return name(choice)
    }

    func name(_ choice: Choice) -> String {
        L.name(choice)
    }

    func displayName(_ id: UUID?) -> String {
        guard let id, let choice = ledger.choices[id]?.value else { return L.text("unspecified") }
        return displayName(choice)
    }

    func displayName(_ choice: Choice) -> String {
        L.displayName(choice)
    }

    func options(_ kind: Choice.Kind, parent: UUID? = nil, includingArchived: Bool = false,
                 operationType: OperationType? = .expense) -> [Choice] {
        ledger.options(kind, parent: parent, includingArchived: includingArchived, operationType: operationType)
            .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }
}
