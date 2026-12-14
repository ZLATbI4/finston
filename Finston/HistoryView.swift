import FinstonCore
import SwiftUI

enum HistoryType: String, CaseIterable {
    case all, expense, income

    var operationType: OperationType? { OperationType(rawValue: rawValue) }
    var label: LocalizedStringKey { operationType?.groupLabel ?? "all" }
}

@Observable
final class HistorySelection {
    var type: HistoryType = .all
    var selectedDate: Date?
    var filters: [HistoryType: ExpenseFilter] = [:]
    var query = ""
    var revealedExpense: Expense?
    var filter: ExpenseFilter {
        get { filters[type, default: ExpenseFilter()] }
        set { filters[type] = newValue }
    }

    func reveal(_ expense: Expense, fromWidget: Bool = false) {
        if fromWidget || (type.operationType != nil && type.operationType != expense.operationType) {
            type = expense.operationType == .income ? .income : .expense
        }
        selectedDate = Calendar.current.isDate(expense.date, equalTo: .now, toGranularity: .month) ? nil : expense.date
        var criteria = filter
        let calendar = Calendar.current
        if let from = criteria.from, expense.date < calendar.startOfDay(for: from) {
            criteria.from = nil
            criteria.through = nil
        }
        if let through = criteria.through, calendar.compare(expense.date, to: through, toGranularity: .day) == .orderedDescending {
            criteria.from = nil
            criteria.through = nil
        }
        if let category = criteria.category, category != expense.category {
            criteria.category = nil
            criteria.subcategory = nil
        }
        if let child = criteria.subcategory, child != expense.subcategory { criteria.subcategory = nil }
        if let payment = criteria.payment, payment != expense.payment { criteria.payment = nil }
        filter = criteria
        if !query.isEmpty && !ExpenseSearch.matches(query, expense: expense) { query = "" }
        revealedExpense = expense
    }
}

struct HistoryView: View {
    private static let builder = HistorySnapshotBuilder()
    @Environment(\.ledgerTheme) private var theme
    let model: AppModel
    @State var history = HistorySelection()
    var fixedFilter: ExpenseFilter? = nil
    var quickAdd: (() -> Void)? = nil
    var tryDemo: (() -> Void)? = nil
    var showDemoSettings: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showFilters = false
    @State private var showMonths = false
    @State private var editing: Expense?
    @State private var searchRevealed = false
    @State private var preparedHistory: HistorySnapshot?
    @FocusState private var searchFocused: Bool

    private var hasCriteria: Bool { history.filter != ExpenseFilter() }
    private var hasFilters: Bool { hasCriteria || history.type != .all }

    private var activeFilter: ExpenseFilter {
        if let fixedFilter { return fixedFilter }
        var criteria = history.filter
        criteria.operationType = history.type.operationType
        return criteria
    }

