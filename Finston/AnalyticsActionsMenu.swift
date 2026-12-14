import SwiftUI

struct AnalyticsActionsMenu: View {
    @Environment(\.ledgerTheme) private var theme
    let rates: RatesModel
    let showManualRates: () -> Void
    let refresh: () -> Void
    let canExport: Bool
    let exporting: Bool
    let export: (ReportFile.Format) -> Void

    private var rateStatus: LocalizedStringKey? {
        if rates.refreshing { return "rates.loading" }
        if rates.failed { return "rates.fetch.error" }
        return nil
    }

    private var status: LocalizedStringKey { exporting ? "export.preparing" : (rateStatus ?? "") }

    var body: some View {
        Menu {
            Section {
                Button("rates.title", systemImage: "arrow.left.arrow.right", action: showManualRates)
                Button("rates.refresh", systemImage: "arrow.clockwise", action: refresh)
            } header: {
                if let rateStatus { Text(rateStatus) }
            }
            ExportButtons(export: export)
                .disabled(!canExport)
        } label: {
            Label("analytics.actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
                .overlay(alignment: .topTrailing) {
                    if exporting {
                        ProgressView()
                            .controlSize(.mini)
                            .offset(x: 5, y: -5)
                            .accessibilityHidden(true)
                    } else if rates.failed && !rates.refreshing {
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 16, height: 16)
                            .background(theme.surface, in: Circle())
                            .offset(x: 5, y: -5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityValue(status)
    }
}
