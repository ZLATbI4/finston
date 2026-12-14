import FinstonCore
import SwiftUI

struct AnalyticsView: View {
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var scenePhase
    private static let reportBuilder = AnalyticsReportBuilder()
    let model: AppModel
    var showDemoSettings: (() -> Void)?
    @State private var filter = AnalyticsPeriod.month.filter(containing: .now, payment: nil)
    @State private var operationType: OperationType = .expense
    @State private var paymentsByType: [OperationType: UUID] = [:]
    @State private var period: AnalyticsPeriod = .month
    @State private var anchor = Date.now
    @State private var filterRequest: AnalyticsPeriod?
    @State private var drilldown: Drilldown?
    @State private var exportFile: ReportFile?
    @State private var exporting = false
    @State private var showManualRates = false
    @State private var mode: ChartMode = .categories
    @State private var refreshedRateKeys: Set<RateKey>?
    @State private var reportDate = Date.now
    @State private var preparedReport: PreparedAnalyticsReport?

    private enum ChartMode { case categories, trend }

    private enum Drilldown: Identifiable {
        case interval(Date, Date)
        case category(UUID)

        var id: String {
            switch self {
            case .interval(let date, _): "date-" + String(date.timeIntervalSince1970)
            case .category(let id): id.uuidString
            }
        }
    }

    private var reportFilter: ExpenseFilter {
        var report = filter
        report.operationType = operationType
        return report
    }

