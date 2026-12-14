import FinstonCore
import SwiftUI
import UIKit

struct FlowSummary: View {
    @Environment(\.ledgerTheme) private var theme
    let totals: HistoryProjection.Totals
    let currency: String
    let operationType: OperationType?
    let monthly: Bool

    var body: some View {
        let income = totals.income
        let expenses = totals.expenses
        let difference = L.historyMoney(income.amount - expenses.amount, currency)
        let partial = income.missing + expenses.missing > 0
        let net = partial ? (income.converted + expenses.converted == 0
                             ? L.text("rates.unavailable") : L.format("history.partial.amount", difference)) : difference
        ViewThatFits(in: .horizontal) {
            if monthly && operationType == nil {
                MonthlySummaryColumns {
                    figure("operations.income", historyTotalText(income, currency: currency), color: theme.accent,
                           inline: false, alignment: .leading)
                    figure("operations.expenses", historyTotalText(expenses, currency: currency), color: .primary,
                           inline: false, alignment: .center)
                    figure("history.difference", net, color: .primary, inline: false, alignment: .trailing)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    figures(income: income, expenses: expenses, currency: currency, net: net)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 4) {
                figures(income: income, expenses: expenses, currency: currency, net: net, inline: true)
            }
        }
        .font(monthly ? .subheadline : .caption)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func figures(income: SpendingTotal, expenses: SpendingTotal, currency: String, net: String,
                                      inline: Bool = false) -> some View {
        if operationType != .expense {
            figure("operations.income", historyTotalText(income, currency: currency), color: theme.accent, inline: inline)
        }
        if operationType != .income {
            figure("operations.expenses", historyTotalText(expenses, currency: currency), color: .primary, inline: inline)
        }
        if monthly && operationType == nil { figure("history.difference", net, color: .primary, inline: inline) }
    }

    @ViewBuilder private func figure(_ label: LocalizedStringKey, _ value: String, color: Color, inline: Bool,
                                     alignment: HorizontalAlignment = .leading) -> some View {
        let title = Text(label).font(.caption).ledgerSecondary()
        let amount = Text(value).fontWeight(.semibold).monospacedDigit().foregroundStyle(color)
        if inline {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title
                    amount
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 2) {
                    title
                    MoneyValueText(value: value).fontWeight(.semibold).monospacedDigit().foregroundStyle(color)
                }
            }
        } else {
            VStack(alignment: alignment, spacing: 2) {
                title
                amount
            }
        }
    }
}

private struct MonthlySummaryColumns: Layout {
    private let spacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let minimumWidth = (sizes.map(\.width).max() ?? 0) * 3 + spacing * 2
        return CGSize(width: max(proposal.width ?? 0, minimumWidth), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let positions: [(CGFloat, UnitPoint)] = [
            (bounds.minX, .topLeading), (bounds.midX, .top), (bounds.maxX, .topTrailing)
        ]
        for (subview, (x, anchor)) in zip(subviews, positions) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: anchor, proposal: .unspecified)
        }
    }
}

struct HistoryTimeline<LeadingContent: View, EmptyContent: View>: View {
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    let model: AppModel
    let content: HistoryTimelineContent
    let monthStart: Date?
    let calendar: Calendar
    let referenceDate: Date
    let currency: String
    @Binding var editing: Expense?
    @Binding var revealedExpense: Expense?
    let operationType: OperationType?
    let leadingContent: LeadingContent
    let emptyContent: EmptyContent
    @State private var pinnedDay: Date?
    @State private var openSwipe: UUID?
    @State private var expenseToDelete: Expense?
    @State private var position = ScrollPosition(idType: HistoryTimelineContent.Target.self)

