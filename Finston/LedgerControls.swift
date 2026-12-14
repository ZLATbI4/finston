import FinstonCore
import SwiftUI

extension OperationType {
    var label: LocalizedStringKey { self == .income ? "operation.income" : "operation.expense" }
    var groupLabel: LocalizedStringKey { self == .income ? "operations.income" : "operations.expenses" }
    var addLabel: LocalizedStringKey { self == .income ? "income.add" : "expense.add" }
}

struct DemoSummaryButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DemoModeIndicator()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("settings"))
        .accessibilityIdentifier("demo-indicator")
    }
}

struct MoneyValueText: View {
    let value: String
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.locale) private var locale

    var body: some View {
        if textSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                Text(value).fixedSize(horizontal: true, vertical: false)
                Text(currencyOnSeparateLine).fixedSize(horizontal: true, vertical: false)
                Text(wrappingDigitGroups).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityLabel(Text(value))
        } else {
            Text(value)
        }
    }

    private var currencyOnSeparateLine: String {
        guard let first = value.firstIndex(where: { $0.wholeNumberValue != nil }),
              let last = value.lastIndex(where: { $0.wholeNumberValue != nil }) else { return value }

        var prefix = value[..<first].trimmingCharacters(in: .whitespaces)
        var number = String(value[first...last])
        if let sign = prefix.first, "+−-".contains(sign) {
            number.insert(sign, at: number.startIndex)
            prefix = prefix.dropFirst().trimmingCharacters(in: .whitespaces)
        }
        let suffix = value[value.index(after: last)...].trimmingCharacters(in: .whitespaces)
        return [prefix, number, suffix].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private var wrappingDigitGroups: String {
        guard let separator = locale.groupingSeparator, !separator.isEmpty else { return currencyOnSeparateLine }
        let escaped = NSRegularExpression.escapedPattern(for: separator)
        let breakOpportunity = "\u{200B}"
        // Currency formatting can use nonbreaking space even when number formatting uses a regular space.
        let separators = separator.trimmingCharacters(in: .whitespaces).isEmpty
            ? "[ \\u00A0\\u202F]" : escaped
        return currencyOnSeparateLine.replacingOccurrences(
            of: #"(?<=\p{Nd})"# + separators + #"(?=\p{Nd})"#,
            with: "$0" + breakOpportunity, options: .regularExpression
        )
    }
}

struct LedgerFieldLayout: LabeledContentStyle {
    @Environment(\.dynamicTypeSize) private var textSize

    func makeBody(configuration: Configuration) -> some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                configuration.label
                configuration.content
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent(configuration)
        }
    }
}

struct LedgerDatePicker: View {
    let title: LocalizedStringKey
    @Binding var selection: Date
    var bounds: ClosedRange<Date>
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).accessibilityHidden(true)
                picker.labelsHidden().accessibilityLabel(Text(title))
            }
        } else {
            picker
        }
    }

    private var picker: some View {
        DatePicker(title, selection: $selection, in: bounds, displayedComponents: .date)
    }
}

struct CurrencyPicker: View {
    var title: LocalizedStringKey = "currency"
    var systemImage: String? = nil
    var codes: [String] = Currencies.codes
    var showsFlags = false
    @Binding var currency: String

    var body: some View {
        NavigationLink {
            CurrencyOptions(title: title, codes: codes.contains(currency) ? codes : [currency] + codes,
                            showsFlags: showsFlags, selection: $currency)
        } label: {
            LabeledContent {
                Text(currencyName(currency)).ledgerSecondary()
            } label: {
                titleLabel
            }
            .labeledContentStyle(LedgerFieldLayout())
        }
        .ledgerRow()
    }

    @ViewBuilder private var titleLabel: some View {
        if let systemImage {
            SettingsIconLabel(title: title, systemImage: systemImage)
        } else {
            Text(title)
        }
    }
}

