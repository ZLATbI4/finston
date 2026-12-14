import FinstonCore
import SwiftUI

struct ExportButtons: View {
    let export: (ReportFile.Format) -> Void

    var body: some View {
        Button("export.csv", systemImage: "tablecells") { export(.csv) }
        Button("export.xlsx", systemImage: "tablecells.fill") { export(.xlsx) }
        Button("export.pdf", systemImage: "doc.richtext") { export(.pdf) }
    }
}

struct ExportDataView: View {
    let model: AppModel
    @State private var file: ReportFile?
    @State private var exporting = false

    var body: some View {
        Form {
            Section {
                ExportButtons(export: export)
                    .ledgerRow()
                    .disabled(exporting || model.entries.all.isEmpty)
            } header: {
                Text("export.all")
            } footer: {
                if exporting {
                    ProgressView("export.preparing")
                } else if model.entries.all.isEmpty {
                    Text("history.operations.empty")
                }
            }
        }
        .ledgerForm()
        .navigationTitle("export.data")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $file) { ShareReport(file: $0) }
    }

    private func export(_ format: ReportFile.Format) {
        guard !exporting else { return }
        exporting = true
        let entries = model.entries.all
        let ledger = model.ledger
        let rates = model.rates.book(ledger)
        Task {
            defer { exporting = false }
            do {
                file = try await Task.detached(priority: .userInitiated) {
                    try ReportExporter.writeAll(entries, ledger: ledger, rates: rates, format: format)
                }.value
            } catch {
                model.error = L.text("export.error")
            }
        }
    }
}
