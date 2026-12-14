import FinstonCore
import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    let model: AppModel
    @State private var choosingFile = false
    @State private var reading = false
    @State private var pending: MoneyManagerFile?
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Button { choosingFile = true } label: {
                    Label("import.choose", systemImage: "folder")
                        .labelStyle(.titleAndIcon)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .ledgerAction(prominent: true)
                .disabled(reading)
                .accessibilityIdentifier("import-choose")
                if reading { ProgressView("import.reading") }
                if let message { Text(message).accessibilityIdentifier("import-result") }
            } footer: {
                Text("import.help")
            }
        }
        .ledgerForm()
        .navigationTitle("import.screen.title")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [UTType(filenameExtension: "xlsx") ?? .spreadsheet]) { result in
            switch result {
            case .success(let url): open(url)
            case .failure: message = L.text("import.error")
            }
        }
        .sheet(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            if let pending {
                ImportPreview(model: model, source: pending) { count in
                    message = L.format("import.finished", count)
                    self.pending = nil
                }
            }
        }
    }

    private func open(_ url: URL) {
        message = nil
        reading = true
        Task { @MainActor in
            defer { reading = false }
            do {
                let calendar = Calendar.current
                let file = try await Task.detached(priority: .userInitiated) {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                    guard let size, size <= 64 * 1024 * 1024 else { throw CocoaError(.fileReadTooLarge) }
                    return try MoneyManagerFile(data: Data(contentsOf: url), calendar: calendar)
                }.value
                if !file.rows.isEmpty && file.pendingRows(in: model.ledger).isEmpty {
                    message = L.text("import.repeated")
                } else {
                    pending = file
                }
            } catch {
                message = L.text("import.error")
            }
        }
    }
}

private struct ImportPreview: View {
    let model: AppModel
    let source: MoneyManagerFile
    let finished: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ImportMappingDraft?
    @State private var reviewMessage: String?
    @State private var payments: [String: UUID] = [:]
    @State private var keeping: Set<Int> = []
    @State private var matches: [MoneyManagerFile.Row] = []
    @State private var importing = false

    private var pendingRows: [MoneyManagerFile.Row] { source.pendingRows(in: model.ledger) }

    private var paymentTitle: LocalizedStringKey { source.isFinston ? "payments" : "import.payment.mapping" }
    private var paymentKeys: [String] { Set(pendingRows.map(\.paymentKey)).filter { !$0.isEmpty }.sorted() }

    private var count: Int { draft?.selectedIDs.count ?? 0 }
    private var completedCount: Int { source.rows.count - pendingRows.count }