    var body: some View {
        let activeDay = textSize.isAccessibilitySize ? nil : content.section(on: pinnedDay)
        let reveal = revealedExpense.flatMap { expense -> HistoryTimelineContent.Target? in
            let target = HistoryTimelineContent.Target.operation(expense.id)
            return content.date(for: target) == calendar.startOfDay(for: expense.date) ? target : nil
        }
        ScrollView {
            leadingContent
            if content.items.isEmpty { emptyContent }
            LazyVStack(spacing: 0) {
                ForEach(content.items) { item in
                    VStack(spacing: 0) {
                        switch item {
                        case .header(let day):
                            dayHeader(day)
                                .opacity(activeDay?.id == day.id ? 0 : 1)
                                .accessibilityHidden(activeDay?.id == day.id)
                        case .row(let row):
                            timelineRow(row)
                        }
                    }
                    .id(item.id)
                }
            }
            .scrollTargetLayout()
            .overlay(alignment: .top) {
                if let activeDay {
                    // Keep the overlay inside the scroll view so a drag can still scroll the timeline.
                    dayHeader(activeDay, pinned: true)
                        .contentShape(Rectangle())
                        .onTapGesture {}
                        .accessibilitySortPriority(1)
                        .visualEffect { card, geometry in
                            card.offset(y: -geometry.frame(in: .scrollView(axis: .vertical)).minY)
                        }
                }
            }
        }
        .scrollPosition($position, anchor: .top)
        .scrollDismissesKeyboard(.immediately)
        .onScrollTargetVisibilityChange(idType: HistoryTimelineContent.Target.self, threshold: 0.01) { visible in
            guard !textSize.isAccessibilitySize, let firstDay = visible.compactMap(content.date(for:)).max(),
                  firstDay != pinnedDay else { return }
            pinnedDay = firstDay
        }
        .onChange(of: monthStart) {
            openSwipe = nil
            pinnedDay = nil
            if reveal == nil { position.scrollTo(edge: .top) }
        }
        .task(id: reveal) {
            guard let reveal, case .operation(let id) = reveal, revealedExpense?.id == id else { return }
            if activeDay != nil, content.items.dropFirst().first?.id == reveal {
                // Preserve the inline day header's space above the first expense.
                position.scrollTo(edge: .top)
            } else {
                position.scrollTo(id: reveal, anchor: .center)
            }
            revealedExpense = nil
        }
        .alert("expense.delete", isPresented: Binding(
            get: { expenseToDelete != nil }, set: { if !$0 { expenseToDelete = nil } }
        ), presenting: expenseToDelete) { expense in
            Button("delete", role: .destructive) {
                model.update { $0.deleteExpense(expense.id) }
                expenseToDelete = nil
            }
            Button("cancel", role: .cancel) { expenseToDelete = nil }
        }
    }

    @ViewBuilder private func timelineRow(_ item: HistoryProjection.Row) -> some View {
        let expense = item.expense
        let row = Button {
            let wasOpen = openSwipe == expense.id
            openSwipe = nil
            if !wasOpen { editing = expense }
        } label: {
            ExpenseRow(model: model, expense: expense, convertedAmount: item.converted, reportCurrency: currency)
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("expense-row")
        .background(theme.surface)
        .overlay(alignment: .bottom) { Divider().padding(.leading, 16) }

        if expense.operationType == .expense {
            let requestDeletion = {
                openSwipe = nil
                expenseToDelete = expense
            }
            SwipeToDeleteRow(isOpen: Binding(
                get: { openSwipe == expense.id },
                set: { isOpen in
                    if isOpen { openSwipe = expense.id }
                    else if openSwipe == expense.id { openSwipe = nil }
                }
            ), requestDeletion: requestDeletion) {
                row.accessibilityAction(named: Text("delete"), requestDeletion)
            }
        } else {
            row
        }
    }

    private func dayHeader(_ section: HistoryProjection.Day, pinned: Bool = false) -> some View {
        let day = calendar.isDate(section.id, equalTo: referenceDate, toGranularity: .year)
            ? section.id.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            : section.id.formatted(.dateTime.month(.abbreviated).day().year())
        let figures = FlowSummary(totals: section.totals, currency: currency, operationType: operationType, monthly: false)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text(day)
                Spacer(minLength: 8)
                figures
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(day)
                figures
            }
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.semibold))
        // Reserve the pinned card's line height in its inline placeholder.
        .padding(.horizontal, pinned || !textSize.isAccessibilitySize ? 12 : 0)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(DayHeaderSurface(pinned: pinned))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(pinned ? "history-day-total" : "history-inline-day-total")
    }
}

