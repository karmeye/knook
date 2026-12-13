import Core
import SwiftUI

enum AppVersion {
    static let current: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case breaks = "Break Reminders"
    case wellness = "Wellness Reminders"
    case schedule = "Schedule"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: "gearshape.fill"
        case .breaks: "clock.fill"
        case .schedule: "calendar"
        case .appearance: "paintbrush.fill"
        case .wellness: "heart.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: .blue
        case .breaks: .orange
        case .schedule: .green
        case .appearance: .purple
        case .wellness: .pink
        }
    }
}

private func settingsFooter(_ text: String) -> some View {
    Text(text)
        .fixedSize(horizontal: false, vertical: true)
}

private struct SidebarIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(color.gradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.25), .clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .strokeBorder(.white.opacity(0.15), lineWidth: 0.5)
                    )
            }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        NavigationSplitView {
            VStack {
                List(SettingsTab.allCases, selection: $selectedTab) { tab in
                    Label {
                        Text(tab.rawValue)
                    } icon: {
                        SidebarIcon(systemImage: tab.icon, color: tab.color)
                    }
                    .tag(tab)
                }
                .listStyle(.sidebar)

                Spacer()

                Text("v\(AppVersion.current)")
                    .font(.caption2)
                    .padding(.bottom, 12)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 320)
        } detail: {
            Group {
                switch selectedTab {
                case .general:
                    GeneralSettingsPane(model: model)
                case .breaks:
                    BreaksSettingsPane(model: model)
                case .schedule:
                    ScheduleSettingsPane(model: model)
                case .appearance:
                    AppearanceSettingsPane(model: model)
                case .wellness:
                    WellnessSettingsPane(model: model)
                }
            }
            .frame(minWidth: 380, idealWidth: 420)
        }
        .toolbar(content: { ToolbarItem { EmptyView() } })
        .toolbar(.hidden)
    }
}

private struct GeneralSettingsPane: View {
    @ObservedObject var model: AppModel

    private var idleMinutes: Binding<Double> {
        Binding(
            get: { model.settings.scheduleSettings.idleResetThreshold / 60 },
            set: { newValue in
                model.settings.scheduleSettings.idleResetThreshold = newValue * 60
                model.saveSettings()
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { model.settings.scheduleSettings.launchAtLogin },
                    set: { newValue in
                        model.settings.scheduleSettings.launchAtLogin = newValue
                        model.saveSettings()
                    }
                ))
            } footer: {
                settingsFooter("Launch knook automatically when you log in.")
            }

            Section {
                Toggle("Pause during fullscreen apps", isOn: Binding(
                    get: { model.settings.smartPauseSettings.pauseDuringFullscreenFocus },
                    set: { newValue in
                        model.settings.smartPauseSettings.pauseDuringFullscreenFocus = newValue
                        model.saveSettings()
                    }
                ))

                Toggle("Pause during calls", isOn: Binding(
                    get: { model.settings.smartPauseSettings.pauseDuringMicrophoneActive },
                    set: { newValue in
                        model.settings.smartPauseSettings.pauseDuringMicrophoneActive = newValue
                        model.saveSettings()
                    }
                ))
            } footer: {
                settingsFooter("Automatically pause break reminders during fullscreen apps or when your microphone is in use.")
            }

