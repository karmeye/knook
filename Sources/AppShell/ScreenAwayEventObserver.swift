import AppKit
import Core
import CoreGraphics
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
    var onAwayChange: (@MainActor (Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var isScreenSaverActive = false
    private var isScreenLocked = false

    init(pauseProvider: ScreenAwayPauseConditionProvider) {
        self.pauseProvider = pauseProvider

        observe("com.apple.screensaver.didstart", event: .screenSaverStarted)
        observe("com.apple.screensaver.didstop", event: .screenSaverStopped)
        observe("com.apple.screenIsLocked", event: .screenLocked)
        observe("com.apple.screenIsUnlocked", event: .screenUnlocked)

        // Notifications only report future changes. If the screen is already
        // locked or the saver is already running when Knook starts, sync
        // that state now.
        if Self.isScreenCurrentlyLocked {
            isScreenLocked = true
            pauseProvider.setAway(true)
        } else if Self.isScreenSaverRunning {
            isScreenSaverActive = true
            pauseProvider.setAway(true)
        }
    }

    private static var isScreenCurrentlyLocked: Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any],
              let value = dict["CGSSessionScreenIsLocked"] as? NSNumber
        else { return false }
        return value.boolValue
    }

    private static var isScreenSaverRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.apple.ScreenSaver.Engine"
        }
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

        let isAway = isScreenSaverActive || isScreenLocked
        pauseProvider.setAway(isAway)
        onAwayChange?(isAway)
    }
}