struct SwipeToDeleteRow<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @ScaledMetric(relativeTo: .subheadline) private var preferredWidth: CGFloat = 104
    @State private var drag: CGFloat?
    @Binding var isOpen: Bool
    var deleteIdentifier = "history-swipe-delete"
    let requestDeletion: () -> Void
    @ViewBuilder let content: Content

    private var width: CGFloat { min(preferredWidth, 184) }
    private var direction: CGFloat { layoutDirection == .leftToRight ? -1 : 1 }
    private var offset: CGFloat { min(width, max(0, (isOpen ? width : 0) + (drag ?? 0))) }

    var body: some View {
        content
            .gesture(ExpenseHorizontalPan(action: handlePan))
            .offset(x: offset * direction)
            .overlay(alignment: .trailing) {
                if offset > 0 {
                    Button(role: .destructive, action: requestDeletion) {
                        VStack(spacing: 4) {
                            Image(systemName: "trash").accessibilityHidden(true)
                            Text("delete").multilineTextAlignment(.center)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: width)
                        .frame(maxHeight: .infinity)
                        .background(Color(red: 0.69, green: 0.12, blue: 0.18))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(deleteIdentifier)
                    .accessibilityHidden(!isOpen)
                    .allowsHitTesting(isOpen && drag == nil)
                    .frame(width: offset, alignment: .trailing)
                    .clipped()
                }
            }
            .clipped()
            .animation(reduceMotion || drag != nil ? nil : .easeOut(duration: 0.18), value: isOpen)
    }

    private func handlePan(_ state: UIGestureRecognizer.State, translation: CGFloat, velocity: CGFloat) {
        let travel = direction * translation
        switch state {
        case .began, .changed:
            drag = travel
        case .ended:
            let projected = travel + direction * velocity * 0.08
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                isOpen = (isOpen ? width : 0) + projected > width / 2
                drag = nil
            }
        case .cancelled, .failed:
            drag = nil
        default: break
        }
    }
}

private struct ExpenseHorizontalPan: UIGestureRecognizerRepresentable {
    let action: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        action(pan.state, pan.translation(in: nil).x, pan.velocity(in: nil).x)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y) * 1.25
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer.view is UIScrollView
        }
    }
}

private struct DayHeaderSurface: ViewModifier {
    @Environment(\.ledgerTheme) private var theme
    let pinned: Bool

    func body(content: Content) -> some View {
        if pinned {
            content.ledgerGlass(in: RoundedRectangle(cornerRadius: 14), backing: theme.surface.opacity(0.76))
        } else {
            content
        }
    }
}

private func historyTotalText(_ total: SpendingTotal, currency: String) -> String {
    if total.missing == 0 { return L.historyMoney(total.amount, currency) }
    if total.converted == 0 { return L.text("rates.unavailable") }
    return L.format("history.partial.amount", L.historyMoney(total.amount, currency))
}

private struct ExpenseRow: View {
    @Environment(\.ledgerTheme) private var theme
    let model: AppModel
    let expense: Expense
    let convertedAmount: Decimal?
    let reportCurrency: String
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        categoryIcon
                        categoryName
                    }
                    amounts
                    details
                }
            } else {
                HStack(spacing: 8) {
                    categoryIcon
                    VStack(alignment: .leading, spacing: 2) {
                        categoryName
                        details.lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    amounts
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var categoryName: some View {
        let name = model.name(expense.category)
        return Text(name.isEmpty ? L.text("choice.unnamed") : name)
            .font(.subheadline.weight(.semibold))
    }

    private var categoryIcon: some View {
        let color = theme.color(expense.category)
        return Group {
            if let emoji = model.ledger.choices[expense.category]?.value?.emoji {
                Text(emoji).font(.system(size: 16))
            } else {
                Image(systemName: "tag.fill")
                    .font(textSize.isAccessibilitySize ? .system(size: 13) : .caption2)
                    .foregroundStyle(color)
            }
        }
        .frame(minWidth: 24, minHeight: 24)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var details: some View {
        let details = [expense.subcategory.map(model.displayName), expense.payment.map(model.name), expense.account,
                       expense.note.isEmpty ? nil : expense.note].compactMap { $0 }
            + (expense.tags ?? []).map { "#" + $0 }
        if !details.isEmpty {
            Text(details.joined(separator: " · ")).font(.caption).ledgerSecondary()
        }
    }

    private var amounts: some View {
        VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
            let amount = signedAmount(expense.amount, expense.currency)
            MoneyValueText(value: amount)
                .font((textSize.isAccessibilitySize ? Font.headline : .subheadline).weight(.semibold))
                .foregroundStyle(expense.operationType == .income ? theme.accent : theme.expenseInk)
                .accessibilityLabel(L.format(expense.operationType == .income ? "history.amount.income" : "history.amount.expense", amount))
            if expense.currency != reportCurrency {
                Group {
                    if let convertedAmount {
                        let amount = signedAmount(convertedAmount, reportCurrency)
                        MoneyValueText(value: amount)
                            .accessibilityLabel(L.format("history.amount.converted", amount))
                    } else {
                        Text("rates.unavailable")
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.isCustom ? theme.secondaryInk : Color.primary.opacity(0.72))
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }

    private func signedAmount(_ amount: Decimal, _ currency: String) -> String {
        (expense.operationType == .income ? "+" : "−") + L.historyMoney(amount, currency)
    }
}
