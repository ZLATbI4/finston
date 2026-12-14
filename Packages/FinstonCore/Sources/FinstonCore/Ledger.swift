import Foundation

public enum OperationType: String, Codable, CaseIterable, Hashable, Sendable {
    case expense, income
}

public struct Expense: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var amount: Decimal
    public var currency: String
    public var category: UUID
    public var subcategory: UUID?
    public var payment: UUID?
    public var note: String
    public var account: String?
    public var importFingerprint: String?
    public var tags: [String]?
    private var storedType: OperationType?
    public var operationType: OperationType {
        get { storedType ?? .expense }
        set { storedType = newValue == .expense ? nil : newValue }
    }

    public init(
        id: UUID = UUID(), date: Date = .now, amount: Decimal, currency: String, category: UUID,
        subcategory: UUID? = nil, payment: UUID? = nil, note: String = "",
        account: String? = nil, importFingerprint: String? = nil, tags: [String] = [],
        operationType: OperationType = .expense
    ) {
        self.id = id
        self.date = date
        self.amount = amount
        self.currency = currency
        self.category = category
        self.subcategory = subcategory
        self.payment = payment
        self.note = note
        self.account = account
        self.importFingerprint = importFingerprint
        self.tags = tags.isEmpty ? nil : tags
        self.storedType = operationType == .expense ? nil : operationType
    }
}

public struct Choice: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case category, subcategory, payment }

    public let id: UUID
    public let kind: Kind
    public let parent: UUID?
    public var name: String
    public var localizationKey: String?
    public var archived: Bool
    public static let defaultCategoryEmoji = "🔵"

    public var emoji: String? {
        didSet {
            if kind != .payment, emoji?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
                emoji = Self.defaultCategoryEmoji
            }
        }
    }
    private var storedType: OperationType?
    public var operationType: OperationType { storedType ?? .expense }

    public init(
        id: UUID = UUID(), kind: Kind, parent: UUID? = nil, name: String,
        localizationKey: String? = nil, archived: Bool = false, emoji: String? = nil,
        operationType: OperationType = .expense
    ) {
        self.id = id
        self.kind = kind
        self.parent = parent
        let hasEmoji = emoji?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let label = kind != .payment && !hasEmoji ? Self.splitLabel(name) : (name, emoji)
        self.name = label.0
        self.emoji = kind == .payment ? label.1 : (label.1 ?? Self.defaultCategoryEmoji)
        self.localizationKey = localizationKey
        self.archived = archived
        self.storedType = operationType == .expense ? nil : operationType
    }

    private enum CodingKeys: String, CodingKey { case id, kind, parent, name, localizationKey, archived, emoji, storedType }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: values.decode(UUID.self, forKey: .id), kind: values.decode(Kind.self, forKey: .kind),
            parent: values.decodeIfPresent(UUID.self, forKey: .parent), name: values.decode(String.self, forKey: .name),
            localizationKey: values.decodeIfPresent(String.self, forKey: .localizationKey),
            archived: values.decode(Bool.self, forKey: .archived), emoji: values.decodeIfPresent(String.self, forKey: .emoji),
            operationType: values.decodeIfPresent(OperationType.self, forKey: .storedType) ?? .expense
        )
    }

    public static func isEmoji(_ character: Character) -> Bool {
        let scalars = character.unicodeScalars
        guard let base = scalars.first, base.properties.isEmoji, !base.properties.isEmojiModifier else { return false }
        if scalars.contains(where: { $0.value == 0xFE0E }) { return false }
        return base.properties.isEmojiPresentation || base.value > 0xFFFF || scalars.contains {
            $0.value == 0xFE0F || $0.value == 0x20E3 || $0.properties.isEmojiModifier
        }
    }

    public static func splitLabel(_ label: String) -> (name: String, emoji: String?) {
        var name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        var leading = ""
        var trailing = ""
        while let first = name.first, isEmoji(first) {
            leading.append(first)
            name = name.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        while let last = name.last, isEmoji(last) {
            trailing.insert(last, at: trailing.startIndex)
            name = name.dropLast().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let emoji = leading + trailing
        return (name, emoji.isEmpty ? nil : emoji)
    }
}

public struct Revision<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public let value: Value?
    public let timestamp: Date
    public let token: String
    // A deleted choice can still be referenced by an operation saved offline.
    let deletedValue: Value?

    public init(_ value: Value?, timestamp: Date = .now, token: String = UUID().uuidString) {
        self.value = value
        self.timestamp = timestamp
        self.token = token
        deletedValue = nil
    }

    init(deleting value: Value, timestamp: Date = .now, token: String = UUID().uuidString) {
        self.value = nil
        self.timestamp = timestamp
        self.token = token
        deletedValue = value
    }

    public func isNewer(than other: Self) -> Bool {
        if timestamp == other.timestamp { return token > other.token }
        return timestamp > other.timestamp
    }
}

