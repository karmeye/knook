import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var commandWMonitor: Any?

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show(model: AppModel) {
        let window = window ?? makeWindow(model: model)
        self.window = window
        if !isVisible {
            window.center()
        }

        // Temporarily become a regular app so the window can hold focus
        // and appear in the dock / Cmd-Tab switcher.
        NSApp.setActivationPolicy(.regular)
        installCommandWMonitor()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func hide() {
        removeCommandWMonitor()
        window?.orderOut(nil)
        revertToAccessory()
    }

    // MARK: - NSWindowDelegate

    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            removeCommandWMonitor()
            revertToAccessory()
            window = nil
        }
    }

    // MARK: - Private

    private func revertToAccessory() {
        NSApp.setActivationPolicy(.accessory)
    }

    private func installCommandWMonitor() {
        guard commandWMonitor == nil else { return }

        commandWMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "w"
            else {
                return event
            }

            let shouldClose = MainActor.assumeIsolated {
                guard let window = self?.window, window.isKeyWindow else { return false }
                window.performClose(nil)
                return true
            }
            return shouldClose ? nil : event
        }
    }

    private func removeCommandWMonitor() {
        guard let commandWMonitor else { return }
        NSEvent.removeMonitor(commandWMonitor)
        self.commandWMonitor = nil
    }

    private func makeWindow(model: AppModel) -> NSWindow {
        let settingsView = SettingsView(model: model)
        let hostingView = NSHostingView(rootView: settingsView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "knook Settings"
        window.contentView = hostingView
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 680, height: 460)
        window.delegate = self
        return window
    }
}
