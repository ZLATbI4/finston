import FinstonCore
import SwiftUI

struct SavedManualRatesView: View {
    let model: AppModel

    private var saved: [RateKey] {
        model.ledger.overrides.compactMap { key, revision in revision.value == nil ? nil : key }
            .sorted { ($0.month, $0.source, $0.target) > ($1.month, $1.source, $1.target) }
    }

    var body: some View {
        Form {
            Section {
                ForEach(saved, id: \.self) { key in
                    if let revision = model.ledger.overrides[key], let value = revision.value {
                        NavigationLink {
                            ApplySavedManualRateView(model: model, key: key, revision: revision, value: value)
                        } label: {
                            LabeledContent {
                                Text(value.formatted(savedRateFormat)).monospacedDigit()
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: "\(key.source) → \(key.target)")
                                    Text(verbatim: key.month.identifier).ledgerSecondary()
                                }
                            }
                            .labeledContentStyle(LedgerFieldLayout())
                        }
                        .ledgerRow()
                        .accessibilityIdentifier("saved-manual-rate-\(key.month.identifier)-\(key.source)-\(key.target)")
                    }
                }
            } footer: {
                Text("rates.saved.explanation")
            }
        }
        .ledgerForm()
        .navigationTitle("rates.saved.title")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private let savedRateFormat = Decimal.FormatStyle.number.precision(.fractionLength(0...128))

private struct ApplySavedManualRateView: View {
    let model: AppModel
    let key: RateKey
    let revision: Revision<Decimal>
    let value: Decimal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @State private var date = Date.now
    @State private var confirm = false
    @State private var applying = false
    @State private var error: LocalizedStringKey?

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private var destinationMonth: String {
        var format = Date.FormatStyle().month(.wide).year().locale(locale)
        format.calendar = calendar
        format.timeZone = timeZone
        return date.formatted(format)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("rates.saved.month", value: key.month.identifier)
                LabeledContent {
                    Text(value.formatted(savedRateFormat)).monospacedDigit()
                } label: {
                    Text(verbatim: "\(key.source) → \(key.target)")
                }
            }
            Section {
                LedgerDatePicker(title: "rates.month", selection: $date, bounds: Date.distantPast...Date.now)
                    .environment(\.calendar, calendar)
                LabeledContent("rates.applies", value: destinationMonth)
                Button("rates.saved.apply") { confirm = true }
                    .ledgerAction()
                    .accessibilityIdentifier("apply-saved-manual-rate")
                    .confirmationDialog("rates.saved.apply", isPresented: $confirm, titleVisibility: .visible) {
                        Button("rates.saved.apply", action: apply)
                            .accessibilityIdentifier("confirm-saved-manual-rate")
                    } message: {
                        Text(L.format("rates.saved.confirm", destinationMonth))
                    }
            }
        }
        .disabled(applying)
        .ledgerForm()
        .labeledContentStyle(LedgerFieldLayout())
        .navigationTitle("rates.saved.apply")
        .navigationBarTitleDisplayMode(.inline)
        .alert("error.title", isPresented: Binding(
            get: { error != nil },
            set: { if !$0 { error = nil } }
        )) {
            Button("done") {}
        } message: {
            if let error { Text(error) }
        }
    }

    private func apply() {
        guard !applying else { return }
        applying = true
        let month = Month(date, calendar: calendar)
        let key = key
        let revision = revision
        Task {
            defer { applying = false }
            guard let result = await model.transact({
                $0.applySavedManualRate(from: key, revision: revision, to: month)
            }) else { return }
            switch result {
            case .applied: dismiss()
            case .sourceChanged: error = "rates.saved.changed"
            case .destinationHasDifferentRate: error = "rates.saved.conflict"
            }
        }
    }
}
