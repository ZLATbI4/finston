import Foundation

public enum DemoSamples {
    // Store Gregorian civil days in UTC so changing time zones cannot regenerate a day.
    public static func refresh(_ ledger: inout Ledger, now: Date = .now, timeZone: TimeZone = .current) -> Bool {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        var utc = local
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let components: Set<Calendar.Component> = [.year, .month, .day]
        guard let today = utc.date(from: local.dateComponents(components, from: now)),
              let windowStart = utc.date(byAdding: .year, value: -2, to: today),
              ledger.demoSamplesThrough.map({ $0 < today }) ?? true else { return false }

        let initialRefresh = ledger.demoSamplesThrough == nil
        let start = ledger.demoSamplesThrough?.addingTimeInterval(86_400) ?? windowStart
        let legacyExpenses = initialRefresh ? legacyThrough(ledger, prefix: "00000000-0000-4000-9000-", calendar: local) : nil
        let legacyIncome = initialRefresh ? legacyThrough(ledger, prefix: "00000000-0000-4000-9100-", calendar: local) : nil
        let expenses = ledger.options(.category)
        let incomes = ledger.options(.category, operationType: .income)
        let otherIncomes = incomes.filter { $0.localizationKey != "choice.income.salary" }
        let salary = incomes.first { $0.localizationKey == "choice.income.salary" }
        let payments = ledger.options(.payment)
        let transfer = payments.first { $0.localizationKey == "choice.transfer" }?.id
        let subcategories = Dictionary(uniqueKeysWithValues: expenses.map { ($0.id, ledger.options(.subcategory, parent: $0.id)) })
        let extraIncomeDay = legacyIncome.flatMap { _ in
            utc.dateInterval(of: .month, for: today)?.start.addingTimeInterval(-86_400 * Double(7 + utc.component(.day, from: today) % 14))
        }

        var day = max(start, windowStart)
        while day <= today {
            defer { day = day.addingTimeInterval(86_400) }
            guard let localDay = local.date(from: utc.dateComponents(components, from: day)) else { continue }
            var random = DayRandom(day)
            if legacyExpenses.map({ $0 < localDay }) ?? true {
                for _ in 0..<Int.random(in: 1...4, using: &random) {
                    guard let category = expenses.randomElement(using: &random) else { break }
                    let purchase = purchases.randomElement(using: &random)!
                    let child = Bool.random(using: &random) ? subcategories[category.id]?.randomElement(using: &random)?.id : nil
                    let amount = Decimal(Int.random(in: purchase.amount, using: &random)) / purchase.divisor
                    ledger.put(Expense(date: sampleTime(on: localDay, now: now, calendar: local, using: &random),
                                       amount: amount, currency: purchase.currency, category: category.id,
                                       subcategory: child, payment: payments.randomElement(using: &random)?.id))
                }
            }

            let payday = utc.component(.day, from: day) == 1
            let newIncomeDay = legacyIncome.map { $0 < localDay } ?? true
            let scheduledIncome = newIncomeDay && (payday || day == today || Int.random(in: 0..<5, using: &random) == 0)
            if scheduledIncome || day == extraIncomeDay,
               let category = (payday ? salary : nil) ?? otherIncomes.randomElement(using: &random) ?? incomes.first {
                let range = payday && category.id == salary?.id ? 205_000...345_000 : 1_001...82_499
                let cents = Int.random(in: range, using: &random)
                let amount = Decimal(cents.isMultiple(of: 100) ? cents + 1 : cents) / 100
                ledger.put(Expense(date: sampleTime(on: localDay, now: now, calendar: local, using: &random),
                                   amount: amount, currency: "USD", category: category.id, payment: transfer,
                                   operationType: .income))
            }
        }
        ledger.demoSamplesThrough = today
        return true
    }

    private static let purchases: [(currency: String, amount: ClosedRange<Int>, divisor: Decimal)] = [
        ("USD", 375...12_800, 100), ("EUR", 330...9_400, 100), ("THB", 5_000...143_000, 100),
        ("RON", 1_300...32_000, 100), ("UAH", 10_000...89_000, 100), ("JPY", 400...7_700, 1),
        ("IDR", 22_000...1_450_000, 1)
    ]

    private static func legacyThrough(_ ledger: Ledger, prefix: String, calendar: Calendar) -> Date? {
        // The original fixture used these UUID ranges and was generated in one pass.
        let start = ledger.expenses.lazy.filter { $0.key.uuidString.hasPrefix(prefix) }
            .map(\.value.timestamp).min()
        return start.map { calendar.startOfDay(for: $0) }
    }

    private static func sampleTime(on day: Date, now: Date, calendar: Calendar, using random: inout DayRandom) -> Date {
        let hour = Int.random(in: 7...22, using: &random)
        let minute = Int.random(in: 0...59, using: &random)
        return min(now, calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day)
    }

    private struct DayRandom: RandomNumberGenerator {
        var state: UInt64

        init(_ day: Date) { state = UInt64(bitPattern: Int64(day.timeIntervalSince1970 / 86_400)) }

        mutating func next() -> UInt64 {
            state = state &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            return state
        }
    }
}
