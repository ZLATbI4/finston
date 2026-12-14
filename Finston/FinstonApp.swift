import FinstonCore
import SwiftUI

enum L {
    static func text(_ key: String) -> String {
        String(localized: String.LocalizationValue(stringLiteral: key))
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: .current, arguments: arguments)
    }

    static func money(_ amount: Decimal, _ currency: String) -> String {
        amount.formatted(.currency(code: currency)) + " " + currency
    }

    static func historyMoney(_ amount: Decimal, _ currency: String) -> String {
        amount.formatted(.currency(code: currency).presentation(.isoCode).rounded(rule: .toNearestOrAwayFromZero))
    }

    static func name(_ choice: Choice) -> String {
        choice.localizationKey.map(text) ?? choice.name
    }

    static func displayName(_ choice: Choice) -> String {
        let name = name(choice)
        guard let emoji = choice.emoji else { return name }
        return name.isEmpty ? emoji : "\(emoji) \(name)"
    }
}

enum LedgerSession {
    static let testID: String? = {
        #if DEBUG
        if let id = ProcessInfo.processInfo.environment["EXPENSES_TEST_STORE"], UUID(uuidString: id) != nil { return id }
        #endif
        return nil
    }()

    static let modeKey = testID.map { "demoMode." + $0 } ?? "demoMode"
    static let demoAppearanceKey = testID.map { "demoAppearancePreference." + $0 } ?? "demoAppearancePreference"

}

@main
struct FinstonApp: App {
    private enum AppTab { case history, analytics, converter, settings }
    private struct EntryRequest: Identifiable {
        let id = UUID()
        let type: OperationType
        var fromWidget = false
    }
    @State private var model = AppModel(demo: UserDefaults.standard.bool(forKey: LedgerSession.modeKey))
    @State private var inactiveModel: AppModel?
    @State private var tab: AppTab = .history
    @State private var entryRequest: EntryRequest?
    @State private var personalHistory = HistorySelection()
    @State private var demoHistory = HistorySelection()
    @State private var revealDemoControl = false
    @State private var settingsNavigationID = UUID()
    @State private var appIconSelection = AppIconSelection()
    @AppStorage("appearancePreference") private var personalAppearance: AppearancePreference = .system
    @AppStorage(LedgerSession.demoAppearanceKey) private var demoAppearance: AppearancePreference = .system
    @Environment(\.scenePhase) private var phase

    private var activeProfile: Bool? {
        phase == .active && model.isReady ? model.isDemo : nil
    }

    var body: some Scene {
        WindowGroup {
            let appearance = model.isDemo ? $demoAppearance : $personalAppearance
            let history = model.isDemo ? demoHistory : personalHistory
            Group {
                if model.isReady {
                    tabs(history: history, appearance: appearance)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ledgerBackground()
                }
            }
            .preferredColorScheme(appearance.wrappedValue.colorScheme)
            .tint(appearance.wrappedValue.theme.accent)
            .environment(\.ledgerTheme, appearance.wrappedValue.theme)
            .onOpenURL(perform: openEntryLink)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                model.refreshDemoSamples()
                model.publishDailySpending()
            }
            .onChange(of: activeProfile, initial: true) { _, profile in
                guard profile != nil else { return }
                Task { await appIconSelection.refresh() }
                model.refreshDemoSamples()
                model.publishDailySpending(activate: true)
            }
            .task(id: model.isDemo) { await model.load() }
            .task {
                await Task.detached(priority: .utility) { ReportExporter.removeAbandonedReports() }.value
            }
            .task(id: activeProfile) {
                let session = model
                guard activeProfile == false, session.cloud.enabled else { return }
                while !Task.isCancelled {
                    await session.syncCloud()
                    try? await Task.sleep(for: .seconds(30))
                }
            }
            .alert("error.title", isPresented: Binding(
                get: { model.error != nil },
                set: { if !$0 { model.error = nil } }
            )) {
                Button("ok", role: .cancel) {}
            } message: { Text(model.error ?? "") }
        }
    }

    private func tabs(history: HistorySelection, appearance: Binding<AppearancePreference>) -> some View {
        TabView(selection: $tab) {
            Tab("history", systemImage: "list.bullet", value: AppTab.history) {
                HistoryView(
                    model: model, history: history,
                    quickAdd: { entryRequest = EntryRequest(type: history.type.operationType ?? .expense) },
                    tryDemo: {
                        selectDemoMode(true)
                        openDemoSettings()
                    },
                    showDemoSettings: openDemoSettings
                )
            }
            Tab("analytics", systemImage: "chart.bar.xaxis", value: AppTab.analytics) {
                AnalyticsView(model: model, showDemoSettings: openDemoSettings)
            }
            Tab("converter.title", systemImage: "arrow.left.arrow.right.circle", value: AppTab.converter) {
                CurrencyConverterView(
                    model: model, isActive: tab == .converter && phase == .active,
                    draftKey: ["converterDraft", LedgerSession.testID ?? "ledger", model.isDemo ? "demo" : "personal"].joined(separator: ".")
                )
            }
            Tab("settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView(
                    model: model, appearance: appearance,
                    demoMode: Binding(get: { model.isDemo }, set: selectDemoMode), revealDemoControl: $revealDemoControl,
                    appIconSelection: appIconSelection
                )
                .id(settingsNavigationID)
            }
        }
        .id(model.isDemo)
        .sheet(item: $entryRequest) { request in
            ExpenseEditor(model: model, initialType: request.type) { saved in
                tab = .history
                history.reveal(saved, fromWidget: request.fromWidget)
            }
        }
    }

    private func openEntryLink(_ url: URL) {
        let type: OperationType
        switch url {
        case DailySpendingWidget.addExpenseURL: type = .expense
        case DailySpendingWidget.addIncomeURL: type = .income
        default: return
        }
        tab = .history
        entryRequest = EntryRequest(type: type, fromWidget: true)
    }

    private func openDemoSettings() {
        revealDemoControl = true
        settingsNavigationID = UUID()
        tab = .settings
    }

    private func selectDemoMode(_ enable: Bool) {
        guard model.isDemo != enable else { return }
        entryRequest = nil
        // The new profile rebuilds the tab view. Keep the switch in sight on compact screens.
        if tab == .settings { revealDemoControl = true }
        UserDefaults.standard.set(enable, forKey: LedgerSession.modeKey)
        let previous = model
        previous.rates.cancelRefresh()
        model = inactiveModel ?? AppModel(demo: enable)
        inactiveModel = previous
    }
}
