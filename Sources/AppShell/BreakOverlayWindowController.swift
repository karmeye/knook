import AppKit
import Core
import SwiftUI

@MainActor
final class BreakOverlayWindowController {
    private var window: NSWindow?
    private var isDismissing = false
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    func show(session: BreakSession) {
        if isDismissing, let window {
            OverlayWindowHelper.cancelAnimations(on: window)
            window.orderOut(nil)
        }
        isDismissing = false
        let window = window ?? OverlayWindowHelper.makeFullscreenWindow()
        self.window = window
        OverlayWindowHelper.presentOverlay(
            in: window,
            rootView: BreakOverlayView(model: model, session: session),
            fadeDuration: 0.5,
            timingFunction: .easeOut
        )
    }

    func hide(completion: @escaping @MainActor () -> Void = {}) {
        guard let window else {
            completion()
            return
        }
        guard !isDismissing else { return }
        isDismissing = true
        window.ignoresMouseEvents = true
        window.makeFirstResponder(nil)
        window.resignKey()
        OverlayWindowHelper.dismissOverlay(window) { [weak self] in
            guard let self, self.window === window else { return }
            window.contentView = nil
            self.window = nil
            completion()
        }
    }

    var isVisible: Bool {
        window?.isVisible == true
    }
}