struct CurrencyOptions: View {
    let title: LocalizedStringKey
    let codes: [String]
    let showsFlags: Bool
    @Binding var selection: String
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var matches: [String] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if search.isEmpty { return codes }
        let exactCode = search.uppercased()
        if codes.contains(exactCode) { return [exactCode] }
        return codes.filter { currencyName($0).localizedStandardContains(search) }
    }

    var body: some View {
        let results = matches
        VStack(spacing: 0) {
            LedgerSearchField(prompt: "currency.search", identifier: "currency-search-field",
                              query: $query, isFocused: $searchFocused)
            List(results, id: \.self) { code in
                CurrencyOption(code: code, showsFlag: showsFlags, selection: $selection).ledgerRow()
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.never)
            .overlay {
                if results.isEmpty { ContentUnavailableView.search(text: query) }
            }
        }
        .ledgerBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LedgerSearchField: View {
    @Environment(\.ledgerTheme) private var theme
    let prompt: LocalizedStringKey
    let identifier: String
    @Binding var query: String
    @FocusState.Binding var isFocused: Bool
    var closeSearch: (() -> Void)? = nil

    var body: some View {
        let showsAction = closeSearch != nil || !query.isEmpty
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .ledgerSecondary()
                .accessibilityHidden(true)
            TextField(prompt, text: $query)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .frame(minHeight: 44)
                .focused($isFocused)
                .onSubmit { isFocused = false }
                .accessibilityIdentifier(identifier)
            Button {
                if let closeSearch { closeSearch() }
                else { query = "" }
            } label: {
                Image(systemName: closeSearch == nil ? "xmark.circle.fill" : "xmark")
                    .ledgerSecondary()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LocalizedStringKey(closeSearch == nil ? "search.clear" : "history.search.close")))
            .accessibilityIdentifier("\(identifier)-\(closeSearch == nil ? "clear" : "close")")
            .opacity(showsAction ? 1 : 0)
            .disabled(!showsAction)
            .accessibilityHidden(!showsAction)
        }
        .padding(.leading, 12)
        .ledgerGlass(in: RoundedRectangle(cornerRadius: 16), backing: theme.surface.opacity(0.9))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

func currencyName(_ code: String) -> String {
    "\(code) · \(currencyDisplayName(code))"
}

func currencyDisplayName(_ code: String) -> String {
    let locale = Bundle.main.preferredLocalizations.first.map { Locale(identifier: $0) } ?? .current
    return locale.localizedString(forCurrencyCode: code) ?? code
}

enum CurrencyFlag {
    private static let flagRegions = Set(Locale.Region.isoRegions.map(\.identifier))

    static func emoji(for code: String) -> String {
        // National currency codes start with their ISO region. Shared X-series currencies use the globe.
        let region = String(code.prefix(2))
        guard region.count == 2, !code.hasPrefix("X"), Self.flagRegions.contains(region) else { return "🌐" }
        let indicators = region.utf8.compactMap { UnicodeScalar(0x1F1E6 + Int($0) - Int(UInt8(ascii: "A"))) }
        return String(String.UnicodeScalarView(indicators))
    }
}

private struct CurrencyOption: View {
    let code: String
    let showsFlag: Bool
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.ledgerTheme) private var theme

    var body: some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                if showsFlag { Text(CurrencyFlag.emoji(for: code)).accessibilityHidden(true) }
                Group {
                    if textSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(code).fontWeight(.semibold)
                            Text(currencyDisplayName(code))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(currencyName(code))
                    }
                }
                .foregroundStyle(theme.accent)
                .layoutPriority(1)
                Spacer(minLength: 10)
                if selection == code {
                    Image(systemName: "checkmark")
                        .foregroundStyle(theme.accent)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityLabel(Text(currencyName(code)))
        .accessibilityAddTraits(selection == code ? .isSelected : [])
    }
}

struct ChoicePicker: View {
    let title: LocalizedStringKey
    let choices: [Choice]
    @Binding var selection: UUID?
    var empty: LocalizedStringKey = "unspecified"
    var keepSelection = false
    var retainedChoice: Choice?

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                Menu {
                    picker
                } label: {
                    LabeledContent {
                        selectedLabel.ledgerSecondary()
                    } label: {
                        Text(title)
                    }
                    .labeledContentStyle(LedgerFieldLayout())
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(title))
                .accessibilityValue(selectedLabel)
            } else {
                picker
            }
        }
        .ledgerRow()
    }

    private var selectedLabel: Text {
        if let selection, let choice = choices.first(where: { $0.id == selection })
            ?? (keepSelection && retainedChoice?.id == selection ? retainedChoice : nil) {
            Text(L.displayName(choice))
        } else {
            Text(empty)
        }
    }

    private var picker: some View {
        Picker(title, selection: $selection) {
            Text(empty).tag(nil as UUID?)
            ForEach(choices) { choice in
                Text(L.displayName(choice)).tag(Optional(choice.id))
            }
            if keepSelection, let selection, !choices.contains(where: { $0.id == selection }) {
                Text(retainedChoice.flatMap { $0.id == selection ? L.displayName($0) : nil } ?? L.text("unspecified"))
                    .tag(Optional(selection))
            }
        }
    }
}