public struct Ledger: Codable, Equatable, Sendable {
    public var expenses: [UUID: Revision<Expense>] = [:]
    public var choices: [UUID: Revision<Choice>] = [:]
    public var reportCurrency = Revision("USD", timestamp: .distantPast, token: "")
    public var averages: [RateKey: Revision<Decimal>] = [:]
    public var overrides: [RateKey: Revision<Decimal>] = [:]
    public var imports: [String: Revision<Bool>] = [:]
    public var receiptRevisions: [UUID: Revision<ReceiptAttachment>]?
    public var converterFavorites: Revision<[String]>?
    public var lastEnteredExpenseCurrency: String?
    public enum PaymentSelection: Codable, Equatable, Sendable {
        case unspecified
        case method(UUID)
    }
    public var lastEnteredExpensePayment: PaymentSelection?
    public var demoIncomeSeeded: Bool?
    var demoSamplesThrough: Date?

    public init() { self.init(seedChoices: true) }

    init(seedChoices: Bool) {
        if seedChoices { choices = StarterChoices.current }
    }

    public var entries: [Expense] {
        expenses.values.compactMap(\.value).sorted { lhs, rhs in
            if lhs.date == rhs.date {
                // UUID byte order is the same as the lexicographic order of its hex string.
                return withUnsafeBytes(of: lhs.id.uuid) { left in
                    withUnsafeBytes(of: rhs.id.uuid) { right in left.lexicographicallyPrecedes(right) }
                }
            }
            return lhs.date > rhs.date
        }
    }

    public var currency: String { reportCurrency.value ?? "USD" }

    public var cashPaymentID: UUID? {
        guard let cash = choices[StarterChoices.cashID]?.value, !isArchived(cash) else { return nil }
        return cash.id
    }

    public var purchaseCurrencyOrder: [String] { currencyOrder(for: .expense) }

    public func currencyOrder(for operationType: OperationType) -> [String] {
        var usage: [String: Int] = [:]
        for revision in expenses.values {
            if let expense = revision.value, expense.operationType == operationType {
                usage[expense.currency, default: 0] += 1
            }
        }
        return Currencies.orderedByUsage(usage)
    }

    public func options(_ kind: Choice.Kind, parent: UUID? = nil, includingArchived: Bool = false,
                        operationType: OperationType? = .expense) -> [Choice] {
        choices.values.compactMap(\.value).filter {
            $0.kind == kind && $0.parent == parent && (includingArchived || !isArchived($0))
                && (kind != .category || operationType == nil || $0.operationType == operationType)
        }.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
    }

    public func isArchived(_ choice: Choice) -> Bool {
        if choice.archived { return true }
        guard let parent = choice.parent else { return false }
        return choices[parent]?.value?.archived ?? true
    }

    public mutating func put(_ expense: Expense) { expenses[expense.id] = Revision(expense) }
    public mutating func deleteExpense(_ id: UUID) {
        expenses[id] = Revision(nil)
        for receipt in receipts(for: id) { removeReceipt(receipt.id) }
    }
    public mutating func clearHistory() {
        func tombstone<Value>(_ revision: Revision<Value>) -> Revision<Value> {
            guard revision.value != nil else { return revision }
            return Revision(nil, timestamp: max(.now, revision.timestamp), token: revision.token + "~")
        }
        expenses = expenses.mapValues(tombstone)
        receiptRevisions = receiptRevisions?.mapValues(tombstone)
        imports = imports.mapValues(tombstone)
        lastEnteredExpenseCurrency = nil
        lastEnteredExpensePayment = nil
    }

    public mutating func put(_ choice: Choice) { choices[choice.id] = Revision(choice) }

    public func receipts(for expenseID: UUID) -> [ReceiptAttachment] {
        (receiptRevisions ?? [:]).values.compactMap(\.value).filter { $0.expenseID == expenseID }.sorted {
            ($0.addedAt, $0.id.uuidString) < ($1.addedAt, $1.id.uuidString)
        }
    }

    public mutating func put(_ receipt: ReceiptAttachment) {
        if receiptRevisions == nil { receiptRevisions = [:] }
        receiptRevisions?[receipt.id] = Revision(receipt)
    }

