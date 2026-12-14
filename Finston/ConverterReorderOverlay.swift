import SwiftUI

struct ConverterReorderOverlay<Row: View>: View {
    @Environment(\.ledgerTheme) private var theme
    let state: ConverterReorderState
    let codes: [String]
    @ViewBuilder let row: (String) -> Row

    var body: some View {
        GeometryReader { geometry in
            if let code = state.code, let frame = state.rowFrames[code] {
                let bounds = geometry.frame(in: .global)
                if let target = state.target, target != code,
                   let origin = codes.firstIndex(of: code), let destination = codes.firstIndex(of: target),
                   let targetFrame = state.rowFrames[target] {
                    let edge = destination < origin ? targetFrame.minY : targetFrame.maxY
                    Capsule()
                        .fill(theme.accent)
                        .frame(width: targetFrame.width, height: 3)
                        .position(x: targetFrame.midX - bounds.minX, y: edge - bounds.minY)
                        .zIndex(1)
                }
                row(code)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 16)
                    .frame(width: frame.width, height: frame.height)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(theme.accent.opacity(0.55))
                    }
                    .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
                    .position(x: frame.midX - bounds.minX, y: frame.midY - bounds.minY)
                    .offset(y: state.translation)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