    var body: some View {
        let request = AnalyticsReportRequest(
            entries: model.entries, filter: reportFilter, rates: model.rates.book(model.ledger, now: reportDate)
        )
        let snapshot = preparedReport.flatMap { $0.request.matchesSelection(request) ? $0 : nil }
        let isCurrent = snapshot?.request == request
        let rateKeys = preparedReport?.rateKeys
        let waitingForRates = snapshot.map {
            $0.report.missing > 0 && $0.report.missing == $0.report.rows.count && model.rates.canRefresh
                && (!isCurrent || refreshedRateKeys != $0.rateKeys || model.rates.refreshing)
        } ?? false
        let observationPlaceholder = waitingForRates
            && snapshot?.rateKeys.contains(where: { $0.month >= request.month }) == true
            ? RateObservation(date: request.rates.now) : nil

        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Group {
                        if textSize.isAccessibilitySize {
                            periodPicker.pickerStyle(.menu)
                        } else {
                            periodPicker.pickerStyle(.segmented)
                        }
                    }
                    .accessibilityIdentifier("analytics-period-mode")
                    .padding(.horizontal, 16)
                    summary(snapshot, currency: request.currency, waitingForRates: waitingForRates,
                            observationPlaceholder: observationPlaceholder)
                    reportChart(snapshot, waitingForRates: waitingForRates)
                }
                .padding(.bottom, 12)
            }
            .ledgerBackground()
            .navigationTitle("analytics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if textSize.isAccessibilitySize {
                        operationPicker.pickerStyle(.menu)
                    } else {
                        operationPicker.pickerStyle(.segmented)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    AnalyticsActionsMenu(
                        rates: model.rates,
                        showManualRates: { showManualRates = true },
                        refresh: {
                            if let snapshot { Task { await model.refreshRates(snapshot.rateKeys, force: true) } }
                        },
                        canExport: isCurrent,
                        exporting: exporting,
                        export: { format in
                            if let snapshot, isCurrent { export(snapshot.report, format: format) }
                        }
                    )
                    .disabled(exporting)
                }
            }
            #if DEBUG
            .onChange(of: mode) { AnalyticsReportTrace.chartChanged() }
            #endif
            .refreshable {
                if let snapshot { await model.refreshRates(snapshot.rateKeys, force: true) }
            }
            .sheet(item: $filterRequest) { requested in
                ReportFilters(model: model, filter: $filter, period: $period, anchor: $anchor, initialPeriod: requested)
            }
            .sheet(isPresented: $showManualRates) {
                NavigationStack {
                    ManualRatesView(model: model)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("done") { showManualRates = false } }
                        }
                }
            }
            .sheet(item: $drilldown) { destination in
                if let snapshot { drilldownView(destination, report: snapshot.report) }
            }
            .sheet(item: $exportFile) { ShareReport(file: $0) }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reportDate = .now }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { reportDate = .now }
            }
            .task(id: request) {
                guard !isCurrent, let result = await Self.reportBuilder.build(request), !Task.isCancelled else { return }
                preparedReport = result
            }
            .task(id: rateKeys) {
                guard let rateKeys else { return }
                await model.refreshRates(rateKeys, force: true)
                guard !Task.isCancelled else { return }
                refreshedRateKeys = rateKeys
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3_600))
                    guard !Task.isCancelled else { break }
                    await model.refreshRates(rateKeys)
                }
            }
        }
    }

    @ViewBuilder
    private func reportChart(_ snapshot: PreparedAnalyticsReport?, waitingForRates: Bool) -> some View {
        let report = snapshot?.report
        let showsChart = waitingForRates || (report.map { $0.rows.count > $0.missing } ?? true)
        if let report, report.rows.isEmpty {
            ContentUnavailableView(operationType == .income ? "analytics.income.empty" : "analytics.empty",
                                   systemImage: "chart.bar")
        } else if showsChart {
            reportModePicker.padding(.horizontal, 16)
            if let snapshot, !waitingForRates {
                if mode == .categories {
                    if !snapshot.slices.isEmpty {
                        CategoryChartCard(model: model, report: snapshot.report, slices: snapshot.slices) { drilldown = .category($0) }
                    }
                } else {
                    TrendChartCard(report: snapshot.report) { drilldown = .interval($0, $1) }
                }
            } else {
                if textSize.isAccessibilitySize {
                    Group {
                        if waitingForRates { ProgressView("rates.loading") }
                        else { ProgressView() }
                    }
                    .reportCard()
                    .padding(.horizontal, 16)
                } else {
                    AnalyticsChartPlaceholder(isTrend: mode == .trend)
                }
            }
        }
    }

    private var periodPicker: some View {
        Picker("period", selection: Binding(get: { period }, set: selectPeriod)) {
            ForEach(AnalyticsPeriod.allCases) { Text($0.label).tag($0) }
        }
    }

    @ViewBuilder private var reportModePicker: some View {
        if textSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    reportModeButton("analytics.mode.categories", for: .categories, fitsOneLine: true)
                    reportModeButton("analytics.mode.trend", for: .trend, fitsOneLine: true)
                }
                VStack(spacing: 8) {
                    reportModeButton("analytics.mode.categories", for: .categories)
                    reportModeButton("analytics.mode.trend", for: .trend)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("analytics.mode"))
        } else {
            Picker("analytics.mode", selection: $mode) {
                Text("analytics.mode.categories").tag(ChartMode.categories)
                Text("analytics.mode.trend").tag(ChartMode.trend)
            }
            .pickerStyle(.segmented)
        }
    }

    private func reportModeButton(_ title: LocalizedStringKey, for selection: ChartMode, fitsOneLine: Bool = false) -> some View {
        Button {
            mode = selection
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: fitsOneLine, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(mode == selection ? theme.accent.opacity(0.18) : theme.surface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityAddTraits(mode == selection ? .isSelected : [])
    }

    private var operationPicker: some View {
        Picker("operation.type", selection: Binding(get: { operationType }, set: { type in
            paymentsByType[operationType] = filter.payment
            filter.payment = paymentsByType[type]
            operationType = type
        })) {
            ForEach(OperationType.allCases, id: \.self) { Text($0.groupLabel).tag($0) }
        }
        .accessibilityIdentifier("analytics-operation-type")
    }

    private func summary(_ snapshot: PreparedAnalyticsReport?, currency: String,
                         waitingForRates: Bool, observationPlaceholder: RateObservation?) -> some View {
        let canGoForward = period != .range && !Calendar.current.isDate(anchor, equalTo: .now, toGranularity: period.unit)
        return VStack(alignment: .leading, spacing: 8) {
            let navigation = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            navigation {
                if !textSize.isAccessibilitySize { periodArrow(-1) }
                Button { filterRequest = period } label: {
                    HStack(spacing: 6) {
                        Text(periodLabel)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "slider.horizontal.3")
                            .font(textSize.isAccessibilitySize ? .system(size: 16) : .caption)
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .ledgerGlass(in: RoundedRectangle(cornerRadius: 22), interactive: true)
                }
                .accessibilityLabel(L.format("analytics.filter.accessibility", periodLabel, currency))
                .accessibilityIdentifier("analytics-filters")
                if textSize.isAccessibilitySize {
                    HStack {
                        periodArrow(-1)
                        Spacer()
                        periodArrow(1).disabled(!canGoForward).opacity(canGoForward ? 1 : 0.45)
                    }
                } else {
                    periodArrow(1).disabled(!canGoForward).opacity(canGoForward ? 1 : 0.45)
                }
            }
            .ledgerGlassGroup(spacing: 4)
            .foregroundStyle(theme.accent)
            .buttonStyle(.plain)
            Divider()
            let totals = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .top))
            totals {
                let inline = operationType.groupLabel
                ViewThatFits(in: .horizontal) {
                    if !textSize.isAccessibilitySize {
                        HStack {
                            Text(inline).font(.subheadline).ledgerSecondary()
                            Spacer(minLength: 8)
                            summaryAmount(snapshot?.report, currency: currency, waitingForRates: waitingForRates)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(inline).font(.subheadline).ledgerSecondary()
                        summaryAmount(snapshot?.report, currency: currency, waitingForRates: waitingForRates)
                    }
                }
                if model.isDemo, let showDemoSettings { DemoSummaryButton(action: showDemoSettings) }
            }
            if let payment = filter.payment {
                Label(model.name(payment), systemImage: "creditcard").font(.caption).ledgerSecondary()
            }
            if let report = snapshot?.report, report.missing != 0 && !waitingForRates {
                Label(L.format("rates.incomplete", report.missing), systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
            if let observation = snapshot?.report.rateObservation ?? observationPlaceholder {
                Label(L.format("rates.observed", observation.formatted(includingTime: model.rates.liveSourceConfigured)),
                      systemImage: "clock")
                    .font(.caption).ledgerSecondary()
                    .redacted(reason: observationPlaceholder == nil ? [] : .placeholder)
                    .accessibilityHidden(observationPlaceholder != nil)
                    .accessibilityIdentifier("analytics-rate-observation")
            }
            if snapshot?.usesManualRates == true {
                Label("rates.manual", systemImage: "pencil").font(.caption).ledgerSecondary()
            }
        }
        .reportCard()
        .padding(.horizontal, 16)
    }

    private func periodArrow(_ offset: Int) -> some View {
        let previous = offset < 0
        let key: LocalizedStringKey = period == .year
            ? (previous ? "analytics.year.previous" : "analytics.year.next")
            : (previous ? "analytics.month.previous" : "analytics.month.next")
        let identifier = "analytics-" + (previous ? "previous-" : "next-") + (period == .year ? "year" : "month")
        return Button { movePeriod(offset) } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44)
                .ledgerGlass(in: Circle(), interactive: true)
        }
        .accessibilityLabel(Text(key))
        .accessibilityIdentifier(identifier)
        .disabled(period == .range)
        .opacity(period == .range && previous ? 0.45 : 1)
    }

    private func summaryAmount(_ report: ExpenseReport?, currency: String, waitingForRates: Bool) -> some View {
        Group {
            if let report {
                reportAmount(report, waitingForRates: waitingForRates)
            } else {
                MoneyValueText(value: L.historyMoney(0, currency))
                    .hidden()
                    .overlay { ProgressView().controlSize(.small) }
                    .accessibilityRepresentation { ProgressView() }
            }
        }
        .font(.title2.weight(.semibold)).monospacedDigit()
    }

    @ViewBuilder
    private func reportAmount(_ report: ExpenseReport, waitingForRates: Bool) -> some View {
        if waitingForRates {
            MoneyValueText(value: L.historyMoney(0, report.currency))
                .hidden()
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.secondary.opacity(0.18))
                        .padding(.vertical, 4)
                }
                .accessibilityRepresentation {
                    Text("rates.loading").accessibilityIdentifier("analytics-total-placeholder")
                }
        } else {
            let amount = report.missing > 0 && report.missing == report.rows.count
                ? L.text("rates.unavailable") : L.historyMoney(report.total, report.currency)
            MoneyValueText(value: amount).accessibilityIdentifier("analytics-total")
        }
    }

    private func selectPeriod(_ value: AnalyticsPeriod) {
        if value == .range {
            filterRequest = .range
        } else {
            period = value
            filter = value.filter(containing: anchor, payment: filter.payment)
        }
    }

    private func movePeriod(_ offset: Int) {
        guard period != .range,
              let date = Calendar.current.date(byAdding: period.unit, value: offset, to: anchor) else { return }
        anchor = min(date, .now)
        filter = period.filter(containing: anchor, payment: filter.payment)
    }

    private var periodLabel: String {
        guard let from = filter.from, let through = filter.through else { return L.text("all") }
        switch period {
        case .month: return from.formatted(.dateTime.month(.wide).year())
        case .year: return from.formatted(.dateTime.year())
        case .range: return "\(from.formatted(date: .abbreviated, time: .omitted)) – \(through.formatted(date: .abbreviated, time: .omitted))"
        }
    }

    @ViewBuilder
    private func drilldownView(_ destination: Drilldown, report: ExpenseReport) -> some View {
        switch destination {
        case .interval(let from, let through):
            let filter = report.filter
            let limited = ExpenseFilter(from: max(from, filter.from ?? from), through: min(through, filter.through ?? through),
                                        payment: filter.payment, operationType: filter.operationType)
            HistoryView(model: model, fixedFilter: limited)
        case .category(let category):
            CategoryBreakdown(model: model, report: report, category: category)
        }
    }

    private func export(_ report: ExpenseReport, format: ReportFile.Format) {
        guard !exporting else { return }
        exporting = true
        let period = periodLabel
        let choices = model.ledger.choices
        Task {
            defer { exporting = false }
            do {
                exportFile = try await Task.detached(priority: .userInitiated) {
                    try ReportExporter.write(report, format: format, period: period, choices: choices)
                }.value
            } catch {
                model.error = L.text("export.error")
            }
        }
    }
}

