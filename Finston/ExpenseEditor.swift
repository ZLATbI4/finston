import FinstonCore
import SwiftUI
import UIKit

struct ExpenseEditor: View {
    let model: AppModel
    var expense: Expense?
    var initialType: OperationType = .expense
    var onSave: ((Expense) -> Void)?
    private enum Field: Hashable { case amount, note, tags }
    private let formSpace = "expense-editor-form"
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focusedField: Field?
    @State private var inputFrames: [Field: CGRect] = [:]
    @State private var formViewportHeight: CGFloat = 0
    @State private var scrolledForFocus: Field?
    @State private var amount = ""
    @State private var currency = "USD"
    @State private var currencyOrder = Currencies.codes
    @State private var category: UUID?
    @State private var subcategory: UUID?
    @State private var payment: UUID?
    @State private var hasExplicitPayment = false
    @State private var date = Date.now
    @State private var note = ""
    @State private var tagText = ""
    @State private var receiptDrafts: [ReceiptDraft] = []
    @State private var receiptRemovals: Set<UUID> = []
    @State private var loadingReceipts = false
    @State private var initialized = false
    @State private var editorAppeared = false
    @State private var needsInitialFocus = true
    @State private var confirmDelete = false
    @State private var saving = false
    @State private var newType: OperationType?

    private var operationType: OperationType { expense?.operationType ?? newType ?? initialType }

    private var enteredAmount: Decimal? { Currencies.input(amount, allowsGrouping: true) }

    private var canFocusNewAmount: Bool {
        editorAppeared && scenePhase == .active && initialized && operationType == .expense
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                form
                if focusedField != nil { keyboardBar }
            }
            .disabled(saving)
            .navigationTitle(editorTitle)
            .navigationBarTitleDisplayMode(textSize.isAccessibilitySize ? .inline : .automatic)
            .toolbar {
                if textSize.isAccessibilitySize {
                    ToolbarItem(placement: .principal) {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("save", action: save)
                        .disabled(saving || enteredAmount == nil || category == nil || loadingReceipts)
                        .accessibilityIdentifier("expense-save")
                }
            }
            .confirmationDialog(deleteLabel, isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("delete", role: .destructive) {
                    guard let id = expense?.id, !saving else { return }
                    saving = true
                    Task {
                        defer { saving = false }
                        if await model.commit({ $0.deleteExpense(id) }) { dismiss() }
                    }
                }
            }
            .onAppear {
                guard !initialized else { return }
                initialized = true
                if let expense {
                    // Decimal supports an exponent down to −128. Keep the stored value when editing.
                    amount = expense.amount.formatted(.number.grouping(.never).precision(.fractionLength(0...128)))
                    currency = expense.currency
                    if !currencyOrder.contains(currency) { currencyOrder.insert(currency, at: 0) }
                    category = expense.category
                    subcategory = expense.subcategory
                    payment = expense.payment
                    date = expense.date
                    note = expense.note
                    tagText = (expense.tags ?? []).joined(separator: ", ")
                } else {
                    let defaults = currencyDefaults(for: operationType)
                    currency = defaults.selection
                    currencyOrder = defaults.order
                    category = defaultCategory(for: operationType)
                    if operationType == .expense {
                        payment = defaultExpensePayment
                    }
                }
            }
        }
        .background {
            if expense == nil && initialType == .expense {
                EditorPresentationObserver { editorAppeared = true }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: canFocusNewAmount, initial: true) { _, canFocus in
            guard canFocus, needsInitialFocus else { return }
            needsInitialFocus = false
            if focusedField == nil { focusedField = .amount }
        }
        .interactiveDismissDisabled(saving)
    }

    private var editorTitle: LocalizedStringKey {
        expense == nil ? operationType.addLabel : (operationType == .income ? "income.edit" : "expense.edit")
    }