    var body: some View {
        let index = model.entries
        let rates = model.rates.book(model.ledger)
        let monthDate = history.selectedDate ?? rates.now
        let latestDate = max(rates.now, index.all.first?.date ?? rates.now)
        let month = rates.calendar.dateInterval(of: .month, for: monthDate)
        let request = HistoryRequest(entries: index, period: fixedFilter == nil ? .month(month) : .drilldown,
                                     filter: activeFilter, rates: rates, query: history.query)
        let displayed = preparedHistory?.request ?? request
        let rateKeys = preparedHistory?.period.rateKeys ?? []
        let scrollsMonthlyFigures = textSize.isAccessibilitySize && fixedFilter == nil

        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    if searchRevealed || !request.query.isEmpty {
                        LedgerSearchField(prompt: "history.search.prompt", identifier: "history-search-field",
                                          query: $history.query, isFocused: $searchFocused, closeSearch: closeSearch)
                            .onAppear {
                                if searchRevealed { searchFocused = true }
                            }
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .clipped()
                if fixedFilter == nil {
                    monthHeader(preparedHistory?.period.totals, currency: displayed.currency,
                                operationType: displayed.filter.operationType,
                                displayedDate: displayed.period.monthStart ?? monthDate, navigationDate: monthDate,
                                latestDate: latestDate, calendar: rates.calendar,
                                showsFigures: !scrollsMonthlyFigures)
                        .contentShape(Rectangle())
                        .simultaneousGesture(dismissSearchKeyboard, isEnabled: searchFocused)
                }
                HistoryTimeline(
                    model: model, content: preparedHistory?.timeline ?? .empty, monthStart: displayed.period.monthStart,
                    calendar: displayed.rates.calendar,
                    referenceDate: rates.now, currency: displayed.currency,
                    editing: $editing, revealedExpense: $history.revealedExpense,
                    operationType: displayed.filter.operationType,
                    leadingContent: Group {
                        if scrollsMonthlyFigures {
                            monthCard {
                                monthFigures(preparedHistory?.period.totals, currency: displayed.currency,
                                             operationType: displayed.filter.operationType)
                            }
                        }
                    },
                    emptyContent: Group {
                        if preparedHistory != nil {
                            emptyHistory(showDemoAction: index.all.isEmpty && !model.isDemo && !searchFocused)
                        }
                    }
                )
                .contentShape(Rectangle())
                .simultaneousGesture(dismissSearchKeyboard, isEnabled: searchFocused)
            }
            .task(id: request) {
                guard preparedHistory?.request != request,
                      let result = await Self.builder.build(request, previous: preparedHistory),
                      !Task.isCancelled else { return }
                preparedHistory = result
            }
            .task(id: rateKeys) {
                await model.refreshRates(rateKeys)
            }
            .navigationTitle("history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: openSearch) {
                        Label("history.search", systemImage: "magnifyingglass")
                    }
                    .accessibilityIdentifier("history-search")
                }
                if fixedFilter == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            searchFocused = false
                            showFilters = true
                        } label: {
                            Label("filters", systemImage: hasFilters
                                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        }
                        .accessibilityValue(hasFilters ? Text("history.filters.active") : Text(""))
                        .accessibilityIdentifier("history-filters")
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } }
                }
            }
            .ledgerBackground()
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                if let quickAdd, !searchFocused {
                    Button(action: quickAdd) {
                        Image(systemName: "plus")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(theme.accentInk)
                            .frame(width: 56, height: 56)
                            .ledgerGlass(in: Circle(), tint: theme.accent, backing: theme.accent, interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel((history.type.operationType ?? .expense).addLabel)
                    .accessibilityIdentifier("add-expense")
                    .padding(.trailing, 16)
                    .padding(.vertical, 4)
                }
            }
            .sheet(item: $editing) { expense in
                ExpenseEditor(model: model, expense: expense) { saved in
                    if fixedFilter == nil, !rates.calendar.isDate(saved.date, equalTo: expense.date, toGranularity: .month) {
                        history.reveal(saved)
                    }
                }
            }
            .sheet(isPresented: $showFilters) { HistoryFilters(model: model, history: history) }
            .sheet(isPresented: $showMonths) {
                HistoryMonthPicker(selected: monthDate, now: rates.now, latest: latestDate,
                                   earliest: index.all.last?.date, calendar: rates.calendar) { date in
                    history.selectedDate = rates.calendar.isDate(date, equalTo: rates.now, toGranularity: .month)
                        ? nil : date
                    showMonths = false
                }
            }
        }
    }

    private var dismissSearchKeyboard: some Gesture {
        TapGesture().onEnded { searchFocused = false }
    }

    private var searchAnimation: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }

    private func openSearch() {
        if searchRevealed || !history.query.isEmpty { searchFocused = true }
        withAnimation(searchAnimation) { searchRevealed = true }
    }

    private func closeSearch() {
        searchFocused = false
        withAnimation(searchAnimation) {
            history.query = ""
            searchRevealed = false
        }
    }

    @ViewBuilder private func emptyHistory(showDemoAction: Bool) -> some View {
        let isUnfiltered = history.query.isEmpty && fixedFilter == nil && !hasFilters
        let hasRestrictions = !history.query.isEmpty || (fixedFilter == nil && hasFilters)
        if textSize.isAccessibilitySize, isUnfiltered, showDemoAction, let tryDemo {
            VStack(alignment: .leading, spacing: 8) {
                Text("history.operations.empty").font(.headline)
                demoAction(tryDemo)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        } else {
            ContentUnavailableView {
                Label(LocalizedStringKey(hasRestrictions ? "history.operations.noMatches" : "history.operations.empty"),
                      systemImage: history.query.isEmpty ? "tray" : "magnifyingglass")
            } description: {
                if isUnfiltered && showDemoAction { Text("history.operations.hint") }
            } actions: {
                if !history.query.isEmpty {
                    Button("history.search.clear", action: closeSearch)
                        .accessibilityIdentifier("history-empty-clear-search")
                } else if fixedFilter == nil {
                    if hasCriteria {
                        Button("filters.clear") { history.filter = ExpenseFilter() }
                            .accessibilityIdentifier("history-empty-clear-filters")
                    } else if history.type != .all {
                        Button("history.types.all") { history.type = .all }
                            .accessibilityIdentifier("history-empty-show-all")
                    } else if showDemoAction, let tryDemo {
                        demoAction(tryDemo)
                    }
                }
            }
        }
    }

    private func demoAction(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("demo.try", systemImage: "play.rectangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44)
                .contentShape([.interaction, .accessibility], Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("try-demo-mode")
    }

    private func monthHeader(_ totals: HistoryProjection.Totals?, currency: String, operationType: OperationType?,
                             displayedDate: Date, navigationDate: Date, latestDate: Date, calendar: Calendar,
                             showsFigures: Bool) -> some View {
        monthCard {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 4) {
                    monthButton(-1, date: navigationDate, calendar: calendar)
                    Button {
                        searchFocused = false
                        showMonths = true
                    } label: {
                        HStack(spacing: 5) {
                            Text(displayedDate.formatted(.dateTime.month(.wide).year()))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.down")
                                .font(.caption)
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityHint(Text("history.month.choose"))
                    .accessibilityIdentifier("history-selected-month")
                    monthButton(1, date: navigationDate, calendar: calendar)
                        .disabled(calendar.compare(navigationDate, to: latestDate, toGranularity: .month) != .orderedAscending)
                }
                if showsFigures { monthFigures(totals, currency: currency, operationType: operationType) }
            }
        }
    }

    private func monthFigures(_ totals: HistoryProjection.Totals?, currency: String, operationType: OperationType?) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            FlowSummary(totals: totals ?? .init(), currency: currency, operationType: operationType, monthly: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .redacted(reason: totals == nil ? .placeholder : [])
                .accessibilityHidden(totals == nil)
                .accessibilityIdentifier("history-month-total")
            if model.isDemo, let showDemoSettings { DemoSummaryButton(action: showDemoSettings) }
        }
    }

    private func monthCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { RoundedRectangle(cornerRadius: 18).fill(theme.surface) }
            .padding(.horizontal, 12)
            .padding(.bottom, 4)
    }

    private func monthButton(_ offset: Int, date: Date, calendar: Calendar) -> some View {
        Button {
            guard let start = calendar.dateInterval(of: .month, for: date)?.start,
                  let selected = calendar.date(byAdding: .month, value: offset, to: start) else { return }
            history.selectedDate = calendar.isDate(selected, equalTo: .now, toGranularity: .month) ? nil : selected
        } label: {
            Image(systemName: offset < 0 ? "chevron.backward" : "chevron.forward")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(offset < 0 ? "analytics.month.previous" : "analytics.month.next"))
        .accessibilityIdentifier(offset < 0 ? "history-previous-month" : "history-next-month")
    }
}

