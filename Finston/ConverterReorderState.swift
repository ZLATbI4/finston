import SwiftUI

@MainActor @Observable
final class ConverterReorderState {
    private(set) var code: String?
    private(set) var translation: CGFloat = 0
    private(set) var target: String?
    @ObservationIgnored var rowFrames: [String: CGRect] = [:]
    @ObservationIgnored var viewport: CGRect = .null

    func track(code: String, translation: CGFloat, target: String?) {
        self.code = code
        self.translation = translation
        self.target = target
    }

    func returnToOrigin() {
        translation = 0
        target = nil
    }

    func finish() {
        code = nil
        returnToOrigin()
    }
}
