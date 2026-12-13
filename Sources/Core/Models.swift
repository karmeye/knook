import Foundation

public enum BreakKind: String, Codable, CaseIterable, Sendable {
    case micro
    case long

    public var title: String {
        switch self {
        case .micro:
            "Short Break"
        case .long:
            "Long Break"
        }
    }
}

public enum SkipPolicy: String, Codable, CaseIterable, Sendable, Identifiable {
    case casual
    case balanced
    case hardcore

    public var id: String { rawValue }

    public var buttonDelay: TimeInterval {
        switch self {
        case .casual:
            0
        case .balanced:
            8
        case .hardcore:
            .infinity
        }
    }

    public var title: String {
        rawValue.capitalized
    }
}

public struct BreakSound: Codable, Hashable, Sendable, Identifiable {
    public let name: String

    public var id: String { name }

    public init(name: String) {
        self.name = name
    }

    public static let none = BreakSound(name: "none")
    public static let submarine = BreakSound(name: "Submarine")
    public static let glass = BreakSound(name: "Glass")
    public static let hero = BreakSound(name: "Hero")

    public var title: String {
        name == Self.none.name ? "None" : name
    }

    public static let available: [BreakSound] = makeAvailable()

    private static let prioritized: [BreakSound] = [.submarine, .glass, .hero]

    public static func resolved(_ sound: BreakSound) -> BreakSound {
        available.contains(sound) ? sound : .none
    }

    private static func makeAvailable() -> [BreakSound] {
        let scanned = systemSoundNames()
        let installed = scanned.isEmpty ? prioritized.map(\.name) : scanned
        let prioritizedInstalled = prioritized.filter { installed.contains($0.name) }
        let rest = installed
            .filter { name in !prioritized.contains { $0.name == name } }
            .sorted()
        return [.none] + (prioritizedInstalled.map(\.name) + rest).map(BreakSound.init(name:))
    }

    private static func systemSoundNames() -> [String] {
        guard let systemLibrary = FileManager.default.urls(for: .libraryDirectory, in: .systemDomainMask).first else {
            return []
        }
        let soundsDirectory = systemLibrary.appendingPathComponent("Sounds")
        guard let files = try? FileManager.default.contentsOfDirectory(at: soundsDirectory, includingPropertiesForKeys: nil) else {
            return []
        }
        return files.compactMap { url in
            guard ["aiff", "aif", "wav"].contains(url.pathExtension.lowercased()) else { return nil }
            return url.deletingPathExtension().lastPathComponent
        }
    }
}

public enum BreakBackgroundStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case dawn
    case ocean
    case moss
    case graphite

    public var id: String { rawValue }
}

public enum BreakHintLeadTime: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case never
    case fiveSeconds
    case tenSeconds
    case thirtySeconds
    case oneMinute

    public var id: String { rawValue }

    public var seconds: TimeInterval? {
        switch self {
        case .never: nil
        case .fiveSeconds: 5
        case .tenSeconds: 10
        case .thirtySeconds: 30
        case .oneMinute: 60
        }
    }

    public var shortTitle: String {
        switch self {
        case .never: "Never"
        case .fiveSeconds: "5s"
        case .tenSeconds: "10s"
        case .thirtySeconds: "30s"
        case .oneMinute: "1 min"
        }
    }
}

public struct OfficeHoursRule: Codable, Hashable, Sendable, Identifiable {
    public var weekday: Int
    public var startMinutes: Int
    public var endMinutes: Int
    public var isEnabled: Bool

    public init(weekday: Int, startMinutes: Int, endMinutes: Int, isEnabled: Bool = true) {
        self.weekday = weekday
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
        self.isEnabled = isEnabled
    }

    public var id: String {
        "\(weekday)-\(startMinutes)-\(endMinutes)"
    }
}

public struct BreakSettings: Codable, Hashable, Sendable {
    public var workInterval: TimeInterval
    public var microBreakDuration: TimeInterval
    public var longBreakDuration: TimeInterval
    public var longBreakCadence: Int
    public var longBreaksEnabled: Bool
    public var allowEarlyEnd: Bool
    public var skipPolicy: SkipPolicy
    public var customMessages: [String]
    public var selectedSound: BreakSound
    public var selectedEndSound: BreakSound
    public var backgroundStyle: BreakBackgroundStyle
    public var manualBreakDismissal: Bool
    public var hintLeadTime: BreakHintLeadTime