    var body: some View {
        NavigationStack {
            List {
                Section("import.overview") {
                    LabeledContent("import.valid", value: String(source.rows.count))
                    ForEach(OperationType.allCases, id: \.self) { type in
                        LabeledContent(type.groupLabel, value: String(source.rows.filter { $0.operationType == type }.count))
                    }
                    LabeledContent("import.new.count", value: String(count))
                    if let first = source.rows.map(\.date).min(), let last = source.rows.map(\.date).max() {
                        LabeledContent("period", value: "\(first.formatted(date: .abbreviated, time: .omitted)) – \(last.formatted(date: .abbreviated, time: .omitted))")
                    }
                    let codes = Set(source.rows.map(\.currency)).sorted().joined(separator: ", ")
                    if !codes.isEmpty { LabeledContent("currency", value: codes) }
                }
                if !pendingRows.isEmpty {
                    Section("import.mapping") {
                        if let mapping = Binding($draft) {
                            let draft = mapping.wrappedValue
                            NavigationLink {
                                ImportMappingView(model: model, draft: mapping)
                            } label: {
                                LabeledContent("import.map.title", value: draft.groups.count.formatted())
                            }
                            .accessibilityIdentifier("import-category-mapping")
                            let totals = draft.creationCounts
                            LabeledContent("import.map.newParents", value: totals.parents.formatted())
                            LabeledContent("import.map.newChildren", value: totals.children.formatted())
                        }
                        if !paymentKeys.isEmpty {
                            NavigationLink(paymentTitle) { paymentMapping }
                        }
                    }
                }
                if completedCount > 0 || !matches.isEmpty || !source.skipped.isEmpty {
                    Section("import.review") {
                        if completedCount > 0 {
                            LabeledContent("import.completed.count", value: String(completedCount))
                        }
                        if !matches.isEmpty {
                            NavigationLink {
                                duplicateReview
                            } label: { LabeledContent("import.matches", value: String(matches.count)) }
                        }
                        if !source.skipped.isEmpty {
                            NavigationLink {
                                List(source.skipped) { row in
                                    LabeledContent(L.format("import.row", row.id), value: L.text("import.skipped.\(row.reason.rawValue)"))
                                }
                                .ledgerForm()
                                .navigationTitle("import.skipped")
                            } label: { LabeledContent("import.skipped", value: String(source.skipped.count)) }
                        }
                    }
                }
            }
            .disabled(importing)
            .ledgerForm()
            .navigationTitle("import.preview")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() }.disabled(importing) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("import.confirm", action: apply)
                        .disabled(importing || count == 0 || draft == nil)
                        .accessibilityIdentifier("import-confirm")
                }
            }
            .onAppear(perform: defaults)
            .onChange(of: keeping) { refreshSelection() }
            .alert("import.review", isPresented: Binding(get: { reviewMessage != nil }, set: { if !$0 { reviewMessage = nil } })) {
                Button("done") { reviewMessage = nil }
            } message: { Text(reviewMessage ?? "") }
        }
        .interactiveDismissDisabled(importing)
    }

    private var paymentMapping: some View {
        Form {
            ForEach(paymentKeys, id: \.self) { key in
                Picker(key, selection: Binding(get: { payments[key] }, set: { payments[key] = $0 })) {
                    Text("unspecified").tag(nil as UUID?)
                    ForEach(model.options(.payment)) { option in
                        Text(model.name(option)).tag(Optional(option.id))
                    }
                }
            }
        }
        .ledgerForm()
        .navigationTitle(paymentTitle)
    }

    private var duplicateReview: some View {
        List {
            Section {
                ForEach(matches) { row in
                    Toggle(isOn: Binding(
                        get: { keeping.contains(row.id) },
                        set: { if $0 { keeping.insert(row.id) } else { keeping.remove(row.id) } }
                    )) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(Text(row.operationType.groupLabel)) · \(L.money(row.amount, row.currency))")
                            Text("\(row.category) · \(row.date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).ledgerSecondary()
                            if !row.account.isEmpty { Text(row.account).font(.caption).ledgerSecondary() }
                        }
                    }
                }
            } header: { Text("import.matches.help") }
        }
        .ledgerForm()
        .navigationTitle("import.matches")
    }

    private func refreshSelection() {
        let excluded = Set(matches.map(\.id)).subtracting(keeping)
        draft?.selectRows(pendingRows.filter { !excluded.contains($0.id) })
    }

    private func defaults() {
        guard draft == nil else { return }
        if source.isFinston {
            let options = model.options(.payment)
            for key in paymentKeys {
                payments[key] = options.first { model.displayName($0) == key }?.id
            }
        }
        draft = ImportMappingDraft(rows: source.rows, model: model)
        refreshMatches()
    }

    private func refreshMatches() {
        let candidates = Set(pendingRows.map(\.id))
        matches = source.matchingRows(in: model.ledger).filter { candidates.contains($0.id) }
        keeping.formIntersection(matches.map(\.id))
        refreshSelection()
    }

    private func apply() {
        guard !importing, let draft else { return }
        importing = true
        let (source, payments, keeping) = (source, payments, keeping)
        Task {
            defer { importing = false }
            let result = await model.transact { ledger in
                source.apply(to: &ledger, destinations: draft.destinations, planned: draft.selectedCreations,
                             payments: payments, keepingMatches: keeping, expectedRowIDs: draft.selectedIDs)
            }
            switch result {
            case .saved(let count): finished(count)
            case .review(let group):
                reviewMessage = L.format("import.map.unavailable", [group.category.name, group.child].compactMap { $0 }.joined(separator: " → "))
            case .selectionChanged:
                refreshMatches()
                reviewMessage = L.text("import.map.changed")
            case nil: reviewMessage = L.text("error.save")
            }
        }
    }
}
