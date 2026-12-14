import SwiftUI

struct ConverterKeypad: View {
    let insert: (String) -> Void
    let erase: () -> Void
    let dismiss: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.ledgerTheme) private var theme
    @FocusState private var focused: Bool

    private var separator: String { locale.decimalSeparator ?? "." }

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 4) {
            Button(action: dismiss) {
                Text("done")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("converter-dismiss-keyboard")
            .gridCellColumns(3)
            GridRow {
                digit(1)
                digit(2)
                digit(3)
            }
            GridRow {
                digit(4)
                digit(5)
                digit(6)
            }
            GridRow {
                digit(7)
                digit(8)
                digit(9)
            }
            GridRow {
                key("decimal", action: { insert(separator) }) { Text(separator) }
                digit(0)
                key("delete", action: erase) { Image(systemName: "delete.left") }
                    .accessibilityLabel(Text("delete"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(theme.background)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("converter-keypad")
        .focusable(interactions: .edit)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(characters: .decimalDigits.union(CharacterSet(charactersIn: separator + "."))) { press in
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty else { return .ignored }
            insert(press.characters == "." ? separator : press.characters)
            return .handled
        }
        .onKeyPress(.delete) {
            erase()
            return .handled
        }
        .onKeyPress(keys: [.return, .escape], phases: .down) { _ in
            dismiss()
            return .handled
        }
        .task { focused = true }
    }

    private func digit(_ value: Int) -> some View {
        let label = value.formatted(.number.locale(locale))
        return key(String(value), action: { insert(label) }) { Text(label) }
    }

    private func key<Label: View>(_ identifier: String, action: @escaping () -> Void,
                                  @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .font(.title3.weight(.medium).monospacedDigit())
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.vertical, 2)
                .background(theme.surface, in: .rect(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("converter-key-\(identifier)")
    }
}