            Section {
                Toggle("Reset timers after idle time", isOn: Binding(
                    get: { model.settings.scheduleSettings.idleResetEnabled },
                    set: { newValue in
                        model.settings.scheduleSettings.idleResetEnabled = newValue
                        model.saveSettings()
                    }
                ))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Idle reset threshold")
                        Spacer()
                        Text("\(Int(idleMinutes.wrappedValue)) min")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: idleMinutes, in: 1...15, step: 1)
                }
            } footer: {
                settingsFooter("Reset the break and wellness timers after this much idle time, and set the idle time used to learn your work hours. Idle time measures the time since the last keyboard, mouse, or trackpad input. It cannot tell whether you are looking at the screen. Reading or watching video without using them still counts as idle.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }
}

private struct BreaksSettingsPane: View {
    @ObservedObject var model: AppModel

    private var workMinutes: Binding<Double> {
        Binding(
            get: { model.settings.breakSettings.workInterval / 60 },
            set: { newValue in
                model.settings.breakSettings.workInterval = newValue * 60
                model.saveSettings()
            }
        )
    }

    private var breakSeconds: Binding<Double> {
        Binding(
            get: { model.settings.breakSettings.microBreakDuration },
            set: { newValue in
                model.settings.breakSettings.microBreakDuration = newValue
                model.saveSettings()
            }
        )
    }

    private var longBreakMinutes: Binding<Double> {
        Binding(
            get: { model.settings.breakSettings.longBreakDuration / 60 },
            set: { newValue in
                model.settings.breakSettings.longBreakDuration = newValue * 60
                model.saveSettings()
            }
        )
    }

    private var longBreakCadence: Binding<Int> {
        Binding(
            get: { model.settings.breakSettings.longBreakCadence },
            set: { newValue in
                model.settings.breakSettings.longBreakCadence = newValue
                model.saveSettings()
            }
        )
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Work duration")
                        Spacer()
                        Text("\(Int(workMinutes.wrappedValue)) min")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: workMinutes, in: 10...90, step: 5)
                }
            } footer: {
                settingsFooter("How long you work before a break reminder appears.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Break duration")
                        Spacer()
                        Text("\(Int(breakSeconds.wrappedValue)) sec")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: breakSeconds, in: 10...120, step: 5)
                }
            } footer: {
                settingsFooter("How long the break overlay stays on screen.")
            }

            Section {
                Picker("Hint before break", selection: Binding(
                    get: { model.settings.breakSettings.hintLeadTime },
                    set: { newValue in
                        model.settings.breakSettings.hintLeadTime = newValue
                        model.saveSettings()
                    }
                )) {
                    ForEach(BreakHintLeadTime.allCases) { leadTime in
                        Text(leadTime.shortTitle).tag(leadTime)
                    }
                }
                .pickerStyle(.segmented)
            } footer: {
                settingsFooter("Show a panel for 10 seconds with a countdown shortly before a break starts.")
            }

            Section {
                Picker("Skip policy", selection: Binding(
                    get: { model.settings.breakSettings.skipPolicy },
                    set: { newValue in
                        model.settings.breakSettings.skipPolicy = newValue
                        model.saveSettings()
                    }
                )) {
                    ForEach(SkipPolicy.allCases) { policy in
                        Text(policy.title).tag(policy)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Allow ending breaks early", isOn: Binding(
                    get: { model.settings.breakSettings.allowEarlyEnd },
                    set: { newValue in
                        model.settings.breakSettings.allowEarlyEnd = newValue
                        model.saveSettings()
                    }
                ))
            } footer: {
                settingsFooter("Casual: skip anytime. Balanced: skip after 8 seconds. Hardcore: no skipping.")
            }

            Section {
                Toggle("Keep overlay open until dismissed", isOn: Binding(
                    get: { model.settings.breakSettings.manualBreakDismissal },
                    set: { newValue in
                        model.settings.breakSettings.manualBreakDismissal = newValue
                        model.saveSettings()
                    }
                ))
            } footer: {
                settingsFooter("When enabled, the break overlay stays on screen after the break ends until you click Dismiss. The next work interval won't start until then.")
            }

            Section {
                Toggle("Long breaks", isOn: Binding(
                    get: { model.settings.breakSettings.longBreaksEnabled },
                    set: { newValue in
                        model.settings.breakSettings.longBreaksEnabled = newValue
                        model.saveSettings()
                    }
                ))

                if model.settings.breakSettings.longBreaksEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Long break duration")
                            Spacer()
                            Text("\(Int(longBreakMinutes.wrappedValue)) min")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: longBreakMinutes, in: 1...15, step: 1)
                    }

                    Stepper(value: longBreakCadence, in: 2...10) {
                        HStack {
                            Text("Every")
                            Text("\(longBreakCadence.wrappedValue) breaks")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                settingsFooter("Periodically take a longer break instead of a micro break.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Breaks")
    }
}

private struct AppearanceSettingsPane: View {
    @ObservedObject var model: AppModel

    private static func previewSound(_ sound: BreakSound) {
        guard sound != .none else { return }
        NSSound(named: sound.name)?.play()
    }

