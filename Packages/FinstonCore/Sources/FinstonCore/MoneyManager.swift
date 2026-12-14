import CryptoKit
import Foundation

public struct MoneyManagerFile: Sendable {
    public struct Category: Hashable, Sendable {
        public let name: String
        public let operationType: OperationType

        public init(name: String, operationType: OperationType) {
            self.name = name
            self.operationType = operationType
        }
    }

    public struct Subcategory: Hashable, Sendable {
        public let category: Category
        public let name: String

        public init(category: Category, name: String) {
            self.category = category
            self.name = name
        }
    }

    public struct Row: Identifiable, Sendable {
        fileprivate let entryID: UUID
        public let id: Int
        public let date: Date
        public let amount: Decimal
        public let currency: String
        public let category: String
        public let subcategory: String?
        fileprivate let originalID: UUID?
        public let paymentKey: String
        public let account: String
        public let note: String
        public let fingerprint: String
        public let operationType: OperationType
        public var categoryKey: Category { Category(name: category, operationType: operationType) }
    }

    public struct Skipped: Identifiable, Sendable {
        public enum Reason: String, Sendable { case otherOperation, missingField, invalidDate, invalidAmount, invalidCurrency }
        public let id: Int
        public let reason: Reason
    }

    public let fingerprint: String
    public let rows: [Row]
    public let isFinston: Bool
    public let skipped: [Skipped]

    public init(data: Data, calendar: Calendar = .current) throws {
        fingerprint = Self.hash(data).map { String(format: "%02x", $0) }.joined()
        let workbook = try Spreadsheet(data)
        // Excel stores Gregorian dates without a time zone.
        var workbookCalendar = Calendar(identifier: .gregorian)
        workbookCalendar.timeZone = calendar.timeZone
        let cells = try workbook.rows()
        guard let headerIndex = cells.firstIndex(where: { Headers($0.values) != nil }),
              let headers = Headers(cells[headerIndex].values) else { throw XLSXError.invalidWorkbook }
        isFinston = headers.isFinston
        var rows: [Row] = []
        var skipped: [Skipped] = []

        for sheetRow in cells.dropFirst(headerIndex + 1) where !sheetRow.values.isEmpty {
            func value(_ key: Headers.Column) -> String {
                guard let column = headers.columns[key] else { return "" }
                return sheetRow.values[column]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }

            func skip(_ reason: Skipped.Reason) { skipped.append(Skipped(id: sheetRow.number, reason: reason)) }
            let operationType: OperationType
            switch value(.operation).lowercased() {
            case "расход", "expense": operationType = .expense
            case "доход", "income": operationType = .income
            case "":
                skip(.missingField)
                continue
            default:
                skip(.otherOperation)
                continue
            }
            let input = value(.date)
            guard let date = Self.excelDate(input, uses1904: workbook.uses1904, calendar: workbookCalendar) else {
                skip(.invalidDate)
                continue
            }
            guard let amount = Self.amount(value(.amount)) else { skip(.invalidAmount); continue }
            let currency = value(.currency).uppercased()
            guard Currencies.importCodes.contains(currency) else { skip(.invalidCurrency); continue }
            let category = value(.category)
            guard !category.isEmpty else { skip(.missingField); continue }
            let child = value(.subcategory)
            let account = value(.account)
            let note = headers.isFinston ? headers.columns[.note].flatMap { sheetRow.values[$0] } ?? "" : value(.note)
            let paymentKey = headers.isFinston ? value(.payment) : account
            var parts = [String(date.timeIntervalSince1970.bitPattern), NSDecimalNumber(decimal: amount).stringValue,
                         currency, category, child, account, note]
            // Keep the identity of expenses already imported by earlier releases.
            if operationType == .income { parts.append(operationType.rawValue) }
            if headers.isFinston && !paymentKey.isEmpty { parts.append(paymentKey) }
            let identity = try JSONEncoder().encode(parts)
            let fingerprint = Self.hash(identity).map { String(format: "%02x", $0) }.joined()
            rows.append(Row(
                entryID: Self.stableID("\(self.fingerprint):\(sheetRow.number)"),
                id: sheetRow.number, date: date, amount: amount, currency: currency, category: category,
                subcategory: child.isEmpty ? nil : child, originalID: UUID(uuidString: value(.originalID)),
                paymentKey: paymentKey, account: account, note: note, fingerprint: fingerprint,
                operationType: operationType
            ))
        }
        self.rows = rows
        self.skipped = skipped
    }

    public func matchingRows(in ledger: Ledger) -> [Row] {
        var counts: [String: Int] = [:]
        for expense in ledger.expenses.values.lazy.compactMap(\.value) {
            if let fingerprint = expense.importFingerprint { counts[fingerprint, default: 0] += 1 }
        }
        return rows.filter { row in
            if let id = row.originalID, ledger.expenses[id]?.value != nil { return true }
            guard counts[row.fingerprint, default: 0] > 0 else { return false }
            counts[row.fingerprint, default: 0] -= 1
            return true
        }
    }