struct SliceLine: View {
    @Environment(\.ledgerTheme) private var theme
    let name: String
    let slice: ExpenseReport.Slice
    let report: ExpenseReport
    var subtotal: Decimal?
    var dimmed = false
    var showsChevron = true
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let fraction = report.percentage(slice.amount, of: subtotal)
        let color = theme.color(slice.id)
        let foreground = dimmed ? theme.secondaryInk : Color.primary

        return Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.subheadline.weight(.semibold))
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            amount.fixedSize(horizontal: true, vertical: false)
                            share(fraction).fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            amount
                            share(fraction)
                        }
                    }
                    ReportComparisonBar(fraction: fraction, color: theme.accent)
                }
                .padding(.vertical, 8)
            } else {
                HStack(spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            badge(fraction, color: color)
                            Text(name)
                            Spacer(minLength: 4)
                            amount
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                badge(fraction, color: color)
                                Text(name)
                            }
                            amount.frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .padding(.vertical, 6)
                    }
                    if showsChevron {
                        Image(systemName: "chevron.right").font(.caption).ledgerSecondary().accessibilityHidden(true)
                    }
                }
            }
        }
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var amount: some View {
        MoneyValueText(value: L.historyMoney(slice.amount, report.currency))
            .fontWeight(textSize.isAccessibilitySize ? .semibold : .regular)
            .monospacedDigit()
    }

    private func badge(_ fraction: Double, color: Color) -> some View {
        share(fraction)
            .fixedSize()
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(color.opacity(0.20), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.5)))
    }

    private func share(_ fraction: Double) -> some View {
        Text(fraction.formatted(.percent.precision(.fractionLength(0...1))))
            .font(.caption.weight(.semibold)).monospacedDigit()
    }
}

