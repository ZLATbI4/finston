import FinstonCore
import SwiftUI

struct ImportMappingView: View {
    let model: AppModel
    @Binding var draft: ImportMappingDraft
    @State private var expanded = Set<MoneyManagerFile.Category>()
    @State private var editing: ImportMappingDraft.Key?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        List {
            ForEach(OperationType.allCases, id: \.self) { type in
                let groups = draft.groups.filter { $0.id.operationType == type }
                if !groups.isEmpty {
                    Section(type.groupLabel) {
                        ForEach(groups) { group in
                            parentRow(group)
                            if expanded.contains(group.id) {
                                ForEach(group.children, id: \.self) { key in childRow(key) }
                            }
                        }
                    }
                }
            }
        }
        .ledgerForm()
        .navigationTitle("import.map.title")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { editing.map(Editor.init) }, set: { editing = $0?.id })) { editor in
            NavigationStack {
                childEditor(editor.id)
                    .navigationTitle(editor.id.child ?? L.text("subcategory.none"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("done") { editing = nil } }
            }
        }
    }

    private struct Editor: Identifiable { let id: ImportMappingDraft.Key }

    private func title(_ id: UUID?) -> String {
        guard let id else { return L.text("subcategory.none") }
        if let choice = draft.planned[id] {
            let label = choice.emoji == Choice.defaultCategoryEmoji && !choice.name.isEmpty ? L.name(choice) : L.displayName(choice)
            return L.format("import.map.create", label)
        }
        guard let choice = model.ledger.choices[id]?.value, !model.ledger.isArchived(choice) else { return L.text("import.map.choose") }
        return model.displayName(choice)
    }

    private func parentRow(_ group: ImportMappingDraft.Group) -> some View {
        let key = group.id
        let isOpen = expanded.contains(key)
        let selected = group.children.reduce(0) { $0 + draft.selected[$1, default: 0] }
        let exceptions = group.children.reduce(0) { count, child in
            guard let route = draft.overrides[child], route.parent != draft.parents[key] else { return count }
            return count + draft.selected[child, default: 0]
        }
        // A parent setting can remain in the draft after every selected row has been routed elsewhere.
        let parentID = draft.parents[key]
        let parentLabel: String
        if selected == exceptions, let parentID, let unused = draft.planned[parentID] {
            parentLabel = L.displayName(unused)
        } else {
            parentLabel = title(parentID)
        }
        return VStack(alignment: .leading, spacing: 2) {
            adaptiveRow {
                Button {
                    if isOpen { expanded.remove(key) } else { expanded.insert(key) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isOpen ? "chevron.down" : "chevron.forward")
                            .font(.caption).foregroundStyle(.tint).frame(minWidth: 14)
                        sourceLabel(key.name, count: group.count)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("import-expand-\(key.operationType.rawValue)-\(key.name)")
                .accessibilityValue(Text(isOpen ? "import.map.expanded" : "import.map.collapsed"))
            } destination: {
                choicePicker(label: parentLabel, context: key.name, source: key.name,
                             options: model.options(.category, operationType: key.operationType), selected: draft.parents[key],
                             fallback: L.text("import.map.keep")) { choice in
                    let id = choice ?? draft.defaultParent(for: key, model: model)
                    draft.setParent(id, for: group, keepUnmatchedChildren: choice == nil, model: model)
                }
                .accessibilityIdentifier("import-parent-\(key.operationType.rawValue)-\(key.name)")
                .disabled(selected == 0)
            }
            if exceptions > 0 {
                Text(L.format("import.map.exceptions", exceptions)).font(.caption).ledgerSecondary()
            }
        }
    }

    private func childRow(_ key: ImportMappingDraft.Key) -> some View {
        let route = draft.overrides[key] ?? draft.inherited[key]
        let path = [title(route?.parent), route?.child.map { title($0) }].compactMap { $0 }.joined(separator: " → ")
        let name = key.child ?? L.text("subcategory.none")
        return adaptiveRow {
            sourceLabel(name, count: draft.counts[key, default: 0])
        } destination: {
            Button { editing = key } label: { ImportChoiceLabel(value: path) }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("import-child-\(key.category.operationType.rawValue)-\(key.category.name)-\(key.child ?? "")")
                .accessibilityLabel(Text(name))
                .accessibilityValue(Text(path))
                .disabled(draft.selected[key] == nil)
        }
        .padding(.leading, textSize.isAccessibilitySize ? 8 : 22)
    }

    private func sourceLabel(_ name: String, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name).foregroundStyle(.primary)
            Text(L.format("import.map.rows", count)).font(.caption).ledgerSecondary()
        }
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder
    private func adaptiveRow<Source: View, Target: View>(@ViewBuilder source: () -> Source,
                                                         @ViewBuilder destination: () -> Target) -> some View {
        ViewThatFits(in: .horizontal) {
            if !textSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    source().fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    destination().fixedSize(horizontal: true, vertical: false)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                source()
                destination()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func childEditor(_ key: ImportMappingDraft.Key) -> some View {
        if let dest = draft.overrides[key] ?? draft.inherited[key], let inherited = draft.inherited[key] {
            Form {
                Section("category") {
                    choicePicker(label: title(dest.parent), context: L.text("category"), source: key.category.name,
                                 options: model.options(.category, operationType: key.category.operationType),
                                 selected: dest.parent, fallback: title(inherited.parent), fill: true) { choice in
                        if let choice {
                            draft.overrides[key] = draft.defaultDestination(key, parent: choice, keepUnmatchedChild: false, model: model)
                        } else {
                            draft.overrides[key] = inherited
                        }
                    }
                }
                Section("subcategory") {
                    choicePicker(label: title(dest.child), context: L.text("subcategory"), source: key.child ?? "",
                                 options: model.options(.subcategory, parent: dest.parent, operationType: key.category.operationType),
                                 selected: dest.child, fallback: key.child == nil ? nil : L.text("import.map.keep"),
                                 allowNone: true, fill: true) { choice in
                        draft.overrides[key] = .init(parent: dest.parent, child: choice)
                    } keepName: {
                        draft.overrides[key] = draft.defaultDestination(key, parent: dest.parent, keepUnmatchedChild: true, model: model)
                    }
                }
                Section {
                    Button("import.map.inherit") { draft.overrides.removeValue(forKey: key); editing = nil }
                }
            }
            .ledgerForm()
        }
    }

    private func choicePicker(label: String, context: String, source: String, options: [Choice], selected: UUID?,
                              fallback: String?, allowNone: Bool = false, fill: Bool = false, select: @escaping (UUID?) -> Void,
                              keepName: (() -> Void)? = nil) -> some View {
        ImportChoicePicker(value: label, context: context, source: source, options: options, selected: selected,
                           fallback: fallback, allowNone: allowNone, fill: fill, select: select, keep: keepName ?? { select(nil) })
    }
}

private struct ImportChoiceLabel: View {
    let value: String
    var body: some View {
        let arrow = Text(Image(systemName: "chevron.up.chevron.down")).font(.caption2)
        Text("\(Text(verbatim: value)) \(arrow)")
            .multilineTextAlignment(.leading)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }
}

private struct ImportChoicePicker: View {
    let value: String
    let context: String
    let source: String
    let options: [Choice]
    let selected: UUID?
    let fallback: String?
    let allowNone: Bool
    let fill: Bool
    let select: (UUID?) -> Void
    let keep: () -> Void
    @State private var browsing = false
    @State private var query = ""

    private func suggested(_ choice: Choice) -> Bool {
        let word = Array(ImportMappingDraft.normalized(Choice.splitLabel(source).name))
        let other = Array(ImportMappingDraft.normalized(L.name(choice)))
        guard min(word.count, other.count) >= 3, abs(word.count - other.count) <= 1, word != other else { return false }
        let shorter = word.count <= other.count ? word : other
        let longer = word.count <= other.count ? other : word
        let first = zip(shorter, longer).prefix { $0 == $1 }.count
        if shorter.count < longer.count { return shorter.dropFirst(first).elementsEqual(longer.dropFirst(first + 1)) }
        if shorter.dropFirst(first + 1).elementsEqual(longer.dropFirst(first + 1)) { return true }
        return first + 1 < shorter.count && shorter[first] == longer[first + 1] && shorter[first + 1] == longer[first]
            && shorter.dropFirst(first + 2).elementsEqual(longer.dropFirst(first + 2))
    }

    var body: some View {
        Group {
            if options.count > 12 {
                Button { query = ""; browsing = true } label: { pickerLabel }
                    .sheet(isPresented: $browsing) {
                        NavigationStack {
                            List { choices }
                                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
                                .navigationTitle(context)
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar { Button("done") { browsing = false } }
                        }
                    }
            } else {
                Menu { choices } label: { pickerLabel }
                    .menuStyle(.borderlessButton)
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(context))
        .accessibilityValue(Text(value))
    }

    private var pickerLabel: some View {
        ImportChoiceLabel(value: value)
            .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
            .contentShape(Rectangle())
    }

    @ViewBuilder private var choices: some View {
        if let fallback { Button(fallback) { keep(); browsing = false } }
        if allowNone { Button("subcategory.none") { select(nil); browsing = false } }
        let filtered = options.filter { query.isEmpty || L.displayName($0).localizedStandardContains(query) }
        let suggestions = filtered.filter(suggested)
        if !suggestions.isEmpty {
            Section("import.map.suggested") { ForEach(suggestions) { option($0) } }
        }
        ForEach(filtered.filter { choice in !suggestions.contains(where: { $0.id == choice.id }) }) { option($0) }
    }

    private func option(_ choice: Choice) -> some View {
        Button {
            select(choice.id)
            browsing = false
        } label: {
            if selected == choice.id { Label(L.displayName(choice), systemImage: "checkmark") }
            else { Text(verbatim: L.displayName(choice)) }
        }
    }
}
