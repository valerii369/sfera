// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct QuickToolsSettings: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var micMute = MicMuteService.shared
    @ObservedObject private var scratchpad = ScratchpadService.shared
    @AppStorage(DefaultsKey.micMuteShortcutEnabled) private var micShortcutEnabled = false
    @AppStorage(DefaultsKey.scratchpadShortcutEnabled) private var scratchpadShortcutEnabled = false
    @AppStorage(DefaultsKey.scratchpadRetention) private var scratchpadRetention = ScratchpadRetention.never.rawValue
    @AppStorage(DefaultsKey.scratchpadArchivePath) private var scratchpadArchivePath = ""
    @AppStorage(DefaultsKey.scratchpadArchiveOnClose) private var scratchpadArchiveOnClose = false
    @AppStorage(DefaultsKey.scratchpadCloseOnClickOutside) private var scratchpadCloseOnClickOutside = true
    @AppStorage(DefaultsKey.scratchpadBackgroundOpacity) private var scratchpadBackgroundOpacity = 0.0
    @AppStorage(DefaultsKey.scratchpadTextSize) private var scratchpadTextSize = ScratchpadSupport.defaultTextSize
    @AppStorage(DefaultsKey.micMuteMenuBarIndicator) private var micMenuBarIndicator = false
    @AppStorage(DefaultsKey.cleaningModeKeepScreenVisible) private var cleaningModeKeepScreenVisible = false

    var body: some View {
        SettingsForm(l10n.s.quickToolsTab) {
            if AppFeature.micMute.isAvailable {
                SettingsSection {
                    Button {
                        MicMuteService.shared.toggle()
                    } label: {
                        Label(micMute.isMuted ? l10n.s.micUnmuteName : l10n.s.micMuteName,
                              systemImage: micMute.isMuted ? "mic.slash.fill" : "mic")
                    }
                    if micMute.isMuted {
                        SettingsSmallLabel(l10n.s.micMutedHUD, systemImage: "mic.slash.fill")
                            .foregroundStyle(.orange)
                    }
                    SettingsNote(l10n.s.micMuteCaption)
                    Toggle(l10n.s.micMuteMenuBarToggle, isOn: $micMenuBarIndicator)
                    SettingsNote(l10n.s.micMuteMenuBarCaption)
                    Toggle(l10n.s.quickToolShortcutToggle, isOn: $micShortcutEnabled)
                        .onChange(of: micShortcutEnabled) { _, _ in
                            MicMuteService.shared.syncWithPreferences()
                        }
                    ShortcutPreferenceRow(role: .micMute,
                                          isEnabled: micShortcutEnabled) {
                        MicMuteService.shared.syncWithPreferences()
                    }
                    if micShortcutEnabled, micMute.shortcutRegistrationFailed {
                        Text(l10n.s.shortcutUnavailable)
                            .font(.settingsSmall)
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text(l10n.s.micMuteName)
                }
                .settingsFormSectionAnchor(.micMute)
            }

            if AppFeature.wallpaper.isAvailable {
                SettingsSection {
                    Toggle(FeatureStrings.wallpaper(l10n.language).applyAllDisplays,
                           isOn: Binding(
                            get: { WallpaperService.shared.applyAllDisplays },
                            set: { WallpaperService.shared.applyAllDisplays = $0 }
                           ))
                    Button {
                        WallpaperService.shared.openSystemWallpaperSettings()
                    } label: {
                        Label(FeatureStrings.wallpaper(l10n.language).openSystemSettings,
                              systemImage: "gearshape")
                    }
                } header: {
                    Text(FeatureStrings.wallpaper(l10n.language).pageTitle)
                }
                .settingsFormSectionAnchor(.wallpaper)
            }

            if AppFeature.scratchpad.isAvailable {
                SettingsSection {
                    Button {
                        ScratchpadService.shared.show()
                    } label: {
                        Label(FeatureStrings.scratchpad(l10n.language).openButton,
                              systemImage: "note.text")
                    }
                    SettingsNote(FeatureStrings.scratchpad(l10n.language).panelCaption)
                    SettingsPicker(FeatureStrings.scratchpad(l10n.language).retentionTitle,
                           selection: $scratchpadRetention) {
                        Text(FeatureStrings.scratchpad(l10n.language).retentionNever)
                            .tag(ScratchpadRetention.never.rawValue)
                        Text(FeatureStrings.scratchpad(l10n.language).retentionDay)
                            .tag(ScratchpadRetention.day.rawValue)
                        Text(FeatureStrings.scratchpad(l10n.language).retentionWeek)
                            .tag(ScratchpadRetention.week.rawValue)
                        Text(FeatureStrings.scratchpad(l10n.language).retentionMonth)
                            .tag(ScratchpadRetention.month.rawValue)
                    }
                    SettingsNote(FeatureStrings.scratchpad(l10n.language).retentionCaption)
                    HStack(spacing: 8) {
                        Text(ScratchpadArchive.strings.document).settingsTitle()
                        Spacer()
                        Text(scratchpadArchivePath.isEmpty ? ScratchpadArchive.strings.noDocument
                             : (scratchpadArchivePath as NSString).lastPathComponent)
                            .foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                            .help(scratchpadArchivePath)
                        if !scratchpadArchivePath.isEmpty {
                            Button(ScratchpadArchive.strings.show) { ScratchpadArchive.reveal() }
                        }
                        Button(ScratchpadArchive.strings.choose) { ScratchpadArchive.choose { _ in } }
                    }
                    SettingsPicker(ScratchpadArchive.strings.onClose, selection: Binding(
                        get: { scratchpadArchiveOnClose && !scratchpadArchivePath.isEmpty },
                        set: { ScratchpadArchive.setFilesOnClose($0) })) {
                        Text(ScratchpadArchive.strings.closeSaves).tag(true)
                        Text(ScratchpadArchive.strings.closeDiscards).tag(false)
                    }
                    SettingsNote(ScratchpadArchive.strings.caption)
                    Toggle(FeatureStrings.scratchpad(l10n.language).closeOnClickOutside,
                           isOn: $scratchpadCloseOnClickOutside)
                        .onChange(of: scratchpadCloseOnClickOutside) { _, _ in
                            ScratchpadService.shared.outsideClickPreferenceDidChange()
                        }
                    SettingsLabeled(FeatureStrings.scratchpad(l10n.language).textSize) {
                        Slider(value: scratchpadTextSizeBinding, in: ScratchpadSupport.textSizeRange, step: 1).frame(width: 200)
                        Text("\(Int(ScratchpadSupport.sanitizedTextSize(scratchpadTextSize)))")
                            .foregroundStyle(.secondary).monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                    SettingsLabeled(FeatureStrings.scratchpad(l10n.language).backgroundOpacity) {
                        Slider(value: scratchpadBackgroundOpacityBinding,
                               in: ScratchpadSupport.backgroundOpacityRange, step: 0.05).frame(width: 200)
                        Text("\(Int((ScratchpadSupport.sanitizedBackgroundOpacity(scratchpadBackgroundOpacity) * 100).rounded()))%")
                            .foregroundStyle(.secondary).monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                    Toggle(l10n.s.quickToolShortcutToggle, isOn: $scratchpadShortcutEnabled)
                        .onChange(of: scratchpadShortcutEnabled) { _, _ in
                            ScratchpadService.shared.syncWithPreferences()
                        }
                    ShortcutPreferenceRow(role: .scratchpad,
                                          isEnabled: scratchpadShortcutEnabled) {
                        ScratchpadService.shared.syncWithPreferences()
                    }
                    if scratchpadShortcutEnabled, scratchpad.shortcutRegistrationFailed {
                        Text(l10n.s.shortcutUnavailable)
                            .font(.settingsSmall)
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text(FeatureStrings.scratchpad(l10n.language).pageTitle)
                }
                .settingsFormSectionAnchor(.scratchpad)
            }

            if AppFeature.cleaningMode.isAvailable {
                SettingsSection {
                    Button {
                        CleaningModeManager.shared.activate()
                    } label: {
                        Label(l10n.s.cleaningStartNow, systemImage: "bubbles.and.sparkles")
                    }
                    SettingsNote(l10n.s.cleaningPanelCaption)
                    Toggle(l10n.s.cleaningKeepScreenVisibleToggle, isOn: $cleaningModeKeepScreenVisible)
                    SettingsNote(l10n.s.cleaningKeepScreenVisibleCaption)
                } header: {
                    Text(l10n.s.cleaningMenuItem)
                }
                .settingsFormSectionAnchor(.cleaningMode)
            }
        }
    }

    private var scratchpadBackgroundOpacityBinding: Binding<Double> {
        Binding(
            get: { ScratchpadSupport.sanitizedBackgroundOpacity(scratchpadBackgroundOpacity) },
            set: { scratchpadBackgroundOpacity = ScratchpadSupport.sanitizedBackgroundOpacity($0) }
        )
    }

    private var scratchpadTextSizeBinding: Binding<Double> {
        Binding(
            get: { ScratchpadSupport.sanitizedTextSize(scratchpadTextSize) },
            set: { scratchpadTextSize = ScratchpadSupport.sanitizedTextSize($0) }
        )
    }
}
