import AppKit
import Foundation

public protocol ActivityMonitoring: Sendable {
    var isEnabled: Bool { get set }
    var idleSeconds: TimeInterval { get }
}

public final class ActivityMonitor: ActivityMonitoring, @unchecked Sendable {
    private let anyInputEventType = CGEventType(rawValue: UInt32.max)!
    private let lock = NSLock()
    private var enabled = true

    public var isEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return enabled
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            enabled = newValue
        }
    }

    public init() {}

    public var idleSeconds: TimeInterval {
        guard isEnabled else { return 0 }
        return CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: anyInputEventType
        )
    }
}

public extension Notification.Name {
    static let knookSystemWillSleep = NSWorkspace.willSleepNotification
    static let knookSystemDidWake = NSWorkspace.didWakeNotification
}