    public init(
        workInterval: TimeInterval,
        microBreakDuration: TimeInterval,
        longBreakDuration: TimeInterval,
        longBreakCadence: Int,
        longBreaksEnabled: Bool,
        allowEarlyEnd: Bool,
        skipPolicy: SkipPolicy,
        customMessages: [String],
        selectedSound: BreakSound,
        selectedEndSound: BreakSound = .none,
        backgroundStyle: BreakBackgroundStyle,
        manualBreakDismissal: Bool = false,
        hintLeadTime: BreakHintLeadTime = .never
    ) {
        self.workInterval = workInterval
        self.microBreakDuration = microBreakDuration
        self.longBreakDuration = longBreakDuration
        self.longBreakCadence = longBreakCadence
        self.longBreaksEnabled = longBreaksEnabled
        self.allowEarlyEnd = allowEarlyEnd
        self.skipPolicy = skipPolicy
        self.customMessages = customMessages
        self.selectedSound = selectedSound
        self.selectedEndSound = selectedEndSound
        self.backgroundStyle = backgroundStyle
        self.manualBreakDismissal = manualBreakDismissal
        self.hintLeadTime = hintLeadTime
    }

    public static let `default` = BreakSettings(
        workInterval: 20 * 60,
        microBreakDuration: 20,
        longBreakDuration: 5 * 60,
        longBreakCadence: 3,
        longBreaksEnabled: true,
        allowEarlyEnd: true,
        skipPolicy: .balanced,
        customMessages: [
            "Look across the room and relax your focus.",
            "Drop your shoulders and unclench your jaw.",
            "Blink slowly a few times and take a breath.",
        ],
        selectedSound: .submarine,
        backgroundStyle: .dawn
    )

}

public struct ScheduleSettings: Codable, Hashable, Sendable {
    public var idleResetThreshold: TimeInterval
    public var idleResetEnabled: Bool
    public var workHoursLearningEnabled: Bool
    public var officeHours: [OfficeHoursRule]
    public var launchAtLogin: Bool

    public init(
        idleResetThreshold: TimeInterval,
        idleResetEnabled: Bool = false,
        workHoursLearningEnabled: Bool = false,
        officeHours: [OfficeHoursRule],
        launchAtLogin: Bool
    ) {
        self.idleResetThreshold = idleResetThreshold
        self.idleResetEnabled = idleResetEnabled
        self.workHoursLearningEnabled = workHoursLearningEnabled
        self.officeHours = officeHours
        self.launchAtLogin = launchAtLogin
    }

    public static let `default` = ScheduleSettings(
        idleResetThreshold: 5 * 60,
        idleResetEnabled: false,
        workHoursLearningEnabled: false,
        officeHours: [],
        launchAtLogin: true
    )

    public func isWithinOfficeHours(_ date: Date, calendar: Calendar = .current) -> Bool {
        let rules = officeHours.filter(\.isEnabled)
        guard !rules.isEmpty else { return true }

        let weekday = calendar.component(.weekday, from: date)
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)

        return rules.contains { rule in
            rule.weekday == weekday && minutes >= rule.startMinutes && minutes < rule.endMinutes
        }
    }
}

public struct SmartPauseSettings: Codable, Hashable, Sendable {
    public var pauseDuringFullscreenFocus: Bool
    public var pauseDuringMicrophoneActive: Bool

    public init(pauseDuringFullscreenFocus: Bool, pauseDuringMicrophoneActive: Bool = true) {
        self.pauseDuringFullscreenFocus = pauseDuringFullscreenFocus
        self.pauseDuringMicrophoneActive = pauseDuringMicrophoneActive
    }

    public static let `default` = SmartPauseSettings(
        pauseDuringFullscreenFocus: true,
        pauseDuringMicrophoneActive: true
    )
}

public enum WellnessReminderKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case posture
    case blink

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .posture:
            "Posture Check"
        case .blink:
            "Blink Reminder"
        }
    }

    public var body: String {
        switch self {
        case .posture:
            "Sit tall, relax your shoulders, and let your neck reset."
        case .blink:
            "Blink slowly a few times and soften your focus for a moment."
        }
    }
}

