import FinstonCore
import SwiftUI

struct SettingsView: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: AppModel
    @Binding var appearance: AppearancePreference
    @Binding var demoMode: Bool
    @Binding var revealDemoControl: Bool
    let appIconSelection: AppIconSelection
    @State private var highlightDemo = false

    @State private var confirmingClear = false
    @State private var confirmation = ""
    private let confirmationWord = "delete"

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                settingsForm
                    .task(id: revealDemoControl) {
                        guard revealDemoControl else { return }
                        // Wait until the destination tab has mounted its form.
                        try? await Task.sleep(for: .milliseconds(250))
                        guard !Task.isCancelled else { return }
                        scroll.scrollTo(demoControl)
                        highlightDemo = true
                        try? await Task.sleep(for: .seconds(2))
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { highlightDemo = false }
                        guard !Task.isCancelled else { return }
                        revealDemoControl = false
                    }
            }
            .navigationTitle("settings")
        }
    }

    private let demoControl = "demo-mode-row"
    private var icon: AppIcon { appIconSelection.current }
    private static func documentURL(for key: String) -> URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              let url = URL(string: value), url.scheme == "https", let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    private var settingsForm: some View {
        Form {
            Section("settings.report") {
                CurrencyPicker(title: "currency.report", systemImage: "banknote", showsFlags: true, currency: Binding(
                    get: { model.ledger.currency },
                    set: { currency in model.update { $0.reportCurrency = Revision(currency) } }
                ))
                NavigationLink { ManualRatesView(model: model) } label: {
                    SettingsIconLabel(title: "rates.title", systemImage: "arrow.left.arrow.right")
                }
                .ledgerRow()
            }
            Section("settings.organize") {
                NavigationLink { ChoicesView(model: model, kind: .category) } label: {
                    SettingsIconLabel(title: "categories", systemImage: "tag")
                }
                .ledgerRow()
                NavigationLink { ChoicesView(model: model, kind: .payment) } label: {
                    SettingsIconLabel(title: "payments", systemImage: "creditcard")
                }
                .ledgerRow()
            }
            Section("settings.appearance") {
                themeRow
                NavigationLink {
                    AppIconSettings(selection: appIconSelection, isPreview: model.isDemo)
                } label: {
                    appIconLabel
                }
                .accessibilityLabel(Text("app-icon.title"))
                .accessibilityValue(Text(icon.label))
                .accessibilityIdentifier("app-icon-settings")
                .ledgerRow()
            }
            Section {
                Toggle(isOn: $demoMode) {
                    SettingsIconLabel(title: "demo.title", systemImage: "play.rectangle")
                }
                .accessibilityIdentifier("demo-mode")
                .listRowBackground(highlightDemo ? Color.orange.opacity(0.25) : theme.surface)
                .id(demoControl)
                if !model.isDemo {
                    NavigationLink { ImportView(model: model) } label: {
                        SettingsIconLabel(title: "import.title", systemImage: "square.and.arrow.down")
                    }
                    .ledgerRow()
                }
                NavigationLink { ExportDataView(model: model) } label: {
                    SettingsIconLabel(title: "export.data", systemImage: "square.and.arrow.up")
                }
                .ledgerRow()
                if model.cloud.enabled {
                    NavigationLink { CloudSettings(cloud: model.cloud, sync: model.syncCloud) } label: {
                        SettingsIconLabel(title: "sync.title", systemImage: "icloud")
                    }
                    .ledgerRow()
                }
            } header: {
                Text("settings.data")
            } footer: {
                if model.isDemo { Text("demo.hint").ledgerSecondary() }
            }
            Section {
                if let url = Self.documentURL(for: "FinstonPrivacyPolicyURL") {
                    Link(destination: url) {
                        SettingsIconLabel(title: "privacy.policy", systemImage: "hand.raised")
                    }
                    .ledgerRow()
                }
                if let url = Self.documentURL(for: "FinstonTermsOfUseURL") {
                    Link(destination: url) {
                        SettingsIconLabel(title: "terms.of-use", systemImage: "doc.text")
                    }
                    .ledgerRow()
                }
                if let url = Self.documentURL(for: "FinstonSourceCodeURL") {
                    Link(destination: url) {
                        Label {
                            Text("source.code")
                        } icon: {
                            Image(.gitHubMark)
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: 18)
                                .frame(width: 28, height: 28)
                                .background(theme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityValue(Text(verbatim: "GitHub"))
                    .accessibilityIdentifier("source-code")
                    .ledgerRow()
                }
            }
            if !model.isDemo {
                Section {
                    Button(role: .destructive) {
                        confirmation = ""
                        confirmingClear = true
                    } label: {
                        Label("history.clear", systemImage: "trash")
                    }
                    .accessibilityIdentifier("clear-history")
                    .ledgerRow()
                }
            }
        }
        .alert("history.clear", isPresented: $confirmingClear) {
            TextField(text: $confirmation) { Text(verbatim: confirmationWord) }
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("cancel", role: .cancel) {}
            Button("delete", role: .destructive) {
                guard confirmation == confirmationWord else { return }
                model.update { $0.clearHistory() }
            }
            .disabled(confirmation != confirmationWord)
        } message: {
            Text("history.clear.message")
        }
        .ledgerForm()
    }

    private var themeRow: some View {
        Group {
            if textSize.isAccessibilitySize {
                Menu {
                    themePicker
                } label: {
                    LabeledContent {
                        Text(appearance.label).ledgerSecondary()
                    } label: {
                        SettingsIconLabel(title: "appearance.theme", systemImage: "circle.lefthalf.filled")
                    }
                    .labeledContentStyle(LedgerFieldLayout())
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("appearance.theme"))
            } else {
                themePicker.pickerStyle(.menu)
            }
        }
        .accessibilityValue(Text(appearance.label))
        .accessibilityIdentifier("appearance-picker")
        .ledgerRow()
    }

    private var themePicker: some View {
        Picker(selection: $appearance) {
            ForEach(AppearancePreference.allCases, id: \.self) { option in
                Text(option.label).tag(option)
            }
        } label: {
            SettingsIconLabel(title: "appearance.theme", systemImage: "circle.lefthalf.filled")
        }
    }

    private var appIconLabel: some View {
        LabeledContent {
            Text(icon.label).ledgerSecondary()
        } label: {
            Label {
                Text("app-icon.title")
            } icon: {
                Image(icon.preview)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            }
        }
        .labeledContentStyle(LedgerFieldLayout())
    }
}

struct ChoicesView: View {
    @Environment(\.ledgerTheme) private var theme
    let model: AppModel
    let kind: Choice.Kind
    var parent: Choice?
    @State var operationType: OperationType = .expense
    @State private var editor: EditorRequest?
    @State private var choiceToRemove: Choice?
    @State private var choiceToMove: Choice?

    private struct EditorRequest: Identifiable {
        let id = UUID()
        let choice: Choice?
    }

    private var title: LocalizedStringKey {
        switch kind {
        case .category: operationType == .income ? "categories.income" : "categories"
        case .subcategory: "subcategories"
        case .payment: "payments"
        }
    }

    private var active: [Choice] {
        model.options(kind, parent: parent?.id, includingArchived: true, operationType: operationType).filter { !$0.archived }
    }

    private var archived: [Choice] {
        model.options(kind, parent: parent?.id, includingArchived: true, operationType: operationType).filter(\.archived)
    }

    var body: some View {
        List {
            if kind == .category {
                Picker("operation.type", selection: $operationType) {
                    ForEach(OperationType.allCases, id: \.self) { Text($0.groupLabel).tag($0) }
                }
                .accessibilityIdentifier("category-operation-type")
                .ledgerRow()
            }
            if let parent, let current = model.ledger.choices[parent.id]?.value {
                Section {
                    LabeledContent {
                        Button("choice.edit.category") { edit(current) }
                            .buttonStyle(.borderless)
                    } label: {
                        Text(model.displayName(current))
                    }
                    .ledgerRow()
                }
            }
            Section {
                ForEach(active) { choice in
                    removalDialog(for: choice) { row(choice) }
                        .ledgerRow()
                        .swipeActions {
                            Button { choiceToRemove = choice } label: {
                                Label("settings.remove", systemImage: "trash")
                            }.tint(.red)
                            Button { edit(choice) } label: { Label("edit", systemImage: "pencil") }.tint(theme.accent)
                        }
                }
                Button { edit(nil) } label: { Label("choice.add", systemImage: "plus") }
                    .ledgerRow()
            }
            if !archived.isEmpty {
                Section("archive.title") {
                    ForEach(archived) { choice in
                        removalDialog(for: choice) {
                            HStack {
                                countedName(choice)
                                Spacer()
                                Button("archive.restore") {
                                    var restored = choice
                                    restored.archived = false
                                    model.update { [restored] in $0.put(restored) }
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .ledgerRow()
                        .swipeActions {
                            if kind != .payment {
                                Button { choiceToRemove = choice } label: {
                                    Label("settings.remove", systemImage: "trash")
                                }.tint(.red)
                            }
                        }
                    }
                }
            }
        }
        .ledgerForm()
        .navigationTitle(title)
        .sheet(item: $editor) { request in choiceEditor(request.choice) }
        .navigationDestination(isPresented: Binding(
            get: { choiceToMove != nil }, set: { if !$0 { choiceToMove = nil } }
        )) {
            if let choiceToMove {
                CategoryMoveView(model: model, source: choiceToMove, operationType: operationType)
            }
        }
    }

    private func removalDialog<Content: View>(for choice: Choice, @ViewBuilder content: () -> Content) -> some View {
        let selected = choiceToRemove?.id == choice.id
        let count = model.entries.categoryCounts[choice.id, default: 0]
        let used = choice.kind == .payment
            ? selected && model.entries.all.contains { $0.payment == choice.id }
            : count > 0
        let title = used && choice.kind != .payment
            ? model.displayName(choice) + " · " + L.format("choice.usage", count)
            : L.text(used ? "archive.question" : "choice.delete.question")
        return content().confirmationDialog(title, isPresented: Binding(
            get: { choiceToRemove?.id == choice.id },
            set: { if !$0, choiceToRemove?.id == choice.id { choiceToRemove = nil } }
        ), titleVisibility: .visible) {
            if used && choice.kind != .payment {
                Button("choice.move.delete") { choiceToMove = choice }
            }
            if !used || !choice.archived {
                Button(used ? "archive.action" : "delete", role: .destructive) {
                    model.update { $0.remove(choice) }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ choice: Choice) -> some View {
        if kind == .category {
            HStack(spacing: 8) {
                NavigationLink {
                    ChoicesView(model: model, kind: .subcategory, parent: choice, operationType: operationType)
                } label: { countedName(choice) }
                Button { edit(choice) } label: {
                    Image(systemName: "pencil")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(L.format("choice.edit.named", model.displayName(choice)))
                .accessibilityIdentifier("choice-edit-category")
            }
            .contextMenu {
                Button("edit") { edit(choice) }
                Button("settings.remove", role: .destructive) { choiceToRemove = choice }
            }
        } else {
            Button { edit(choice) } label: { countedName(choice).foregroundStyle(.primary) }
            .contextMenu { Button("settings.remove", role: .destructive) { choiceToRemove = choice } }
        }
    }

    @ViewBuilder
    private func countedName(_ choice: Choice) -> some View {
        if choice.kind == .payment {
            Text(model.displayName(choice))
        } else {
            let count = model.entries.categoryCounts[choice.id, default: 0]
            HStack {
                Text(model.displayName(choice))
                Spacer(minLength: 8)
                Text(count, format: .number)
                    .font(.subheadline.monospacedDigit())
                    .ledgerSecondary()
                    .fixedSize()
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(model.displayName(choice)))
            .accessibilityValue(Text(L.format("choice.usage", count)))
        }
    }

    private func choiceEditor(_ editedChoice: Choice?) -> some View {
        let editingKind = editedChoice?.kind ?? kind
        let parentID = editedChoice == nil ? parent?.id : editedChoice?.parent
        return ChoiceEditor(
            name: editedChoice.map(model.name) ?? "", emoji: editedChoice?.emoji, kind: editingKind,
            isEditing: editedChoice != nil,
            usedNames: model.options(editingKind, parent: parentID, includingArchived: true, operationType: operationType)
                .filter { $0.id != editedChoice?.id }.map(model.name)
        ) { name, emoji in
            if let editedChoice {
                guard var choice = model.ledger.choices[editedChoice.id]?.value else { return false }
                if model.name(choice) != name {
                    choice.name = name
                    choice.localizationKey = nil
                }
                choice.emoji = emoji
                if choice == model.ledger.choices[choice.id]?.value { return true }
                return await model.commit { [choice] in $0.put(choice) }
            }
            let choice = Choice(kind: editingKind, parent: parentID, name: name, emoji: emoji, operationType: operationType)
            return await model.commit { $0.put(choice) }
        }
    }

    private func edit(_ choice: Choice?) {
        editor = EditorRequest(choice: choice)
    }
}

struct ChoiceEditor: View {
    @Environment(\.ledgerTheme) private var theme
    let initialName: String
    let initialEmoji: String?
    let kind: Choice.Kind
    let isEditing: Bool
    let usedNames: [String]
    let save: (String, String?) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var emoji: String
    @State private var saving = false
    @FocusState private var focusedEmoji: Bool

    private static let emojiOptions = ["🍽️", "☕️", "🛒", "🏠", "🚗", "🚆", "✈️", "💊", "🎁", "👕", "🎮", "💼"]

    init(name: String, emoji: String?, kind: Choice.Kind, isEditing: Bool, usedNames: [String],
         save: @escaping (String, String?) async -> Bool) {
        initialName = name
        initialEmoji = emoji
        self.kind = kind
        self.isEditing = isEditing
        self.usedNames = usedNames
        self.save = save
        _name = State(initialValue: name)
        _emoji = State(initialValue: emoji ?? "")
    }

    private var trimmedName: String {
        kind == .payment ? name.trimmingCharacters(in: .whitespacesAndNewlines) : Choice.splitLabel(name).name
    }

    private var trimmedEmoji: String { emoji.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var validEmoji: Bool {
        trimmedEmoji.isEmpty || trimmedEmoji == initialEmoji || (trimmedEmoji.count == 1 && trimmedEmoji.first.map(Choice.isEmoji) == true)
    }

    private var canSave: Bool {
        if !validEmoji { return false }
        if trimmedName.isEmpty { return isEditing && initialName.isEmpty && !trimmedEmoji.isEmpty }
        return trimmedName == initialName || !usedNames.contains { $0.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("choice.name", text: $name)
                    .accessibilityLabel(Text("choice.name"))
                    .accessibilityIdentifier("choice-name")
                    .ledgerRow()
                if kind != .payment { emojiSection }
            }
            .disabled(saving)
            .ledgerForm()
            .navigationTitle(isEditing ? "edit" : "choice.add")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("save", action: submit)
                        .disabled(saving || !canSave)
                        .accessibilityIdentifier("choice-save")
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func submit() {
        guard !saving, canSave else { return }
        saving = true
        let embeddedEmoji = kind == .payment ? nil : Choice.splitLabel(name).emoji
        let name = trimmedName
        let emoji = trimmedEmoji.isEmpty ? embeddedEmoji : trimmedEmoji
        Task {
            defer { saving = false }
            if await save(name, emoji) { dismiss() }
        }
    }

    private var emojiSection: some View {
        Section {
            TextField("choice.emoji.placeholder", text: $emoji)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedEmoji)
                .accessibilityLabel("choice.emoji")
                .accessibilityIdentifier("choice-emoji")
                .ledgerRow()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                ForEach(Self.emojiOptions, id: \.self) { icon in
                    Button {
                        emoji = icon
                        focusedEmoji = false
                    } label: {
                        Text(icon)
                            .font(.title3)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(trimmedEmoji == icon ? theme.accent.opacity(0.24) : theme.background, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityAddTraits(trimmedEmoji == icon ? .isSelected : [])
                    .accessibilityIdentifier("choice-emoji-option-\(icon)")
                }
            }
            .padding(.vertical, 4)
            .ledgerRow()
            if !emoji.isEmpty {
                Button("choice.emoji.remove") { emoji = ""; focusedEmoji = false }
                    .accessibilityIdentifier("choice-emoji-remove")
                    .ledgerRow()
            }
        } header: {
            Text("choice.emoji")
        } footer: {
            Text(LocalizedStringKey(validEmoji ? "choice.emoji.hint" : "choice.emoji.invalid"))
        }
    }
}
