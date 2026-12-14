import SwiftUI
import UIKit

// A recognizer on the list's native scroll view lets a vertical pan take over
// immediately when movement exceeds the long press's allowable distance.
struct ConverterReorderInteraction: UIViewRepresentable {
    let enabled: Bool
    let action: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        let coordinator = context.coordinator
        view.mounted = { [weak view, weak coordinator] in
            guard let view else { return }
            coordinator?.attach(from: view)
        }
        return view
    }

    func updateUIView(_ view: AttachmentView, context: Context) {
        context.coordinator.configuration = self
        if context.coordinator.press.isEnabled != enabled {
            context.coordinator.press.isEnabled = enabled
        }
    }

    static func dismantleUIView(_ view: AttachmentView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class AttachmentView: UIView {
        var mounted: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            mounted?()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            mounted?()
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var configuration: ConverterReorderInteraction
        let press = UILongPressGestureRecognizer()
        private weak var attachment: UIView?
        private var start: CGFloat = 0

        init(_ configuration: ConverterReorderInteraction) {
            self.configuration = configuration
            super.init()
            press.minimumPressDuration = 0.35
            press.isEnabled = configuration.enabled
            press.delegate = self
            press.addTarget(self, action: #selector(recognized(_:)))
        }

        func attach(from view: UIView) {
            guard view.window != nil else {
                detach()
                return
            }
            attachment = view
            var ancestor = view.superview
            while let candidate = ancestor {
                if let scroll = candidate as? UIScrollView {
                    if press.view !== scroll {
                        press.view?.removeGestureRecognizer(press)
                        scroll.addGestureRecognizer(press)
                    }
                    return
                }
                ancestor = candidate.superview
            }
        }

        func detach() {
            press.view?.removeGestureRecognizer(press)
            attachment = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard configuration.enabled, let attachment else { return false }
            return attachment.bounds.contains(touch.location(in: attachment))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            (press.view as? UIScrollView)?.panGestureRecognizer === other
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            (press.view as? UIScrollView)?.panGestureRecognizer !== other
        }

        @objc private func recognized(_ press: UILongPressGestureRecognizer) {
            let position = press.location(in: attachment).y
            if press.state == .began { start = position }
            configuration.action(press.state, position, position - start)
        }
    }
}
