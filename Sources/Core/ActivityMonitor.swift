import AppKit
import Foundation

public protocol ActivityMonitoring: Sendable {
    var idleSeconds: TimeInterval { get }
}

public final class ActivityMonitor: ActivityMonitoring, @unchecked Sendable {
    private let anyInputEventType = CGEventType(rawValue: UInt32.max)!

    public init() {}

    public var idleSeconds: TimeInterval {
        CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: anyInputEventType
        )
    }
}

public extension Notification.Name {
    static let knookSystemWillSleep = NSWorkspace.willSleepNotification
    static let knookSystemDidWake = NSWorkspace.didWakeNotification
}
