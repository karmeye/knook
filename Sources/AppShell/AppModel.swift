import AppKit
@preconcurrency import Combine
import Foundation
import Core
import OSLog
import SwiftUI
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: AppSettings
    @Published var appState: AppState
    @Published var launchPhase: AppLaunchPhase
    @Published var menuBarMode: MenuBarMode
    @Published var onboardingState: OnboardingState
    @Published var settingsError: String?
    @Published var pendingWellnessEvent: WellnessReminderEvent?
    @Published var pendingBreakHintDate: Date?
    @Published var breakStats: BreakStatsData = .empty

    private let scheduler: BreakScheduler
    private let wellnessReminderEngine: WellnessReminderEngine
    private let settingsStore: SettingsStore
    private var activityMonitor: any ActivityMonitoring
    let launchAtLoginController: LaunchAtLoginController
    private let workspaceContextProvider: any WorkspaceContextProviding
    private let fullscreenPauseProvider: FullscreenPauseConditionProvider
    private let microphonePauseProvider: MicrophoneActivePauseConditionProvider
    private let screenAwayPauseProvider: ScreenAwayPauseConditionProvider
    private let injectedWindowCoordinator: (any WindowCoordinator)?
    private let wellnessIntervalOverride: TimeInterval?
    private let breakStatsStore: BreakStatsStore
    let activityLogStore: ActivityLogStore
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "knook", category: "Timer")

    private var tickTimer: (any DispatchSourceTimer)?
    private var wantsTickTimer = false
    private var isScreenAway = false
    private var wakeObserver: NSObjectProtocol?
    private var screenAwayEventObserver: ScreenAwayEventObserver?
    private var hasHandledInitialAppLaunch = false
    private var lastTickDate: Date?
    private var lastIdleSeconds: TimeInterval = 0
    private var wellnessTimerPausedForBreakOverlay = false
    private var announcedBreakHintDate: Date?
    private(set) var latestState: AppState
    private var isStatusItemVisible = true
    private var isPopoverVisible = false

    private lazy var settingsWindowController = SettingsWindowController()
    private lazy var onboardingFlowWindowController = OnboardingFlowWindowController()
    private lazy var breakOverlayController = BreakOverlayWindowController(model: self)
    private lazy var panelController = PanelController<StackPanelID>()
    private lazy var defaultWindowCoordinator = AppWindowCoordinator(
        model: self,
        onboardingFlowController: onboardingFlowWindowController,
        breakOverlayController: breakOverlayController,
        panelController: panelController
    )
    private var windowCoordinator: any WindowCoordinator {
        injectedWindowCoordinator ?? defaultWindowCoordinator
    }

    init(
        settingsStore: SettingsStore = SettingsStore(),
        activityMonitor: any ActivityMonitoring = ActivityMonitor(),
        scheduler: BreakScheduler? = nil,
        launchAtLoginController: LaunchAtLoginController = LaunchAtLoginController(),
        workspaceContextProvider: any WorkspaceContextProviding = WorkspaceContextProvider(),
        windowCoordinator: (any WindowCoordinator)? = nil,
        launchConfiguration: AppLaunchConfiguration = .current,
        startsTimer: Bool = true,
        observesSystemEvents: Bool = true
    ) {
        self.settingsStore = settingsStore
        self.activityMonitor = activityMonitor
        var loadedSettings = (try? settingsStore.load()) ?? .default
        let storedSound = loadedSettings.breakSettings.selectedSound
        let storedEndSound = loadedSettings.breakSettings.selectedEndSound
        loadedSettings.breakSettings.selectedSound = BreakSound.resolved(storedSound)
        loadedSettings.breakSettings.selectedEndSound = BreakSound.resolved(storedEndSound)
        if loadedSettings.breakSettings.selectedSound != storedSound
            || loadedSettings.breakSettings.selectedEndSound != storedEndSound {
            // Persist the resolved sounds before launch overrides are applied,
            // so a sound that is no longer installed is not left in the file.
            try? settingsStore.save(loadedSettings)
        }
        if let work = launchConfiguration.workIntervalOverride {
            loadedSettings.breakSettings.workInterval = work
        }
        if let brk = launchConfiguration.breakDurationOverride {
            loadedSettings.breakSettings.microBreakDuration = brk
        }
        let requiresStarterSetup = Self.requiresStarterSetup(
            settings: loadedSettings,
            launchConfiguration: launchConfiguration
        )
        let scheduler = scheduler ?? BreakScheduler(settings: loadedSettings)
        let fullscreenPauseProvider = FullscreenPauseConditionProvider(
            workspaceContextProvider: workspaceContextProvider
        )
        let screenAwayPauseProvider = ScreenAwayPauseConditionProvider()
        self.scheduler = scheduler
        self.wellnessReminderEngine = WellnessReminderEngine(
            settings: Self.wellnessSettingsForRuntime(
                loadedSettings.wellnessSettings,
                intervalOverride: launchConfiguration.wellnessIntervalOverride
            ),
            idleResetThreshold: loadedSettings.scheduleSettings.idleResetThreshold,
            idleResetEnabled: loadedSettings.scheduleSettings.idleResetEnabled
        )
        self.settings = loadedSettings
        self.onboardingState = loadedSettings.onboardingState
        self.launchPhase = requiresStarterSetup ? .onboarding : .ready
        self.menuBarMode = requiresStarterSetup ? .setup : .active
        self.launchAtLoginController = launchAtLoginController
        self.workspaceContextProvider = workspaceContextProvider
        self.fullscreenPauseProvider = fullscreenPauseProvider
        self.microphonePauseProvider = MicrophoneActivePauseConditionProvider()
        self.screenAwayPauseProvider = screenAwayPauseProvider
        self.injectedWindowCoordinator = windowCoordinator
        self.wellnessIntervalOverride = launchConfiguration.wellnessIntervalOverride
        self.breakStatsStore = BreakStatsStore()
        self.breakStats = BreakStatsStore().load()
        self.activityLogStore = ActivityLogStore()

        scheduler.setPauseProviders(Self.makePauseProviders(
            settings: loadedSettings,
            fullscreenPauseProvider: fullscreenPauseProvider,
            microphonePauseProvider: microphonePauseProvider,
            screenAwayPauseProvider: screenAwayPauseProvider
        ))

        let now = Date()
        let initialState = requiresStarterSetup
            ? Self.setupState(now: now)
            : scheduler.currentState(now: now)
        self.appState = initialState
        self.latestState = initialState
        syncActivityMonitorEnabled()

        if observesSystemEvents {
            self.screenAwayEventObserver = ScreenAwayEventObserver(
                pauseProvider: screenAwayPauseProvider
            )
            self.screenAwayEventObserver?.onAwayChange = { [weak self] isAway in
                self?.setScreenAway(isAway)
            }
            if screenAwayPauseProvider.isPaused(at: Date()) {
                setScreenAway(true)
            }
            self.bindSystemEvents()
        }
        if startsTimer {
            self.startTimer()
        }
    }

    func handleAppDidFinishLaunching(now: Date = Date()) {
        guard !hasHandledInitialAppLaunch else { return }
        hasHandledInitialAppLaunch = true

        if launchPhase == .ready {
            applySettingsSideEffects()
            tick(now: now)
        } else {
            windowCoordinator.show(.onboardingFlow)
        }
    }

    private static func requiresStarterSetup(
        settings: AppSettings,
        launchConfiguration: AppLaunchConfiguration
    ) -> Bool {
        launchConfiguration.forceOnboarding || !settings.onboardingState.hasCompletedStarterSetup
    }

    private static func wellnessSettingsForRuntime(
        _ settings: WellnessSettings,
        intervalOverride: TimeInterval?
    ) -> WellnessSettings {
        guard let intervalOverride else { return settings }
        var runtimeSettings = settings
        runtimeSettings.blink.interval = intervalOverride
        return runtimeSettings
    }

    func tick(now: Date = Date()) {
        defer { scheduleNextTick() }

        guard launchPhase == .ready else {
            let state = Self.setupState(now: now)
            latestState = state
            appState = state
            pendingWellnessEvent = nil
            pendingBreakHintDate = nil
            windowCoordinator.hideAllTransientWindows()
            return
        }

        if let lastTickDate, now.timeIntervalSince(lastTickDate) < 0.5 {
            return
        }
        lastTickDate = now

        if screenAwayPauseProvider.consumeReturnFromAway() {
            wellnessReminderEngine.reset(at: now)
        }

        let idleSeconds = activityMonitor.idleSeconds
        lastIdleSeconds = idleSeconds

        if settings.scheduleSettings.workHoursLearningEnabled,
           idleSeconds < settings.scheduleSettings.idleResetThreshold {
            activityLogStore.recordActivity(at: now)
        }

        let snapshot = scheduler.advance(to: now, idleSeconds: idleSeconds)
        apply(snapshot: snapshot, now: now, idleSeconds: idleSeconds)
        processWellnessReminders(now: now, idleSeconds: idleSeconds, state: snapshot.state)
        processBreakHint(now: now, state: snapshot.state)
    }

    func finishOnboardingFlow(preset: OnboardingPreset) {
        let now = Date()

        preset.applyTo(&settings.breakSettings)
        settings.onboardingState = OnboardingState(
            hasCompletedStarterSetup: true,
            completedAt: now,
            lastCompletedVersion: AppSettings.currentSchemaVersion
        )

        do {
            try settingsStore.save(settings)
            onboardingState = settings.onboardingState
        } catch {
            settingsError = error.localizedDescription
        }

        windowCoordinator.hide(.onboardingFlow)

        launchPhase = .ready
        menuBarMode = .active
        syncActivityMonitorEnabled()
        _ = scheduler.updateSettings(settings, now: now)
        wellnessReminderEngine.updateSettings(
            Self.wellnessSettingsForRuntime(
                settings.wellnessSettings,
                intervalOverride: wellnessIntervalOverride
            ),
            idleResetThreshold: settings.scheduleSettings.idleResetThreshold,
            idleResetEnabled: settings.scheduleSettings.idleResetEnabled
        )
        configurePauseProviders()
        wellnessReminderEngine.reset(at: now)
        applySettingsSideEffects()
        tick(now: now)
        requestNotificationPermissions()
        settingsError = nil
    }

    func startBreakNow() {
        guard launchPhase == .ready else {
            if launchPhase == .onboarding {
                windowCoordinator.show(.onboardingFlow)
            }
            return
        }
        guard !windowCoordinator.isBreakOverlayVisible,
              !scheduler.isWorkIntervalPendingAfterDismissal
        else {
            return
        }
        let now = Date()
        let snapshot = scheduler.startBreakNow(at: now)
        apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
    }

    func postpone(minutes: Int) {
        guard launchPhase == .ready else { return }
        let now = Date()
        let snapshot = scheduler.postpone(minutes: minutes, now: now)
        apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
    }

    func skipCurrentBreak() {
        guard launchPhase == .ready else { return }
        let now = Date()
        let snapshot = scheduler.skipCurrentBreak(at: now)
        apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
    }

    func pauseOrResume() {
        guard launchPhase == .ready else { return }
        let now = Date()
        let snapshot: BreakScheduler.Snapshot
        if latestState.isPaused {
            snapshot = scheduler.resume(now: now)
        } else {
            snapshot = scheduler.pause(reason: "Paused manually", now: now)
        }
        apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
    }

    func endBreakEarly() {
        guard launchPhase == .ready else { return }
        let now = Date()
        let snapshot = scheduler.endBreakEarly(at: now)
        apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
    }

    func dismissBreak() {
        guard launchPhase == .ready else { return }
        let now = Date()
        let snapshot = scheduler.dismissBreak(at: now)
        apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
    }

    private func syncActivityMonitorEnabled() {
        activityMonitor.isEnabled = settings.scheduleSettings.idleResetEnabled
    }

    func saveSettings() {
        do {
            try settingsStore.save(settings)
            syncActivityMonitorEnabled()
            onboardingState = settings.onboardingState
            wellnessReminderEngine.updateSettings(
                Self.wellnessSettingsForRuntime(
                    settings.wellnessSettings,
                    intervalOverride: wellnessIntervalOverride
                ),
                idleResetThreshold: settings.scheduleSettings.idleResetThreshold,
                idleResetEnabled: settings.scheduleSettings.idleResetEnabled
            )
            configurePauseProviders()
            if launchPhase == .ready {
                let now = Date()
                let snapshot = scheduler.updateSettings(settings, now: now)
                apply(snapshot: snapshot, now: now, idleSeconds: activityMonitor.idleSeconds)
            }
            applySettingsSideEffects()
            settingsError = nil
        } catch {
            settingsError = error.localizedDescription
        }
    }

    func applySuggestedOfficeHours() {
        let suggested = activityLogStore.suggestedOfficeHours()
        guard !suggested.isEmpty else { return }
        settings.scheduleSettings.officeHours = suggested
        saveSettings()
    }

    func clearOfficeHours() {
        settings.scheduleSettings.officeHours = []
        saveSettings()
    }

    func openSettings() {
        settingsWindowController.show(model: self)
    }

    func dismissBreakWindow() {
        windowCoordinator.hideBreakOverlay(completion: {})
    }

    func dismissStarterSetupWithDefaults() {
        finishOnboardingFlow(preset: .eyeCare)
    }

    private func apply(snapshot: BreakScheduler.Snapshot, now: Date, idleSeconds: TimeInterval) {
        let state = snapshot.state
        latestState = state
        logTimerState(snapshot: snapshot, now: now, idleSeconds: idleSeconds)
        reconcileTimerWindows(state: state)
        syncWellnessTimerWithBreakOverlay(now: now)
        publishAppStateIfNeeded(state)

        if snapshot.breakJustStarted, let breakSession = snapshot.state.activeBreak {
            playSound(for: settings.breakSettings.selectedSound)
            pendingWellnessEvent = nil
            pendingBreakHintDate = nil
            scheduleNotification(title: breakSession.kind.title, body: breakSession.message)
        }

        if snapshot.breakJustReachedEnd {
            playSound(for: settings.breakSettings.selectedEndSound)
        }

        if snapshot.breakJustEnded, let kind = snapshot.completedBreakKind {
            breakStats = breakStatsStore.recordBreak(kind: kind, on: now)
        }

        // apply() is also reached from saveSettings() and dismissal handling, which bypass tick().
        // Reschedule here so the next wakeup always uses the latest break and idle deadlines.
        scheduleNextTick()
    }

    private func startTimer() {
        wantsTickTimer = true
        ensureTickTimer()
        scheduleNextTick()
    }

    private func ensureTickTimer() {
        guard tickTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.tick(now: Date())
            }
        }
        timer.activate()
        tickTimer = timer
    }

    func setScreenAway(_ isAway: Bool) {
        guard isScreenAway != isAway else { return }
        isScreenAway = isAway
        guard wantsTickTimer else { return }

        if isAway {
            // Tick once so the scheduler enters its away pause while the
            // provider already reports away, then stop the timer entirely
            // until return. scheduleNextTick() stays inert while away.
            lastTickDate = nil
            tick(now: Date())
            tickTimer?.cancel()
            tickTimer = nil
        } else {
            lastTickDate = nil
            ensureTickTimer()
            tickTimer?.schedule(deadline: .now(), leeway: .milliseconds(100))
        }
    }

    private func scheduleNextTick() {
        guard !isScreenAway, let tickTimer else { return }
        let timing = nextTickTiming()
        tickTimer.schedule(
            deadline: .now() + timing.interval,
            leeway: timing.leeway
        )
    }

    private func nextTickTiming() -> (interval: TimeInterval, leeway: DispatchTimeInterval) {
        if shouldPublishAppState {
            return (1, .milliseconds(100))
        }

        let now = Date()
        var interval = Self.maximumHiddenTickInterval

        if let nextBreakDate = latestState.nextBreakDate {
            interval = min(interval, max(nextBreakDate.timeIntervalSince(now), 1))
        }
        if let activeBreak = latestState.activeBreak {
            interval = min(interval, max(activeBreak.scheduledEnd.timeIntervalSince(now), 1))
        }
        if let lead = settings.breakSettings.hintLeadTime.seconds,
           latestState.activeBreak == nil,
           !latestState.isPaused,
           let nextBreakDate = latestState.nextBreakDate,
           announcedBreakHintDate != nextBreakDate {
            let hintDate = nextBreakDate.addingTimeInterval(-lead)
            interval = min(interval, max(hintDate.timeIntervalSince(now), 1))
        }
        // Wake for wellness reminders too, but only when advance() could
        // actually fire one. Otherwise an overdue due date would spin the
        // timer at 1s while paused, in a break, or outside office hours.
        if latestState.activeBreak == nil,
            !latestState.isPaused,
            settings.scheduleSettings.isWithinOfficeHours(now),
            let nextWellnessDate = wellnessReminderEngine.nextDueDate(at: now) {
            interval = min(interval, max(nextWellnessDate.timeIntervalSince(now), 1))
        }
        if settings.scheduleSettings.idleResetEnabled {
            let idleThreshold = settings.scheduleSettings.idleResetThreshold
            if lastIdleSeconds < idleThreshold {
                interval = min(interval, max(idleThreshold - lastIdleSeconds, 1))
            }
        }

        let leewaySeconds = min(1, interval * 0.1)
        return (interval, .milliseconds(Int(leewaySeconds * 1000)))
    }

    private static let maximumHiddenTickInterval: TimeInterval = 60

    func setStatusItemVisible(_ isVisible: Bool) {
        updateVisibility(isVisible, current: isStatusItemVisible) { [self] in isStatusItemVisible = $0 }
    }

    func setPopoverVisible(_ isVisible: Bool) {
        updateVisibility(isVisible, current: isPopoverVisible) { [self] in isPopoverVisible = $0 }
    }

    private func updateVisibility(_ isVisible: Bool, current: Bool, set: (Bool) -> Void) {
        guard current != isVisible else { return }
        set(isVisible)
        if isVisible {
            publishCurrentState()
        }
        scheduleNextTick()
    }

    private var shouldPublishAppState: Bool {
        launchPhase != .ready
            || isStatusItemVisible
            || isPopoverVisible
            || windowCoordinator.isBreakOverlayVisible
    }

    private func publishAppStateIfNeeded(_ state: AppState) {
        guard shouldPublishAppState else { return }
        appState = state
    }

    private func publishCurrentState() {
        let now = Date()
        let state = launchPhase == .ready
            ? scheduler.currentState(now: now)
            : Self.setupState(now: now)
        latestState = state
        appState = state
    }

    private func bindSystemEvents() {
        wakeObserver = NotificationCenter.default.addObserver(
            forName: .knookSystemDidWake,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isScreenAway else { return }
                self.tick(now: Date())
            }
        }
    }

    private func applySettingsSideEffects() {
        guard launchPhase == .ready else { return }
        do {
            try launchAtLoginController.setEnabled(settings.scheduleSettings.launchAtLogin)
        } catch {
            settingsError = "Launch at login could not be updated: \(error.localizedDescription)"
        }
    }

    private var canUseUserNotifications: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    private func requestNotificationPermissions() {
        guard canUseUserNotifications else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func scheduleNotification(title: String, body: String) {
        guard canUseUserNotifications else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func playSound(for sound: BreakSound) {
        guard sound != .none else { return }
        NSSound(named: sound.name)?.play()
    }

    private func processWellnessReminders(now: Date, idleSeconds: TimeInterval, state: AppState) {
        syncWellnessTimerWithBreakOverlay(now: now)
        guard !windowCoordinator.isBreakOverlayVisible else { return }

        if let existing = pendingWellnessEvent,
           windowCoordinator.isVisible(.wellnessReminder(existing.kind)) {
            let context = WellnessContext(
                isOnboardingComplete: onboardingState.hasCompletedStarterSetup,
                isPaused: state.isPaused,
                activeBreak: state.activeBreak,
                idleSeconds: idleSeconds,
                isWithinOfficeHours: settings.scheduleSettings.isWithinOfficeHours(now),
                now: now
            )
            for event in wellnessReminderEngine.advance(context: context) {
                if event.deliveryStyle == .notification {
                    scheduleNotification(title: event.title, body: event.body)
                }
                wellnessReminderEngine.markDelivered(event.kind, at: now)
            }
            return
        }

        if let existing = pendingWellnessEvent,
           !windowCoordinator.isVisible(.wellnessReminder(existing.kind)) {
            pendingWellnessEvent = nil
        }

        let context = WellnessContext(
            isOnboardingComplete: onboardingState.hasCompletedStarterSetup,
            isPaused: state.isPaused,
            activeBreak: state.activeBreak,
            idleSeconds: idleSeconds,
            isWithinOfficeHours: settings.scheduleSettings.isWithinOfficeHours(now),
            now: now
        )

        guard let event = wellnessReminderEngine.advance(context: context).first else {
            if state.activeBreak != nil {
                if let existingEvent = pendingWellnessEvent {
                    windowCoordinator.hide(.wellnessReminder(existingEvent.kind))
                }
                pendingWellnessEvent = nil
            }
            return
        }

        pendingWellnessEvent = event
        switch event.deliveryStyle {
        case .panel:
            playSound(for: settings.breakSettings.selectedSound)
            windowCoordinator.show(.wellnessReminder(event.kind))
        case .notification:
            scheduleNotification(title: event.title, body: event.body)
        }
        wellnessReminderEngine.markDelivered(event.kind, at: now)
    }

    private func processBreakHint(now: Date, state: AppState) {
        guard let lead = settings.breakSettings.hintLeadTime.seconds,
              state.activeBreak == nil,
              !state.isPaused,
              let nextBreakDate = state.nextBreakDate,
              announcedBreakHintDate != nextBreakDate,
              now >= nextBreakDate.addingTimeInterval(-lead),
              now < nextBreakDate
        else { return }

        announcedBreakHintDate = nextBreakDate
        pendingBreakHintDate = nextBreakDate
        playSound(for: settings.breakSettings.selectedSound)
        windowCoordinator.show(.breakHint(nextBreakDate, scheduler.upcomingBreakKind))
    }

    private func syncWellnessTimerWithBreakOverlay(now: Date) {
        let isBreakOverlayVisible = windowCoordinator.isBreakOverlayVisible
        guard isBreakOverlayVisible != wellnessTimerPausedForBreakOverlay else { return }

        wellnessTimerPausedForBreakOverlay = isBreakOverlayVisible
        // Appearing resets and stops the timers for the break. Disappearing is
        // normally handled by handleBreakOverlayDismissalCompleted() at the
        // moment the window is destroyed; this covers any missed path.
        wellnessReminderEngine.reset(at: now)
    }

    func handleBreakOverlayDismissalCompleted() {
        guard wellnessTimerPausedForBreakOverlay else { return }
        wellnessTimerPausedForBreakOverlay = false
        wellnessReminderEngine.reset(at: Date())
    }

    private func reconcileTimerWindows(state: AppState) {
        if let activeBreak = state.activeBreak {
            if !windowCoordinator.isBreakOverlayVisible || windowCoordinator.currentBreakOverlaySessionID != activeBreak.id {
                logger.debug("Showing break overlay session=\(activeBreak.id.uuidString, privacy: .public)")
                windowCoordinator.showBreakOverlay(session: activeBreak)
            }
            return
        }

        if windowCoordinator.isBreakOverlayVisible {
            logger.debug("Hiding break overlay because there is no active break")
            if scheduler.isWorkIntervalPendingAfterDismissal {
                windowCoordinator.hideBreakOverlay { [weak self] in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        let now = Date()
                        let snapshot = self.scheduler.startWorkIntervalAfterDismissal(at: now)
                        self.apply(snapshot: snapshot, now: now, idleSeconds: self.activityMonitor.idleSeconds)
                    }
                }
            } else {
                windowCoordinator.hideBreakOverlay(completion: {})
            }
        } else if scheduler.isWorkIntervalPendingAfterDismissal {
            // The overlay was never shown, so no dismissal completion will
            // arrive. Start the work interval now instead of leaving it pending.
            let now = Date()
            let snapshot = scheduler.startWorkIntervalAfterDismissal(at: now)
            apply(snapshot: snapshot, now: now, idleSeconds: self.activityMonitor.idleSeconds)
        }
    }

    private func logTimerState(snapshot: BreakScheduler.Snapshot, now: Date, idleSeconds: TimeInterval) {
        let nextBreakDescription = snapshot.state.nextBreakDate?.formatted(date: .omitted, time: .standard) ?? "nil"
        let activeBreakDescription = snapshot.state.activeBreak.map {
            "\($0.kind.rawValue):\($0.scheduledEnd.formatted(date: .omitted, time: .standard))"
        } ?? "nil"
        let overlayVisible = self.windowCoordinator.isBreakOverlayVisible
        logger.debug(
            "tick now=\(now.formatted(date: .omitted, time: .standard), privacy: .public) nextBreak=\(nextBreakDescription, privacy: .public) activeBreak=\(activeBreakDescription, privacy: .public) paused=\(snapshot.state.isPaused, privacy: .public) idleSeconds=\(idleSeconds, privacy: .public) overlayVisible=\(overlayVisible, privacy: .public)"
        )
    }

    private static func setupState(now: Date) -> AppState {
        AppState(
            now: now,
            nextBreakDate: nil,
            activeBreak: nil,
            isPaused: false,
            pauseReason: nil,
            statusText: "Finish setup to start your break rhythm"
        )
    }

    private func configurePauseProviders() {
        scheduler.setPauseProviders(
            Self.makePauseProviders(
                settings: settings,
                fullscreenPauseProvider: fullscreenPauseProvider,
                microphonePauseProvider: microphonePauseProvider,
                screenAwayPauseProvider: screenAwayPauseProvider
            )
        )
    }

    private static func makePauseProviders(
        settings: AppSettings,
        fullscreenPauseProvider: FullscreenPauseConditionProvider,
        microphonePauseProvider: MicrophoneActivePauseConditionProvider,
        screenAwayPauseProvider: ScreenAwayPauseConditionProvider
    ) -> [any PauseConditionProvider] {
        var providers: [any PauseConditionProvider] = []
        if settings.smartPauseSettings.pauseDuringFullscreenFocus {
            providers.append(fullscreenPauseProvider)
        }
        if settings.smartPauseSettings.pauseDuringMicrophoneActive {
            providers.append(microphonePauseProvider)
        }
        providers.append(screenAwayPauseProvider)
        return providers
    }
}
