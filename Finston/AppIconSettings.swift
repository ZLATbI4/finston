import OSLog
import SwiftUI
import UIKit

enum AppIcon: String, CaseIterable, Identifiable {
    case blue, yellow, red, green, orange, black, purple

    var id: String { rawValue }
    var label: LocalizedStringKey { LocalizedStringKey("app-icon.color." + rawValue) }
    var preview: String { "IconPreview-" + rawValue }
    var alternateName: String? { self == .blue ? nil : "AppIcon-" + rawValue }

    static let legacyPurpleAlternateName = "AppIcon-dracula"

    @MainActor static var current: Self {
        let name = UIApplication.shared.alternateIconName
        if name == legacyPurpleAlternateName { return .purple }
        return allCases.first { $0.alternateName == name } ?? .blue
    }
}

@MainActor @Observable
final class AppIconSelection {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Finston", category: "AppIcon")
    private(set) var current = AppIcon.current
    private(set) var isChanging = false

    func refresh() async {
        guard !isChanging else { return }
        current = AppIcon.current
        guard UIApplication.shared.alternateIconName == AppIcon.legacyPurpleAlternateName else { return }
        do {
            try await select(.purple)
        } catch {
            logger.error("Failed to migrate the legacy Purple app icon: \(error.localizedDescription, privacy: .public)")
        }
    }

    func select(_ icon: AppIcon) async throws {
        guard !isChanging, UIApplication.shared.supportsAlternateIcons,
              UIApplication.shared.alternateIconName != icon.alternateName else { return }
        isChanging = true
        defer { isChanging = false }
        try await UIApplication.shared.setAlternateIconName(icon.alternateName)
        current = icon
    }
}

struct AppIconSettings: View {
    let selection: AppIconSelection
    let isPreview: Bool
    @State private var failed = false

    var body: some View {
        List {
            ForEach(AppIcon.allCases) { icon in
                Button {
                    Task { await select(icon) }
                } label: {
                    HStack(spacing: 14) {
                        Image(icon.preview)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityHidden(true)
                        Text(icon.label)
                            .foregroundStyle(.primary)
                        Spacer()
                        if selection.current == icon {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isPreview || selection.isChanging || !UIApplication.shared.supportsAlternateIcons)
                .accessibilityAddTraits(selection.current == icon ? .isSelected : [])
                .accessibilityIdentifier("app-icon-" + icon.id)
                .ledgerRow()
            }
            if isPreview {
                Text("app-icon.demo.hint")
                    .ledgerSecondary()
                    .ledgerRow()
            } else if !UIApplication.shared.supportsAlternateIcons {
                Text("app-icon.unavailable")
                    .ledgerSecondary()
                    .ledgerRow()
            }
        }
        .ledgerForm()
        .navigationTitle("app-icon.title")
        .alert("app-icon.error.title", isPresented: $failed) {
            Button("ok", role: .cancel) {}
        } message: {
            Text("app-icon.error.message")
        }
    }

    private func select(_ icon: AppIcon) async {
        guard !isPreview else { return }
        do {
            try await selection.select(icon)
        } catch {
            failed = true
        }
    }
}