public enum WellnessDeliveryStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case panel
    case notification

    public var id: String { rawValue }
}

public enum WellnessPanelDuration: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case fiveSeconds
    case tenSeconds
    case fifteenSeconds
    case thirtySeconds
    case oneMinute
    case untilClicked

    public var id: String { rawValue }

    public var seconds: TimeInterval? {
        switch self {
        case .fiveSeconds: 5
        case .tenSeconds: 10
        case .fifteenSeconds: 15
        case .thirtySeconds: 30
        case .oneMinute: 60
        case .untilClicked: nil
        }
    }

    public var title: String {
        switch self {
        case .fiveSeconds: "5 seconds"
        case .tenSeconds: "10 seconds"
        case .fifteenSeconds: "15 seconds"
        case .thirtySeconds: "30 seconds"
        case .oneMinute: "1 minute"
        case .untilClicked: "Until clicked"
        }
    }
}

public struct WellnessReminderConfig: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var interval: TimeInterval
    public var deliveryStyle: WellnessDeliveryStyle

    public init(isEnabled: Bool, interval: TimeInterval, deliveryStyle: WellnessDeliveryStyle) {
        self.isEnabled = isEnabled
        self.interval = interval
        self.deliveryStyle = deliveryStyle
    }
}

public struct WellnessSettings: Codable, Hashable, Sendable {
    public var posture: WellnessReminderConfig
    public var blink: WellnessReminderConfig
    public var panelDuration: WellnessPanelDuration

    public init(
        posture: WellnessReminderConfig,
        blink: WellnessReminderConfig,
        panelDuration: WellnessPanelDuration = .fiveSeconds
    ) {
        self.posture = posture
        self.blink = blink
        self.panelDuration = panelDuration
    }

    public static let `default` = WellnessSettings(
        posture: WellnessReminderConfig(isEnabled: true, interval: 30 * 60, deliveryStyle: .panel),
        blink: WellnessReminderConfig(isEnabled: true, interval: 10 * 60, deliveryStyle: .panel)
    )

    public static let migratedDefault = WellnessSettings(
        posture: WellnessReminderConfig(isEnabled: false, interval: 30 * 60, deliveryStyle: .panel),
        blink: WellnessReminderConfig(isEnabled: false, interval: 10 * 60, deliveryStyle: .panel)
    )

    enum CodingKeys: String, CodingKey {
        case posture
        case blink
        case panelDuration
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            posture: try container.decode(WellnessReminderConfig.self, forKey: .posture),
            blink: try container.decode(WellnessReminderConfig.self, forKey: .blink),
            panelDuration: try container.decodeIfPresent(WellnessPanelDuration.self, forKey: .panelDuration) ?? .fiveSeconds
        )
    }
}

public struct WellnessContext: Sendable {
    public var isOnboardingComplete: Bool
    public var isPaused: Bool
    public var activeBreak: BreakSession?
    public var idleSeconds: TimeInterval
    public var isWithinOfficeHours: Bool
    public var now: Date

    public init(
        isOnboardingComplete: Bool,
        isPaused: Bool,
        activeBreak: BreakSession?,
        idleSeconds: TimeInterval,
        isWithinOfficeHours: Bool,
        now: Date
    ) {
        self.isOnboardingComplete = isOnboardingComplete
        self.isPaused = isPaused
        self.activeBreak = activeBreak
        self.idleSeconds = idleSeconds
        self.isWithinOfficeHours = isWithinOfficeHours
        self.now = now
    }
}

public struct WellnessReminderEvent: Sendable, Identifiable, Hashable {
    public let id = UUID()
    public var kind: WellnessReminderKind
    public var title: String
    public var body: String
    public var deliveryStyle: WellnessDeliveryStyle
    public var panelDuration: WellnessPanelDuration
    public var scheduledAt: Date

    public init(
        kind: WellnessReminderKind,
        title: String,
        body: String,
        deliveryStyle: WellnessDeliveryStyle,
        panelDuration: WellnessPanelDuration = .fiveSeconds,
        scheduledAt: Date
    ) {
        self.kind = kind
        self.title = title
        self.body = body
        self.deliveryStyle = deliveryStyle
        self.panelDuration = panelDuration
        self.scheduledAt = scheduledAt
    }
}