private struct CategoryBreakdown: View {
    let model: AppModel
    let report: ExpenseReport
    let category: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var expenses: ExpenseFilter?

    var body: some View {
        let slices = report.slices(subcategoriesOf: category)
        let subtotal = slices.map(\.amount).reduce(0, +)
        NavigationStack {
            List {
                Section("subcategories") {
                    ForEach(slices) { slice in
                        if let id = slice.id {
                            Button {
                                var filter = categoryFilter
                                filter.subcategory = id
                                expenses = filter
                            } label: {
                                SliceLine(name: model.displayName(id), slice: slice, report: report, subtotal: subtotal)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                var filter = categoryFilter
                                filter.unspecifiedSubcategory = true
                                expenses = filter
                            } label: {
                                SliceLine(name: L.text("subcategory.none"), slice: slice, report: report, subtotal: subtotal)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Button(report.filter.operationType == .income ? "analytics.category.income" : "analytics.category.expenses") {
                    expenses = categoryFilter
                }
            }
            .ledgerForm()
            .navigationTitle(model.displayName(category))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } } }
            .sheet(isPresented: Binding(get: { expenses != nil }, set: { if !$0 { expenses = nil } })) {
                if let expenses { HistoryView(model: model, fixedFilter: expenses) }
            }
        }
    }

    private var categoryFilter: ExpenseFilter {
        var filter = report.filter
        filter.category = category
        return filter
    }
}

private enum AnalyticsPeriod: String, CaseIterable, Identifiable {
    case month, year, range

