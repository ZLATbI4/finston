import FinstonCore
import Foundation

enum SampleExpenses {
    private static let currencies: [(code: String, amount: Decimal, rate: Decimal)] = [
        ("USD", 5, 1), ("THB", 200, Decimal(1) / 40), ("RON", 25, Decimal(1) / 5),
        ("EUR", 4, Decimal(5) / 4), ("JPY", 500, Decimal(1) / 100), ("UAH", 200, Decimal(1) / 40)
    ]

    static func demoQuotes(now: Date = .now) -> [String: Quote] {
        var quotes = Dictionary(uniqueKeysWithValues: currencies.map { ($0.code, Quote(1 / $0.rate, date: now)) })
        quotes["IDR"] = Quote(18_000, date: now)
        quotes["MXN"] = Quote(18, date: now)
        quotes["PLN"] = Quote(4, date: now)
        quotes["TRY"] = Quote(45, date: now)
        return quotes
    }

    static func populate(_ ledger: inout Ledger, now: Date, calendar: Calendar = .current) {
        let categories = ledger.options(.category)
        let methods = ledger.options(.payment)
        guard !categories.isEmpty, !methods.isEmpty else { return }
        let subcategories = categories.map { ledger.options(.subcategory, parent: $0.id) }
        let volumes = [72, 88, 104, 120, 144]
        let current = Month(now, calendar: calendar)
        var number = 0

        for offset in 0..<30 {
            guard let start = calendar.date(byAdding: .month, value: -offset, to: current.start(calendar: calendar)) else { continue }
            let month = Month(start, calendar: calendar)
            let finalDay = min(calendar.startOfDay(for: now), month.end(calendar: calendar))
            let lastOffset = calendar.dateComponents([.day], from: start, to: finalDay).day ?? 0
            let volume = volumes[offset % volumes.count]
            for currency in currencies where currency.code != "USD" {
                let key = RateKey(month: month, source: currency.code, target: "USD")
                if offset == 0 { ledger.overrides[key] = Revision(currency.rate) }
                else { ledger.averages[key] = Revision(currency.rate) }
            }

            for index in 0..<volume {
                let dayOffset = index * lastOffset / (volume - 1)
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: start) else { continue }
                let hour = index == volume - 1 ? 23 : index % 24
                let minute = index == volume - 1 ? 59 : index % 60
                let purchaseTime = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
                let categoryIndex = number % categories.count
                let children = subcategories[categoryIndex]
                let child = !children.isEmpty && number % 6 != 0 ? children[(number / categories.count) % children.count].id : nil
                let currency = currencies[number % currencies.count]
                let method = methods[(number / currencies.count) % methods.count]
                number += 1
                let id = UUID(uuidString: "00000000-0000-4000-9000-" + String(format: "%012d", number))!
                ledger.put(Expense(id: id, date: min(now, purchaseTime), amount: currency.amount * Decimal(index % 4 + 1),
                                   currency: currency.code, category: categories[categoryIndex].id, subcategory: child,
                                   payment: method.id, note: "QA sample \(number)"))
            }
        }
    }
}