    public mutating func removeReceipt(_ id: UUID) {
        if receiptRevisions == nil { receiptRevisions = [:] }
        receiptRevisions?[id] = Revision(nil)
    }

    /// Stage new destinations with the move so cancelling or rejecting a stale path leaves no choices behind.
    public mutating func moveAndRemove(_ sourceID: UUID, to parentID: UUID, child childID: UUID?,
                                       creating newChoices: [Choice] = []) -> Bool {
        guard let source = choices[sourceID]?.value, source.kind != .payment,
              let sourceParent = source.parent.flatMap({ choices[$0]?.value }) ?? (source.kind == .category ? source : nil),
              parentID != sourceID, childID != sourceID else { return false }
        var candidate = self
        for choice in newChoices {
            guard candidate.choices[choice.id] == nil, choice.id == parentID || choice.id == childID else { return false }
            candidate.put(choice)
        }
        guard let parent = candidate.choices[parentID]?.value, parent.kind == .category,
              parent.operationType == sourceParent.operationType, !candidate.isArchived(parent) else { return false }
        if let childID {
            guard let child = candidate.choices[childID]?.value, child.kind == .subcategory,
                  child.parent == parentID, !candidate.isArchived(child) else { return false }
        }
        for revision in expenses.values {
            guard var entry = revision.value,
                  entry.category == sourceID || entry.subcategory == sourceID else { continue }
            guard entry.operationType == parent.operationType else { return false }
            entry.category = parentID
            entry.subcategory = childID
            candidate.put(entry)
        }
        candidate.remove(source)
        self = candidate
        return true
    }

    public mutating func remove(_ choice: Choice) {
        let used = expenses.values.lazy.compactMap(\.value).contains {
            $0.category == choice.id || $0.subcategory == choice.id || $0.payment == choice.id
        }
        if used {
            var archived = choices[choice.id]?.value ?? choice
            archived.archived = true
            put(archived)
        } else {
            for child in options(.subcategory, parent: choice.id, includingArchived: true) {
                choices[child.id] = Revision(deleting: child)
            }
            choices[choice.id] = Revision(deleting: choices[choice.id]?.value ?? choice)
        }
    }

    public mutating func merge(_ remote: Ledger) {
        func combine<K, V>(_ local: inout [K: Revision<V>], _ other: [K: Revision<V>]) {
            local.merge(other) { a, b in b.isNewer(than: a) ? b : a }
        }
        combine(&expenses, remote.expenses)
        choices.merge(remote.choices) { local, remote in
            let (winner, older) = remote.isNewer(than: local) ? (remote, local) : (local, remote)
            // Preserve a known label when merging a deletion written by an earlier build.
            guard winner.value == nil, winner.deletedValue == nil, let choice = older.value ?? older.deletedValue else {
                return winner
            }
            return Revision(deleting: choice, timestamp: winner.timestamp, token: winner.token)
        }
        retainReferencedChoices()
        combine(&overrides, remote.overrides)
        combine(&imports, remote.imports)
        if let otherReceipts = remote.receiptRevisions {
            var receipts = receiptRevisions ?? [:]
            combine(&receipts, otherReceipts)
            receiptRevisions = receipts
        }
        if let receipts = receiptRevisions {
            for (id, revision) in receipts {
                guard let receipt = revision.value, let parent = expenses[receipt.expenseID], parent.value == nil else { continue }
                receiptRevisions?[id] = Revision(nil, timestamp: max(revision.timestamp, parent.timestamp), token: revision.token + "~")
            }
        }
        // Each monthly average is fixed by its first successful fetch.
        averages.merge(remote.averages) { a, b in a.isNewer(than: b) ? b : a }
        if remote.reportCurrency.isNewer(than: reportCurrency) { reportCurrency = remote.reportCurrency }
        if let favorites = remote.converterFavorites,
           converterFavorites.map({ favorites.isNewer(than: $0) }) ?? true {
            converterFavorites = favorites
        }
    }

    private mutating func retainReferencedChoices() {
        var referenced = Set(choices.values.lazy.compactMap { $0.value?.parent })
        for expense in expenses.values.lazy.compactMap(\.value) {
            referenced.insert(expense.category)
            if let child = expense.subcategory { referenced.insert(child) }
            if let payment = expense.payment { referenced.insert(payment) }
        }
        for id in referenced {
            guard let revision = choices[id] else {
                choices[id] = StarterChoices.referenced(id)
                continue
            }
            guard revision.value == nil, var choice = revision.deletedValue ?? StarterChoices.referenced(id)?.value else { continue }
            choice.archived = true
            // Use the deleting revision's time so devices resolve the same conflict identically.
            choices[id] = Revision(choice, timestamp: revision.timestamp, token: revision.token + "~")
        }
    }
}

