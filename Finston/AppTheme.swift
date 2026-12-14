import SwiftUI

enum AppearancePreference: String, CaseIterable {
    case system, light, dark
    // Keep the stored value so existing personal and Demo selections survive the rename.
    case purple = "dracula"
    case notes, sage, sakura, lagoon, graphite

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .notes, .sage, .sakura: .light
        case .dark, .purple, .lagoon, .graphite: .dark
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .system: "appearance.system"
        case .light: "appearance.light"
        case .dark: "appearance.dark"
        case .purple: "appearance.purple"
        case .notes: "appearance.notes"
        case .sage: "appearance.sage"
        case .sakura: "appearance.sakura"
        case .lagoon: "appearance.lagoon"
        case .graphite: "appearance.graphite"
        }
    }

    var theme: AppTheme {
        switch self {
        case .system, .light, .dark: .standard
        case .purple: .purple
        case .notes: .notes
        case .sage: .sage
        case .sakura: .sakura
        case .lagoon: .lagoon
        case .graphite: .graphite
        }
    }
}

struct AppTheme {
    let accent: Color
    let surface: Color
    let background: Color
    let accentInk: Color
    let chartColors: [Color]
    var secondaryInk: Color = .secondary
    var isCustom = false

    var expenseInk: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 1, green: 0.59, blue: 0.60, alpha: 1)
                : UIColor(red: 0.67, green: 0.13, blue: 0.19, alpha: 1)
        })
    }

    private static let standardAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.46, green: 0.70, blue: 1, alpha: 1)
            : UIColor(red: 0.12, green: 0.33, blue: 0.72, alpha: 1)
    })

    static let standard = AppTheme(
        accent: standardAccent, surface: Color(uiColor: .secondarySystemGroupedBackground),
        background: Color(uiColor: .systemGroupedBackground),
        accentInk: Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .white }),
        chartColors: [
            standardAccent, categoryColor(red: 0.12, green: 0.58, blue: 0.48),
            categoryColor(red: 0.69, green: 0.38, blue: 0.18), categoryColor(red: 0.55, green: 0.37, blue: 0.73),
            categoryColor(red: 0.24, green: 0.54, blue: 0.74), categoryColor(red: 0.72, green: 0.32, blue: 0.46),
            categoryColor(red: 0.46, green: 0.54, blue: 0.21), categoryColor(red: 0.41, green: 0.43, blue: 0.59)
        ],
        secondaryInk: Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.73, green: 0.73, blue: 0.77, alpha: 1)
                : UIColor(red: 0.34, green: 0.35, blue: 0.39, alpha: 1)
        })
    )

    static let purple = AppTheme(
        accent: hex(0xC7AFFB), surface: hex(0x2D2442), background: hex(0x1E182C), accentInk: hex(0x211932),
        chartColors: [0xC7AFFB, 0x80D8B4, 0xF6B582, 0xEF9BCE, 0x81CBF3, 0xE8D274, 0xB7D583, 0xB4AADE].map(hex),
        secondaryInk: hex(0xC5BDD7),
        isCustom: true
    )

    static let notes = AppTheme(
        accent: hex(0x764822), surface: hex(0xFFF9E9), background: hex(0xF5E9CD), accentInk: .white,
        chartColors: [0x764822, 0x216654, 0x9C4428, 0x694281, 0x235F84, 0x8A3D62, 0x5C631F, 0x62547C].map(hex),
        secondaryInk: hex(0x665A46),
        isCustom: true
    )

    static let sage = AppTheme(
        accent: hex(0x22583F), surface: hex(0xF7FCF6), background: hex(0xE2EEE3), accentInk: hex(0xFFFFFF),
        chartColors: [0x22583F, 0x345A94, 0x995021, 0x755091, 0x106471, 0x983D60, 0x63651B, 0x505274].map(hex),
        secondaryInk: hex(0x465B4D),
        isCustom: true
    )

    static let sakura = AppTheme(
        accent: hex(0x89325F), surface: hex(0xFFF9FB), background: hex(0xF9E6ED), accentInk: hex(0xFFFFFF),
        chartColors: [0x89325F, 0x206462, 0x97501B, 0x624796, 0x285F92, 0x9D3931, 0x566823, 0x595377].map(hex),
        secondaryInk: hex(0x694B59),
        isCustom: true
    )

    static let lagoon = AppTheme(
        accent: hex(0x62E6DB), surface: hex(0x103043), background: hex(0x061C2C), accentInk: hex(0x032631),
        chartColors: [0x62E6DB, 0xFFA779, 0xACB3FF, 0xF5D272, 0xFF98BF, 0x85C8FF, 0xB1DC82, 0xD6A6FB].map(hex),
        secondaryInk: hex(0xB2CCDA),
        isCustom: true
    )

    static let graphite = AppTheme(
        accent: hex(0xCCF76A), surface: hex(0x242628), background: hex(0x111214), accentInk: hex(0x1D260A),
        chartColors: [0xCCF76A, 0x83B7FF, 0xFBA875, 0xD6A0FF, 0x66D8C5, 0xFF93AC, 0xF6D072, 0xA5ACDD].map(hex),
        secondaryInk: hex(0xC3C6CA),
        isCustom: true
    )

    private static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 255) / 255,
              green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    private static func categoryColor(red: CGFloat, green: CGFloat, blue: CGFloat) -> Color {
        Color(uiColor: UIColor { traits in
            let blend: CGFloat = traits.userInterfaceStyle == .dark ? 0.28 : 0
            func component(_ value: CGFloat) -> CGFloat { value + (1 - value) * blend }
            return UIColor(red: component(red), green: component(green), blue: component(blue), alpha: 1)
        })
    }

    func color(_ id: UUID?) -> Color {
        guard let id else { return secondaryInk }
        let raw = withUnsafeBytes(of: id.uuid) { $0.reduce(0) { $0 &+ Int($1) } }
        return chartColors[raw % chartColors.count]
    }
}