    var body: some View {
        Form {
            Section {
                Picker("Break sound", selection: Binding(
                    get: { model.settings.breakSettings.selectedSound },
                    set: { newValue in
                        model.settings.breakSettings.selectedSound = newValue
                        model.saveSettings()
                        Self.previewSound(newValue)
                    }
                )) {
                    ForEach(BreakSound.available) { sound in
                        Text(sound.title).tag(sound)
                    }
                }

                Picker("End of break sound", selection: Binding(
                    get: { model.settings.breakSettings.selectedEndSound },
                    set: { newValue in
                        model.settings.breakSettings.selectedEndSound = newValue
                        model.saveSettings()
                        Self.previewSound(newValue)
                    }
                )) {
                    ForEach(BreakSound.available) { sound in
                        Text(sound.title).tag(sound)
                    }
                }
            } footer: {
                settingsFooter("Sound played when a break starts, and when a break ends.")
            }

            Section {
                let selected = model.settings.breakSettings.backgroundStyle
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(BreakBackgroundStyle.allCases) { style in
                        let isSelected = style == selected
                        Button {
                            model.settings.breakSettings.backgroundStyle = style
                            model.saveSettings()
                        } label: {
                            VStack(spacing: 6) {
                                BreakBackgroundView(style: style)
                                    .frame(height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
                                    )

                                Text(style.rawValue.capitalized)
                                    .font(.caption)
                                    .foregroundStyle(isSelected ? .primary : .secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Background style")
            } footer: {
                settingsFooter("Visual theme for the break overlay.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Appearance")
    }
}

private struct ScheduleSettingsPane: View {
    @ObservedObject var model: AppModel

    private var hasOfficeHours: Bool {
        !model.settings.scheduleSettings.officeHours.isEmpty
    }

    private var hasSuggestions: Bool {
        model.activityLogStore.hasEnoughData()
    }

    var body: some View {
        Form {
            Section {
                Toggle("Learn my work hours", isOn: Binding(
                    get: { model.settings.scheduleSettings.workHoursLearningEnabled },
                    set: { newValue in
                        model.settings.scheduleSettings.workHoursLearningEnabled = newValue
                        model.saveSettings()
                    }
                ))

                if hasOfficeHours {
                    ForEach(model.settings.scheduleSettings.officeHours) { rule in
                        HStack {
                            Text(weekdayName(rule.weekday))
                                .frame(width: 50, alignment: .leading)
                            Text("\(formatTime(rule.startMinutes)) \u{2013} \(formatTime(rule.endMinutes))")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button("Clear office hours") {
                        model.clearOfficeHours()
                    }
                } else if hasSuggestions {
                    Text("knook has learned your work pattern.")
                        .foregroundStyle(.secondary)

                    Button("Apply suggested hours") {
                        model.applySuggestedOfficeHours()
                    }
                } else if model.settings.scheduleSettings.workHoursLearningEnabled {
                    Text("knook is learning when you work. Check back in a few days.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Learning is off.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Office Hours")
            } footer: {
                settingsFooter("When office hours are set, break reminders only run during those times. Learning records your active hours so knook can suggest them.")
            }
        }
        .formStyle(.grouped)
    }

    private func weekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.current.shortWeekdaySymbols
        guard weekday >= 1, weekday <= symbols.count else { return "?" }
        return symbols[weekday - 1]
    }

    private func formatTime(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        var components = DateComponents()
        components.hour = h
        components.minute = m
        let date = Calendar.current.date(from: components) ?? Date()
        return formatter.string(from: date)
    }
}

private struct WellnessSettingsPane: View {
    @ObservedObject var model: AppModel

    private var postureMinutes: Binding<Double> {
        Binding(
            get: { model.settings.wellnessSettings.posture.interval / 60 },
            set: { newValue in
                model.settings.wellnessSettings.posture.interval = newValue * 60
                model.saveSettings()
            }
        )
    }

    private var blinkMinutes: Binding<Double> {
        Binding(
            get: { model.settings.wellnessSettings.blink.interval / 60 },
            set: { newValue in
                model.settings.wellnessSettings.blink.interval = newValue * 60
                model.saveSettings()
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle("Posture reminders", isOn: Binding(
                    get: { model.settings.wellnessSettings.posture.isEnabled },
                    set: { newValue in
                        model.settings.wellnessSettings.posture.isEnabled = newValue
                        model.saveSettings()
                    }
                ))

                if model.settings.wellnessSettings.posture.isEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Interval")
                            Spacer()
                            Text("\(Int(postureMinutes.wrappedValue)) min")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: postureMinutes, in: 5...60, step: 5)
                    }

                    Picker("Delivery", selection: Binding(
                        get: { model.settings.wellnessSettings.posture.deliveryStyle },
                        set: { newValue in
                            model.settings.wellnessSettings.posture.deliveryStyle = newValue
                            model.saveSettings()
                        }
                    )) {
                        Text("Panel").tag(WellnessDeliveryStyle.panel)
                        Text("Notification").tag(WellnessDeliveryStyle.notification)
                    }
                    .pickerStyle(.segmented)
                }
            } footer: {
                settingsFooter("Gentle reminders to check your posture.")
            }

            Section {
                Toggle("Blink reminders", isOn: Binding(
                    get: { model.settings.wellnessSettings.blink.isEnabled },
                    set: { newValue in
                        model.settings.wellnessSettings.blink.isEnabled = newValue
                        model.saveSettings()
                    }
                ))

                if model.settings.wellnessSettings.blink.isEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Interval")
                            Spacer()
                            Text("\(Int(blinkMinutes.wrappedValue)) min")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: blinkMinutes, in: 5...30, step: 5)
                    }

                    Picker("Delivery", selection: Binding(
                        get: { model.settings.wellnessSettings.blink.deliveryStyle },
                        set: { newValue in
                            model.settings.wellnessSettings.blink.deliveryStyle = newValue
                            model.saveSettings()
                        }
                    )) {
                        Text("Panel").tag(WellnessDeliveryStyle.panel)
                        Text("Notification").tag(WellnessDeliveryStyle.notification)
                    }
                    .pickerStyle(.segmented)
                }
            } footer: {
                settingsFooter("Reminders to blink and rest your eyes.")
            }

            Section {
                Picker("Visible for", selection: Binding(
                    get: { model.settings.wellnessSettings.panelDuration },
                    set: { newValue in
                        model.settings.wellnessSettings.panelDuration = newValue
                        model.saveSettings()
                    }
                )) {
                    ForEach(WellnessPanelDuration.allCases) { duration in
                        Text(duration.title).tag(duration)
                    }
                }
            } header: {
                Text("Panel")
            } footer: {
                settingsFooter("Click anywhere on the panel to dismiss it.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Wellness")
    }
}