    var id: Self { self }
    var label: LocalizedStringKey { LocalizedStringKey("period." + rawValue) }
    var unit: Calendar.Component { self == .year ? .year : .month }

    func filter(containing date: Date, payment: UUID?) -> ExpenseFilter {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: unit, for: date),
              let last = calendar.date(byAdding: .day, value: -1, to: interval.end) else {
            return ExpenseFilter(from: date, through: date, payment: payment)
        }
        return ExpenseFilter(from: interval.start, through: last, payment: payment)
    }
}

private struct ReportFilters: View {
    let model: AppModel
    @Binding var filter: ExpenseFilter
    @Binding var period: AnalyticsPeriod
    @Binding var anchor: Date
    let initialPeriod: AnalyticsPeriod
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var month = Date.now
    @State private var year = Calendar.current.dateInterval(of: .year, for: .now)?.start ?? .now
    @State private var from = Date.now
    @State private var through = Date.now
    @State private var draftPeriod: AnalyticsPeriod = .month
    @State private var payment: UUID?
    @State private var currency = "USD"
    @State private var saving = false

    private var draftPeriodPicker: some View {
        Picker("period", selection: $draftPeriod) {
            ForEach(AnalyticsPeriod.allCases) { Text($0.label).tag($0) }
        }
    }

    private var reportYears: [Date] {
        let calendar = Calendar.current
        let now = Date.now
        let earliest = min(year, model.entries.all.last?.date ?? now, now)
        var interval = calendar.dateInterval(of: .year, for: now)
        var years: [Date] = []
        while let current = interval {
            years.append(current.start)
            guard current.start > earliest,
                  let preceding = calendar.dateInterval(of: .year, for: current.start.addingTimeInterval(-1)),
                  preceding.start < current.start else { break }
            interval = preceding
        }
        return years
    }

    var body: some View {
        NavigationStack {
            Form {
                if textSize.isAccessibilitySize {
                    draftPeriodPicker.pickerStyle(.menu)
                } else {
                    draftPeriodPicker.pickerStyle(.segmented)
                }
                switch draftPeriod {
                case .range:
                    LedgerDatePicker(title: "period.from", selection: $from, bounds: Date.distantPast...through)
                    LedgerDatePicker(title: "period.to", selection: $through, bounds: from...max(.now, through))
                case .month:
                    LedgerDatePicker(title: "period.month", selection: $month, bounds: Date.distantPast...Date.now)
                    Text(month.formatted(.dateTime.month(.wide).year()))
                        .ledgerSecondary()
                case .year:
                    Picker("period.year", selection: $year) {
                        ForEach(reportYears, id: \.self) { start in
                            Text(start.formatted(.dateTime.year())).tag(start)
                        }
                    }
                    .accessibilityIdentifier("analytics-report-year")
                }
                CurrencyPicker(title: "currency.report", currency: $currency)
                ChoicePicker(title: "payment", choices: model.options(.payment, includingArchived: true),
                             selection: $payment, empty: "all")
            }
            .disabled(saving)
            .ledgerForm()
            .navigationTitle("filters")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("done", action: apply)
                        .disabled(saving)
                }
            }
            .onAppear {
                from = min(filter.from ?? .now, .now)
                through = min(filter.through ?? .now, .now)
                month = anchor
                year = Calendar.current.dateInterval(of: .year, for: anchor)?.start ?? anchor
                draftPeriod = initialPeriod
                payment = filter.payment
                currency = model.ledger.currency
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func apply() {
        guard !saving else { return }
        saving = true
        let currency = currency
        Task {
            defer { saving = false }
            if currency != model.ledger.currency {
                guard await model.commit({ $0.reportCurrency = Revision(currency) }) else { return }
            }
            period = draftPeriod
            switch draftPeriod {
            case .range:
                anchor = min(from, .now)
                filter = ExpenseFilter(from: from, through: through, payment: payment)
            case .month, .year:
                anchor = min(draftPeriod == .month ? month : year, .now)
                filter = period.filter(containing: anchor, payment: payment)
            }
            dismiss()
        }
    }
}