private struct HistoryMonthPicker: View {
    let selected: Date
    let now: Date
    let latest: Date
    let calendar: Calendar
    let select: (Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var year: Date
    private let years: [Date]

    init(selected: Date, now: Date, latest: Date, earliest: Date?, calendar: Calendar,
         select: @escaping (Date) -> Void) {
        self.selected = selected
        self.now = now
        self.latest = latest
        self.calendar = calendar
        self.select = select
        _year = State(initialValue: calendar.dateInterval(of: .year, for: selected)?.start ?? selected)
        let lowerBound = min(selected, now, earliest ?? now)
        var years: [Date] = []
        var interval = calendar.dateInterval(of: .year, for: latest)
        while let current = interval {
            years.append(current.start)
            guard current.start > lowerBound,
                  let previous = calendar.dateInterval(of: .year, for: current.start.addingTimeInterval(-1)),
                  previous.start < current.start else { break }
            interval = previous
        }
        self.years = years
    }

    private var months: [Date] {
        guard let end = calendar.dateInterval(of: .year, for: year)?.end else { return [] }
        var months: [Date] = []
        var date = year
        while date < end && date <= latest {
            months.append(date)
            guard let next = calendar.dateInterval(of: .month, for: date)?.end, next > date else { break }
            date = next
        }
        return months.reversed()
    }

    var body: some View {
        NavigationStack {
            Form {
                Button("history.month.current") { select(now) }
                    .accessibilityIdentifier("history-current-month")
                Picker("period.year", selection: $year) {
                    ForEach(years, id: \.self) { date in
                        Text(date.formatted(.dateTime.year())).tag(date)
                    }
                }
                .accessibilityIdentifier("history-month-year")
                ForEach(months, id: \.self) { date in
                    let isSelected = calendar.isDate(date, equalTo: selected, toGranularity: .month)
                    Button {
                        select(date)
                    } label: {
                        HStack {
                            Text(date.formatted(.dateTime.month(.wide)))
                            Spacer()
                            if isSelected { Image(systemName: "checkmark").accessibilityHidden(true) }
                        }
                    }
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("history-month-option")
                }
            }
            .ledgerForm()
            .navigationTitle("history.month.choose")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } } }
        }
    }
}