public enum OnboardingPreset: String, CaseIterable, Sendable {
    case eyeCare
    case deepWork
    case standingDesk

    public var title: String {
        switch self {
        case .eyeCare: "Eye care"
        case .deepWork: "Deep work"
        case .standingDesk: "Standing desk"
        }
    }

    public var description: String {
        switch self {
        case .eyeCare: "20-20-20 rule. Every 20 minutes, look away for 20 seconds."
        case .deepWork: "50 minutes of focus, then a 10-minute break."
        case .standingDesk: "Move every 30 minutes with a 5-minute break."
        }
    }

    public var subtitle: String {
        switch self {
        case .eyeCare: "20 min work, 20 sec break"
        case .deepWork: "50 min work, 10 min break"
        case .standingDesk: "30 min work, 5 min break"
        }
    }

    public var systemImage: String {
        switch self {
        case .eyeCare: "eye"
        case .deepWork: "brain.head.profile"
        case .standingDesk: "figure.stand"
        }
    }

    public func applyTo(_ settings: inout BreakSettings) {
        switch self {
        case .eyeCare:
            settings.workInterval = 20 * 60
            settings.microBreakDuration = 20
            settings.longBreakDuration = 5 * 60
            settings.longBreaksEnabled = true
            settings.longBreakCadence = 3
        case .deepWork:
            settings.workInterval = 50 * 60
            settings.microBreakDuration = 10 * 60
            settings.longBreaksEnabled = false
        case .standingDesk:
            settings.workInterval = 30 * 60
            settings.microBreakDuration = 5 * 60
            settings.longBreaksEnabled = false
        }
    }
}

public struct OnboardingState: Codable, Hashable, Sendable {
    public var hasCompletedStarterSetup: Bool
    public var completedAt: Date?
    public var lastCompletedVersion: Int?

    public init(hasCompletedStarterSetup: Bool, completedAt: Date? = nil, lastCompletedVersion: Int? = nil) {
        self.hasCompletedStarterSetup = hasCompletedStarterSetup
        self.completedAt = completedAt
        self.lastCompletedVersion = lastCompletedVersion
    }

    public static let `default` = OnboardingState(hasCompletedStarterSetup: false)
}

public enum HintKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case firstBreak

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .firstBreak:
            "Skip or postpone"
        }
    }

    public var body: String {
        switch self {
        case .firstBreak:
            "If you need a little more time, you can postpone this break."
        }
    }

    public var symbolName: String {
        switch self {
        case .firstBreak:
            "pause.circle"
        }
    }
}

public enum HintDeliveryStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case panel

    public var id: String { rawValue }
}

public struct HintEvent: Sendable, Identifiable, Hashable {
    public let id = UUID()
    public var kind: HintKind
    public var title: String
    public var body: String
    public var delivery: HintDeliveryStyle

    public init(kind: HintKind, title: String, body: String, delivery: HintDeliveryStyle) {
        self.kind = kind
        self.title = title
        self.body = body
        self.delivery = delivery
    }
}

public struct ContextualEducationState: Codable, Hashable, Sendable {
    public var hasSeenFirstBreakHint: Bool

    public init(hasSeenFirstBreakHint: Bool) {
        self.hasSeenFirstBreakHint = hasSeenFirstBreakHint
    }

    public static let `default` = ContextualEducationState(
        hasSeenFirstBreakHint: false
    )

}

public struct AppSettings: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 6

    public var schemaVersion: Int
    public var breakSettings: BreakSettings
    public var scheduleSettings: ScheduleSettings
    public var smartPauseSettings: SmartPauseSettings
    public var wellnessSettings: WellnessSettings
    public var onboardingState: OnboardingState
    public var contextualEducationState: ContextualEducationState

    public init(
        schemaVersion: Int = AppSettings.currentSchemaVersion,
        breakSettings: BreakSettings,
        scheduleSettings: ScheduleSettings,
        smartPauseSettings: SmartPauseSettings,
        wellnessSettings: WellnessSettings,
        onboardingState: OnboardingState,
        contextualEducationState: ContextualEducationState
    ) {
        self.schemaVersion = schemaVersion
        self.breakSettings = breakSettings
        self.scheduleSettings = scheduleSettings
        self.smartPauseSettings = smartPauseSettings
        self.wellnessSettings = wellnessSettings
        self.onboardingState = onboardingState
        self.contextualEducationState = contextualEducationState
    }

    public static let `default` = AppSettings(
        breakSettings: .default,
        scheduleSettings: .default,
        smartPauseSettings: .default,
        wellnessSettings: .default,
        onboardingState: .default,
        contextualEducationState: .default
    )

}

