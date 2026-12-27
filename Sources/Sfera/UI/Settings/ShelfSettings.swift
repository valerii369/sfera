// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct ShelfSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var shelf = ShelfService.shared
    @AppStorage(DefaultsKey.shelfEnabled) private var enabled = false
    @AppStorage(DefaultsKey.shelfShortcutEnabled) private var shortcutEnabled = true
    @AppStorage(DefaultsKey.shelfShortcutAddsFinderSelection) private var shortcutAddsFinderSelection = false
    @AppStorage(DefaultsKey.shelfShakeToOpen) private var shake = true
    @AppStorage(DefaultsKey.shelfDropZoneEnabled) private var dropZone = true
    @AppStorage(DefaultsKey.shelfDockPlacement) private var dockPlacement = ShelfDockPlacement.menuBar.rawValue
    @AppStorage(DefaultsKey.notchEnabled) private var islandEnabled = false
    @AppStorage(DefaultsKey.shelfEdgeDragEnabled) private var edgeDrag = false
    @AppStorage(DefaultsKey.shelfCloseAfterDrop) private var closeAfterDrop = false
    @AppStorage(DefaultsKey.shelfRemoveAfterDrop) private var removeAfterDrop = true
    @AppStorage(DefaultsKey.shelfClearOnClose) private var clearOnClose = false
    @AppStorage(DefaultsKey.notchShelf) private var opensInIsland = true
    @State private var showingAppPicker = false
    @State private var islandShowsFiles = NotchSupport.showsFiles()

    var body: some View {
        SettingsForm(l10n.s.shelfName) {
            SettingsSection {
                Toggle(l10n.s.shelfEnable, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in
                        ShelfService.shared.syncWithPreferences()
                    }
                SettingsNote(l10n.s.shelfEnableCaption)
                // Adding the Finder selection asks to control Finder, so the
                // promise only holds while that option is off.
                if !(shortcutEnabled && shortcutAddsFinderSelection) {
                    SettingsSmallLabel(l10n.s.shelfNoPermission, systemImage: "checkmark.shield")
                        .foregroundStyle(.secondary)
                }
            }

            SettingsSection(l10n.s.shelfHowTitle) {
                bullet("1", l10n.s.shelfStep1)
                bullet("2", l10n.s.shelfStep2)
                bullet("3", l10n.s.shelfStep3)
            }

            if enabled {
                // Mirrors the island page's Files choice, which only matters while the island shows Files.
                if islandShowsFiles {
                    SettingsSection {
                        SettingsSegmented(FeatureStrings.notchEditor(l10n.language).destinations, selection: $opensInIsland) {
                            Text(FeatureStrings.notch(l10n.language).title).tag(true)
                            Text(FeatureStrings.notchEditor(l10n.language).separate).tag(false)
                        }
                    }
                }

                SettingsSection {
                    Toggle(l10n.s.shelfShortcutToggle, isOn: $shortcutEnabled)
                        .onChange(of: shortcutEnabled) { _, _ in
                            ShelfService.shared.syncHotkey()
                        }
                    ShortcutPreferenceRow(role: .shelf, isEnabled: shortcutEnabled) {
                        ShelfService.shared.syncHotkey()
                    }
                    if shortcutEnabled, shelf.hotkeyRegistrationFailed {
                        Text(l10n.s.shortcutUnavailable)
                            .font(.settingsSmall)
                            .foregroundStyle(.orange)
                    }
                    if shortcutEnabled {
                        SettingsRows {
                            Toggle(l10n.s.shelfShortcutFinderSelection, isOn: $shortcutAddsFinderSelection)
                            SettingsNote(l10n.s.shelfShortcutFinderSelectionCaption)
                            if shortcutAddsFinderSelection {
                                SettingsNote(l10n.s.cutPasteAutomationNote)
                            }
                        }
                    }
                    SettingsRows {
                        Toggle(l10n.s.shelfShakeToggle, isOn: $shake)
                            .onChange(of: shake) { _, _ in
                                ShelfService.shared.syncDragMonitor()
                            }
                        SettingsNote(l10n.s.shelfShakeCaption)
                    }
                    SettingsRows {
                        Toggle(l10n.s.shelfDropZoneToggle, isOn: $dropZone)
                            .onChange(of: dropZone) { _, _ in
                                ShelfService.shared.syncDragMonitor()
                            }
                        SettingsNote(dockPlacement == ShelfDockPlacement.topCenter.rawValue && !islandOn
                             ? l10n.s.shelfDropZoneCaptionTopCenter : l10n.s.shelfDropZoneCaption)
                    }
                    if dropZone {
                        SettingsRows {
                            SettingsPicker(l10n.s.shelfDockPlacement, selection: $dockPlacement) {
                                Text(l10n.s.shelfDockMenuBar).tag(ShelfDockPlacement.menuBar.rawValue)
                                Text(l10n.s.shelfDockTopCenter).tag(ShelfDockPlacement.topCenter.rawValue)
                            }
                            .disabled(islandOn)
                            .onChange(of: dockPlacement) { _, _ in
                                ShelfService.shared.syncDockedShelf()
                            }
                            if islandOn {
                                SettingsNote(l10n.s.shelfDockIslandNote)
                            }
                        }
                    }
                    SettingsRows {
                        Toggle(l10n.s.shelfEdgeToggle, isOn: $edgeDrag)
                            .onChange(of: edgeDrag) { _, _ in
                                ShelfService.shared.syncDragMonitor()
                            }
                        SettingsNote(l10n.s.shelfEdgeCaption)
                    }
                    Button {
                        ShelfService.shared.summon()
                    } label: {
                        Label(l10n.s.shelfOpenNow, systemImage: "tray.and.arrow.down")
                    }
                }

                SettingsSection(l10n.s.shelfBehaviorTitle) {
                    SettingsRows {
                        Toggle(l10n.s.shelfCloseAfterDrop, isOn: $closeAfterDrop)
                        SettingsNote(l10n.s.shelfCloseAfterDropCaption)
                    }
                    SettingsRows {
                        Toggle(l10n.s.shelfRemoveAfterDrop, isOn: $removeAfterDrop)
                        SettingsNote(l10n.s.shelfRemoveAfterDropCaption)
                    }
                    SettingsRows {
                        Toggle(l10n.s.shelfClearOnClose, isOn: $clearOnClose)
                        SettingsNote(l10n.s.shelfClearOnCloseCaption)
                    }
                }

                SettingsSection(l10n.s.shelfExclusionsTitle) {
                    if sortedExclusions.isEmpty {
                        SettingsNote(l10n.s.shelfExclusionsEmpty)
                    } else {
                        ForEach(sortedExclusions, id: \.self) { bundleID in
                            HStack(spacing: 9) {
                                Image(nsImage: InstalledApps.icon(for: bundleID))
                                    .resizable()
                                    .frame(width: 20, height: 20)
                                Text(InstalledApps.name(for: bundleID))
                                Spacer()
                                Button {
                                    shelf.removeAutomaticExclusion(bundleID)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Button {
                        showingAppPicker = true
                    } label: {
                        Label(l10n.s.autoQuitAddApp, systemImage: "plus")
                    }
                    SettingsNote(l10n.s.shelfExclusionsCaption)
                }
            }
        }
        // The island can be switched on or its modules changed elsewhere while this page is open.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)) { _ in
            islandShowsFiles = NotchSupport.showsFiles()
        }
        .sheet(isPresented: $showingAppPicker) {
            appPickerSheet
        }
    }

    private var islandOn: Bool {
        islandEnabled && NotchSupport.isEnabled()
    }

    private var sortedExclusions: [String] {
        shelf.automaticExclusions.sorted {
            InstalledApps.name(for: $0)
                .localizedCaseInsensitiveCompare(InstalledApps.name(for: $1)) == .orderedAscending
        }
    }

    private var appPickerSheet: some View {
        let excluded = Set(shelf.automaticExclusions)
        return AppPickerView {
            showingAppPicker = false
        } onSelect: { url in
            showingAppPicker = false
            guard let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
            shelf.addAutomaticExclusion(bundleID)
        } loadApps: {
            InstalledApps.installedBundleApplications(excluding: excluded)
        }
    }

    private func bullet(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.settingsAccent))
            Text(text)
                .font(.settingsText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
