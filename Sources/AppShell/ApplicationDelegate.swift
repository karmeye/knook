import AppKit
@preconcurrency import Combine
import SwiftUI

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let model: AppModel

    private var statusItem: NSStatusItem!
    private var popover: NSPopover?
    private var cancellables = Set<AnyCancellable>()
    private var statusItemOcclusionObserver: NSObjectProtocol?
    private var eventMonitor: Any?
    private var lastCloseDate: Date = .distantPast
    private var latestMenuBarContent: MenuBarLabelContent?
    private var lastMenuBarContent: MenuBarLabelContent?

    override init() {
        self.model = AppModel()
        super.init()
    }

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        _ = NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        OverlayWindowHelper.activatePendingWindow()
    }

    // Keep SwiftUI from reopening the empty Settings scene when Knook is reopened.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.configureAppIcon()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp])
        }

        if let statusItemWindow = statusItem.button?.window {
            statusItemOcclusionObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: statusItemWindow,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.model.setStatusItemVisible(self.isStatusItemVisible)
                    self.renderLatestMenuBarContent()
                }
            }
        }
        model.setStatusItemVisible(isStatusItemVisible)

        model.$appState
            .combineLatest(model.$launchPhase)
            .sink { [weak self] appState, launchPhase in
                let content = MenuBarLabelFormatter.content(
                    launchPhase: launchPhase,
                    state: appState
                )
                self?.updateStatusBarButton(content: content)
            }
            .store(in: &cancellables)

        model.handleAppDidFinishLaunching()
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }

        if Date().timeIntervalSince(lastCloseDate) < 0.25 { return }

        if popover?.isShown ?? false {
            closePopover()
        } else {
            openPopover(relativeTo: button)
        }
    }

    private func makePopover() -> NSPopover {
        let pop = NSPopover()
        pop.behavior = .applicationDefined
        pop.animates = false
        pop.delegate = self
        pop.contentViewController = NSHostingController(
            rootView: PopoverContentView(
                model: model,
                dismiss: { [weak self] in self?.closePopover() }
            )
        )
        return pop
    }

    private func openPopover(relativeTo button: NSStatusBarButton) {
        if popover == nil {
            popover = makePopover()
        }
        guard let popover else { return }
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        popover.contentViewController?.view.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        model.setPopoverVisible(true)
        installEventMonitor()
    }

    private func closePopover() {
        guard let popover else {
            model.setPopoverVisible(false)
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        }
        model.setPopoverVisible(false)
        lastCloseDate = Date()
        removeEventMonitor()
        self.popover = nil
    }

    func popoverDidClose(_ notification: Notification) {
        model.setPopoverVisible(false)
    }

    private func installEventMonitor() {
        removeEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return }
            if let button = self.statusItem.button,
               let buttonWindow = button.window
            {
                let localRect = button.convert(button.bounds, to: nil)
                let screenRect = buttonWindow.convertToScreen(localRect)
                let clickScreenPoint: NSPoint
                if let eventWindow = event.window {
                    clickScreenPoint = eventWindow.convertToScreen(
                        NSRect(origin: event.locationInWindow, size: .zero)
                    ).origin
                } else {
                    clickScreenPoint = event.locationInWindow
                }
                if screenRect.contains(clickScreenPoint) { return }
            }
            self.closePopover()
        }
    }

    private func removeEventMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private func updateStatusBarButton(content: MenuBarLabelContent) {
        latestMenuBarContent = content
        renderLatestMenuBarContent()
    }

    private func renderLatestMenuBarContent() {
        guard isStatusItemVisible,
              let button = statusItem.button,
              let content = latestMenuBarContent
        else {
            return
        }
        guard content != lastMenuBarContent else { return }
        defer { lastMenuBarContent = content }

        let symbolImage = NSImage(
            systemSymbolName: content.symbolName,
            accessibilityDescription: content.accessibilityLabel
        )
        symbolImage?.isTemplate = true
        button.image = symbolImage
        if let countdown = content.countdownText {
            button.imagePosition = .imageLeading
            button.alignment = .left
            let font = NSFont.monospacedDigitSystemFont(
                ofSize: NSFont.systemFontSize,
                weight: .regular
            )
            button.attributedTitle = NSAttributedString(
                string: countdown,
                attributes: [.font: font]
            )
        } else {
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
        }
    }

    private var isStatusItemVisible: Bool {
        guard statusItem.isVisible,
              let window = statusItem.button?.window
        else {
            return false
        }

        return window.isVisible && window.occlusionState.contains(.visible)
    }

    static func configureAppIcon(bundleURL: URL = Bundle.main.bundleURL) {
        guard shouldApplyRuntimeIcon(bundleURL: bundleURL),
              let iconURL = resourceBundle.url(forResource: "AppIcon", withExtension: "png"),
              let iconImage = NSImage(contentsOf: iconURL)
        else {
            return
        }

        iconImage.size = NSSize(width: 128, height: 128)
        NSApplication.shared.applicationIconImage = iconImage
    }

    nonisolated static func shouldApplyRuntimeIcon(bundleURL: URL) -> Bool {
        bundleURL.pathExtension != "app"
    }

    private static var resourceBundle: Bundle {
        #if SWIFT_PACKAGE
        Bundle.module
        #else
        Bundle.main
        #endif
    }
}
