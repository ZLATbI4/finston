import FinstonCore
import Security
import SwiftUI

@MainActor @Observable
final class RatesModel {
    struct LedgerAccess {
        let savedAverages: @MainActor () -> [RateKey: Revision<Decimal>]
        let saveAverages: @MainActor ([RateKey: Decimal]) async -> Bool
        let quotesChanged: @MainActor () -> Void
    }

    private static let cacheWrites = DispatchQueue(label: "dev.expenses.tracker.rate-cache", qos: .utility)
    var quotes: [String: Quote] = [:]
    var refreshing = false
    var failed = false
    var liveSourceConfigured: Bool { credential != nil }
    var canRefresh: Bool { allowRemoteRefresh }
    private var credential: String?
    @ObservationIgnored private let cache: URL
    @ObservationIgnored private let allowRemoteRefresh: Bool
    @ObservationIgnored private let sampleQuotes: [String: Quote]?
    @ObservationIgnored private let client: ExchangeRatesClient
    @ObservationIgnored private var lastRequest = Date.distantPast
    @ObservationIgnored private var requestedLatest: Set<String> = []
    @ObservationIgnored private var pending: Set<RateKey> = []
    @ObservationIgnored private var forcePending = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    #if DEBUG
    @ObservationIgnored var simulateRefresh = false
    @ObservationIgnored var simulateConverterRefresh = false
    #endif

    init(cache: URL, allowRemoteRefresh: Bool = true, sampleQuotes: [String: Quote]? = nil,
         client: ExchangeRatesClient = .init()) {
        self.cache = cache
        self.allowRemoteRefresh = allowRemoteRefresh
        self.sampleQuotes = sampleQuotes
        self.client = client
        quotes = sampleQuotes ?? [:]
    }

    func restoreCache() async {
        guard sampleQuotes == nil else { return }
        let restored = await Task.detached(priority: .userInitiated) { [cache, allowRemoteRefresh] in
            let credential = allowRemoteRefresh ? RatesCredential.read() : nil
            let quotes = (try? Data(contentsOf: cache)).flatMap { try? JSONDecoder().decode([String: Quote].self, from: $0) }
            return (credential: credential, quotes: quotes ?? [:])
        }.value
        credential = restored.credential
        quotes = restored.quotes
    }

    func book(_ ledger: Ledger, now: Date = .now) -> RateBook {
        RateBook(ledger: ledger, quotes: quotes, now: now, historicalFallbackQuotes: sampleQuotes ?? [:])
    }

    func cancelRefresh() {
        pending.removeAll()
        forcePending = false
        refreshTask?.cancel()
    }

    func refresh(_ keys: Set<RateKey>, force: Bool = false, ledger: LedgerAccess) async {
        guard allowRemoteRefresh else { return }
        if let refreshTask, refreshTask.isCancelled { await refreshTask.value }
        guard !Task.isCancelled else { return }
        pending.formUnion(keys.filter { $0.source != $0.target })
        guard !pending.isEmpty else { return }
        forcePending = forcePending || force
        if let refreshTask {
            await refreshTask.value
            return
        }
        let task = Task {
            refreshing = true
            failed = false
            defer {
                refreshing = false
                refreshTask = nil
            }
            while !Task.isCancelled && !pending.isEmpty {
                let keys = pending
                let force = forcePending
                pending.removeAll()
                forcePending = false
                await refreshBatch(keys, ledger: ledger, force: force)
            }
        }
        refreshTask = task
        await task.value
    }

    private func refreshBatch(_ keys: Set<RateKey>, ledger: LedgerAccess, force: Bool) async {
        #if DEBUG
        if simulateRefresh {
            // Keep History from populating the quote before Analytics can show its placeholder.
            guard force else { return }
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            quotes["THB"] = Quote(10, date: .now)
            return
        }
        #endif
        let today = Month(.now)
        let live = keys.filter { $0.month >= today }
        let currencies = Set(live.flatMap { [$0.source, $0.target] })
        let interval = liveSourceConfigured ? ExchangeRatesClient.authenticatedRefreshInterval : ExchangeRatesClient.dailyRefreshInterval
        if !currencies.isEmpty, force || Date.now.timeIntervalSince(lastRequest) >= interval || !currencies.isSubset(of: requestedLatest) {
            do {
                let received = try await latestQuotes(for: currencies)
                try Task.checkCancellation()
                let updated = quotes.merging(received) { previous, fresh in fresh.date >= previous.date ? fresh : previous }
                if quotes != updated {
                    quotes = updated
                    ledger.quotesChanged()
                }
                requestedLatest.formUnion(currencies)
                lastRequest = .now
                try await writeCache(updated)
            } catch {
                if Task.isCancelled { return }
                failed = true
            }
        }
        let averages = ledger.savedAverages()
        let historical = keys.filter { $0.month < today && averages[$0]?.value == nil }
        let months = Dictionary(grouping: historical, by: \.month)
        let calendar = Calendar.current
        var saved: [RateKey: Decimal] = [:]
        // Cap concurrent requests when opening a long imported history for the first time.
        let dates = months.keys.sorted(by: >)
        for start in stride(from: 0, to: dates.count, by: 4) {
            if Task.isCancelled { break }
            let values = await withTaskGroup(of: [RateKey: Decimal]?.self) { group in
                for month in dates[start..<min(start + 4, dates.count)] {
                    let pairs = months[month, default: []]
                    group.addTask { [client] in
                        do {
                            let history = try await client.history(
                                month: month, pairs: Set(pairs), calendar: calendar
                            )
                            return Dictionary(uniqueKeysWithValues: pairs.compactMap { pair in
                                RateBook.average(key: pair, observations: history).map { (pair, $0) }
                            })
                        } catch { return nil }
                    }
                }
                var values: [[RateKey: Decimal]?] = []
                for await result in group { values.append(result) }
                return values
            }
            for group in values {
                if let group { saved.merge(group) { first, _ in first } }
                else if !Task.isCancelled { failed = true }
            }
        }
        if !Task.isCancelled, !saved.isEmpty {
            if !(await ledger.saveAverages(saved)) { failed = true }
        }
    }

