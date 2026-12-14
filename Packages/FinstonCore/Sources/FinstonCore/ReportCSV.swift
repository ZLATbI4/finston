import Foundation

public enum ReportCSV {
    public static func build(_ report: ExpenseReport, name: (UUID?) -> String) -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        let header = [
            "date", "category", "subcategory", "payment_method", "note", "account",
            "original_amount", "original_currency", "exchange_rate", "rate_kind", "rate_observed",
            "report_amount", "report_currency", "operation_type"
        ]
        func number(_ value: Decimal?) -> String {
            value.map { NSDecimalNumber(decimal: $0).stringValue } ?? ""
        }
        func observed(_ observation: RateObservation?) -> String {
            guard let observation else { return "" }
            if observation.isDayOnly {
                return observation.date.formatted(.iso8601.year().month().day().dateSeparator(.dash))
            }
            return formatter.string(from: observation.date)
        }

        let rows = report.rows.map { row in
            let expense = row.expense
            return [
                formatter.string(from: expense.date), spreadsheetText(name(expense.category)),
                spreadsheetText(expense.subcategory.map { name($0) } ?? ""),
                spreadsheetText(expense.payment.map { name($0) } ?? ""),
                spreadsheetText(expense.note), spreadsheetText(expense.account ?? ""),
                number(expense.amount), expense.currency, number(row.rate?.value), row.rate?.kind.rawValue ?? "unavailable",
                observed(row.rate?.observation), number(row.converted), report.currency,
                expense.operationType.rawValue
            ]
        }
        let csv = ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        return Data(csv.utf8)
    }

    private static func spreadsheetText(_ text: String) -> String {
        // Spreadsheet readers may ignore leading whitespace, controls, and formatting characters.
        let content = text.unicodeScalars.drop(while: { scalar in
            scalar.properties.isWhitespace || scalar.properties.generalCategory == .control
                || scalar.properties.generalCategory == .format
        })
        guard let first = content.first, "=+-@＝＋－＠".unicodeScalars.contains(first) else { return text }
        return "'" + text
    }

    private static func escape(_ text: String) -> String {
        if text.contains(",") || text.contains("\"") || text.contains("\r") || text.contains("\n") {
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return text
    }
}
