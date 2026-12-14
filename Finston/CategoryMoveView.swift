import FinstonCore
import SwiftUI

struct CategoryMoveView: View {
    let model: AppModel
    let source: Choice
    let operationType: OperationType

    @Environment(\.dismiss) private var dismiss
    @State private var parentID: UUID?
    @State private var childID: UUID?
    @State private var newParent: Choice?
    @State private var newChild: Choice?
    @State private var adding: Choice.Kind?
    @State private var saving = false
    @State private var failed = false

    private func options(_ kind: Choice.Kind) -> [Choice] {
        model.options(kind, parent: kind == .subcategory ? parentID : nil, operationType: operationType)
            .filter { $0.id != source.id }
    }

    var body: some View {
        Form {
            Section {
                Text(model.displayName(source))
                Text(L.format("choice.usage", model.entries.categoryCounts[source.id, default: 0]))
                    .ledgerSecondary()
            }
            destinationSection(.category, selection: $parentID, staged: newParent)
            if parentID != nil {
                destinationSection(.subcategory, selection: $childID, staged: newChild)
            }
            Button("choice.move.delete", role: .destructive, action: submit)
                .disabled(parentID == nil)
        }
        .disabled(saving)
        .ledgerForm()
        .navigationTitle("choice.move")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() }.disabled(saving) }
        }
        .onChange(of: parentID) { childID = nil; newChild = nil }
        .sheet(isPresented: Binding(get: { adding != nil }, set: { if !$0 { adding = nil } })) {
            if let adding {
                let parent = adding == .subcategory ? parentID : nil
                ChoiceEditor(name: "", emoji: nil, kind: adding, isEditing: false,
                             usedNames: model.options(adding, parent: parent, includingArchived: true,
                                                     operationType: operationType).map(model.name)) { name, emoji in
                    let choice = Choice(kind: adding, parent: parent, name: name, emoji: emoji, operationType: operationType)
                    if adding == .category {
                        newParent = choice
                        parentID = choice.id
                    } else {
                        newChild = choice
                        childID = choice.id
                    }
                    return true
                }
            }
        }
        .alert("error.save", isPresented: $failed) { Button("done") {} }
        .navigationBarBackButtonHidden(true)
    }

    private func destinationSection(_ kind: Choice.Kind, selection: Binding<UUID?>, staged: Choice?) -> some View {
        let label: LocalizedStringKey = kind == .category ? "category" : "subcategory"
        return Section {
            Menu {
                if kind == .subcategory {
                    Button("subcategory.none") { selection.wrappedValue = nil }
                }
                ForEach(options(kind) + [staged].compactMap { $0 }) { choice in
                    Button {
                        selection.wrappedValue = choice.id
                    } label: {
                        if selection.wrappedValue == choice.id {
                            Label(model.displayName(choice), systemImage: "checkmark")
                        } else {
                            Text(model.displayName(choice))
                        }
                    }
                }
            } label: {
                HStack {
                    if let id = selection.wrappedValue, let choice = model.ledger.choices[id]?.value ?? staged {
                        Text(model.displayName(choice))
                    } else {
                        Text(kind == .category ? "import.map.choose" : "subcategory.none")
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("move-picker-\(kind.rawValue)")
            Button("choice.add", systemImage: "plus") { adding = kind }
                .accessibilityIdentifier("move-add-\(kind.rawValue)")
        } header: { Text(label) }
    }

    private func submit() {
        guard !saving, let parentID else { return }
        saving = true
        let child = childID
        let additions = [newParent, newChild].compactMap { $0 }.filter { $0.id == parentID || $0.id == child }
        let sourceID = source.id
        Task {
            let moved = await model.transact { ledger in
                for addition in additions {
                    let existing = ledger.options(addition.kind, parent: addition.parent, includingArchived: true,
                                                  operationType: addition.operationType)
                    if existing.contains(where: { L.name($0).localizedCaseInsensitiveCompare(addition.name) == .orderedSame }) {
                        return false
                    }
                }
                return ledger.moveAndRemove(sourceID, to: parentID, child: child, creating: additions)
            }
            saving = false
            if moved == true { dismiss() } else { failed = true }
        }
    }
}
