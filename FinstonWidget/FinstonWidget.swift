import FinstonCore
import SwiftUI
import WidgetKit

private struct Entry: TimelineEntry {
    let date: Date
    let spending: DailySpendingSnapshot?
    var demo = false
}

private struct Provider: TimelineProvider {
    let type: OperationType

    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, spending: DailySpendingSnapshot(day: .now, currency: "USD", amount: 24))
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(for: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date.now
        let current = entry(for: now)
        guard let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end else {
            completion(Timeline(entries: [current], policy: .atEnd))
            return
        }
        let next = Entry(date: midnight, spending: current.spending?.forDate(midnight), demo: current.demo)
        completion(Timeline(entries: [current, next], policy: .after(midnight)))
    }

    private func entry(for date: Date) -> Entry {
        let (snapshot, demo) = DailySpendingWidget.readActive(
            profileURL: DailySpendingWidget.profileURL(),
            personalURL: DailySpendingWidget.storageURL(operationType: type),
            demoURL: DailySpendingWidget.storageURL(demo: true, operationType: type)
        )
        return Entry(date: date, spending: snapshot?.forDate(date), demo: demo)
    }
}

private struct SpendingWidgetView: View {
    let entry: Entry
    let type: OperationType

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(title, systemImage: type == .income ? "arrow.down.circle.fill" : "plus.circle.fill")
                .font(.caption2.weight(.semibold))
            if let spending = entry.spending {
                if let amount = spending.amount {
                    Text(amount.formatted(.currency(code: spending.currency).presentation(.isoCode)))
                        .font(.headline.monospacedDigit())
                        .privacySensitive()
                    if spending.missing > 0 {
                        Text("widget.partial").font(.caption2)
                    }
                } else {
                    Text("widget.rates.unavailable").font(.caption)
                }
            } else {
                Text("widget.open").font(.caption)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(type == .income ? "widget.income.add.hint" : "widget.add.hint"))
        .containerBackground(.clear, for: .widget)
        .widgetURL(type == .income ? DailySpendingWidget.addIncomeURL : DailySpendingWidget.addExpenseURL)
    }

    private var title: LocalizedStringKey {
        if type == .income { return entry.demo ? "widget.income.demo" : "widget.income.today" }
        return entry.demo ? "widget.demo" : "widget.today"
    }
}

@MainActor
private func dailyConfiguration(for type: OperationType) -> some WidgetConfiguration {
    StaticConfiguration(kind: type == .income ? DailySpendingWidget.incomeKind : DailySpendingWidget.kind,
                        provider: Provider(type: type)) { entry in
        SpendingWidgetView(entry: entry, type: type)
    }
    .configurationDisplayName(LocalizedStringKey(type == .income ? "widget.income.name" : "widget.name"))
    .description(LocalizedStringKey(type == .income ? "widget.income.description" : "widget.description"))
    .supportedFamilies([.accessoryRectangular])
}

private struct DailyExpensesWidget: Widget {
    var body: some WidgetConfiguration { dailyConfiguration(for: .expense) }
}

private struct DailyIncomeWidget: Widget {
    var body: some WidgetConfiguration { dailyConfiguration(for: .income) }
}

@main
struct FinstonWidget: WidgetBundle {
    var body: some Widget {
        DailyExpensesWidget()
        DailyIncomeWidget()
    }
}
