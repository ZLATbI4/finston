import CoreGraphics
import CoreText
import FinstonCore
import SwiftUI
import UIKit

struct ReportFile: Identifiable, Sendable {
    enum Format: String, Sendable { case csv, pdf, xlsx }
    let url: URL
    var id: URL { url }
}

struct ShareReport: UIViewControllerRepresentable {
    let file: ReportFile

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { [file] _, _, _, _ in
            Task.detached(priority: .utility) {
                try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent())
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

enum ReportExporter {
    private static let workingDirectory = URL.temporaryDirectory.appending(path: "FinstonReports", directoryHint: .isDirectory)
    private static let startupCleanup: Void = {
        let files = FileManager.default
        try? files.removeItem(at: workingDirectory)

        // Earlier versions put each report in a UUID folder directly under tmp.
        let temporaryItems = (try? files.contentsOfDirectory(at: .temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        for directory in temporaryItems where UUID(uuidString: directory.lastPathComponent) != nil {
            guard let items = try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil),
                  items.count == 1, let file = items.first, isLegacyReport(file) else { continue }
            try? files.removeItem(at: directory)
        }
    }()

    static func removeAbandonedReports() {
        _ = startupCleanup
    }

    static func write(_ report: ExpenseReport, format: ReportFile.Format, period: String,
                      choices: [UUID: Revision<Choice>]) throws -> ReportFile {
        let prefix = report.filter.operationType == .income ? "income" : "expenses"
        return try writeFile(named: "\(prefix)-\(report.currency).\(format.rawValue)") { url in
            try render(report, format: format, period: period, choices: choices, url: url)
        }
    }

    static func writeAll(_ entries: [Expense], ledger: Ledger, rates: RateBook, format: ReportFile.Format) throws -> ReportFile {
        try writeFile(named: "Finston-\(ledger.currency).\(format.rawValue)") { url in
            func report(_ type: OperationType?) -> ExpenseReport {
                ExpenseReport(expenses: entries, filter: ExpenseFilter(operationType: type), currency: ledger.currency, rates: rates)
            }
            let period = L.text("export.all")
            if format == .pdf {
                // Never add income and spending together in the PDF totals.
                let sections = OperationType.allCases.map { report($0) }.filter { !$0.rows.isEmpty }
                try pdf(sections, period: period, choices: ledger.choices, url: url)
            } else {
                try render(report(nil), format: format, period: period, choices: ledger.choices, url: url)
            }
        }
    }

    private static func writeFile(named name: String, render: (URL) throws -> Void) throws -> ReportFile {
        removeAbandonedReports()
        let directory = workingDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: name)
        do {
            try render(url)
            return ReportFile(url: url)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private static func render(_ report: ExpenseReport, format: ReportFile.Format, period: String,
                               choices: [UUID: Revision<Choice>], url: URL) throws {
        switch format {
        case .csv:
            try ReportCSV.build(report) { label($0, in: choices) }.write(to: url, options: .atomic)
        case .xlsx:
            try ReportXLSX.build(report) { label($0, in: choices) }.write(to: url, options: .atomic)
        case .pdf:
            try pdf([report], period: period, choices: choices, url: url)
        }
    }

    private static func isLegacyReport(_ file: URL) -> Bool {
        guard ["csv", "pdf"].contains(file.pathExtension) else { return false }
        let components = file.deletingPathExtension().lastPathComponent.split(separator: "-", maxSplits: 1)
        guard components.count == 2, components[0] == "expenses" || components[0] == "income" else { return false }
        let currency = components[1].utf8
        return currency.count == 3 && currency.allSatisfy { (65...90).contains($0) }
    }

    private static func label(_ id: UUID?, in choices: [UUID: Revision<Choice>], includesEmoji: Bool = true) -> String {
        guard let id, let choice = choices[id]?.value else { return L.text("unspecified") }
        return includesEmoji ? L.displayName(choice) : L.name(choice)
    }

    private static func pdf(_ reports: [ExpenseReport], period: String, choices: [UUID: Revision<Choice>], url: URL) throws {
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let graphics = CGContext(url as CFURL, mediaBox: &page, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer { graphics.closePDF() }
        let margin: CGFloat = 44
        let bodyFont = UIFont.systemFont(ofSize: 11)
        let caption = UIFont.systemFont(ofSize: 9)
        let heading = UIFont.systemFont(ofSize: 15, weight: .semibold)
        let keyFigure = UIFont.monospacedDigitSystemFont(ofSize: 27, weight: .semibold)
        let ink = CGColor(red: 0.10, green: 0.14, blue: 0.21, alpha: 1)
        let secondary = CGColor(red: 0.30, green: 0.34, blue: 0.40, alpha: 1)
        let blue = CGColor(red: 0.12, green: 0.33, blue: 0.72, alpha: 1)
        let foreground = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        var cursor = margin
        var pageNumber = 0
        func beginPage() {
            if pageNumber > 0 { graphics.endPDFPage() }
            pageNumber += 1
            graphics.beginPDFPage(nil)
            let footer = NSAttributedString(string: L.format("export.page", pageNumber),
                                            attributes: [.font: caption, foreground: secondary])
            graphics.textMatrix = .identity
            graphics.textPosition = CGPoint(x: margin, y: margin - 8 - caption.ascender)
            CTLineDraw(CTLineCreateWithAttributedString(footer), graphics)
            cursor = margin
        }

        func block(_ text: String, font: UIFont? = nil, color: CGColor? = nil, spacing: CGFloat = 8) {
            let font = font ?? bodyFont
            let attributed = NSAttributedString(string: text, attributes: [.font: font, foreground: color ?? ink])
            let setter = CTFramesetterCreateWithAttributedString(attributed)
            var offset = 0
            while offset < attributed.length {
                let available = page.height - margin - cursor
                if available < font.lineHeight + 14 {
                    beginPage()
                    continue
                }
                let frameBounds = CGRect(x: margin, y: margin, width: page.width - margin * 2, height: available)
                let path = CGPath(rect: frameBounds, transform: nil)
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: offset, length: 0), path, nil)
                let visible = CTFrameGetVisibleStringRange(frame)
                guard visible.length > 0 else {
                    beginPage()
                    continue
                }
                graphics.saveGState()
                graphics.textMatrix = .identity
                CTFrameDraw(frame, graphics)
                graphics.restoreGState()
                let measured = CTFramesetterSuggestFrameSizeWithConstraints(
                    setter, visible, nil, CGSize(width: frameBounds.width, height: .greatestFiniteMagnitude), nil
                )
                cursor += ceil(measured.height) + spacing
                offset = visible.location + visible.length
            }
        }

        for report in reports {
            beginPage()
            let income = report.filter.operationType == .income
            block(L.text(income ? "export.income.title" : "export.title"), font: heading, color: blue)
            block(period + " · " + report.currency, color: secondary)
            if let payment = report.filter.payment {
                block(L.text("payment") + " · " + label(payment, in: choices, includesEmoji: false), color: secondary)
            }
            block(L.text("analytics.total"), color: secondary, spacing: 4)
            block(report.rows.count > 0 && report.missing == report.rows.count
                  ? L.text("rates.unavailable") : L.money(report.total, report.currency), font: keyFigure, spacing: 16)
            if report.missing > 0 { block(L.format("rates.incomplete", report.missing), color: blue) }
            if report.rows.isEmpty { block(L.text("analytics.empty"), color: secondary) }
            if let observation = report.rateObservation {
                block(L.format("rates.observed", observation.formatted(includingTime: true)), color: secondary)
            }
            let slices = report.slices()
            if !slices.isEmpty {
                block(L.text("analytics.breakdown"), font: heading, spacing: 10)
                for slice in slices {
                    let percent = report.percentage(slice.amount).formatted(.percent.precision(.fractionLength(0...1)))
                    block("\(label(slice.id, in: choices))  ·  \(L.money(slice.amount, report.currency))  ·  \(percent)", spacing: 6)
                }
            }
            if !report.rows.isEmpty { block(L.text(income ? "operations.income" : "export.expenses"), font: heading, spacing: 12) }
            for line in report.rows {
                let expense = line.expense
                let day = expense.date.formatted(date: .abbreviated, time: .omitted)
                let breakdown = [label(expense.category, in: choices), expense.subcategory.map { label($0, in: choices) },
                                 expense.payment.map { label($0, in: choices, includesEmoji: false) }].compactMap { $0 }.joined(separator: " · ")
                let amount = L.money(expense.amount, expense.currency)
                let converted = line.converted.map { L.money($0, report.currency) } ?? L.text("rates.unavailable")
                block("\(day)  ·  \(breakdown)  ·  \(amount)  →  \(converted)", spacing: 4)
                if line.rate?.kind == .manual, let rate = line.rate {
                    block(L.text("rates.manual") + " · " + rate.value.formatted(.number.precision(.fractionLength(0...12))),
                          font: caption, color: secondary, spacing: 4)
                }
                if !expense.note.isEmpty { block(expense.note, font: caption, color: secondary, spacing: 4) }
                cursor += 5
            }
        }
        graphics.endPDFPage()
    }
}
