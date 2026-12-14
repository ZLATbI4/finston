import Foundation

public enum CloudItem: Codable, Equatable, Sendable {
    case expense(UUID, Revision<Expense>)
    case choice(UUID, Revision<Choice>)
    case currency(Revision<String>)
    case average(RateKey, Revision<Decimal>)
    case override(RateKey, Revision<Decimal>)
    case imported(String, Revision<Bool>)
    case receipt(UUID, Revision<ReceiptAttachment>)
    case converterFavorites(Revision<[String]>)

    public var id: String {
        switch self {
        case .expense(let id, _): "expense-\(id.uuidString)"
        case .choice(let id, _): "choice-\(id.uuidString)"
        case .currency: "report-currency"
        case .average(let key, _): "average-\(key.month.identifier)-\(key.source)-\(key.target)"
        case .override(let key, _): "override-\(key.month.identifier)-\(key.source)-\(key.target)"
        case .imported(let id, _): "import-\(id)"
        case .receipt(let id, _): "receipt-\(id.uuidString)"
        case .converterFavorites: "converter-favorites"
        }
    }
}

public extension Ledger {
    var cloudItems: [CloudItem] {
        let seed = Date.distantPast
        return expenses.map(CloudItem.expense)
            + choices.filter { $0.value.timestamp != seed }.map(CloudItem.choice)
            + averages.map(CloudItem.average)
            + overrides.map(CloudItem.override)
            + imports.map(CloudItem.imported)
            + (receiptRevisions ?? [:]).map(CloudItem.receipt)
            + (reportCurrency.timestamp != seed ? [.currency(reportCurrency)] : [])
            + (converterFavorites.map { [.converterFavorites($0)] } ?? [])
    }

    mutating func merge(cloudItems: [CloudItem]) {
        var remote = Ledger(seedChoices: false)
        for item in cloudItems {
            switch item {
            case .expense(let id, let revision): remote.expenses[id] = revision
            case .choice(let id, let revision): remote.choices[id] = revision
            case .currency(let revision): remote.reportCurrency = revision
            case .converterFavorites(let revision): remote.converterFavorites = revision
            case .average(let key, let revision): remote.averages[key] = revision
            case .override(let key, let revision): remote.overrides[key] = revision
            case .imported(let id, let revision): remote.imports[id] = revision
            case .receipt(let id, let revision):
                if remote.receiptRevisions == nil { remote.receiptRevisions = [:] }
                remote.receiptRevisions?[id] = revision
            }
        }
        merge(remote)
    }
}