    private func importKey(_ type: OperationType) -> String {
        type == .expense ? fingerprint : "income:" + fingerprint
    }

    public func pendingRows(in ledger: Ledger) -> [Row] {
        rows.filter { row in
            let marker = ledger.imports[importKey(row.operationType)]
            guard marker?.value != true else { return false }
            guard let existing = ledger.expenses[row.entryID] else { return true }
            // Clearing history explicitly permits reimporting deleted rows from this workbook.
            return existing.value == nil && marker != nil && marker?.value == nil
        }
    }

    @discardableResult
    public func apply(
        to ledger: inout Ledger, categories: [Category: UUID] = [:], subcategories: [Subcategory: UUID] = [:],
        payments: [String: UUID] = [:], keepingMatches: Set<Int> = []
    ) -> Int {
        let pending = pendingRows(in: ledger)
        guard !pending.isEmpty else { return 0 }
        let matches = Set(matchingRows(in: ledger).map(\.id)).subtracting(keepingMatches)
        var categories = categories
        var children = subcategories

        func choiceID(in ledger: inout Ledger, kind: Choice.Kind, parent: UUID?, name: String, type: OperationType) -> UUID {
            let choice = Self.workbookChoice(name: name, parent: parent, type: type)
            let id = choice.id
            if ledger.choices[id]?.value == nil {
                if let existing = ledger.options(kind, parent: parent, operationType: type)
                    .first(where: { $0.name == choice.name && $0.emoji == choice.emoji }) {
                    return existing.id
                }
                ledger.put(choice)
            }
            return id
        }

        return insert(pending, excluding: matches, into: &ledger, payments: payments) { row, ledger in
            let type = row.operationType
            let key = row.categoryKey
            let selectedCategory = categories[key].flatMap { ledger.choices[$0]?.value }
            let category = selectedCategory.flatMap { $0.kind == .category && $0.operationType == type ? $0.id : nil }
                ?? choiceID(in: &ledger, kind: .category, parent: nil, name: key.name, type: type)
            categories[key] = category
            let subcategory = row.subcategory.map { name in
                let key = Subcategory(category: row.categoryKey, name: name)
                let selectedChild = children[key].flatMap { ledger.choices[$0]?.value }
                let id = selectedChild.flatMap { $0.kind == .subcategory && $0.parent == category ? $0.id : nil }
                    ?? choiceID(in: &ledger, kind: .subcategory, parent: category, name: name, type: type)
                children[key] = id
                return id
            }
            return (category, subcategory)
        }
    }

    /// Reuse the source identity used by earlier imports, including across devices.
    public static func workbookChoice(name: String, parent: UUID?, type: OperationType) -> Choice {
        let prefix = type == .expense ? "money-manager" : "money-manager-income"
        let kind: Choice.Kind = parent == nil ? .category : .subcategory
        let id = stableID("\(prefix):\(kind.rawValue):\(parent?.uuidString ?? ""):\(name)")
        return Choice(id: id, kind: kind, parent: parent, name: name, operationType: type)
    }

    public struct GroupKey: Hashable, Sendable {
        public let category: Category
        public let child: String?

        public init(category: Category, child: String?) {
            self.category = category
            self.child = child
        }
    }

    public struct Destination: Hashable, Sendable {
        public let parent: UUID
        public let child: UUID?

        public init(parent: UUID, child: UUID?) {
            self.parent = parent
            self.child = child
        }
    }

    public enum MappedResult: Sendable {
        case saved(Int)
        case review(GroupKey)
        case selectionChanged
    }

    public func apply(to ledger: inout Ledger, destinations: [GroupKey: Destination],
                      planned: [UUID: Choice], payments: [String: UUID], keepingMatches: Set<Int>,
                      expectedRowIDs: Set<Int>? = nil) -> MappedResult {
        let pending = pendingRows(in: ledger)
        let excluded = Set(matchingRows(in: ledger).map(\.id)).subtracting(keepingMatches)
        let selected = pending.filter { !excluded.contains($0.id) }
        if let expectedRowIDs, Set(selected.map(\.id)) != expectedRowIDs { return .selectionChanged }
        let groups = Set(selected.map { GroupKey(category: $0.categoryKey, child: $0.subcategory) })
        var creations: [UUID: Choice] = [:]
        func valid(_ id: UUID, kind: Choice.Kind, parent: UUID?, type: OperationType) -> Bool {
            if let choice = ledger.choices[id]?.value {
                if let expected = planned[id], expected != choice { return false }
                return !ledger.isArchived(choice) && choice.kind == kind && choice.parent == parent && (kind != .category || choice.operationType == type)
            }
            guard ledger.choices[id] == nil, let choice = planned[id], choice.kind == kind, choice.parent == parent, choice.operationType == type else { return false }
            creations[id] = choice
            return true
        }
        for group in groups {
            let type = group.category.operationType
            guard let dest = destinations[group], valid(dest.parent, kind: .category, parent: nil, type: type),
                  dest.child.map({ valid($0, kind: .subcategory, parent: dest.parent, type: type) }) ?? true else {
                return .review(group)
            }
        }
        for choice in creations.values { ledger.put(choice) }
        let count = insert(pending, excluding: excluded, into: &ledger, payments: payments) { row, _ in
            let dest = destinations[GroupKey(category: row.categoryKey, child: row.subcategory)]!
            return (dest.parent, dest.child)
        }
        return .saved(count)
    }