public struct LedgerFile: Sendable {
    public enum CommitError: Error {
        case receiptWrite
    }

    public let url: URL
    public init(url: URL) { self.url = url }

    public func read() throws -> Ledger {
        do {
            var ledger = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: url))
            for (id, choice) in StarterChoices.income where ledger.choices[id] == nil {
                ledger.choices[id] = choice
            }
            return ledger
        }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return Ledger() }
    }

    public func write(_ ledger: Ledger) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ledger).write(to: url, options: .atomic)
    }

    /// Commit new receipt images with ledger metadata. The caller serializes commits per file.
    public func commit<Value: Sendable>(
        to previous: Ledger, receiptFiles: ReceiptFileStore, images: [UUID: Data] = [:],
        _ change: (inout Ledger) -> Value
    ) throws -> (ledger: Ledger?, entries: LedgerEntries?, value: Value) {
        var candidate = previous
        let value = change(&candidate)
        guard images.keys.allSatisfy({ id in
            previous.receiptRevisions?[id] == nil && candidate.receiptRevisions?[id]?.value != nil && !receiptFiles.contains(id)
        }) else { throw CommitError.receiptWrite }
        let persisted = try persist(candidate, after: previous, receiptFiles: receiptFiles, images: images)
        return (persisted.ledger, persisted.entries, value)
    }

    public func apply(_ download: LedgerDownload, to previous: Ledger, receiptFiles: ReceiptFileStore) throws
        -> (ledger: Ledger?, entries: LedgerEntries?) {
        var candidate = previous
        candidate.merge(cloudItems: download.items)
        var assets: [UUID: URL] = [:]
        for id in download.missingReceiptIDs(in: candidate, files: receiptFiles) {
            guard let asset = download.receiptAssets[id] else { throw LedgerDownload.MissingReceiptAsset() }
            assets[id] = asset
        }
        return try persist(candidate, after: previous, receiptFiles: receiptFiles, assets: assets)
    }

    private func persist(
        _ candidate: Ledger, after previous: Ledger, receiptFiles: ReceiptFileStore,
        images: [UUID: Data] = [:], assets: [UUID: URL] = [:]
    ) throws -> (ledger: Ledger?, entries: LedgerEntries?) {
        var written: [UUID] = []
        do {
            for (id, data) in images {
                do { try receiptFiles.write(data, for: id) }
                catch { throw CommitError.receiptWrite }
                written.append(id)
            }
            for (id, asset) in assets {
                do { try receiptFiles.restore(from: asset, for: id) }
                catch { throw CommitError.receiptWrite }
                written.append(id)
            }
            guard candidate != previous else { return (nil, nil) }
            try write(candidate)
        } catch {
            for id in written { try? receiptFiles.remove(id) }
            throw error
        }
        for (id, revision) in candidate.receiptRevisions ?? [:]
            where revision.value == nil && previous.receiptRevisions?[id] != revision {
            try? receiptFiles.remove(id)
        }
        let entries = candidate.expenses == previous.expenses ? nil : LedgerEntries(candidate)
        return (candidate, entries)
    }
}