    private var form: some View {
        ScrollViewReader { scroll in
            fields
                .onChange(of: focusedField) { _, field in
                    scrolledForFocus = nil
                    scrollToFocusedFieldIfNeeded(field, using: scroll)
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { oldHeight, height in
                    formViewportHeight = height
                    if height < oldHeight { scrollToFocusedFieldIfNeeded(focusedField, using: scroll) }
                }
        }
    }

    private func scrollToFocusedFieldIfNeeded(_ field: Field?, using scroll: ScrollViewProxy) {
        guard let field, field != .amount || textSize.isAccessibilitySize, field != scrolledForFocus,
              let frame = inputFrames[field], formViewportHeight > 0,
              frame.minY < 0 || frame.maxY > formViewportHeight else { return }
        scrolledForFocus = field
        scroll.scrollTo(field, anchor: .center)
    }

    private var fields: some View {
        Form {
            if textSize.isAccessibilitySize {
                Section {
                    Text(editorTitle)
                        .font(.title2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("expense-editor-title")
                        .listRowBackground(Color.clear)
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("amount").font(.subheadline).accessibilityHidden(true)
                    TextField("amount", text: $amount, prompt: Text(verbatim: "0"))
                        .font(.title2.weight(.semibold)).monospacedDigit()
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .amount)
                        .accessibilityLabel(Text("amount"))
                        .accessibilityIdentifier("expense-amount")
                }
                .contentShape(Rectangle())
                .onTapGesture { focusedField = .amount }
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(formSpace)) }) { inputFrames[.amount] = $0 }
                .ledgerRow()
                .id(Field.amount)
                CurrencyPicker(codes: currencyOrder, showsFlags: true, currency: $currency)
                if expense == nil {
                    Picker("operation.type", selection: Binding(get: { operationType }, set: changeOperationType)) {
                        ForEach(OperationType.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .accessibilityIdentifier("entry-operation-type")
                    .ledgerRow()
                }
            }
            Section {
                ChoicePicker(title: "category", choices: model.options(.category, operationType: operationType),
                             selection: $category, keepSelection: true, retainedChoice: retainedChoice(category))
                    .onChange(of: category) { _, category in
                        if let subcategory, model.ledger.choices[subcategory]?.value?.parent != category { self.subcategory = nil }
                    }
                if let category {
                    ChoicePicker(
                        title: "subcategory", choices: model.options(.subcategory, parent: category),
                        selection: $subcategory, keepSelection: true, retainedChoice: retainedChoice(subcategory)
                    )
                }
                ChoicePicker(title: "payment", choices: model.options(.payment), selection: paymentSelection,
                             keepSelection: true, retainedChoice: retainedChoice(payment))
                LedgerDatePicker(title: "date", selection: $date, bounds: Date.distantPast...Date.now)
                    .ledgerRow()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("note").font(.subheadline).accessibilityHidden(true)
                TextField("note", text: $note, prompt: Text(verbatim: ""), axis: .vertical)
                    .focused($focusedField, equals: .note)
                    .accessibilityLabel(Text("note"))
                    .accessibilityIdentifier("expense-note")
            }
            .contentShape(Rectangle())
            .onTapGesture { focusedField = .note }
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(formSpace)) }) { inputFrames[.note] = $0 }
            .ledgerRow()
            .id(Field.note)
            VStack(alignment: .leading, spacing: 4) {
                Text("tags").font(.subheadline).accessibilityHidden(true)
                TextField("tags", text: $tagText, prompt: Text(verbatim: ""))
                    .textInputAutocapitalization(.never)
                    .focused($focusedField, equals: .tags)
                    .accessibilityLabel(Text("tags"))
                    .accessibilityHint(Text("tags.prompt"))
                    .accessibilityIdentifier("expense-tags")
                Text("tags.prompt").font(.caption).ledgerSecondary().accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .onTapGesture { focusedField = .tags }
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(formSpace)) }) { inputFrames[.tags] = $0 }
            .ledgerRow()
            .id(Field.tags)
            ReceiptEditor(
                fileStore: model.receiptFiles, saved: expense.map { model.ledger.receipts(for: $0.id) } ?? [],
                additions: $receiptDrafts, removals: $receiptRemovals, loading: $loadingReceipts
            )
            if let account = expense?.account { LabeledContent("account", value: account).ledgerRow() }
            if expense != nil {
                Button(deleteLabel, role: .destructive) { confirmDelete = true }
                    .ledgerRow()
            }
        }
        .ledgerForm()
        .scrollDismissesKeyboard(.interactively)
        .contentShape(Rectangle())
        .gesture(
            EditorBackgroundTap(coordinateSpace: formSpace, isEnabled: focusedField != nil) { location in
                guard let field = focusedField, !inputFrames.values.contains(where: { $0.contains(location) }) else { return }
                Task { @MainActor in
                    if focusedField == field { focusedField = nil }
                }
            }
        )
        .coordinateSpace(.named(formSpace))
    }

    private func retainedChoice(_ id: UUID?) -> Choice? {
        id.flatMap { model.ledger.choices[$0]?.value }
    }

    private var keyboardBar: some View {
        let suggestions = focusedField == .note
            ? ExpenseSearch.noteSuggestions(for: note, in: model.entries, excluding: expense?.id)
            : []
        return HStack(spacing: 8) {
            if suggestions.isEmpty {
                Spacer(minLength: 0)
            } else {
                noteSuggestions(suggestions)
            }
            Button {
                focusedField = nil
            } label: {
                Text("done")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("expense-dismiss-keyboard")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background {
            Rectangle()
                .fill(.regularMaterial)
                .onTapGesture { focusedField = nil }
        }
    }

    private func noteSuggestions(_ suggestions: [String]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        note = suggestion
                        focusedField = nil
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.up.left").accessibilityHidden(true)
                            Text(verbatim: suggestion).lineLimit(2)
                        }
                        .font(.subheadline)
                        .frame(maxWidth: 248, alignment: .leading)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("expense-note-suggestion")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.never)
    }

    private var deleteLabel: LocalizedStringKey { operationType == .income ? "income.delete" : "expense.delete" }

    private func currencyDefaults(for type: OperationType) -> (selection: String, order: [String]) {
        var order = model.ledger.currencyOrder(for: type)
        let reportingCurrency = model.ledger.currency
        let fallback = Currencies.codes.contains(reportingCurrency) ? reportingCurrency : "USD"
        guard type == .expense else { return (fallback, order) }

        let recent = model.ledger.lastEnteredExpenseCurrency.flatMap { order.contains($0) ? $0 : nil }
            ?? model.entries.all.first { $0.operationType == .expense && order.contains($0.currency) }?.currency
        guard let recent, let index = order.firstIndex(of: recent) else { return (fallback, order) }
        order.remove(at: index)
        order.insert(recent, at: 0)
        return (recent, order)
    }

    private var paymentSelection: Binding<UUID?> {
        Binding(get: { payment }, set: { selection in
            payment = selection
            hasExplicitPayment = true
        })
    }

    private var defaultExpensePayment: UUID? {
        let ledger = model.ledger
        let id: UUID?
        switch ledger.lastEnteredExpensePayment {
        case .method(let remembered): id = remembered
        case .unspecified: return nil
        case nil:
            guard let recent = model.entries.all.first(where: { $0.operationType == .expense }) else {
                return ledger.cashPaymentID
            }
            id = recent.payment
        }
        guard let id else { return nil }
        guard let choice = ledger.choices[id]?.value, choice.kind == .payment, !ledger.isArchived(choice) else {
            return ledger.cashPaymentID
        }
        return id
    }

    private func changeOperationType(_ selected: OperationType) {
        let previous = operationType
        guard previous != selected else { return }
        let defaults = currencyDefaults(for: selected)
        if currency == currencyDefaults(for: previous).selection { currency = defaults.selection }
        currencyOrder = defaults.order
        if !hasExplicitPayment {
            payment = selected == .expense ? defaultExpensePayment : nil
        }
        newType = selected
        category = defaultCategory(for: selected)
        subcategory = nil
    }

    private func defaultCategory(for type: OperationType) -> UUID? {
        let categories = model.options(.category, operationType: type)
        let key = type == .income ? "choice.income.salary" : "choice.food"
        return (categories.first { $0.localizationKey == key } ?? categories.first)?.id
    }

    private func save() {
        guard !saving, let enteredAmount, let category else { return }
        let value = Expense(
            id: expense?.id ?? UUID(), date: date, amount: enteredAmount, currency: currency,
            category: category, subcategory: subcategory, payment: payment, note: note,
            account: expense?.account, importFingerprint: expense?.importFingerprint, tags: ExpenseSearch.tags(from: tagText),
            operationType: operationType
        )
        let additions = receiptDrafts
        let removals = receiptRemovals
        saving = true
        Task {
            defer { saving = false }
            if await model.saveExpense(value, additions: additions, removals: removals) {
                dismiss()
                onSave?(value)
            }
        }
    }
}

private struct EditorPresentationObserver: UIViewControllerRepresentable {
    let didAppear: () -> Void

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.didAppear = didAppear
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.didAppear = didAppear
    }

    final class Controller: UIViewController {
        var didAppear: (() -> Void)?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            didAppear?()
        }
    }
}

private struct EditorBackgroundTap: UIGestureRecognizerRepresentable {
    let coordinateSpace: String
    let isEnabled: Bool
    let action: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let tap = UITapGestureRecognizer()
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        tap.isEnabled = isEnabled
        return tap
    }

    func updateUIGestureRecognizer(_ tap: UITapGestureRecognizer, context: Context) {
        tap.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ tap: UITapGestureRecognizer, context: Context) {
        guard tap.state == .ended else { return }
        action(context.converter.location(in: .named(coordinateSpace)))
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let touchedView = view {
                if touchedView is any UITextInput { return false }
                view = touchedView.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