extension EnvironmentValues {
    @Entry var ledgerTheme: AppTheme = .standard
}

private struct LedgerBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        theme.background.overlay(alignment: .top) {
            if !reduceTransparency {
                RadialGradient(colors: [theme.accent.opacity(colorScheme == .dark ? 0.19 : 0.11), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 430)
            }
        }
        .ignoresSafeArea()
    }
}

private struct LedgerGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let backing: Color?
    let interactive: Bool
    @Environment(\.ledgerTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(tint ?? theme.surface, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.13)).allowsHitTesting(false))
        } else {
            content.background(backing ?? .clear, in: shape)
                .glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        }
    }
}

private struct LedgerRow: ViewModifier {
    @Environment(\.ledgerTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme.isCustom {
            content.listRowBackground(theme.surface)
        } else {
            content
        }
    }
}

private struct LedgerSecondary: ViewModifier {
    @Environment(\.ledgerTheme) private var theme

    func body(content: Content) -> some View {
        content.foregroundStyle(theme.secondaryInk)
    }
}

private struct ReportCard: ViewModifier {
    @Environment(\.ledgerTheme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        content.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface, in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.08)).allowsHitTesting(false))
    }
}

extension View {
    func ledgerBackground() -> some View {
        background { LedgerBackdrop() }
    }

    func ledgerForm() -> some View {
        scrollContentBackground(.hidden)
            .ledgerBackground()
    }

    func ledgerRow() -> some View {
        modifier(LedgerRow())
    }

    func ledgerSecondary() -> some View {
        modifier(LedgerSecondary())
    }

    func ledgerGlass(in shape: some InsettableShape, tint: Color? = nil, backing: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LedgerGlass(shape: shape, tint: tint, backing: backing, interactive: interactive))
    }

    func ledgerGlassGroup(spacing: CGFloat) -> some View {
        GlassEffectContainer(spacing: spacing) { self }
    }

    @ViewBuilder
    func ledgerAction(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.glass)
        }
    }

    func reportCard() -> some View {
        modifier(ReportCard())
    }
}

struct DemoModeIndicator: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let ink = dark ? Color(red: 1, green: 0.88, blue: 0.54) : Color(red: 0.31, green: 0.22, blue: 0.04)
        let background = dark ? Color(red: 0.30, green: 0.23, blue: 0.09) : Color(red: 1, green: 0.91, blue: 0.64)
        HStack(spacing: 6) {
            Image(systemName: "play.rectangle")
                .accessibilityHidden(true)
            Text("demo.title")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(background, in: Capsule())
    }
}

struct SettingsIconLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Environment(\.ledgerTheme) private var theme

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 28, height: 28)
                .background(theme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
        }
    }
}