struct HistoryFilters: View {
    let model: AppModel
    @Bindable var history: HistorySelection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Picker("operation.type", selection: $history.type) {
                    ForEach(HistoryType.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("history-operation-type")
                Toggle("period.limit", isOn: Binding(
                    get: { history.filter.from != nil },
                    set: { enabled in
                        let month = Calendar.current.dateInterval(of: .month, for: history.selectedDate ?? .now)
                        history.filter.from = enabled ? month?.start : nil
                        history.filter.through = enabled ? month?.end.addingTimeInterval(-1) : nil
                    }
                ))
                if let defaultFrom = history.filter.from, let defaultThrough = history.filter.through {
                    DatePicker("period.from", selection: Binding(
                        get: { history.filter.from ?? defaultFrom },
                        set: { history.filter.from = $0 }
                    ), in: ...defaultThrough, displayedComponents: .date)
                    DatePicker("period.to", selection: Binding(
                        get: { history.filter.through ?? defaultThrough },
                        set: { history.filter.through = $0 }
                    ), in: defaultFrom..., displayedComponents: .date)
                }
                ChoicePicker(title: "category",
                             choices: model.options(.category, includingArchived: true, operationType: history.type.operationType),
                             selection: Binding(get: { history.filter.category }, set: { category in
                                 history.filter.category = category
                                 history.filter.subcategory = nil
                             }), empty: "all")
                if let category = history.filter.category {
                    ChoicePicker(title: "subcategory",
                                 choices: model.options(.subcategory, parent: category, includingArchived: true),
                                 selection: $history.filter.subcategory, empty: "all")
                }
                ChoicePicker(title: "payment", choices: model.options(.payment, includingArchived: true),
                             selection: $history.filter.payment, empty: "all")
                Button("filters.clear") { history.filter = ExpenseFilter() }
            }
            .ledgerForm()
            .navigationTitle("filters")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } } }
        }
    }
}