public struct BreakSession: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var kind: BreakKind
    public var startedAt: Date
    public var scheduledEnd: Date
    public var message: String
    public var backgroundStyle: BreakBackgroundStyle
    public var skipAvailableAfter: Date?

    public init(
        id: UUID = UUID(),
        kind: BreakKind,
        startedAt: Date,
        scheduledEnd: Date,
        message: String,
        backgroundStyle: BreakBackgroundStyle,
        skipAvailableAfter: Date?
    ) {
        self.id = id
        self.kind = kind
        self.startedAt = startedAt
        self.scheduledEnd = scheduledEnd
        self.message = message
        self.backgroundStyle = backgroundStyle
        self.skipAvailableAfter = skipAvailableAfter
    }
}

public struct AppState: Sendable {
    public var now: Date
    public var nextBreakDate: Date?
    public var activeBreak: BreakSession?
    public var isPaused: Bool
    public var pauseReason: String?
    public var statusText: String
    public var breakNeedsDismissal: Bool

    public init(
        now: Date,
        nextBreakDate: Date?,
        activeBreak: BreakSession?,
        isPaused: Bool,
        pauseReason: String?,
        statusText: String,
        breakNeedsDismissal: Bool = false
    ) {
        self.now = now
        self.nextBreakDate = nextBreakDate
        self.activeBreak = activeBreak
        self.isPaused = isPaused
        self.pauseReason = pauseReason
        self.statusText = statusText
        self.breakNeedsDismissal = breakNeedsDismissal
    }
}

public extension TimeInterval {
    var countdownString: String {
        let total = max(Int(ceil(self)), 0)
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var clockString: String {
        countdownString
    }
}

// MARK: - Break Stats

public struct DailyBreakRecord: Codable, Hashable, Sendable {
    public var date: String
    public var microBreakCount: Int
    public var longBreakCount: Int

    public var totalCount: Int { microBreakCount + longBreakCount }

    public init(date: String, microBreakCount: Int = 0, longBreakCount: Int = 0) {
        self.date = date
        self.microBreakCount = microBreakCount
        self.longBreakCount = longBreakCount
    }
}

public struct BreakStatsData: Codable, Hashable, Sendable {
    public var dailyRecords: [DailyBreakRecord]
    public var currentStreak: Int
    public var longestStreak: Int
    public var lastBreakDate: String?

    public init(
        dailyRecords: [DailyBreakRecord] = [],
        currentStreak: Int = 0,
        longestStreak: Int = 0,
        lastBreakDate: String? = nil
    ) {
        self.dailyRecords = dailyRecords
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.lastBreakDate = lastBreakDate
    }

    public static let empty = BreakStatsData()

    public func todayCount(on date: Date = Date()) -> Int {
        let key = Self.dateKey(for: date)
        return dailyRecords.first { $0.date == key }?.totalCount ?? 0
    }

    public static func dateKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = .current
        return formatter.string(from: date)
    }
}

// MARK: - Activity Log

public struct WeekdayActivityLog: Codable, Hashable, Sendable {
    public var weekday: Int
    public var activeHours: Set<Int>
    public var sampleCount: Int

    public init(weekday: Int, activeHours: Set<Int> = [], sampleCount: Int = 0) {
        self.weekday = weekday
        self.activeHours = activeHours
        self.sampleCount = sampleCount
    }
}

public struct ActivityLogData: Codable, Hashable, Sendable {
    public var weekdayLogs: [WeekdayActivityLog]
    public var lastRecordedDate: String?

    public init(weekdayLogs: [WeekdayActivityLog] = [], lastRecordedDate: String? = nil) {
        self.weekdayLogs = weekdayLogs
        self.lastRecordedDate = lastRecordedDate
    }

    public static let empty = ActivityLogData()
}
