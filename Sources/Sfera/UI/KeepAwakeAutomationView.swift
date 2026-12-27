// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct KeepAwakeAutomationEditor: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var awake = KeepAwakeManager.shared
    @AppStorage(DefaultsKey.keepAwakeExternalDisplay) private var externalDisplay = false
    @AppStorage(DefaultsKey.keepAwakeConnectedToPower) private var connectedToPower = false
    @AppStorage(DefaultsKey.keepAwakeRunningApps) private var runningApps = false
    @AppStorage(DefaultsKey.keepAwakeAutomationRequireAll) private var requireAll = false

    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            HStack(alignment: .top, spacing: compact ? 6 : 8) {
                conditionTile(
                    title: strings.externalDisplayToggle,
                    icon: "display",
                    selected: externalDisplay
                ) {
                    externalDisplay.toggle()
                    awake.automationPreferencesDidChange()
                }
                conditionTile(
                    title: strings.powerToggle,
                    icon: "powerplug.fill",
                    selected: connectedToPower
                ) {
                    connectedToPower.toggle()
                    awake.automationPreferencesDidChange()
                }
                conditionTile(
                    title: strings.runningAppsToggle,
                    icon: "app.fill",
                    selected: runningApps
                ) {
                    runningApps.toggle()
                    awake.automationPreferencesDidChange()
                }
            }
            // One condition cannot be combined with anything, so the mode
            // would be a control with no effect (issue #1587).
            if selectedConditionCount > 1 {
                Group {
                    if compact {
                        Picker(selection: $requireAll) { matchOptions } label: { EmptyView() }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .controlSize(.small)
                            .font(.system(size: 10, weight: .medium))
                    } else {
                        SettingsSegmented("", selection: $requireAll) { matchOptions }.labelsHidden()
                    }
                }
                .onChange(of: requireAll) { _, _ in
                    awake.automationPreferencesDidChange()
                }
            }
            if runningApps {
                AppBundleList(title: strings.runningAppsListTitle,
                              caption: strings.runningAppsListCaption,
                              addTitle: strings.runningAppsAddButton,
                              removeLabel: strings.runningAppsRemoveButton,
                              bundleIDs: awake.runningAppBundleIDs,
                              reachesEveryApp: true,
                              onAdd: { saveRunningApps(awake.runningAppBundleIDs + [$0]) },
                              onRemove: { id in saveRunningApps(awake.runningAppBundleIDs.filter { $0 != id }) })
            }
        }
    }

    @ViewBuilder private var matchOptions: some View {
        Text(strings.matchAny).tag(false)
        Text(strings.matchAll).tag(true)
    }

    private var selectedConditionCount: Int {
        [externalDisplay, connectedToPower, runningApps].filter { $0 }.count
    }

    private var strings: KeepAwakeAutomationStrings {
        FeatureStrings.keepAwakeAutomation(l10n.language)
    }

    private func saveRunningApps(_ bundleIDs: [String]) {
        let sanitized = Defaults.sanitizedBundleIdentifierList(bundleIDs)
        UserDefaults.standard.set(sanitized, forKey: DefaultsKey.keepAwakeRunningAppBundleIDs)
        awake.automationPreferencesDidChange()
    }

    /// The panel's glass look, as in the active-icon picker above it.
    private var glass: Bool { !compact || PanelSurface.usesOwnWindow }

    @ViewBuilder
    private func conditionTile(title: String,
                               icon: String,
                               selected: Bool,
                               action: @escaping () -> Void) -> some View {
        if glass {
            glassTile(title: title, icon: icon, selected: selected, action: action)
        } else {
            stockTile(title: title, icon: icon, selected: selected, action: action)
        }
    }

    /// A rounded tile with the icon over a one-line name, ringed in the
    /// accent when on, like the chosen active icon; the name in full is the
    /// tooltip.
    private func glassTile(title: String,
                           icon: String,
                           selected: Bool,
                           action: @escaping () -> Void) -> some View {
        // Rounded like the panel's cards, not like its capsules.
        let shape = RoundedRectangle(cornerRadius: compact ? 12 : SettingsMetrics.tile, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .frame(height: 18)
                PanelOneLineText(text: title)
                    .font(compact ? .system(size: 10, weight: .medium) : .settingsBlock)
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: compact ? 56 : 66)
            .background(shape.fill(selected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.06)))
            .overlay(shape.strokeBorder(selected ? Color.accentColor.opacity(0.75) : Color.secondary.opacity(0.13),
                                        lineWidth: selected ? 1.2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func stockTile(title: String,
                           icon: String,
                           selected: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    Spacer(minLength: 4)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(7)
            .frame(maxWidth: .infinity, minHeight: 65, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor.opacity(0.32) : Color.primary.opacity(0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

}
