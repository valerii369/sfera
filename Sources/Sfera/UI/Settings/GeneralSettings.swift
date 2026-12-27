// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import ServiceManagement

/// App-wide startup and appearance settings.
struct GeneralSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var appearance = AppAppearanceController.shared
    @ObservedObject private var hotkeys = HotkeyManager.shared
    // Seeded from the stored choice so the switch does not flash off while
    // the status read is still on its way.
    @State private var loginRegistration: LaunchAtLoginSupport.Registration =
        UserDefaults.standard.bool(forKey: DefaultsKey.launchAtLoginWanted) ? .enabled : .off
    @State private var loginError: String?
    @State private var loginPending = false
    @State private var loginRefreshID = UUID()
    @AppStorage(DefaultsKey.hotkeyEnabled) private var hotkeyEnabled = true

    private var text: GeneralSettingsStrings { FeatureStrings.generalSettings(l10n.language) }
    private var appearanceStrings: AppearanceStrings { FeatureStrings.appearance(l10n.language) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                Text(l10n.s.tabGeneral).font(.title2.bold())
                basicsCard
                appearanceCard
                if AppFeature.keepAwake.isAvailable {
                    shortcutCard
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(SettingsMetrics.page)
        }
        .onAppear { refreshLaunchAtLogin() }
        .onReceive(NotificationCenter.default.publisher(
            for: LaunchAtLoginSupport.settingsRefreshRequested)) { _ in
            refreshLaunchAtLogin()
        }
    }

    private var basicsCard: some View {
        SettingsCard {
            SettingsRow(symbol: "laptopcomputer", title: l10n.s.launchAtLogin,
                        caption: text.launchAtLoginCaption) {
                HStack {
                    if loginPending { ProgressView().controlSize(.small) }
                    // Waiting on approval it is still registered, so it reads on and
                    // switching it off unregisters it, which also clears the note.
                    Toggle(l10n.s.launchAtLogin, isOn: Binding(
                        get: { loginRegistration != .off },
                        set: { setLaunchAtLogin($0) }
                    ))
                        .labelsHidden()
                        .toggleStyle(PanelSwitchStyle())
                        .disabled(loginPending)
                }
            }
            if loginRegistration == .needsApproval {
                SettingsNote(l10n.s.launchAtLoginNeedsApproval)
                Button(l10n.s.permissionOpenSettings) {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else if let loginError {
                Text(loginError)
                    .font(.settingsSmall)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            SettingsRow(symbol: "globe", title: l10n.s.languageLabel) {
                SettingsMenuPicker(l10n.s.languageLabel, shown: l10n.language.displayName, selection: $l10n.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
            }
        }
    }

    private var appearanceCard: some View {
        SettingsCard(title: appearanceStrings.label) {
            HStack(spacing: 10) {
                ForEach(AppAppearance.allCases) { option in
                    AppearanceChoice(option: option,
                                     title: option.title(appearanceStrings),
                                     selected: appearance.appearance == option) {
                        appearance.appearance = option
                    }
                }
            }
            SettingsNote(text.appearanceCaption)
#if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Divider()
                SettingsRow(symbol: "sparkles", title: appearanceStrings.liquidGlass,
                            caption: text.liquidGlassCaption) { EmptyView() }
                SettingsRows {
                    Toggle(text.liquidGlassOtherWindows, isOn: $appearance.liquidGlassEnabled)
                        .accessibilityLabel("\(appearanceStrings.liquidGlass), \(text.liquidGlassOtherWindows)")
                    Toggle(FeatureStrings.notch(l10n.language).title,
                           isOn: $appearance.notchLiquidGlassEnabled)
                        .accessibilityLabel("\(appearanceStrings.liquidGlass), \(FeatureStrings.notch(l10n.language).title)")
                }
                .toggleStyle(TrailingSwitchToggleStyle())
                .padding(.leading, settingsRowTextInset)
            }
#endif
        }
    }

    private var shortcutCard: some View {
        SettingsCard(title: l10n.s.globalHotkeySection) {
            SettingsRow(symbol: "keyboard", title: l10n.s.hotkeyToggle, caption: l10n.s.hotkeyCaption) {
                Toggle(l10n.s.hotkeyToggle, isOn: $hotkeyEnabled)
                    .labelsHidden()
                    .toggleStyle(PanelSwitchStyle())
                    .onChange(of: hotkeyEnabled) { _, enabled in
                        HotkeyManager.shared.setEnabled(enabled)
                    }
            }
            ShortcutPreferenceRow(role: .keepAwake, isEnabled: hotkeyEnabled) {
                HotkeyManager.shared.syncWithPreferences()
            }
            .padding(.leading, settingsRowTextInset)
            if hotkeyEnabled, hotkeys.registrationFailed {
                Text(l10n.s.shortcutUnavailable)
                    .font(.settingsSmall)
                    .foregroundStyle(.orange)
                    .padding(.leading, settingsRowTextInset)
            }
        }
    }

    // Reads come with every visit and activation, so they update the switch
    // quietly; only a change makes it wait. A read that replaces a change's
    // answer runs after that change, so it frees the switch too.
    private func refreshLaunchAtLogin() {
        let requestID = UUID()
        loginRefreshID = requestID
        LaunchAtLogin.refresh { registration in
            guard loginRefreshID == requestID else { return }
            loginRegistration = registration
            loginError = nil
            loginPending = false
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let requestID = UUID()
        loginRefreshID = requestID
        // Hold the switch where the user put it while the system answers,
        // instead of letting it spring back until the change lands.
        loginRegistration = enabled ? .enabled : .off
        loginError = nil
        loginPending = true
        LaunchAtLogin.setEnabled(enabled) { registration, error in
            guard loginRefreshID == requestID else { return }
            loginRegistration = registration
            // Approval guidance follows current system status, including on a
            // fresh page, instead of retaining an error from a previous attempt.
            loginError = registration == .needsApproval ? nil : error?.localizedDescription
            loginPending = false
        }
    }

}

/// Three little desks with Sfera on each, so the choice needs no reading.
private struct AppearanceChoice: View {
    let option: AppAppearance
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                thumbnail
                    .frame(height: 100)
                    .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.tilePicture, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: SettingsMetrics.tilePicture, style: .continuous)
                            .strokeBorder(selected ? Color.settingsAccent : Color.primary.opacity(0.12),
                                          lineWidth: selected ? 2 : 1)
                    }
                Text(title)
                    .font(.settingsBlock)
                    .foregroundStyle(selected ? Color.settingsSelectedLabel : .primary)
            }
            .frame(maxWidth: .infinity)
            .padding(SettingsMetrics.tile - SettingsMetrics.tilePicture)
            .background(selected ? Color.settingsAccent.opacity(0.08) : Color.clear,
                        in: RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var thumbnail: some View {
        switch option {
        case .light:
            SferaDesk(dark: false)
        case .dark:
            SferaDesk(dark: true)
        case .system:
            ZStack {
                SferaDesk(dark: false)
                SferaDesk(dark: true)
                    .mask(DiagonalHalf())
            }
        }
    }
}

/// The lower-right half of a rectangle, cut corner to corner.
private struct DiagonalHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The idle menu bar glyph, tinted white for dark surfaces.
struct MenuBarGlyph: View {
    /// Observed so the previews follow a newly chosen symbol right away.
    @AppStorage(DefaultsKey.menuBarIconSymbol) private var symbolName = ""

    var body: some View {
        Group {
            if let image = BlackHoleGlyph.mark(symbolName: Defaults.sanitizedMenuBarIconSymbol(symbolName)) {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "circle.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }
        }
        .foregroundStyle(.white)
    }
}
