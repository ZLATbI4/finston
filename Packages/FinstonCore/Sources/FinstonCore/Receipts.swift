import Foundation

public struct ReceiptAttachment: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let expenseID: UUID
    public let addedAt: Date

    public init(id: UUID = UUID(), expenseID: UUID, addedAt: Date = .now) {
        self.id = id
        self.expenseID = expenseID
        self.addedAt = addedAt
    }
}

public struct ReceiptFileStore: Sendable {
    public static let maximumImageBytes = 4 * 1024 * 1024
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    public func url(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("jpg")
    }

    public func contains(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: url(for: id).path)
    }

    public func write(_ data: Data, for id: UUID) throws {
        guard !data.isEmpty, data.count <= Self.maximumImageBytes else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(for: id), options: .atomic)
    }

    public func restore(from url: URL, for id: UUID) throws {
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= Self.maximumImageBytes else { throw CocoaError(.fileReadTooLarge) }
        try write(Data(contentsOf: url, options: .mappedIfSafe), for: id)
    }

    public func remove(_ id: UUID) throws {
        do { try FileManager.default.removeItem(at: url(for: id)) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { return }
    }
}

public enum ExpenseSearch {
    public static func tags(from text: String) -> [String] {
        var seen: Set<String> = []
        return text.split(whereSeparator: { $0 == "," || $0.isNewline }).compactMap { part in
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, seen.insert(normalized(name)).inserted else { return nil }
            return name
        }
    }

    public static func matches(_ query: String, expense: Expense) -> Bool {
        Query(query).matches(expense)
    }

    struct Query {
        private let terms: [(value: String, tagOnly: Bool)]

        init(_ text: String) {
            terms = text.split(whereSeparator: \.isWhitespace).map { term in
                let tagOnly = term.hasPrefix("#")
                return (normalized(String(tagOnly ? term.dropFirst() : term)), tagOnly)
            }
        }

        var isEmpty: Bool { terms.isEmpty }

        func matches(_ expense: Expense) -> Bool {
            if isEmpty { return true }
            let note = normalized(expense.note)
            let tags = (expense.tags ?? []).map(normalized)
            return terms.allSatisfy { term in
                !term.value.isEmpty && (tags.contains { $0.contains(term.value) }
                                        || (!term.tagOnly && note.contains(term.value)))
            }
        }
    }

    public static func noteSuggestions(for text: String, in ledger: Ledger, excluding expenseID: UUID? = nil) -> [String] {
        noteSuggestions(for: text, in: LedgerEntries(ledger), excluding: expenseID)
    }

    public static func noteSuggestions(for text: String, in entries: LedgerEntries, excluding expenseID: UUID? = nil) -> [String] {
        let query = normalized(text.trimmingCharacters(in: .whitespacesAndNewlines))
        var seen: Set<String> = []
        var suggestions: [String] = []
        for entry in entries.all where entry.id != expenseID {
            let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let match = normalized(note)
            guard !match.isEmpty, match != query, query.isEmpty || match.contains(query),
                  seen.insert(match).inserted else { continue }
            suggestions.append(note)
            if suggestions.count == 3 { break }
        }
        return suggestions
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}
