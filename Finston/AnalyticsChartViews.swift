import Charts
import FinstonCore
import SwiftUI

struct AnalyticsChartPlaceholder: View {
    let isTrend: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: isTrend ? 12 : 10) {
            Text(isTrend ? LocalizedStringKey("analytics.trend") : "analytics.breakdown").font(.headline)
            Group {
                if isTrend {
                    HStack(alignment: .bottom, spacing: 12) {
                        ForEach([48.0, 84, 60, 104, 72], id: \.self) { height in
                            RoundedRectangle(cornerRadius: 4).frame(width: 16, height: height)
                        }
                    }
                } else {
                    Circle().frame(width: 176, height: 176)
                }
            }
            .foregroundStyle(.secondary.opacity(0.18))
            .frame(maxWidth: .infinity)
            .frame(height: isTrend ? 180 : 250)
            .accessibilityHidden(true)
        }
        .reportCard()
        .padding(.horizontal, 16)
    }
}

struct CategoryChartCard: View {
    let model: AppModel
    let report: ExpenseReport
    let slices: [ExpenseReport.Slice]
    let openCategory: (UUID) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: UUID?

    var body: some View {
        let highlighted = textSize.isAccessibilitySize ? nil : selected
        VStack(alignment: .leading, spacing: 10) {
            Text("analytics.breakdown").font(.headline)
            if !textSize.isAccessibilitySize {
                ReportPieChart(slices: slices, total: report.total, selected: selected,
                               categoryName: { model.name($0) },
                               categoryEmoji: { model.ledger.choices[$0]?.value?.emoji }, toggle: toggle)
            }
            VStack(spacing: 0) {
                ForEach(slices) { slice in
                    if let id = slice.id {
                        Divider()
                        HStack(spacing: 0) {
                            Button {
                                if textSize.isAccessibilitySize {
                                    openCategory(id)
                                } else {
                                    toggle(id)
                                }
                            } label: {
                                SliceLine(name: model.displayName(id), slice: slice, report: report,
                                          dimmed: highlighted != nil && highlighted != id, showsChevron: false)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("analytics-category-" + id.uuidString)
                            .accessibilityAddTraits(highlighted == id ? .isSelected : [])

                            if !textSize.isAccessibilitySize {
                                Button { openCategory(id) } label: {
                                    Image(systemName: "chevron.forward")
                                        .font(.caption)
                                        .ledgerSecondary()
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("subcategories"))
                                .accessibilityValue(Text(model.name(id)))
                                .accessibilityIdentifier("analytics-category-details-" + id.uuidString)
                            }
                        }
                        .padding(.horizontal, 4)
                        .background(highlighted == id ? theme.accent.opacity(0.15) : .clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .reportCard()
        .padding(.horizontal, 16)
        .onChange(of: report.filter) { selected = nil }
        .onChange(of: report.currency) { selected = nil }
        .onChange(of: slices.map(\.id)) { _, ids in
            if let selected, !ids.contains(selected) { self.selected = nil }
        }
    }

    private func toggle(_ id: UUID) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            selected = selected == id ? nil : id
        }
    }
}

private struct ReportPieChart: View {
    let slices: [ExpenseReport.Slice]
    let total: Decimal
    let selected: UUID?
    let categoryName: (UUID) -> String
    let categoryEmoji: (UUID) -> String?
    let toggle: (UUID) -> Void
    @Environment(\.ledgerTheme) private var theme

    @ScaledMetric(relativeTo: .caption2) private var captionSize: CGFloat = 11

    @ScaledMetric(relativeTo: .body) private var emojiSize: CGFloat = 18

    private struct Sector: Identifiable {
        let id: UUID
        let start: Double
        let end: Double

        var angle: Double { share >= 0.99999 ? 0 : (start + end) / 2 }
        var share: Double { (end - start) / (2 * .pi) }
        var percent: String { share.formatted(.percent.precision(.fractionLength(0...1))) }

        func point(from center: CGPoint, distance: CGFloat) -> CGPoint {
            CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
        }
    }

    var body: some View {
        let sectors = makeSectors()
        VStack(alignment: .leading, spacing: 2) {
            GeometryReader { geometry in
                let size = geometry.size
                let left = visibleSectors(sectors, right: false)
                let right = visibleSectors(sectors, right: true)
                let leftWidth = columnWidth(left, chartWidth: size.width)
                let rightWidth = columnWidth(right, chartWidth: size.width)
                // Leave room for the selected wedge and its leader on either side.
                let radius = max(1, min((size.width - leftWidth - rightWidth) / 2 - 16, size.height / 2 - 10))
                let centerX = min(max(size.width / 2, leftWidth + 16 + radius),
                                  size.width - rightWidth - 16 - radius)
                let center = CGPoint(x: centerX, y: size.height / 2)
                ZStack {
                    ForEach(sectors) { sector in
                        let active = selected == sector.id
                        let displaced = active && sectors.count > 1 ? sector.point(from: center, distance: 9) : center
                        let shape = PieWedge(center: displaced, radius: radius, start: sector.start, end: sector.end)
                        Button { toggle(sector.id) } label: {
                            shape.fill(theme.color(sector.id))
                                .opacity(selected == nil || active ? 1 : 0.37)
                                .contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(categoryName(sector.id))
                        .accessibilityValue(sector.percent)
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .accessibilityIdentifier("analytics-slice-" + sector.id.uuidString)
                        .zIndex(active ? 1 : 0)
                    }
                    ZStack {
                        callouts(left, right: false, center: center, radius: radius, size: size,
                                 labelWidth: leftWidth, canDisplace: sectors.count > 1)
                        callouts(right, right: true, center: center, radius: radius, size: size,
                                 labelWidth: rightWidth, canDisplace: sectors.count > 1)
                    }
                    .zIndex(2)
                    .accessibilityHidden(true)
                }
            }
            .frame(height: 250)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("spending-category-chart")
            if let sector = sectors.first(where: { $0.id == selected }) {
                Text("\(categoryName(sector.id)) · \(sector.percent)").font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
            }
        }
    }

    private func makeSectors() -> [Sector] {
        guard total > 0 else { return [] }
        var start = -Double.pi / 2
        return slices.compactMap { slice in
            guard let id = slice.id else { return nil }
            let end = start + 2 * .pi * NSDecimalNumber(decimal: slice.amount / total).doubleValue
            defer { start = end }
            return Sector(id: id, start: start, end: end)
        }
    }

    private func visibleSectors(_ sectors: [Sector], right: Bool) -> [Sector] {
        let onSide = sectors.filter { (cos($0.angle) >= 0) == right }
        let leading = onSide.prefix(3).filter { $0.share >= 0.045 || $0.id == selected }
        let extra = onSide.first { candidate in
            candidate.id == selected && !leading.contains { $0.id == candidate.id }
        }
        return ((extra.map { [$0] } ?? []) + leading).prefix(3).sorted { sin($0.angle) < sin($1.angle) }
    }

    private func columnWidth(_ sectors: [Sector], chartWidth: CGFloat) -> CGFloat {
        let emojiFont = UIFont.systemFont(ofSize: emojiSize)
        let percentFont = UIFont.monospacedDigitSystemFont(ofSize: captionSize, weight: .regular)
        let width = sectors.reduce(CGFloat.zero) { widest, sector in
            let emoji = (categoryEmoji(sector.id) ?? "") as NSString
            let emojiWidth = emoji.size(withAttributes: [.font: emojiFont]).width
            let percent = (sector.percent as NSString).size(withAttributes: [.font: percentFont])
            return max(widest, ceil(max(emojiWidth, percent.width)) + 2)
        }
        return min(width, chartWidth * 0.30)
    }

    private func callouts(_ ordered: [Sector], right: Bool, center: CGPoint, radius: CGFloat,
                          size: CGSize, labelWidth: CGFloat, canDisplace: Bool) -> some View {
        ForEach(Array(ordered.enumerated()), id: \.element.id) { index, sector in
            let color = theme.color(sector.id)
            let radiusOffset: CGFloat = sector.id == selected && canDisplace ? 9 : 0
            let start = sector.point(from: center, distance: radius + radiusOffset)
            let direction: CGFloat = right ? 1 : -1
            let turn = CGPoint(x: center.x + direction * (radius + radiusOffset + 2), y: start.y)
            let y = center.y + CGFloat(2 * index - ordered.count + 1) * 29
            let labelX = right ? size.width - labelWidth : labelWidth
            let lineX = right ? labelX - 5 : labelX + 5
            Path { path in
                path.move(to: start)
                path.addLine(to: turn)
                path.addLine(to: CGPoint(x: lineX, y: y))
            }
            .stroke(color, lineWidth: 1.25)
            .allowsHitTesting(false)
            Button { toggle(sector.id) } label: {
                VStack(alignment: right ? .leading : .trailing, spacing: 1) {
                    if let emoji = categoryEmoji(sector.id), !emoji.isEmpty {
                        Text(verbatim: emoji)
                            .font(.system(size: emojiSize))
                            .lineLimit(1)
                    }
                    Text(sector.percent)
                        .font(.caption2.monospacedDigit())
                        .ledgerSecondary()
                }
                .frame(width: labelWidth, height: 44, alignment: right ? .leading : .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(x: right ? size.width - labelWidth / 2 : labelWidth / 2, y: y)
        }
    }
}

private struct PieWedge: Shape {
    var center: CGPoint
    var radius: CGFloat
    let start: Double
    let end: Double

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(center.x, center.y) }
        set { center = CGPoint(x: newValue.first, y: newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let span = end - start
        if span >= 2 * .pi - 0.0001 {
            return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        let gap = min(0.013, span / 8)
        return Path { path in
            path.move(to: center)
            path.addArc(center: center, radius: radius, startAngle: .radians(start + gap),
                        endAngle: .radians(end - gap), clockwise: false)
            path.closeSubpath()
        }
    }
}

struct TrendChartCard: View {
    let report: ExpenseReport
    let openInterval: (Date, Date) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.ledgerTheme) private var theme
    @State private var selected: Date?

    private var unit: Calendar.Component { report.daily ? .day : .month }

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                intervals
            } else {
                chart
            }
        }
        .reportCard()
        .padding(.horizontal, 16)
        .onChange(of: report.filter) { selected = nil }
        .onChange(of: report.currency) { selected = nil }
    }

    private var intervals: some View {
        let largest = report.buckets.map(\.amount).max() ?? 0
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(report.buckets) { bucket in
                Button { openBucket(bucket.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bucketLabel(bucket.id)).font(.subheadline.weight(.semibold))
                        MoneyValueText(value: L.historyMoney(bucket.amount, report.currency))
                            .font(.headline).monospacedDigit()
                        ReportComparisonBar(fraction: report.percentage(bucket.amount, of: largest), color: theme.accent)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("analytics-interval-" + String(bucket.id.timeIntervalSince1970))
                if bucket.id != report.buckets.last?.id { Divider() }
            }
        }
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("analytics.trend").font(.headline)
            Chart {
                ForEach(report.buckets) { bucket in
                    BarMark(x: .value(L.text("date"), bucket.id, unit: unit),
                            y: .value(L.text("amount"), NSDecimalNumber(decimal: bucket.amount).doubleValue))
                        .foregroundStyle(theme.accent.opacity(selected == nil || selected == bucket.id ? 1 : 0.35))
                        .cornerRadius(3)
                        .accessibilityLabel(bucketLabel(bucket.id))
                        .accessibilityValue(L.money(bucket.amount, report.currency))
                }
            }
            .frame(height: 180)
            .accessibilityIdentifier("spending-trend-chart")
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(anchor: .top) {
                        if let date = value.as(Date.self) {
                            Text(report.daily ? date.formatted(.dateTime.day()) : date.formatted(.dateTime.month(.abbreviated)))
                                .ledgerSecondary()
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.formatted(.number.notation(.compactName).precision(.significantDigits(1...3))))
                                .ledgerSecondary()
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { point in
                            guard let match = bucket(at: point, proxy: proxy, geometry: geometry) else { return }
                            selected = selected == match ? nil : match
                        }
                        .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height),
                                  let match = bucket(at: value.location, proxy: proxy, geometry: geometry) else { return }
                            selected = match
                        })
                }
            }
            .accessibilityAdjustableAction { direction in
                guard !report.buckets.isEmpty else { return }
                let current = report.buckets.firstIndex { $0.id == selected }
                let index = switch direction {
                case .increment: min((current ?? -1) + 1, report.buckets.count - 1)
                case .decrement: max((current ?? 1) - 1, 0)
                @unknown default: current ?? 0
                }
                selected = report.buckets[index].id
            }

            if let chosen = report.buckets.first(where: { $0.id == selected }) {
                LabeledContent {
                    Text(L.historyMoney(chosen.amount, report.currency)).foregroundStyle(.primary)
                } label: {
                    Text(bucketLabel(chosen.id))
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("analytics-trend-selection")
                Button(report.filter.operationType == .income ? "analytics.trend.income" : "analytics.trend.expenses",
                       systemImage: "list.bullet") {
                    openBucket(chosen.id)
                }
                .ledgerAction()
                .accessibilityIdentifier("analytics-trend-expenses")
            }
        }
    }

    private func openBucket(_ date: Date) {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: unit, for: date),
              let last = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return }
        openInterval(interval.start, last)
    }

    private func bucketLabel(_ date: Date) -> String {
        guard report.daily else { return date.formatted(.dateTime.month(.wide).year()) }
        guard textSize.isAccessibilitySize else { return date.formatted(date: .abbreviated, time: .omitted) }
        if let from = report.filter.from, let through = report.filter.through,
           Calendar.current.isDate(from, equalTo: through, toGranularity: .year) {
            return date.formatted(.dateTime.month(.wide).day())
        }
        return date.formatted(date: .long, time: .omitted)
    }

    private func bucket(at point: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Date? {
        guard let anchor = proxy.plotFrame else { return nil }
        let bounds = geometry[anchor]
        guard bounds.minX ... bounds.maxX ~= point.x,
              let date: Date = proxy.value(atX: point.x - bounds.minX) else { return nil }
        return report.buckets.first { Calendar.current.isDate($0.id, equalTo: date, toGranularity: unit) }?.id
    }
}


struct ReportComparisonBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(color.opacity(0.16))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(color)
                        .frame(width: geometry.size.width * min(max(fraction, 0), 1))
                }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}