    private func insert(_ pending: [Row], excluding matches: Set<Int>, into ledger: inout Ledger,
                        payments: [String: UUID], resolve: (Row, inout Ledger) -> (UUID, UUID?)) -> Int {
        var inserted = 0
        for row in pending where !matches.contains(row.id) {
            let type = row.operationType
            let (category, subcategory) = resolve(row, &ledger)
            ledger.put(Expense(
                id: row.entryID, date: row.date, amount: row.amount, currency: row.currency, category: category,
                subcategory: subcategory, payment: payments[row.paymentKey], note: row.note,
                account: row.account.isEmpty ? nil : row.account, importFingerprint: row.fingerprint, operationType: type
            ))
            inserted += 1
        }
        for type in Set(pending.map(\.operationType)) { ledger.imports[importKey(type)] = Revision(true) }
        return inserted
    }

    private static func hash(_ bytes: Data) -> SHA256.Digest { SHA256.hash(data: bytes) }

    private static func stableID(_ identity: String) -> UUID {
        var bytes = Array(hash(Data(identity.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func amount(_ input: String) -> Decimal? {
        let text = input.replacingOccurrences(of: ",", with: ".")
        guard text.range(of: #"^\+?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"#, options: .regularExpression) != nil,
              let amount = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), amount > 0
        else { return nil }
        return amount
    }

    private static func excelDate(_ input: String, uses1904: Bool, calendar: Calendar) -> Date? {
        let iso = ISO8601DateFormatter()
        if let serial = Double(input), serial.isFinite, (0...2_958_465).contains(serial) {
            let wholeDays = Int(serial.rounded(.down))
            if !uses1904 && wholeDays == 60 { return nil }
            let offset = !uses1904 && wholeDays > 60 ? wholeDays - 1 : wholeDays
            let base = uses1904 ? DateComponents(year: 1904, month: 1, day: 1) : DateComponents(year: 1899, month: 12, day: 31)
            guard let start = calendar.date(from: base),
                  let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let seconds = Int(((serial - Double(wholeDays)) * 86_400).rounded())
            return calendar.date(bySettingHour: seconds / 3_600, minute: seconds / 60 % 60, second: seconds % 60, of: day)
        }
        if let date = iso.date(from: input) { return date }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = calendar
        parser.timeZone = calendar.timeZone
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "dd.MM.yyyy HH:mm:ss", "dd.MM.yyyy HH:mm", "dd.MM.yyyy"] {
            parser.dateFormat = format
            if let date = parser.date(from: input) { return date }
        }
        return nil
    }
}

private struct Headers {
    enum Column: String, CaseIterable {
        case date, operation, category, subcategory, note, account, amount, currency, payment, originalID

        func names(isFinston: Bool) -> [String] {
            if isFinston {
                switch self {
                case .operation: return ["operation_type"]
                case .amount: return ["original_amount"]
                case .currency: return ["original_currency"]
                case .payment: return ["payment_method"]
                case .originalID: return ["operation_id"]
                default: return [rawValue]
                }
            }
            switch self {
            case .payment, .originalID: return []
            case .date: return ["период", "дата", "date"]
            case .category: return ["категория", "category"]
            case .subcategory: return ["подкатегория", "subcategory", "sub-category", "sub category"]
            case .note: return ["заметки", "note", "notes"]
            case .account: return ["активы", "account", "accounts", "asset", "assets"]
            case .operation: return ["доход/расход", "income/expense"]
            case .amount: return ["сумма", "amount"]
            case .currency: return ["bалюта", "валюта", "currency"]
            }
        }
    }

    let isFinston: Bool
    let columns: [Column: Int]

    init?(_ row: [Int: String]) {
        let normalized = row.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let isFinston = normalized.values.contains("operation_type")
        self.isFinston = isFinston
        var columns: [Column: Int] = [:]
        for (index, header) in normalized.sorted(by: { $0.key < $1.key }) {
            if let column = Column.allCases.first(where: { $0.names(isFinston: isFinston).contains(header) }), columns[column] == nil {
                columns[column] = index
            }
        }
        guard [Column.date, .category, .operation, .amount, .currency].allSatisfy({ columns[$0] != nil }) else { return nil }
        self.columns = columns
    }
}
