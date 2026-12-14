import FinstonCore
import SwiftUI
import UIKit

struct CurrencyConverterView: View {
    private struct Draft: Codable {
        var source: String
        var amount: Decimal = 100
        var selected: String
    }

    private struct AmountEdit {
        let code: String
        var input: String
        var selectsWholeAmount = true
    }

    private struct RefreshContext: Equatable {
        let isActive: Bool
        let codes: [String]
    }

    let model: AppModel
    let isActive: Bool
    @AppStorage private var draftData: Data
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.locale) private var locale
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState(for: .voiceOver) private var accessibleAmount: String?
    @State private var editing: AmountEdit?
    @State private var adding = false
    @State private var refreshFailed = false
    @State private var savingFavorites = false
    @State private var reorderState = ConverterReorderState()
    @State private var orderBeforeDrop: [String]?
    @State private var openSwipe: String?

    init(model: AppModel, isActive: Bool, draftKey: String) {
        self.model = model
        self.isActive = isActive
        _draftData = AppStorage(wrappedValue: Data(), draftKey)
    }

    private var codes: [String] {
        if let orderBeforeDrop { return orderBeforeDrop }
        if let saved = model.ledger.converterFavorites?.value { return saved }
        let reporting = model.ledger.currency
        let source = Currencies.codes.contains(reporting) ? reporting : "USD"
        return source == "USD" ? ["USD", "EUR"] : source == "EUR" ? ["EUR", "USD"] : [source, "USD", "EUR"]
    }

    private var draft: Draft {
        let saved = try? JSONDecoder().decode(Draft.self, from: draftData)
        let first = codes.first ?? "USD"
        guard var saved else { return Draft(source: first, selected: first) }
        if !codes.contains(saved.source) {
            saved.amount = quote(from: saved.source, to: first)?.convert(saved.amount, to: first) ?? 100
            saved.source = first
        }
        if !codes.contains(saved.selected) { saved.selected = saved.source }
        return saved
    }

    var body: some View {
        let current = draft
        NavigationStack {
            Group {
                if codes.isEmpty {
                    ContentUnavailableView {
                        Label("converter.empty", systemImage: "arrow.left.arrow.right.circle")
                    } actions: {
                        Button("converter.add") { adding = true }
                    }
                } else {
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 10) {
                                LazyVStack(spacing: 0) {
                                    ForEach(codes, id: \.self) { code in
                                        VStack(spacing: 0) {
                                            currencyRow(code, draft: current)
                                            if code != codes.last {
                                                Divider().padding(.horizontal, 16)
                                            }
                                        }
                                        .id("converter-position-" + code)
                                    }
                                }
                                .background(theme.surface, in: RoundedRectangle(cornerRadius: 25))
                                .clipShape(RoundedRectangle(cornerRadius: 25))
                                VStack(alignment: .leading, spacing: 6) { rateStatus(for: current) }
                                    .font(.footnote)
                                    .ledgerSecondary()
                                    .padding(.horizontal, 16)
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                        }
                        .contentMargins(.bottom, 16, for: .scrollContent)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                            let previousHeight = reorderState.viewport.height
                            reorderState.viewport = frame
                            if frame.height < previousHeight, let code = editing?.code,
                               let row = reorderState.rowFrames[code], row.maxY > frame.maxY {
                                scroll.scrollTo("converter-position-" + code, anchor: .center)
                            }
                        }
                        .overlay {
                            ConverterReorderOverlay(state: reorderState, codes: codes) { code in
                                let foreground = current.selected == code ? theme.accent : Color.primary
                                rowLayout(code, foreground: foreground) {
                                    amountLabel(formattedAmount(code, draft: current) ?? L.text("rates.unavailable"),
                                                foreground: foreground)
                                }
                            }
                        }
                        .refreshable { await refresh(force: true) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if editing != nil {
                    ConverterKeypad(insert: insertDigitOrSeparator, erase: eraseDigit, dismiss: { editing = nil })
                }
            }
            .ledgerBackground()
            .navigationTitle("converter.title")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if model.rates.canRefresh && codes.contains(where: { $0 != "USD" }) {
                        Button("rates.refresh", systemImage: "arrow.clockwise") {
                            Task { await refresh(force: true) }
                        }
                        .disabled(model.rates.refreshing)
                    }
                    if !codes.isEmpty {
                        Button("converter.add", systemImage: "plus") {
                            editing = nil
                            adding = true
                        }
                    }
                }
            }
            .sheet(isPresented: $adding) {
                NavigationStack {
                    CurrencyOptions(
                        title: "converter.add", codes: Currencies.codes.filter { !codes.contains($0) },
                        showsFlags: true, selection: Binding(get: { "" }, set: add)
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("cancel") { adding = false }
                        }
                    }
                }
                .ledgerBackground()
            }
        }
        .task(id: RefreshContext(isActive: isActive, codes: codes.sorted())) {
            guard isActive else { return }
            if model.ledger.converterFavorites == nil {
                let defaults = codes
                // A newly seeded device must never overwrite an edited list from iCloud.
                model.update {
                    guard $0.converterFavorites == nil else { return }
                    $0.converterFavorites = Revision(defaults, timestamp: .distantPast, token: defaults.joined(separator: "-"))
                }
            }
            await refresh(force: false)
        }
        .onChange(of: isActive) { _, active in
            if !active {
                editing = nil
                openSwipe = nil
                reorderState.finish()
            }
        }
        .onChange(of: codes) { _, newCodes in
            if let code = editing?.code, !newCodes.contains(code) { editing = nil }
            reorderState.rowFrames = reorderState.rowFrames.filter { newCodes.contains($0.key) }
            if !newCodes.isEmpty, !draftData.isEmpty { save(draft) }
        }
    }

    private func quote(from: String, to: String) -> AppliedRate? {
        RateBook.latestRate(from: from, to: to, quotes: model.rates.quotes)
    }

    private func amount(in code: String, draft: Draft) -> Decimal? {
        if code == draft.source { return draft.amount }
        return quote(from: draft.source, to: code)?.convert(draft.amount, to: code)
    }

    private func formatted(_ amount: Decimal, code: String) -> String {
        amount.formatted(.number.precision(.fractionLength(Currencies.precision(code))).locale(locale))
    }

    private func beginEditing(_ code: String, input: String, draft: Draft) {
        openSwipe = nil
        editing = AmountEdit(code: code, input: input)
        if draftData.isEmpty || draft.selected != code {
            var selected = draft
            selected.selected = code
            save(selected)
        }
    }

    private func insertDigitOrSeparator(_ key: String) {
        guard let editing else { return }
        let input = editing.selectsWholeAmount ? "" : editing.input
        let separator = locale.decimalSeparator ?? "."
        guard key != separator || !input.contains(separator) else { return }
        let prefix = input.isEmpty && key == separator ? 0.formatted(.number.locale(locale)) : input
        updateInput(prefix + key)
    }

    private func eraseDigit() {
        guard let editing else { return }
        updateInput(editing.selectsWholeAmount ? "" : String(editing.input.dropLast()))
    }

    private func pasteAmount(_ text: String) {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Currencies.input(input, locale: locale, allowsGrouping: true, allowsZero: true) != nil else { return }
        if let grouping = locale.groupingSeparator, !grouping.isEmpty, grouping != locale.decimalSeparator {
            updateInput(input.replacingOccurrences(of: grouping, with: ""))
        } else {
            updateInput(input)
        }
    }

    private func updateInput(_ input: String) {
        guard let code = editing?.code else { return }
        editing = AmountEdit(code: code, input: input, selectsWholeAmount: false)
        guard let amount = Currencies.input(input, locale: locale, allowsZero: true) else { return }
        save(Draft(source: code, amount: amount, selected: code))
    }

    private func save(_ draft: Draft) {
        if let encoded = try? JSONEncoder().encode(draft) { draftData = encoded }
    }

    private func add(_ code: String) {
        guard Currencies.codes.contains(code), !codes.contains(code) else { return }
        setFavorites(codes + [code])
    }

    private func setFavorites(_ newCodes: [String], completingDrop: Bool = false) {
        guard !savingFavorites, newCodes != codes else { return }
        savingFavorites = true
        let current = draft
        let submitted = draftData
        if completingDrop { orderBeforeDrop = codes }
        Task {
            defer { savingFavorites = false }
            let committed = await model.commit { $0.converterFavorites = Revision(newCodes) }
            if committed, draftData == submitted {
                save(current)
            }
            if completingDrop {
                if committed {
                    withAnimation(reorderAnimation) {
                        orderBeforeDrop = nil
                        reorderState.finish()
                    }
                } else {
                    orderBeforeDrop = nil
                    returnDragPreview()
                }
            }
        }
    }

    private func remove(_ code: String) {
        if editing?.code == code { editing = nil }
        setFavorites(codes.filter { $0 != code })
    }

    private func move(_ source: String, to target: String, completingDrop: Bool = false) {
        var updated = codes
        guard let origin = updated.firstIndex(of: source), let destination = updated.firstIndex(of: target),
              origin != destination, !savingFavorites else {
            if completingDrop { returnDragPreview() }
            return
        }
        updated.remove(at: origin)
        updated.insert(source, at: destination)
        setFavorites(updated, completingDrop: completingDrop)
    }

    private var reorderAnimation: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }

    private func reorder(_ code: String, state: UIGestureRecognizer.State, position: CGFloat, translation: CGFloat) {
        switch state {
        case .began, .changed:
            reorderState.track(code: code, translation: translation, target: dropTarget(at: position))
        case .ended:
            openSwipe = nil
            if let target = dropTarget(at: position) {
                move(code, to: target, completingDrop: true)
            } else {
                returnDragPreview()
            }
        case .cancelled, .failed:
            if reorderState.code == code, orderBeforeDrop == nil { returnDragPreview() }
        default: break
        }
    }

    private func returnDragPreview() {
        guard let code = reorderState.code else { return }
        withAnimation(reorderAnimation) {
            reorderState.returnToOrigin()
        } completion: {
            if reorderState.code == code, reorderState.translation == 0 { reorderState.finish() }
        }
    }

    private func dropTarget(at y: CGFloat) -> String? {
        let viewport = reorderState.viewport
        guard y >= viewport.minY, y <= viewport.maxY else { return nil }
        let visibleRows = codes.compactMap { code in reorderState.rowFrames[code].map { (code: code, frame: $0) } }
        guard let first = visibleRows.first, let last = visibleRows.last,
              y >= first.frame.minY - 16, y <= last.frame.maxY + 16 else { return nil }
        return visibleRows.min { abs($0.frame.midY - y) < abs($1.frame.midY - y) }?.code
    }

    private func refresh(force: Bool) async {
        let month = Month(.now)
        let keys = Set(codes.filter { $0 != "USD" }.map { RateKey(month: month, source: "USD", target: $0) })
        guard !keys.isEmpty, model.rates.canRefresh else { return }
        await model.refreshRates(keys, force: force)
        if !Task.isCancelled { refreshFailed = model.rates.failed }
    }

    @ViewBuilder private func rateStatus(for draft: Draft) -> some View {
        if let observation = codes.compactMap({ quote(from: draft.source, to: $0)?.observation }).min() {
            Text(L.format("rates.observed", observation.formatted()))
        }
        if refreshFailed {
            Text("rates.fetch.error")
        }
    }

    private func currencyRow(_ code: String, draft current: Draft) -> some View {
        let input = formattedAmount(code, draft: current)
        let value = input ?? L.text("rates.unavailable")
        let index = codes.firstIndex(of: code) ?? 0
        let foreground = current.selected == code ? theme.accent : Color.primary
        return Group {
            if let editing, editing.code == code {
                let value = editing.input.isEmpty ? 0.formatted(.number.locale(locale)) : editing.input
                rowLayout(code, foreground: theme.accent) {
                    amountLabel(value, foreground: theme.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(theme.accent.opacity(editing.selectsWholeAmount ? 0.22 : 0),
                                    in: .rect(cornerRadius: 6))
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(currencyName(code)))
                .accessibilityValue(Text(value))
                .accessibilityAddTraits(.isSelected)
                .accessibilityIdentifier("converter-amount")
                .accessibilityFocused($accessibleAmount, equals: code)
                .task {
                    if UIAccessibility.isVoiceOverRunning { accessibleAmount = code }
                }
                .contextMenu {
                    Button("copy", systemImage: "document.on.document") {
                        UIPasteboard.general.string = editing.input
                    }
                    .disabled(editing.input.isEmpty)
                    PasteButton(payloadType: String.self) { values in
                        if self.editing?.code == code, let text = values.first { pasteAmount(text) }
                    }
                }
            } else {
                SwipeToDeleteRow(isOpen: Binding(
                    get: { openSwipe == code },
                    set: { isOpen in
                        if isOpen { openSwipe = code }
                        else if openSwipe == code { openSwipe = nil }
                    }
                ), deleteIdentifier: "converter-delete-\(code)", requestDeletion: {
                    openSwipe = nil
                    remove(code)
                }) {
                    Button {
                        beginEditing(code, input: input ?? "", draft: current)
                    } label: {
                        rowLayout(code, foreground: foreground) {
                            amountLabel(value, foreground: foreground)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(currencyName(code)))
                    .accessibilityValue(Text(value))
                    .accessibilityAddTraits(current.selected == code ? .isSelected : [])
                    .accessibilityIdentifier("converter-row-\(code)")
                    .accessibilityActions {
                        Button("delete") { remove(code) }
                        if index > 0 {
                            Button("converter.move.up") { move(code, to: codes[index - 1]) }
                        }
                        if index + 1 < codes.count {
                            Button("converter.move.down") { move(code, to: codes[index + 1]) }
                        }
                    }
                    .opacity(code == reorderState.code ? 0.24 : 1)
                    .background(theme.surface)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            reorderState.rowFrames[code] = $0
        }
        .onDisappear { reorderState.rowFrames.removeValue(forKey: code) }
        .background {
            ConverterReorderInteraction(enabled: editing == nil && openSwipe == nil && !savingFavorites) { state, position, translation in
                guard let frame = reorderState.rowFrames[code] else { return }
                reorder(code, state: state, position: frame.minY + position, translation: translation)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func formattedAmount(_ code: String, draft: Draft) -> String? {
        amount(in: code, draft: draft).map { formatted($0, code: code) }
    }

    private func amountLabel(_ value: String, foreground: Color) -> some View {
        MoneyValueText(value: value)
            .monospacedDigit()
            .foregroundStyle(foreground)
            .multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
    }

    private func rowLayout<Amount: View>(_ code: String, foreground: Color,
                                         @ViewBuilder amount: () -> Amount) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            currencyLabel(code, foreground: foreground)
            if !textSize.isAccessibilitySize { Spacer(minLength: 4) }
            amount()
        }
    }

    private func currencyLabel(_ code: String, foreground: Color) -> some View {
        let name = currencyDisplayName(code)
        return HStack(spacing: 10) {
            Text(CurrencyFlag.emoji(for: code)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(code).font(.headline).foregroundStyle(foreground)
                Text(name).font(.subheadline).ledgerSecondary()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
