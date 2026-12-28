// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The Energy page: Keep Awake with its live status and options, the
/// displays' brightness and power, extra brightness on XDR panels, and
/// Bluetooth on sleep. One card per feature, opened by a row that names it,
/// says what it is doing right now and switches it.
struct EnergySettings: View {
    var focus: SettingsSectionAnchor?
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var permissions = Permissions.shared
    @AppStorage(DefaultsKey.defaultDuration) private var defaultDuration = 0
    @AppStorage(DefaultsKey.batteryLimit) private var batteryLimit = 10
    @AppStorage(DefaultsKey.keepAwakeAutoStart) private var keepAwakeAutoStart = false
    @AppStorage(DefaultsKey.keepAwakeRightClickToggle) private var keepAwakeRightClickToggle = false
    @AppStorage(DefaultsKey.keepAwakeAllowDisplaySleep) private var keepAwakeAllowDisplaySleep = false
    @AppStorage(DefaultsKey.keepAwakePauseWhenLocked) private var keepAwakePauseWhenLocked = false
    @AppStorage(DefaultsKey.keepAwakeAutomationRequireAll) private var keepAwakeAutomationRequireAll = false
    @AppStorage(DefaultsKey.showCountdown) private var showCountdown = false
    @AppStorage(DefaultsKey.keepAwakeMenuBarIcon) private var showsInMenuBar = false
    @AppStorage(DefaultsKey.notchKeepAwakeActivity) private var showsInIsland = true
    @AppStorage(DefaultsKey.notchKeepAwakeTime) private var islandTime = true
    @AppStorage(DefaultsKey.notchEnabled) private var islandOn = false
    @AppStorage(DefaultsKey.keepAwakeIconTint) private var keepAwakeIconTint = KeepAwakeIconTint.orange.rawValue
    @AppStorage(DefaultsKey.keepAwakeActiveIcon) private var keepAwakeActiveIcon = KeepAwakeActiveIcon.sfera.rawValue
    @AppStorage(DefaultsKey.keepAwakeMouseJiggleEnabled) private var keepAwakeMouseJiggle = false
    @AppStorage(DefaultsKey.keepAwakeMouseJiggleInterval) private var keepAwakeMouseJiggleInterval = 5

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                VStack(alignment: .leading, spacing: 5) {
                    SettingsPageTitle(pageTitle, note: pageDescription)
                }
                if (focus == nil || focus == .keepAwake), AppFeature.keepAwake.isAvailable {
                    keepAwakeCard
                        .settingsSectionAnchor(.keepAwake, cornerRadius: SettingsMetrics.corner)
                    keepAwakeIconCard
                    keepAwakeOptionsCard
                }
                if (focus == nil || focus == .edgeLight), AppFeature.edgeLight.isAvailable {
                    EdgeLightSettingsCard()
                        .settingsSectionAnchor(.edgeLight, cornerRadius: SettingsMetrics.corner)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(SettingsMetrics.page)
        }
        // Shared subviews draw plain toggles; outside a Form those would be
        // checkboxes, so the whole page asks for switches.
        .toggleStyle(PanelSwitchStyle())
        .onAppear {
            defaultDuration = Defaults.sanitizedDefaultDuration(defaultDuration)
            batteryLimit = Defaults.sanitizedBatteryLimit(batteryLimit)
            keepAwakeIconTint = Defaults.sanitizedKeepAwakeIconTint(keepAwakeIconTint).rawValue
            keepAwakeActiveIcon = Defaults.sanitizedKeepAwakeActiveIcon(keepAwakeActiveIcon).rawValue
            keepAwakeMouseJiggleInterval = Defaults.sanitizedKeepAwakeMouseJiggleInterval(keepAwakeMouseJiggleInterval)
            refreshVisibleServices()
        }
        .onChange(of: focus) { _, _ in refreshVisibleServices() }
    }

    private func refreshVisibleServices() {
        if focus == nil || focus == .keepAwake {
            awake.refreshPasswordlessStatus()
        }
    }

    private var pageTitle: String {
        switch focus {
        case .keepAwake: return l10n.s.keepAwakeTitle
        case .edgeLight: return FeatureStrings.edgeLight(l10n.language).title
        default: return l10n.s.keepAwakeTitle
        }
    }

    private var pageDescription: String {
        switch focus {
        case .keepAwake: return FeatureStrings.hub(l10n.language).descKeepAwake
        case .edgeLight: return FeatureStrings.edgeLight(l10n.language).hubDescription
        default: return FeatureStrings.hub(l10n.language).descKeepAwake
        }
    }

    // MARK: - Keep awake

    /// The feature itself: what it is doing now, the switch, the default
    /// duration and the conditions that start it by themselves.
    private var keepAwakeCard: some View {
        SettingsCard {
            // A running countdown only while there is one to run down; an
            // automatic session names its condition instead, as in the panel.
            if awake.isActive, awake.sessionTrigger != .automation, let end = awake.endDate {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    sessionRow(status: "\(l10n.s.keepAwakeEndsIn) \(KeepAwakeCard.remainingText(until: end))")
                }
            } else {
                sessionRow(status: sessionStatus)
            }
            SettingsMenuRow(symbol: nil, title: l10n.s.defaultDurationLabel, selection: durationBinding) {
                ForEach(DurationPicker.choices, id: \.self) { minutes in
                    Text(DurationPicker.title(for: minutes, l10n.s)).tag(minutes)
                }
            }
            Divider()
            SettingsRows {
                Text(automationStrings.automationSection)
                SettingsNote(automationStrings.caption(requireAll: keepAwakeAutomationRequireAll))
                KeepAwakeAutomationEditor()
            }
            SettingsRow(symbol: "lock.fill", title: automationStrings.pauseWhenLockedToggle,
                        caption: automationStrings.pauseWhenLockedCaption) {
                Toggle(automationStrings.pauseWhenLockedToggle, isOn: $keepAwakePauseWhenLocked)
                    .labelsHidden()
            }
        }
    }

    /// The feature's name, what it is doing right now and its switch.
    private func sessionRow(status: String) -> some View {
        SettingsRow(symbol: "moon.zzz.fill", title: l10n.s.keepAwakeTitle, caption: status) {
            Toggle(l10n.s.keepAwakeTitle, isOn: sessionBinding)
                .labelsHidden()
        }
    }

    private var sessionStatus: String {
        guard awake.isActive else { return l10n.s.keepAwakeNormalRules }
        if awake.sessionTrigger == .automation {
            return automationStrings.activeStatus(for: awake.activeAutomationConditions)
        }
        return l10n.s.keepAwakeUntilDisabled
    }

    private var sessionBinding: Binding<Bool> {
        Binding(
            get: { awake.isActive },
            set: { on in
                if on {
                    awake.startLastPick()
                } else if awake.isActive {
                    awake.toggle()
                }
            }
        )
    }

    private var durationBinding: Binding<Int> {
        Binding(get: { defaultDuration }, set: { minutes in
            defaultDuration = minutes
            // A chosen default is the newest pick, so the switch starts it.
            UserDefaults.standard.set(false, forKey: DefaultsKey.keepAwakeSwitchUsesUntil)
        })
    }

    /// The icon of a running session, and where it is seen: in the island, in
    /// the menu bar or in both, each with the time left or without it.
    private var keepAwakeIconCard: some View {
        let ru = l10n.language == .ru
        let island = islandOn && features.isAvailable(.notch)
        let menuBar = ru ? "В строке меню" : "In the menu bar"
        return SettingsCard(title: ru ? "Значок, пока режим включён" : "Icon while it is on") {
            KeepAwakeIconPicker(iconValue: $keepAwakeActiveIcon, tintValue: $keepAwakeIconTint)
            Divider()
            Text(ru ? "Где показывать" : "Where to show it").font(.settingsText)
            SettingsFeatureSwitchRow(symbol: "capsule.fill", title: ru ? "В Dynamic Island" : "In Dynamic Island",
                                     caption: islandOn ? (ru ? "Появляется в закрытом острове, пока режим включён." : "Appears in the closed island while it is on.")
                                                       : (ru ? "Сначала включите Dynamic Island." : "Turn on Dynamic Island first."),
                                     isOn: $showsInIsland, feature: .notch, enabled: islandOn)
            if island, showsInIsland { timeRow($islandTime) }
            SettingsRow(symbol: "menubar.rectangle", title: menuBar,
                        caption: island ? (ru ? "Появляется вместо значка Sfera Guro, даже если тот скрыт." : "Takes the place of the Sfera Guro icon, even a hidden one.")
                                        : (ru ? "Без Dynamic Island значок всегда здесь." : "Without Dynamic Island it is always here.")) {
                Toggle(menuBar, isOn: island ? $showsInMenuBar : .constant(true)).labelsHidden().disabled(!island)
            }
            if showsInMenuBar || !island { timeRow($showCountdown) }
        }
    }

    private func timeRow(_ isOn: Binding<Bool>) -> some View {
        let title = l10n.language == .ru ? "Показывать оставшееся время" : "Show the time left"
        return HStack {
            Text(title).font(.settingsText).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn).labelsHidden()
        }
        // Under the place it belongs to.
        .padding(.leading, 18)
    }

    /// Everything else Keep Awake can do, one row each.
    private var keepAwakeOptionsCard: some View {
        SettingsCard(title: l10n.s.keepAwakeOptions) {
            SettingsRow(symbol: "play.circle", title: l10n.s.keepAwakeAutoStart,
                        caption: l10n.s.keepAwakeAutoStartCaption) {
                Toggle(l10n.s.keepAwakeAutoStart, isOn: $keepAwakeAutoStart).labelsHidden()
            }
            SettingsRow(symbol: "cursorarrow.click.2", title: l10n.s.keepAwakeRightClickToggle,
                        caption: l10n.s.keepAwakeRightClickToggleCaption) {
                Toggle(l10n.s.keepAwakeRightClickToggle, isOn: $keepAwakeRightClickToggle).labelsHidden()
            }
            SettingsRow(symbol: "display", title: displaySleepStrings.allowDisplaySleep,
                        caption: displaySleepStrings.allowDisplaySleepCaption) {
                Toggle(displaySleepStrings.allowDisplaySleep, isOn: $keepAwakeAllowDisplaySleep).labelsHidden()
            }
            SettingsRow(symbol: "cursorarrow.motionlines", title: l10n.s.keepAwakeMouseJiggle,
                        caption: l10n.s.keepAwakeMouseJiggleCaption) {
                Toggle(l10n.s.keepAwakeMouseJiggle, isOn: $keepAwakeMouseJiggle).labelsHidden()
            }
            if keepAwakeMouseJiggle {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(l10n.s.keepAwakeMouseJiggleInterval)
                        Spacer()
                        SettingsMenuPicker(l10n.s.keepAwakeMouseJiggleInterval, selection: $keepAwakeMouseJiggleInterval) {
                            ForEach(Defaults.allowedKeepAwakeMouseJiggleIntervals, id: \.self) { minutes in
                                Text(KeepAwakeMouseJiggleIntervalPicker.label(for: minutes)).tag(minutes)
                            }
                        }
                    }
                    if !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }
            if PowerSampler.hasInternalBattery {
                Divider()
                SettingsRow(symbol: "battery.25percent", title: l10n.s.batteryDisableBelow,
                            caption: l10n.s.batteryProtectionCaption) {
                    SettingsMenuPicker(l10n.s.batteryDisableBelow, selection: $batteryLimit) {
                        Text(l10n.s.batteryNever).tag(0)
                        Text("5%").tag(5)
                        Text("10%").tag(10)
                        Text("15%").tag(15)
                        Text("20%").tag(20)
                    }
                }
            }
            Divider()
            SettingsRow(symbol: "laptopcomputer", title: l10n.s.clamshellTitle, caption: clamshellCaption) {
                Toggle(l10n.s.clamshellTitle, isOn: $awake.clamshellPreferred)
                    .labelsHidden()
                    .disabled(awake.clamshellSetupInProgress)
            }
            if awake.clamshellSetupFailed {
                Text(l10n.s.sudoersFailed)
                    .font(.settingsSmall)
                    .foregroundStyle(.red)
                    .padding(.leading, settingsRowTextInset)
            }
            if awake.clamshellPreferred {
                SettingsRow(symbol: "sun.min", title: l10n.s.dimScreenOnLidCloseTitle,
                            caption: l10n.s.dimScreenOnLidCloseCaption) {
                    Toggle(l10n.s.dimScreenOnLidCloseTitle, isOn: $awake.dimScreenOnLidClose)
                        .labelsHidden()
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
    }

    private var clamshellCaption: String {
        awake.clamshellSetupInProgress ? l10n.s.configuring : l10n.s.clamshellExplanation
    }

    private var automationStrings: KeepAwakeAutomationStrings {
        FeatureStrings.keepAwakeAutomation(l10n.language)
    }

    private var displaySleepStrings: KeepAwakeDisplaySleepStrings {
        FeatureStrings.keepAwakeDisplaySleep(l10n.language)
    }
}
