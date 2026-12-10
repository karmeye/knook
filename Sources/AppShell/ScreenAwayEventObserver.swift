import AppKit
import Core
import Foundation

@MainActor
final class ScreenAwayEventObserver {
    private enum Event {
        case screenSaverStarted
        case screenSaverStopped
        case screenLocked
        case screenUnlocked
    }

    private let center = DistributedNotificationCenter.default()
    private let pauseProvider: ScreenAwayPauseConditionProvider
    private var observers: [NSObjectProtocol] = []
    private var isScreenSaverActive = false
    private var isScreenLocked = false

    init(pauseProvider: ScreenAwayPauseConditionProvider) {
        self.pauseProvider = pauseProvider

        observe("com.apple.screensaver.didstart", event: .screenSaverStarted)
        observe("com.apple.screensaver.didstop", event: .screenSaverStopped)
        observe("com.apple.screenIsLocked", event: .screenLocked)
        observe("com.apple.screenIsUnlocked", event: .screenUnlocked)
    }

    isolated deinit {
        observers.forEach(center.removeObserver)
    }

    private func observe(_ name: String, event: Event) {
        let observer = center.addObserver(
            forName: Notification.Name(name),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handle(event)
            }
        }
        observers.append(observer)
    }

    private func handle(_ event: Event) {
        switch event {
        case .screenSaverStarted:
            isScreenSaverActive = true
        case .screenSaverStopped:
            isScreenSaverActive = false
        case .screenLocked:
            isScreenLocked = true
        case .screenUnlocked:
            isScreenLocked = false
        }

        pauseProvider.setAway(isScreenSaverActive || isScreenLocked)
    }
}