    private func latestQuotes(for currencies: Set<String>) async throws -> [String: Quote] {
        #if DEBUG
        if simulateConverterRefresh {
            try await Task.sleep(for: .seconds(12))
            return ["EUR": Quote(Decimal(8) / 10, date: .now)]
        }
        #endif
        return try await client.latest(currencies: currencies, appID: credential)
    }

    private func writeCache(_ quotes: [String: Quote]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Self.cacheWrites.async { [cache] in
                continuation.resume(with: Result {
                    try FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try JSONEncoder().encode(quotes).write(to: cache, options: .atomic)
                })
            }
        }
    }

}

private enum RatesCredential {
    private static let lookup: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "ExpensesTracker.ExchangeRates",
        kSecAttrAccount as String: "OpenExchangeRates"
    ]

    static func read() -> String? {
        var query = lookup
        query[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
              let bytes = value as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

}

struct ManualRatesView: View {
    let model: AppModel
    @State private var date = Date.now
    @State private var source = "THB"
    @State private var target: String
    @State private var input = ""

    init(model: AppModel) {
        self.model = model
        _target = State(initialValue: model.ledger.currency)
    }

    private var key: RateKey { RateKey(month: Month(date), source: source, target: target) }

    private var rateMonthLabel: String {
        var format = Date.FormatStyle().month(.wide).year()
        format.calendar = Calendar(identifier: .gregorian)
        return date.formatted(format)
    }

    private var rateCurrencies: [String] {
        let overrideCurrencies = model.ledger.overrides.flatMap { entry in
            entry.value.value == nil ? [] : [entry.key.source, entry.key.target]
        }
        let entryCurrencies = model.ledger.expenses.values.compactMap { $0.value?.currency }
        let used = Set(entryCurrencies + overrideCurrencies + [model.ledger.currency])
        return Currencies.codes + used.subtracting(Currencies.codes).sorted()
    }

    var body: some View {
        let currencies = rateCurrencies
        Form {
            Section {
                LedgerDatePicker(title: "rates.month", selection: $date, bounds: Date.distantPast...Date.now)
                LabeledContent("rates.applies", value: rateMonthLabel)
                CurrencyPicker(title: "rates.from", codes: currencies, showsFlags: true, currency: $source)
                CurrencyPicker(title: "rates.to", codes: currencies, showsFlags: true, currency: $target)
            }
            Section {
                let automatic = model.rates.book(model.ledger).rate(for: key, includeOverride: false)
                LabeledContent("rates.automatic", value: automatic.map { format($0.value) } ?? L.text("rates.unavailable"))
                if let value = model.ledger.overrides[key]?.value {
                    LabeledContent("rates.manual", value: format(value))
                }
                if source != target {
                    TextField("rates.enter", text: $input).keyboardType(.decimalPad)
                    Button("save") {
                        guard let value = Currencies.input(input) else { return }
                        let key = key
                        let submitted = input
                        Task {
                            if await model.commit({ $0.overrides[key] = Revision(value) }), input == submitted { input = "" }
                        }
                    }
                    .ledgerAction()
                    .disabled(Currencies.input(input) == nil)
                    if model.ledger.overrides[key]?.value != nil {
                        Button("rates.reset", role: .destructive) {
                            let key = key
                            model.update { $0.overrides[key] = Revision(nil) }
                        }
                    }
                }
            }
            if model.ledger.overrides.values.contains(where: { $0.value != nil }) {
                Section {
                    NavigationLink("rates.saved.title") { SavedManualRatesView(model: model) }
                        .ledgerRow()
                        .accessibilityIdentifier("saved-manual-rates")
                }
            }
        }
        .ledgerForm()
        .labeledContentStyle(LedgerFieldLayout())
        .navigationTitle("rates.title")
        .task(id: key) {
            input = ""
            await model.refreshRates([key])
        }
    }

    private func format(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0...12)))
    }
}
