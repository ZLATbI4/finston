import FinstonCore
import Foundation

struct ImportMappingDraft {
    typealias Category = MoneyManagerFile.Category
    typealias Key = MoneyManagerFile.GroupKey
    typealias Destination = MoneyManagerFile.Destination

    struct Group: Identifiable {
        let id: Category
        let children: [Key]
        let count: Int
    }

    private(set) var groups: [Group] = []
    private(set) var counts: [Key: Int] = [:]
    private(set) var selectedIDs = Set<Int>()
    private(set) var selected: [Key: Int] = [:]
    private(set) var parents: [Category: UUID] = [:]
    private(set) var inherited: [Key: Destination] = [:]
    var overrides: [Key: Destination] = [:]
    private(set) var planned: [UUID: Choice] = [:]
    private struct Creation: Hashable {
        let type: OperationType
        let parent: UUID?
        let name: String
    }
    private var occupiedIDs: Set<UUID>
    private var creations: [Creation: UUID] = [:]

    @MainActor
    init(rows: [MoneyManagerFile.Row], model: AppModel) {
        occupiedIDs = Set(model.ledger.choices.keys)
        for row in rows { counts[Key(category: row.categoryKey, child: row.subcategory), default: 0] += 1 }
        groups = Dictionary(grouping: counts.keys, by: \.category).map { category, keys in
            Group(id: category, children: keys.sorted { ($0.child ?? "") < ($1.child ?? "") },
                  count: keys.reduce(0) { $0 + counts[$1, default: 0] })
        }.sorted { ($0.id.operationType.rawValue, $0.id.name) < ($1.id.operationType.rawValue, $1.id.name) }
        for group in groups {
            let category = group.id
            let options = model.options(.category, operationType: category.operationType)
            let parent = Self.match(category.name, options: options) ?? creation(category.name, category: category, parent: nil)
            setParent(parent, for: group, keepUnmatchedChildren: true, model: model)
        }
    }

    mutating func selectRows(_ rows: [MoneyManagerFile.Row]) {
        selectedIDs = Set(rows.map(\.id))
        selected.removeAll(keepingCapacity: true)
        for row in rows { selected[Key(category: row.categoryKey, child: row.subcategory), default: 0] += 1 }
    }

    static func normalized(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ").folding(options: .caseInsensitive, locale: .current)
    }

    @MainActor
    static func match(_ name: String, options: [Choice]) -> UUID? {
        let label = Choice.splitLabel(name)
        let clean = normalized(label.name)
        let matches = options.filter { normalized(L.name($0)) == clean }
        if !clean.isEmpty, matches.count == 1 { return matches[0].id }
        let decorated = matches.filter { label.emoji != nil && $0.emoji == label.emoji }
        return decorated.count == 1 ? decorated[0].id : nil
    }

    mutating func creation(_ name: String, category: Category, parent: UUID?) -> UUID {
        let key = Creation(type: category.operationType, parent: parent, name: name)
        if let id = creations[key] { return id }
        var choice = MoneyManagerFile.workbookChoice(name: name, parent: parent, type: category.operationType)
        if occupiedIDs.contains(choice.id) {
            choice = Choice(kind: choice.kind, parent: parent, name: name, operationType: category.operationType)
        }
        creations[key] = choice.id
        planned[choice.id] = choice
        return choice.id
    }

    @MainActor
    mutating func defaultParent(for category: Category, model: AppModel) -> UUID {
        Self.match(category.name, options: model.options(.category, operationType: category.operationType))
            ?? creation(category.name, category: category, parent: nil)
    }

    @MainActor
    mutating func defaultDestination(_ key: Key, parent: UUID, keepUnmatchedChild: Bool, model: AppModel) -> Destination {
        let child = key.child.flatMap { name in
            Self.match(name, options: model.options(.subcategory, parent: parent, operationType: key.category.operationType))
                ?? (keepUnmatchedChild ? creation(name, category: key.category, parent: parent) : nil)
        }
        return Destination(parent: parent, child: child)
    }

    @MainActor
    mutating func setParent(_ parent: UUID, for group: Group, keepUnmatchedChildren: Bool, model: AppModel) {
        parents[group.id] = parent
        for key in group.children {
            inherited[key] = defaultDestination(key, parent: parent, keepUnmatchedChild: keepUnmatchedChildren, model: model)
        }
    }

    var destinations: [Key: Destination] { inherited.merging(overrides) { _, explicit in explicit } }

    var selectedCreations: [UUID: Choice] {
        var choices: [UUID: Choice] = [:]
        for key in selected.keys {
            guard let destination = overrides[key] ?? inherited[key] else { continue }
            choices[destination.parent] = planned[destination.parent]
            if let child = destination.child { choices[child] = planned[child] }
        }
        return choices
    }

    var creationCounts: (parents: Int, children: Int) {
        let choices = selectedCreations.values
        return (choices.count { $0.kind == .category }, choices.count { $0.kind == .subcategory })
    }
}
