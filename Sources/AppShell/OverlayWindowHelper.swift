import AppKit
import SwiftUI

extension Notification.Name {
    static let overlayWindowDidBecomeKey = Notification.Name("knook.overlayWindowDidBecomeKey")
}

private final class KeyableOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// The screen containing the mouse cursor, falling back to the main screen.
var activeScreen: NSScreen {
    let mouseLocation = NSEvent.mouseLocation
    return NSScreen.screens.first { $0.frame.contains(mouseLocation) }
        ?? NSScreen.main
        ?? NSScreen.screens.first
        ?? NSScreen()
}

@MainActor
enum OverlayWindowHelper {
    private static var dismissGeneration: UInt64 = 0
    private static var pendingActivationWindow: NSWindow?

    static func activatePendingWindow() {
        guard NSApp.isActive, let window = pendingActivationWindow, window.isVisible else { return }

        window.makeKeyAndOrderFront(nil)
        guard window.isKeyWindow else { return }

        pendingActivationWindow = nil
        NotificationCenter.default.post(name: .overlayWindowDidBecomeKey, object: window)
    }

    static func makeFullscreenWindow() -> NSWindow {
        let window = KeyableOverlayWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return window
    }

    /// Cancel any in-flight alpha animations and snap to zero immediately.
    static func cancelAnimations(on window: NSWindow) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            window.animator().alphaValue = 0
        }
        window.alphaValue = 0
        // Stop all Core Animation animations so they don't continue running on a window that is about to be reused or torn down.
        window.contentView?.layer?.removeAllAnimations()
    }

    static func presentOverlay<Content: View>(
        in window: NSWindow,
        rootView: Content,
        fadeDuration: TimeInterval = 0.5,
        timingFunction: CAMediaTimingFunctionName = .easeOut
    ) {
        dismissGeneration &+= 1
        cancelAnimations(on: window)

        let screenFrame = activeScreen.frame
        window.setFrame(screenFrame, display: true)

        let contentFrame = NSRect(origin: .zero, size: screenFrame.size)
        let blurView = NSVisualEffectView(frame: contentFrame)
        blurView.blendingMode = .behindWindow
        blurView.material = .hudWindow
        blurView.state = .active
        blurView.appearance = NSAppearance(named: .darkAqua)
        blurView.autoresizingMask = [.width, .height]

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = contentFrame
        hostingView.autoresizingMask = [.width, .height]

        blurView.addSubview(hostingView)
        window.contentView = blurView
        window.alphaValue = 0
        window.ignoresMouseEvents = false
        pendingActivationWindow = window
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        if NSApp.isActive {
            activatePendingWindow()
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: timingFunction)
            window.animator().alphaValue = 1
        }
    }

    static func dismissOverlay(
        _ window: NSWindow,
        fadeDuration: TimeInterval = 0.4,
        completion: @escaping @MainActor () -> Void = {}
    ) {
        if pendingActivationWindow === window {
            pendingActivationWindow = nil
        }
        let generation = dismissGeneration
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                guard generation == dismissGeneration else { return }
                window.orderOut(nil)
                completion()
            }
        })
    }
}