public enum Currencies {
    // SIX ISO 4217 List One, 2026-09-17. Use current monetary currencies in pickers.
    private static let currentCodes = Set("""
        AED AFN ALL AMD AOA ARS AUD AWG AZN BAM BBD BDT BHD BIF BMD BND BOB
        BRL BSD BTN BWP BYN BZD CAD CDF CHF CLP CNY COP CRC CUP CVE CZK DJF
        DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL GHS GIP GMD GNF GTQ GYD
        HKD HNL HTG HUF IDR ILS INR IQD IRR ISK JMD JOD JPY KES KGS KHR KMF
        KPW KRW KWD KYD KZT LAK LBP LKR LRD LSL LYD MAD MDL MGA MKD MMK MNT
        MOP MRU MUR MVR MWK MXN MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN
        PGK PHP PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK SGD SHP
        SLE SOS SRD SSP STN SVC SYP SZL THB TJS TMT TND TOP TRY TTD TWD TZS
        UAH UGX USD UYU UZS VED VES VND VUV WST XAF XCD XCG XOF XPF YER ZAR
        ZMW ZWG
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static let importCodes = currentCodes.union(Locale.Currency.isoCurrencies.filter(\.isISOCurrency).map(\.identifier))

    public static let codes: [String] = {
        // BIS Triennial Survey, table D11.3, April 2025 global FX turnover.
        let traded = [
            "USD", "EUR", "JPY", "GBP", "CNY", "CHF", "AUD", "CAD", "HKD", "SGD",
            "INR", "KRW", "SEK", "MXN", "NZD", "NOK", "TWD", "BRL", "ZAR", "PLN",
            "DKK", "IDR", "TRY", "THB", "ILS", "HUF", "CZK", "CLP", "PHP", "COP",
            "MYR", "AED", "SAR", "RON", "PEN", "RUB", "ARS", "BHD"
        ]
        return traded + currentCodes.subtracting(traded).sorted()
    }()

    static func orderedByUsage(_ usage: [String: Int]) -> [String] {
        codes.enumerated().sorted { left, right in
            let leftCount = usage[left.element, default: 0]
            let rightCount = usage[right.element, default: 0]
            if leftCount != rightCount { return leftCount > rightCount }
            return left.offset < right.offset
        }.map(\.element)
    }

    public static func precision(_ currency: String) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.maximumFractionDigits
    }

    public static func rounded(_ value: Decimal, currency: String) -> Decimal {
        rounded(value, fractionDigits: precision(currency))
    }

    static func rounded(_ value: Decimal, fractionDigits: Int) -> Decimal {
        var value = value
        var result = Decimal()
        NSDecimalRound(&result, &value, fractionDigits, .plain)
        return result
    }

    public static func input(_ text: String, locale: Locale = .current, allowsGrouping: Bool = false,
                             allowsZero: Bool = false) -> Decimal? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var text = trimmed.unicodeScalars.map { scalar in
            if scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue {
                return String(Int(digit))
            }
            return String(scalar)
        }.joined()

        let decimalSeparator = locale.decimalSeparator ?? "."
        if allowsGrouping, let groupingSeparator = locale.groupingSeparator, !groupingSeparator.isEmpty {
            let sections = text.components(separatedBy: decimalSeparator)
            if let integer = sections.first, integer.contains(groupingSeparator),
               let ungrouped = ungroupedInteger(integer, separator: groupingSeparator, locale: locale) {
                text = ([ungrouped] + sections.dropFirst()).joined(separator: decimalSeparator)
            }
        }
        if decimalSeparator != "." {
            text = text.replacingOccurrences(of: decimalSeparator, with: ".")
        }
        // One decimal separator and digits only. Reject partially parsed input.
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.contains(where: { !$0.isEmpty }),
              parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let amount = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")),
              amount > 0 || (allowsZero && amount == 0)
        else { return nil }
        return amount
    }

    private static func ungroupedInteger(_ integer: String, separator: String, locale: Locale) -> String? {
        let groups = integer.components(separatedBy: separator)
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        let groupSize = formatter.groupingSize
        let innerSize = formatter.secondaryGroupingSize == 0 ? groupSize : formatter.secondaryGroupingSize
        guard let first = groups.first, let last = groups.last, let leadingDigit = first.first, leadingDigit != "0",
              first.count <= innerSize, last.count == groupSize,
              groups.dropFirst().dropLast().allSatisfy({ $0.count == innerSize })
        else { return nil }
        return groups.joined()
    }
}

public struct ExpenseFilter: Equatable, Sendable {
    public var from: Date?
    public var through: Date?
    public var category: UUID?
    public var subcategory: UUID?
    public var payment: UUID?
    public var unspecifiedSubcategory = false
    public var operationType: OperationType?

    public init(from: Date? = nil, through: Date? = nil, category: UUID? = nil, subcategory: UUID? = nil,
                payment: UUID? = nil, operationType: OperationType? = nil) {
        self.from = from
        self.through = through
        self.category = category
        self.subcategory = subcategory
        self.payment = payment
        self.operationType = operationType
    }

    public func contains(_ expense: Expense, calendar: Calendar = .current) -> Bool {
        if let operationType, expense.operationType != operationType { return false }
        if let from, expense.date < calendar.startOfDay(for: from) { return false }
        if let through, calendar.compare(expense.date, to: through, toGranularity: .day) == .orderedDescending { return false }
        if let category, expense.category != category { return false }
        if let subcategory, expense.subcategory != subcategory { return false }
        if unspecifiedSubcategory && expense.subcategory != nil { return false }
        if let payment, expense.payment != payment { return false }
        return true
    }
}
