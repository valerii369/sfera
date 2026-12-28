// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI

extension Notification.Name {
    static let menuPanelWillShow = Notification.Name("SferaMenuPanelWillShow")
}

struct MenuPanelFocusRequest: Equatable {
    let target: MenuPanelFocusTarget
    let serial: Int
}

enum MenuPanelFocusTarget: Equatable {
    case normal
    case section(PanelSectionID)
    case metric(MetricDetailKind)
}

final class MenuPanelFocus: ObservableObject {
    static let shared = MenuPanelFocus()

    @Published private(set) var request: MenuPanelFocusRequest?
    @Published private(set) var activeMetric: MetricDetailKind?
    @Published private(set) var isSwitchingMetricAnchor = false
    @Published private(set) var popoverIsVisible = false
    private var serial = 0

    private init() {}

    func showNormalPanel() {
        serial += 1
        activeMetric = nil
        request = MenuPanelFocusRequest(target: .normal, serial: serial)
    }

    func focus(_ section: PanelSectionID) {
        serial += 1
        activeMetric = nil
        request = MenuPanelFocusRequest(target: .section(section), serial: serial)
    }

    func focus(_ metric: MetricDetailKind) {
        serial += 1
        activeMetric = metric
        request = MenuPanelFocusRequest(target: .metric(metric), serial: serial)
    }

    func clearMetricFocus() {
        activeMetric = nil
    }

    func setSwitchingMetricAnchor(_ switching: Bool) {
        isSwitchingMetricAnchor = switching
    }

    func setPopoverVisible(_ visible: Bool) {
        guard popoverIsVisible != visible else { return }
        popoverIsVisible = visible
    }
}

/// Content of the menu bar popover: keep-awake controls, the volume mixer and
/// the system monitor.
struct MenuPanelView: View {
    @AppStorage(DefaultsKey.showUpdateInWindows) private var showUpdateInWindows = false
    var notchSize: CGSize? = nil
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var updates = UpdateService.shared
    @ObservedObject private var panelFocus = MenuPanelFocus.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(DefaultsKey.monitorShowMixer) private var showMixer = true
    @AppStorage(DefaultsKey.monitorShowSystem) private var showSystem = true
    @AppStorage(DefaultsKey.monitorShowNetwork) private var showNetwork = true
    @AppStorage(DefaultsKey.monitorShowDisk) private var showDisk = true
    @AppStorage(DefaultsKey.monitorShowPower) private var showPower = true
    @AppStorage(DefaultsKey.panelShowKeepAwake) private var showKeepAwake = true
    @AppStorage(DefaultsKey.panelShowUtilities) private var showUtilities = true
    @AppStorage(DefaultsKey.panelShowControls) private var showControls = true
    @AppStorage(DefaultsKey.panelShowWallpaper) private var showWallpaper = true
    @AppStorage(DefaultsKey.panelShowEdgeLight) private var showEdgeLight = true
    @AppStorage(DefaultsKey.panelSectionOrder) private var sectionOrderRaw = ""
    @State private var navigableContentHeight: CGFloat = 0
    @State private var metricContentHeight: CGFloat = 0
    @State private var updateBannerHeight: CGFloat = 0
    @State private var selectedSection: PanelSectionID = PanelLayout.order.first ?? .keepAwake
    @State private var selectedMetric: MetricDetailKind?
    @FocusState private var focusedSection: PanelSectionID?

    /// Cap the panel to the usable screen height so it never overflows the menu
    /// bar; taller content scrolls inside. Measured against the display the
    /// menu bar icon is on, which is not always the one holding the key window.
    /// The popover's window is the panel plus 13 pt for the arrow and 13 pt
    /// below it, and a window taller than the usable height makes AppKit open
    /// the popover beside the icon instead of under it. The cap leaves those
    /// 26 pt and 2 more.
    private var maxHeight: CGFloat {
        let anchored = PanelInteractionState.shared.anchorScreen
            .flatMap { anchor in anchor.isStillAttached ? anchor : nil }
        return max(360, ((anchored ?? NSScreen.withMenuBar)?.visibleFrame.height ?? 760) - 28)
    }

    var body: some View {
        Group {
            if let notchSize {
                embeddedPanel(size: notchSize)
            } else if selectedMetric != nil {
                metricPanel
            } else {
                navigablePanel
            }
        }
        // Inner bordered buttons ("Grant access", "Recent captures"…) as capsules,
        // like the OpenMontage glass buttons; the footer buttons draw their own shape.
        .buttonBorderShape(.capsule)
        .onAppear {
            applyFocus(panelFocus.request)
            KeepAwakeManager.shared.refreshPasswordlessStatus()
            syncMonitorSampling()
        }
        .onReceive(NotificationCenter.default.publisher(for: .menuPanelWillShow)) { _ in
            syncMonitorSampling()
        }
        .onDisappear {
            if !panelFocus.isSwitchingMetricAnchor {
                SystemMonitor.shared.setMenuPanelNeeds(.none)
            }
        }
        .onChange(of: monitorNeeds) { _, _ in
            syncMonitorSampling()
        }
        .onChange(of: updates.state) { _, state in
            if !state.showsMenuPanelBanner {
                updateBannerHeight = 0
            }
        }
        .onChange(of: panelFocus.request) { _, request in
            applyFocus(request)
        }
        .onChange(of: focusedSection) { _, section in
            if let section { selectedSection = section }
        }
    }

    private var monitorNeeds: SystemMonitorPanelNeeds {
        if let selectedMetric {
            return selectedMetric.monitorNeeds
        }
        switch activeSection {
        case .system: return SystemMonitorPanelNeeds(system: true)
        case .network: return SystemMonitorPanelNeeds(network: true)
        case .disk: return SystemMonitorPanelNeeds(disk: true)
        case .power: return SystemMonitorPanelNeeds(power: true, powerCard: true)
        default: return .none
        }
    }

    private func syncMonitorSampling() {
        SystemMonitor.shared.setMenuPanelNeeds(monitorNeeds)
    }

    private func applyFocus(_ request: MenuPanelFocusRequest?) {
        guard let request else { return }
        switch request.target {
        case .normal:
            selectedMetric = nil
        case .section(let section):
            guard isSectionVisible(section) else { return }
            selectedMetric = nil
            selectedSection = section
            focusedSection = section
        case .metric(let metric):
            focusedSection = nil
            selectedMetric = metric
            selectedSection = metric.panelSection
        }
    }

    /// Uses the same sections and actions inside an existing surface. The
    /// host already supplies the title and material; one native scroll view
    /// keeps long sections usable without nesting two scroll regions.
    private func embeddedPanel(size: CGSize) -> some View {
        VStack(spacing: 12) {
            Group {
                if let selectedMetric { metricNavigationHeader(selectedMetric) }
                else { sectionNavigation }
            }
            .frame(height: 38)
            // No buttons under the content: Settings is in the island's top
            // row, Quit in the menu bar icon's own menu.
            OverlayScrollView(measuredHeight: $navigableContentHeight) {
                Group {
                    if let selectedMetric { MetricDetailView(kind: selectedMetric) }
                    else { section(for: activeSection, collapsible: false) }
                }
                .frame(width: size.width)
                .environment(\.notchPresentation, true)
                .environment(\.colorScheme, .dark)
            }
            .frame(width: size.width, height: max(0, size.height - 50))
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 18, bottomTrailingRadius: 18, style: .continuous))
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private var navigablePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Only a banner that shows takes a place, and the stack's gap with it.
            if updates.state.showsMenuPanelBanner {
                UpdateBanner()
                    .reportHeight($updateBannerHeight)
            }
            header
            sectionNavigation

            OverlayScrollView(measuredHeight: $navigableContentHeight) {
                VStack(alignment: .leading, spacing: 12) {
                    section(for: activeSection, collapsible: false)
                }
                .frame(width: PanelSurface.contentWidth)
            }
            .frame(width: PanelSurface.contentWidth, height: navigableScrollHeight)

            pinnedFooter
        }
        .padding(12)
        .frame(width: PanelSurface.contentWidth + 24, height: navigablePanelHeight, alignment: .top)
        .panelGlassSurface()
    }

    private var metricPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Only a banner that shows takes a place, and the stack's gap with it.
            if updates.state.showsMenuPanelBanner {
                UpdateBanner()
                    .reportHeight($updateBannerHeight)
            }
            header

            if let selectedMetric {
                metricNavigationHeader(selectedMetric)
                OverlayScrollView(measuredHeight: $metricContentHeight) {
                    MetricDetailView(kind: selectedMetric)
                        .frame(width: PanelSurface.contentWidth)
                }
                .frame(width: PanelSurface.contentWidth, height: metricScrollHeight)
            }

            pinnedFooter
        }
        .padding(12)
        .frame(width: PanelSurface.contentWidth + 24, height: metricPanelHeight, alignment: .top)
        .panelGlassSurface()
    }

    /// The major sections in the user's saved order. Reading `sectionOrderRaw`
    /// (the @AppStorage backing) establishes the dependency so reordering in
    /// Settings refreshes the live panel; PanelLayout fills in any sections the
    /// saved order omits.
    private var orderedSections: [PanelSectionID] {
        _ = sectionOrderRaw
        return PanelLayout.order
    }

    private var visibleSections: [PanelSectionID] {
        orderedSections.filter(isSectionVisible)
    }

    private var activeSection: PanelSectionID {
        visibleSections.contains(selectedSection) ? selectedSection : (visibleSections.first ?? .keepAwake)
    }

    private var navigableScrollHeight: CGFloat {
        let measured = navigableContentHeight == 0 ? estimatedNavigableContentHeight : navigableContentHeight
        return min(measured, max(80, maxHeight - navigableChromeHeight))
    }

    private var navigablePanelHeight: CGFloat {
        min(maxHeight, max(220, navigableScrollHeight + navigableChromeHeight))
    }

    private var metricScrollHeight: CGFloat {
        let measured = metricContentHeight == 0 ? estimatedMetricContentHeight : metricContentHeight
        return min(measured, max(80, maxHeight - metricChromeHeight))
    }

    private var metricPanelHeight: CGFloat {
        min(maxHeight, max(220, metricScrollHeight + metricChromeHeight))
    }

    private var navigableChromeHeight: CGFloat {
        // Own window: exactly what is around the scroll area, so the gap under
        // the footer is the same 12 pt as above and at the sides — 12 + 12
        // padding, tabs 38, two 12 pt gaps, footer 33 + 4. The stock popover
        // keeps its rounder estimate.
        chromeHeight(ownWindow: 24 + 38 + 12 + 12 + 37)
    }

    private var metricChromeHeight: CGFloat {
        // As above with the metric's back row (24) in place of the tabs.
        chromeHeight(ownWindow: 24 + 24 + 12 + 12 + 37)
    }

    private func chromeHeight(ownWindow: CGFloat) -> CGFloat {
        let bannerHeight = updates.state.showsMenuPanelBanner
            ? (max(updateBannerHeight, 48) + 12)
            : 0
        // The header's mark: 28 pt and the stack's 12 pt gap. It is left out
        // while the glass update card carries the mark instead.
        let headerHeight: CGFloat = updateCardShowsMark ? 0 : 40
        guard PanelSurface.usesOwnWindow else { return 140 + headerHeight + bannerHeight }
        // The glass surface reaches a few points past the content's frame at
        // the sides; 7 pt more at the bottom gives the footer the same visible gap.
        return ownWindow + headerHeight + bannerHeight + 7
    }

    private var estimatedNavigableContentHeight: CGFloat {
        switch activeSection {
        case .keepAwake: return 250
        case .mixer: return 250
        case .system: return 460
        case .network: return 190
        case .disk: return 360
        case .power: return 170
        case .utilities: return 500
        case .controls: return 360
        case .wallpaper: return 480
        case .edgeLight: return 250
        }
    }

    private var estimatedMetricContentHeight: CGFloat {
        guard let selectedMetric else { return 320 }
        switch selectedMetric {
        case .cpu, .gpu, .memory: return 430
        case .network: return 330
        case .disk: return 360
        case .battery, .power: return 360
        }
    }

    /// Renders the section for an id, honoring its "show in panel" toggle. Each
    /// section self-hides when it has nothing to show, so the order is stable
    /// whether or not a section is currently populated.
    @ViewBuilder
    private func section(for id: PanelSectionID, collapsible: Bool = true) -> some View {
        switch id {
        case .keepAwake: KeepAwakeCard(collapsible: collapsible)
        case .mixer: if showMixer { MixerSection(collapsible: collapsible) }
        case .system:
            if showSystem {
                SystemSection(collapsible: collapsible)
            }
        case .network: if showNetwork { NetworkSection(collapsible: collapsible) }
        case .disk: if showDisk { DiskSection(collapsible: collapsible) }
        case .power: if showPower { PowerSection(collapsible: collapsible) }
        case .utilities: UtilitiesSection(collapsible: collapsible, startCleaning: startCleaning)
        case .controls: QuickControlsSection(collapsible: collapsible)
        case .wallpaper: if showWallpaper { WallpaperSection(collapsible: collapsible) }
        case .edgeLight: if showEdgeLight { EdgeLightPanelCard(collapsible: collapsible) }
        }
    }

    /// The rule lives in PanelLayout; reading the @AppStorage values here is
    /// what keeps the tabs refreshing when Settings flips one of them.
    private func isSectionVisible(_ id: PanelSectionID) -> Bool {
        _ = (showKeepAwake, showMixer, showSystem, showNetwork,
             showDisk, showPower, showUtilities, showControls, showWallpaper,
             showEdgeLight)
        return PanelLayout.isVisibleInPanel(id)
    }

    private var sectionNavigation: some View {
        HStack(spacing: 2) {
            ForEach(visibleSections) { id in
                let isActive = activeSection == id
                Button {
                    selectedSection = id
                    focusedSection = id
                } label: {
                    Image(systemName: id.symbolName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focused($focusedSection, equals: id)
                // The chosen tab is white, not the system accent: with a
                // graphite accent it read as grey on the dark glass.
                .foregroundStyle(isActive ? (notchSize != nil || colorScheme != .light ? Color.white : Color.primary)
                                          : Color.secondary.opacity(0.86))
                .background(
                    Capsule()
                        .fill(isActive ? navigationActiveFill : Color.clear)
                )
                .help(id.title(l10n.s))
                // Icon-only tabs: VoiceOver reads the section name, not the
                // symbol's, and hears which one is showing.
                .accessibilityLabel(id.title(l10n.s))
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
        .padding(4)
        // A capsule with capsule tabs, matching the glass update card.
        .background(
            Capsule()
                .fill(notchSize != nil ? Color.white.opacity(0.065) : PanelSurface.cardFill(for: colorScheme))
        )
        .overlay(
            Capsule()
                .strokeBorder(notchSize != nil ? Color.clear : PanelSurface.border(for: colorScheme), lineWidth: 0.7)
        )
    }

    private var navigationActiveFill: Color {
        if notchSize != nil { return .white.opacity(0.16) }
        // No chip in the panel: the white icon alone marks the chosen tab.
        return .clear
    }

    private func metricNavigationHeader(_ kind: MetricDetailKind) -> some View {
        HStack(spacing: 8) {
            Button {
                selectedMetric = nil
                selectedSection = kind.panelSection
                MenuPanelFocus.shared.clearMetricFocus()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(PanelSurface.cardFill(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 0.7)
            )

            Label(kind.title(l10n.s), systemImage: kind.symbolName)
                .font(.system(size: 12.5, weight: .semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Starts cleaning mode and closes the panel so the lock overlay is the only
    /// thing on screen. The footer button and the right-click menu both call this.
    private func startCleaning() {
        // Close the panel first so, if activate() has to show the Accessibility
        // alert, it isn't stranded on top of the still-open panel.
        appDelegate()?.closePopover()
        CleaningModeManager.shared.activate()
    }

    @ViewBuilder
    private var header: some View {
        if !updateCardShowsMark {
            MenuPanelHeader()
        }
    }

    /// The glass update card already carries the app's mark in its ring, so the
    /// header's mark would be a second one right under it.
    private var updateCardShowsMark: Bool {
        guard showUpdateInWindows, PanelSurface.usesOwnWindow, case .available = updates.state else { return false }
        return true
    }

    /// The footer at the panel's bottom edge. The panel's height is an
    /// estimate with a few points to spare; they used to be split above and
    /// below the content, so the top gap was wider than the 12 pt at the
    /// sides. Now the content starts 12 pt from the top and any spare points
    /// sit above the footer.
    private var pinnedFooter: some View {
        footer.frame(maxHeight: .infinity, alignment: .bottom)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            footerButton(l10n.s.panelSettings,
                         systemImage: "gearshape",
                         horizontalPadding: 7) {
                // The hosted utility's own page, or the general one from the
                // panel's lists: the router is sticky, so it is set every time.
                SettingsRouter.shared.page = PanelInteractionState.shared.hostedSettingsPage ?? .general
                appDelegate()?.openSettingsWindow()
            }

            footerButton(l10n.s.panelQuit,
                         systemImage: "power",
                         horizontalPadding: 7) {
                NSApp.terminate(nil)
            }
        }
        .frame(maxWidth: .infinity)
        // The glass buttons are the update button's height (OMGlassButtonStyle).
        .frame(height: PanelSurface.usesOwnWindow && notchSize == nil ? 33 : 30)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func footerButton(_ title: String, systemImage: String,
                              horizontalPadding: CGFloat = 8,
                              action: @escaping () -> Void) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *), PanelSurface.usesOwnWindow, notchSize == nil {
            // The same glass capsule as the update card's "Update" button.
            Button(action: action) {
                Label(title, systemImage: systemImage)
                    // The update button's type, so the two read as one size.
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.3), radius: 1.2, y: 0.4)
                    .padding(.horizontal, horizontalPadding)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(OMGlassButtonStyle())
            .environment(\.colorScheme, .dark)
        } else {
            stockFooterButton(title, systemImage: systemImage,
                              horizontalPadding: horizontalPadding, action: action)
        }
#else
        stockFooterButton(title, systemImage: systemImage,
                          horizontalPadding: horizontalPadding, action: action)
#endif
    }

    private func stockFooterButton(_ title: String, systemImage: String,
                                   horizontalPadding: CGFloat,
                                   action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .minimumScaleFactor(0.78)
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, horizontalPadding)
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(notchSize != nil ? .black : PanelSurface.cardFill(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 0.8)
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}

private struct MenuPanelHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        ZStack {
            HStack(spacing: 9) {
                BrandMark(width: 30, tint: markTint)
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(AppInfo.name)
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(l10n.s.versionPrefix) \(AppInfo.version)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            if AppInfo.isBeta {
                HStack {
                    Text(l10n.s.betaBadgeLabel.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.18))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())

                    Spacer()

                    Button {
                        appDelegate()?.openFeedbackWindow()
                    } label: {
                        Image(systemName: "bubble.left.and.text.bubble.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(FeatureStrings.feedback(l10n.language).openButton)
                }
            }
        }
        .frame(height: 28)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
    }

    private var markTint: Color {
        colorScheme == .light ? Color(white: 0.03) : .white
    }
}

private enum UtilityPanelItem: String, PanelOrderItem, Identifiable {
    // Case order IS the default panel order (PanelLayout.itemOrder falls back
    // to allCases). Screenshot leads in 3.1.13; existing orders that predate it
    // are migrated once without disturbing the rest of the user's layout.
    case screenshot, cleaner, clipboard, windowLayout,
         uninstaller, cleaning, screenOCR, scratchpad, screenRecorder

    var id: String { rawValue }

    /// The hub feature behind the tile; off in the hub removes it everywhere,
    /// including the edit and hidden lists.
    var feature: AppFeature {
        switch self {
        case .cleaner: return .cleaner
        case .clipboard: return .clipboardHistory
        case .windowLayout: return .windowLayout
        case .uninstaller: return .uninstaller
        case .cleaning: return .cleaningMode
        case .screenOCR: return .screenOCR
        case .screenshot: return .screenshot
        case .screenRecorder: return .screenRecorder
        case .scratchpad: return .scratchpad
        }
    }
}

struct UtilitiesSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @State private var showUninstaller = false
    @State private var showCleanerPanel = false
    @State private var showClipboardPanel = false
    @State private var showRecentCapturesPanel = false
    @State private var showWindowLayoutPanel = false
    @AppStorage(DefaultsKey.panelUtilityCleaning) private var showCleaning = true
    @AppStorage(DefaultsKey.panelUtilityUninstaller) private var showUninstallerAction = true
    @AppStorage(DefaultsKey.panelUtilityCleaner) private var showCleanerAction = true
    @AppStorage(DefaultsKey.panelUtilityClipboard) private var showClipboard = true
    @AppStorage(DefaultsKey.panelUtilityWindowLayout) private var showWindowLayout = true
    @AppStorage(DefaultsKey.panelUtilityScreenOCR) private var showScreenOCR = true
    @AppStorage(DefaultsKey.panelUtilityScreenshot) private var showScreenshot = true
    @AppStorage(DefaultsKey.panelUtilityScratchpad) private var showScratchpad = true
    @AppStorage(DefaultsKey.panelUtilityScreenRecorder) private var showScreenRecorder = true
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @AppStorage(DefaultsKey.clipboardHistoryEnabled) private var clipboardEnabled = false
    @AppStorage(DefaultsKey.panelUtilityOrder) private var utilityOrderRaw = ""
    @State private var draggingItem: UtilityPanelItem?
    var collapsible = true
    var startCleaning: () -> Void

    var body: some View {
        PanelSection(.utilities, title: l10n.s.utilitiesSection, collapsible: collapsible,
                     supportsEditing: true,
                     editButtonVisible: !isHostingUtility,
                     resetAction: resetPanelDefaults) { editing in
            if showUninstaller {
                PanelUninstallerView {
                    showUninstaller = false
                }
            } else if showCleanerPanel {
                PanelCleanerView {
                    showCleanerPanel = false
                }
            } else if showClipboardPanel {
                PanelClipboardView {
                    PanelInteractionState.shared.viewKeepsPopoverOpen = false
                    showClipboardPanel = false
                }
            } else if showRecentCapturesPanel {
                PanelRecentCapturesView {
                    PanelInteractionState.shared.viewKeepsPopoverOpen = false
                    showRecentCapturesPanel = false
                }
            } else if showWindowLayoutPanel {
                PanelWindowLayoutView {
                    PanelInteractionState.shared.viewKeepsPopoverOpen = false
                    showWindowLayoutPanel = false
                }
            } else {
                PanelRowGroup(items: items(editing: editing)) { item in
                    PanelReorderableItem(item: item,
                                         isEnabled: editing,
                                         previewsAsCard: true,
                                         order: itemOrderBinding,
                                         dragging: $draggingItem) {
                        itemView(item, editing: editing)
                    }
                }
            }
        }
        .onChange(of: isHostingUtility) { _, keepsOpen in
            PanelInteractionState.shared.viewKeepsPopoverOpen = keepsOpen
        }
        .onChange(of: hostedSettingsPage) { _, page in
            PanelInteractionState.shared.hostedSettingsPage = page
        }
        .onDisappear {
            // Another section, or a metric, replacing this one takes the
            // tool off screen with it; a closed panel does not, and keeps it.
            PanelInteractionState.shared.viewKeepsPopoverOpen = false
            PanelInteractionState.shared.hostedSettingsPage = nil
        }
    }

    /// The Settings page that belongs to whichever tool the section is
    /// showing, derived from the same state as `isHostingUtility` so every
    /// hosted tool is covered by the one list. Mirrored by the `onChange`
    /// beside it, and cleared only where this section leaves the screen.
    private var hostedSettingsPage: SettingsPage? {
        if showUninstaller { return .uninstaller }
        if showCleanerPanel { return .cleaner }
        if showClipboardPanel { return .clipboard }
        if showRecentCapturesPanel { return .screenshot }
        if showWindowLayoutPanel { return .windowLayout }
        return nil
    }

    /// True while the section is showing one of the tools instead of its own
    /// list. A hosted tool turns the panel into a work surface, so clicks
    /// elsewhere in the app must not dismiss it.
    private var isHostingUtility: Bool {
        showUninstaller || showCleanerPanel || showClipboardPanel
            || showRecentCapturesPanel || showWindowLayoutPanel
    }

    private var cleaningNeedsAccessibility: Bool {
        showCleaning && !permissions.accessibility
    }

    private var cleaningCaption: String {
        cleaningNeedsAccessibility
            ? "\(l10n.s.permissionRequired): \(l10n.s.permissionAccessibility)"
            : l10n.s.cleaningPanelCaption
    }

    private var orderedItems: [UtilityPanelItem] {
        _ = utilityOrderRaw
        return PanelLayout.itemOrder(UtilityPanelItem.self, key: DefaultsKey.panelUtilityOrder)
    }

    private var itemOrderBinding: Binding<[UtilityPanelItem]> {
        Binding {
            orderedItems
        } set: { newValue in
            PanelLayout.setItemOrder(newValue, key: DefaultsKey.panelUtilityOrder)
        }
    }

    private func items(editing: Bool) -> [UtilityPanelItem] {
        orderedItems.filter { $0.feature.isAvailable && (editing || isVisible($0)) }
    }

    private func isVisible(_ item: UtilityPanelItem) -> Bool {
        switch item {
        case .clipboard: return showClipboard
        case .windowLayout: return showWindowLayout
        case .uninstaller: return showUninstallerAction
        case .cleaner: return showCleanerAction
        case .cleaning: return showCleaning
        case .screenOCR: return showScreenOCR
        case .scratchpad: return showScratchpad
        case .screenshot: return showScreenshot
        case .screenRecorder: return showScreenRecorder
        }
    }

    @ViewBuilder
    private func itemView(_ item: UtilityPanelItem, editing: Bool) -> some View {
        switch item {
        case .clipboard:
            UtilityActionButton(title: FeatureStrings.clipboard(l10n.language).title,
                                caption: clipboardEnabled
                                    ? FeatureStrings.clipboard(l10n.language).caption
                                    : FeatureStrings.clipboard(l10n.language).disabled,
                                systemImage: "doc.on.clipboard",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showClipboard,
                                // In the glass panel the "turn on history" hint waits in the
                                // tooltip too, so the row stays one line like the others.
                                captionStaysVisible: !clipboardEnabled && !PanelSurface.usesOwnWindow,
                                shortcutHint: shortcutHint(.clipboard),
                                action: {
                                    showClipboardPanel = true
                                })
        case .windowLayout:
            UtilityActionButton(title: FeatureStrings.windowLayout(l10n.language).title,
                                caption: FeatureStrings.windowLayout(l10n.language).caption,
                                systemImage: "rectangle.3.group",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showWindowLayout,
                                action: {
                                    showWindowLayoutPanel = true
                                })
        case .uninstaller:
            UtilityActionButton(title: l10n.s.uninstallerName,
                                caption: l10n.s.uninstallerEnableCaption,
                                systemImage: "trash",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showUninstallerAction,
                                action: {
                                    showUninstaller = true
                                })
        case .cleaner:
            UtilityActionButton(title: l10n.s.cleanerName,
                                caption: l10n.s.cleanerPanelCaption,
                                systemImage: "sparkle",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showCleanerAction,
                                action: {
                                    showCleanerPanel = true
                                })
        case .cleaning:
            UtilityActionButton(title: l10n.s.cleaningMenuItem,
                                caption: cleaningCaption,
                                systemImage: "keyboard",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showCleaning,
                                needsAttention: cleaningNeedsAccessibility,
                                permissionButtonTitle: l10n.s.permissionRequest,
                                permissionAction: cleaningNeedsAccessibility ? grantAccessibility : nil,
                                action: startCleaning)
        case .screenOCR:
            UtilityActionButton(title: l10n.s.ocrName,
                                caption: ocrCaption,
                                systemImage: "text.viewfinder",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showScreenOCR,
                                needsAttention: !permissions.screenRecording,
                                permissionButtonTitle: l10n.s.permissionRequest,
                                permissionAction: permissions.screenRecording ? nil : grantScreenRecordingPermission,
                                shortcutHint: shortcutHint(.screenOCR),
                                action: {
                                    appDelegate()?.closePopover()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                        ScreenTextService.shared.capture()
                                    }
                                })
        case .screenshot:
            UtilityActionButton(title: FeatureStrings.screenshot(l10n.language).pageTitle,
                                caption: screenshotCaption,
                                systemImage: "camera.viewfinder",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showScreenshot,
                                needsAttention: !permissions.screenRecording,
                                permissionButtonTitle: l10n.s.permissionRequest,
                                permissionAction: permissions.screenRecording ? nil : grantScreenRecordingPermission,
                                shortcutHint: shortcutHint(.screenshot),
                                accessoryTitle: FeatureStrings.recentCaptures(l10n.language).title,
                                accessorySystemImage: "clock.arrow.circlepath",
                                accessoryAction: showRecentCaptures,
                                action: {
                                    appDelegate()?.closePopover()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                        ScreenshotService.shared.capture()
                                    }
                                })
        case .screenRecorder:
            UtilityActionButton(title: screenRecorderTitle,
                                caption: screenRecorderCaption,
                                systemImage: recorder.isRecording ? "stop.circle" : "record.circle",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showScreenRecorder,
                                needsAttention: !permissions.screenRecording,
                                captionStaysVisible: recorder.isRecording,
                                permissionButtonTitle: l10n.s.permissionRequest,
                                permissionAction: permissions.screenRecording ? nil : grantScreenRecordingPermission,
                                shortcutHint: shortcutHint(.screenRecorder),
                                accessoryTitle: recorder.isRecording
                                    ? nil
                                    : FeatureStrings.recentCaptures(l10n.language).title,
                                accessorySystemImage: "clock.arrow.circlepath",
                                accessoryAction: recorder.isRecording ? nil : showRecentCaptures,
                                action: {
                                    appDelegate()?.closePopover()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                        ScreenRecorderService.shared.toggle()
                                    }
                                })
        case .scratchpad:
            UtilityActionButton(title: FeatureStrings.scratchpad(l10n.language).pageTitle,
                                caption: FeatureStrings.scratchpad(l10n.language).panelCaption,
                                systemImage: "note.text",
                                isEditing: editing,
                                showsDragHandle: true,
                                visibility: $showScratchpad,
                                shortcutHint: shortcutHint(.scratchpad),
                                action: {
                                    appDelegate()?.closePopover()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                        ScratchpadService.shared.show()
                                    }
                                })
        }
    }

    /// The row's key hint: only when the shortcut is actually REGISTERED,
    /// using the same gates the services use (the clipboard needs both the
    /// feature and its shortcut toggle), so the badge never advertises a
    /// combo that does nothing.
    private func shortcutHint(_ role: GlobalShortcutRole) -> String? {
        guard role.isAvailable(using: { $0.isAvailable }),
              role.requiredEnableKeys.allSatisfy({ UserDefaults.standard.bool(forKey: $0) })
        else { return nil }
        return role.savedShortcut.displayString
    }

    private var ocrCaption: String {
        permissions.screenRecording
            ? l10n.s.ocrCaption
            : "\(l10n.s.permissionRequired): \(l10n.s.permissionScreenRecording)"
    }

    /// While a recording runs the tile becomes the way to end it, so the
    /// panel never shows an action the person cannot take.
    private var screenRecorderTitle: String {
        let strings = FeatureStrings.recorder(l10n.language)
        return recorder.isRecording ? strings.stopButton : strings.pageTitle
    }

    private var screenRecorderCaption: String {
        guard permissions.screenRecording else {
            return "\(l10n.s.permissionRequired): \(l10n.s.permissionScreenRecording)"
        }
        let strings = FeatureStrings.recorder(l10n.language)
        return recorder.isRecording
            ? RecorderSupport.elapsedLabel(seconds: recorder.elapsedSeconds)
            : strings.panelCaption
    }

    private var screenshotCaption: String {
        permissions.screenRecording
            ? FeatureStrings.screenshot(l10n.language).panelCaption
            : "\(l10n.s.permissionRequired): \(l10n.s.permissionScreenRecording)"
    }

    private func grantScreenRecordingPermission() {
        Permissions.shared.requestScreenRecording()
    }

    private func showRecentCaptures() {
        showRecentCapturesPanel = true
    }

    private func resetPanelDefaults() {
        PanelLayout.resetItemOrder(key: DefaultsKey.panelUtilityOrder)
        utilityOrderRaw = ""
        showClipboard = true
        showWindowLayout = true
        showUninstallerAction = true
        showCleanerAction = true
        showCleaning = true
        showScreenOCR = true
        showScreenshot = true
        showScratchpad = true
    }

    private func grantAccessibility() {
        Permissions.shared.requestAccessibility()
        Permissions.shared.openAccessibilitySettings()
    }
}

private enum ControlPanelItem: String, PanelOrderItem, Identifiable {
    case switcher, autoQuit, shelf, windowMaximize, dockPreview,
         dockClick, dockClickHide, dockClickCycle, radialMenu, notch, spacesOrder

    var id: String { rawValue }

    /// The hub feature behind the toggle; off in the hub removes the row
    /// everywhere, including the edit and hidden lists.
    var feature: AppFeature {
        switch self {
        case .switcher: return .switcher
        case .autoQuit: return .autoQuit
        case .shelf: return .shelf
        case .windowMaximize: return .windowMaximizer
        case .dockPreview: return .dockPreview
        case .dockClick, .dockClickHide, .dockClickCycle: return .dockClick
        case .notch: return .notch
        case .spacesOrder: return .spacesOrder
        case .radialMenu: return .radialMenu
        }
    }
}

/// Groups the quick controls so the section stays short: categories start
/// collapsed and remember whether the user opened them.
private enum ControlCategory: String, CaseIterable, Identifiable {
    case windows, inputDevices, files

    var id: String { rawValue }

    static func category(for item: ControlPanelItem) -> ControlCategory {
        switch item {
        case .switcher, .dockPreview, .dockClick, .dockClickHide, .dockClickCycle, .windowMaximize, .autoQuit, .notch,
             .spacesOrder:
            return .windows
        case .radialMenu:
            return .inputDevices
        case .shelf:
            return .files
        }
    }
}

struct QuickControlsSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var switcher = AppSwitcher.shared
    @ObservedObject private var dockPreview = DockPreviewService.shared
    @ObservedObject private var autoQuit = AutoQuitService.shared
    @ObservedObject private var windowMaximizer = WindowMaximizer.shared
    @ObservedObject private var shelf = ShelfService.shared
    @AppStorage(DefaultsKey.switcherEnabled) private var switcherEnabled = true
    @AppStorage(DefaultsKey.switcherShortcut) private var switcherShortcutStorage = GlobalShortcut.switcherDefault.storageValue
    @AppStorage(DefaultsKey.switcherIconRowMode) private var switcherIconRowMode = false
    @AppStorage(DefaultsKey.switcherSimpleMode) private var switcherSimpleMode = false
    @AppStorage(DefaultsKey.dockPreviewEnabled) private var dockPreviewEnabled = false
    @AppStorage(DefaultsKey.autoQuitEnabled) private var autoQuitEnabled = false
    @AppStorage(DefaultsKey.shelfEnabled) private var shelfEnabled = false
    @AppStorage(DefaultsKey.windowMaximizeEnabled) private var windowMaximizeEnabled = false
    @AppStorage(DefaultsKey.dockClickMinimize) private var dockClickEnabled = false
    @AppStorage(DefaultsKey.dockClickHide) private var dockClickHideEnabled = false
    @AppStorage(DefaultsKey.dockClickCycleWindows) private var dockClickCycleEnabled = false
    @AppStorage(DefaultsKey.spacesOrderEnabled) private var spacesOrderEnabled = false
    @AppStorage(DefaultsKey.notchEnabled) private var notchEnabled = false
    @AppStorage(DefaultsKey.panelControlNotch) private var showNotch = true
    @AppStorage(DefaultsKey.radialMenuEnabled) private var radialMenuEnabled = false
    @AppStorage(DefaultsKey.panelControlSwitcher) private var showSwitcher = true
    @AppStorage(DefaultsKey.panelControlDockPreview) private var showDockPreview = true
    @AppStorage(DefaultsKey.panelControlAutoQuit) private var showAutoQuit = true
    @AppStorage(DefaultsKey.panelControlShelf) private var showShelf = true
    @AppStorage(DefaultsKey.panelControlWindowMaximize) private var showWindowMaximize = true
    @AppStorage(DefaultsKey.panelControlDockClick) private var showDockClick = true
    @AppStorage(DefaultsKey.panelControlDockClickHide) private var showDockClickHide = true
    @AppStorage(DefaultsKey.panelControlDockClickCycle) private var showDockClickCycle = true
    @AppStorage(DefaultsKey.panelControlSpacesOrder) private var showSpacesOrder = true
    @AppStorage(DefaultsKey.panelControlRadialMenu) private var showRadialMenu = true
    @AppStorage(DefaultsKey.panelControlWindowsExpanded) private var windowsExpanded = false
    @AppStorage(DefaultsKey.panelControlInputExpanded) private var inputExpanded = false
    @AppStorage(DefaultsKey.panelControlFilesExpanded) private var filesExpanded = false
    @AppStorage(DefaultsKey.panelControlOrder) private var controlOrderRaw = ""
    @State private var draggingItem: ControlPanelItem?
    var collapsible = true

    var body: some View {
        PanelSection(.controls, title: l10n.s.quickControlsSection, collapsible: collapsible,
                     supportsEditing: true,
                     resetAction: resetPanelDefaults) { editing in
            VStack(alignment: .leading, spacing: 10) {
                ForEach(ControlCategory.allCases) { category in
                    categoryView(category, editing: editing)
                }
            }
        }
    }

    @ViewBuilder
    private func categoryView(_ category: ControlCategory, editing: Bool) -> some View {
        let categoryItems = items(editing: editing).filter { ControlCategory.category(for: $0) == category }
        if !categoryItems.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                categoryHeader(category, items: categoryItems, editing: editing)
                if editing || isExpanded(category) {
                    PanelRowGroup(items: categoryItems) { item in
                        PanelReorderableItem(item: item,
                                             isEnabled: editing,
                                             previewsAsCard: true,
                                             order: itemOrderBinding,
                                             dragging: $draggingItem) {
                            itemView(item, editing: editing)
                        }
                    }
                }
            }
        }
    }

    private func categoryHeader(_ category: ControlCategory,
                                items categoryItems: [ControlPanelItem],
                                editing: Bool) -> some View {
        let enabledCount = categoryItems.filter(isEnabled).count
        return Button {
            guard !editing else { return }
            withAnimation(.easeOut(duration: 0.15)) {
                setExpanded(category, !isExpanded(category))
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(editing || isExpanded(category) ? 90 : 0))
                Text(title(for: category).uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.5)
                Spacer(minLength: 0)
                Text("\(enabledCount)/\(categoryItems.count)")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(enabledCount > 0 ? Color.accentColor : Color.secondary)
                    .monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(editing)
    }

    private func title(for category: ControlCategory) -> String {
        switch category {
        case .windows: return l10n.s.panelCategoryWindows
        case .inputDevices: return l10n.s.panelCategoryInput
        case .files: return l10n.s.panelCategoryFiles
        }
    }

    private func isExpanded(_ category: ControlCategory) -> Bool {
        switch category {
        case .windows: return windowsExpanded
        case .inputDevices: return inputExpanded
        case .files: return filesExpanded
        }
    }

    private func setExpanded(_ category: ControlCategory, _ expanded: Bool) {
        switch category {
        case .windows: windowsExpanded = expanded
        case .inputDevices: inputExpanded = expanded
        case .files: filesExpanded = expanded
        }
    }

    private func isEnabled(_ item: ControlPanelItem) -> Bool {
        switch item {
        case .switcher: return switcherEnabled
        case .autoQuit: return autoQuitEnabled
        case .shelf: return shelfEnabled
        case .windowMaximize: return windowMaximizeEnabled
        case .dockPreview: return dockPreviewEnabled
        case .dockClick: return dockClickEnabled
        case .dockClickHide: return dockClickHideEnabled
        case .dockClickCycle: return dockClickCycleEnabled
        case .spacesOrder: return spacesOrderEnabled
        case .notch: return notchEnabled
        case .radialMenu: return radialMenuEnabled
        }
    }

    /// The simple layout never captures the screen, so the panel must not
    /// nag for Screen Recording while it is active (the Settings page
    /// already follows the same rule).
    private var switcherNeedsScreenRecording: Bool {
        SwitcherSupport.needsScreenRecording(switcherEnabled: switcherEnabled,
                                             simpleMode: switcherSimpleMode,
                                             dockPreviewEnabled: false)
    }

    private var switcherCaption: String {
        guard switcherEnabled else { return l10n.s.switcherEnableCaption }
        if !permissions.accessibility { return missingPermission(l10n.s.permissionAccessibility) }
        if switcherNeedsScreenRecording, !permissions.screenRecording {
            return missingPermission(l10n.s.permissionScreenRecording)
        }
        return l10n.s.switcherEnableCaption
    }

    private var dockPreviewCaption: String {
        guard dockPreviewEnabled else { return l10n.s.dockPreviewEnableCaption }
        if !permissions.accessibility { return missingPermission(l10n.s.permissionAccessibility) }
        if !permissions.screenRecording { return missingPermission(l10n.s.permissionScreenRecording) }
        switch dockPreview.blockedReason {
        case .dockUnavailable: return l10n.s.dockPreviewDockUnavailable
        default:
            return l10n.s.dockPreviewEnableCaption
        }
    }

    private var dockPreviewNeedsAttention: Bool {
        !permissions.accessibility
            || !permissions.screenRecording
            || dockPreview.blockedReason != nil
    }

    private var orderedItems: [ControlPanelItem] {
        _ = controlOrderRaw
        return PanelLayout.itemOrder(ControlPanelItem.self, key: DefaultsKey.panelControlOrder)
    }

    private var itemOrderBinding: Binding<[ControlPanelItem]> {
        Binding {
            orderedItems
        } set: { newValue in
            PanelLayout.setItemOrder(newValue, key: DefaultsKey.panelControlOrder)
        }
    }

    private func items(editing: Bool) -> [ControlPanelItem] {
        orderedItems.filter { $0.feature.isAvailable && (editing || isVisible($0)) }
    }

    private func isVisible(_ item: ControlPanelItem) -> Bool {
        switch item {
        case .switcher: return showSwitcher
        case .autoQuit: return showAutoQuit
        case .shelf: return showShelf
        case .windowMaximize: return showWindowMaximize
        case .dockPreview: return showDockPreview
        case .dockClick: return showDockClick
        case .dockClickHide: return showDockClickHide
        case .dockClickCycle: return showDockClickCycle
        case .spacesOrder: return showSpacesOrder
        case .notch: return showNotch
        case .radialMenu: return showRadialMenu
        }
    }

    @ViewBuilder
    private func itemView(_ item: ControlPanelItem, editing: Bool) -> some View {
        switch item {
        case .switcher:
            VStack(alignment: .leading, spacing: 0) {
                PanelToggleRow(title: l10n.s.switcherSection,
                               caption: switcherCaption,
                               systemImage: "rectangle.on.rectangle",
                               isOn: $switcherEnabled,
                               isEditing: editing,
                               showsDragHandle: true,
                               visibility: $showSwitcher,
                               needsAttention: switcherEnabled && (!permissions.accessibility
                                   || (switcherNeedsScreenRecording && !permissions.screenRecording)),
                               permissionButtonTitle: l10n.s.permissionRequest,
                               permissionAction: switcherPermissionAction)
                    .onChange(of: switcherEnabled) { _, enabled in
                        AppSwitcher.shared.syncWithPreferences()
                        guard enabled else { return }
                        if !permissions.accessibility {
                            grantAccessibility()
                        } else if switcherNeedsScreenRecording, !permissions.screenRecording {
                            grantScreenRecording()
                        }
                    }
                if switcherEnabled && !editing {
                    switcherIconRowOption
                }
            }
        case .autoQuit:
            PanelToggleRow(title: l10n.s.autoQuitName,
                           caption: caption(l10n.s.autoQuitEnableCaption, needsAccessibility: autoQuitEnabled),
                           systemImage: "xmark.rectangle",
                           isOn: $autoQuitEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showAutoQuit,
                           needsAttention: autoQuitEnabled && !permissions.accessibility,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: accessibilityPermissionAction(autoQuitEnabled))
                .onChange(of: autoQuitEnabled) { _, enabled in
                    AutoQuitService.shared.syncWithPreferences()
                    requestAccessibilityIfNeeded(enabled)
                }
        case .shelf:
            PanelToggleRow(title: l10n.s.shelfName,
                           caption: l10n.s.shelfEnableCaption,
                           systemImage: "tray.full",
                           isOn: $shelfEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showShelf,
                           accessoryTitle: shelfEnabled && shelf.itemCount > 0
                               ? "\(l10n.s.shelfMenuItem) (\(shelf.itemCount))" : nil,
                           accessoryAction: {
                               appDelegate()?.closePopover()
                               ShelfService.shared.expandDocked()
                           })
                .onChange(of: shelfEnabled) { _, _ in
                    ShelfService.shared.syncWithPreferences()
                }
        case .windowMaximize:
            PanelToggleRow(title: l10n.s.windowMaximizeName,
                           caption: caption(l10n.s.windowMaximizeCaption, needsAccessibility: windowMaximizeEnabled),
                           systemImage: "arrow.up.left.and.arrow.down.right",
                           isOn: $windowMaximizeEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showWindowMaximize,
                           needsAttention: windowMaximizeEnabled && !permissions.accessibility,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: accessibilityPermissionAction(windowMaximizeEnabled))
                .onChange(of: windowMaximizeEnabled) { _, enabled in
                    WindowMaximizer.shared.syncWithPreferences()
                    requestAccessibilityIfNeeded(enabled)
                }
        case .dockPreview:
            PanelToggleRow(title: l10n.s.dockPreviewName,
                           caption: dockPreviewCaption,
                           systemImage: "dock.rectangle",
                           isOn: $dockPreviewEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showDockPreview,
                           needsAttention: dockPreviewEnabled && dockPreviewNeedsAttention,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: dockPreviewPermissionAction)
                .onChange(of: dockPreviewEnabled) { _, enabled in
                    DockPreviewService.shared.syncWithPreferences()
                    guard enabled else { return }
                    if !permissions.accessibility {
                        grantAccessibility()
                    } else if !permissions.screenRecording {
                        grantScreenRecording()
                    }
                }
        case .dockClick:
            PanelToggleRow(title: l10n.s.dockClickMinimize,
                           caption: caption(l10n.s.dockClickMinimizeCaption, needsAccessibility: dockClickEnabled),
                           systemImage: "dock.arrow.down.rectangle",
                           isOn: $dockClickEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showDockClick,
                           needsAttention: dockClickEnabled && !permissions.accessibility,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: accessibilityPermissionAction(dockClickEnabled))
                .onChange(of: dockClickEnabled) { _, enabled in
                    if enabled { dockClickHideEnabled = false }
                    DockClickService.shared.syncWithPreferences()
                    requestAccessibilityIfNeeded(enabled)
                }
        case .dockClickHide:
            PanelToggleRow(title: l10n.s.dockClickHide,
                           caption: caption(l10n.s.dockClickHideCaption, needsAccessibility: dockClickHideEnabled),
                           systemImage: "eye.slash",
                           isOn: $dockClickHideEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showDockClickHide,
                           needsAttention: dockClickHideEnabled && !permissions.accessibility,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: accessibilityPermissionAction(dockClickHideEnabled))
                .onChange(of: dockClickHideEnabled) { _, enabled in
                    if enabled { dockClickEnabled = false }
                    DockClickService.shared.syncWithPreferences()
                    requestAccessibilityIfNeeded(enabled)
                }
        case .dockClickCycle:
            PanelToggleRow(title: l10n.s.dockClickCycleWindows,
                           caption: caption(l10n.s.dockClickCycleWindowsCaption, needsAccessibility: dockClickCycleEnabled),
                           systemImage: "dock.rectangle",
                           isOn: $dockClickCycleEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showDockClickCycle,
                           needsAttention: dockClickCycleEnabled && !permissions.accessibility,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: accessibilityPermissionAction(dockClickCycleEnabled))
                .onChange(of: dockClickCycleEnabled) { _, enabled in
                    DockClickService.shared.syncWithPreferences()
                    requestAccessibilityIfNeeded(enabled)
                }
        case .notch:
            let text = FeatureStrings.notch(l10n.language)
            PanelToggleRow(title: text.title,
                           caption: text.description,
                           systemImage: "macbook",
                           isOn: $notchEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showNotch,
                           accessoryTitle: l10n.s.menuSettings,
                           accessoryAction: {
                               SettingsRouter.shared.page = .notch
                               appDelegate()?.openSettingsWindow()
                           })
                .onChange(of: notchEnabled) { _, _ in
                    NotchService.shared.syncWithPreferences()
                }
        case .radialMenu:
            let radialStrings = FeatureStrings.radialMenu(l10n.language)
            // Only wheels that press keys for the user (shortcut or media
            // slices) or watch a side button involve Accessibility.
            let needsAccessibility = RadialMenuSupport.needsAccessibility(
                RadialMenuSupport.decodeProfiles(UserDefaults.standard.data(forKey: DefaultsKey.radialMenuProfiles)))
            PanelToggleRow(title: radialStrings.pageTitle,
                           caption: radialMenuEnabled && needsAccessibility && !permissions.accessibility
                               ? missingPermission(l10n.s.permissionAccessibility)
                               : radialStrings.panelCaption,
                           systemImage: "ellipsis.rectangle",
                           isOn: $radialMenuEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showRadialMenu,
                           needsAttention: radialMenuEnabled && needsAccessibility
                               && !permissions.accessibility,
                           permissionButtonTitle: l10n.s.permissionRequest,
                           permissionAction: needsAccessibility
                               ? accessibilityPermissionAction(radialMenuEnabled)
                               : nil,
                           accessoryTitle: radialMenuEnabled ? radialStrings.manageButton : nil,
                           accessoryAction: {
                               SettingsRouter.shared.page = .radialMenu
                               appDelegate()?.openSettingsWindow()
                           })
                .onChange(of: radialMenuEnabled) { _, enabled in
                    RadialMenuService.shared.syncWithPreferences()
                    if needsAccessibility {
                        requestAccessibilityIfNeeded(enabled)
                    }
                }
        case .spacesOrder:
            PanelToggleRow(title: l10n.s.spacesOrderName,
                           caption: l10n.s.spacesOrderCaption,
                           systemImage: "rectangle.split.3x1",
                           isOn: $spacesOrderEnabled,
                           isEditing: editing,
                           showsDragHandle: true,
                           visibility: $showSpacesOrder)
                .onChange(of: spacesOrderEnabled) { _, _ in
                    SpacesOrderHold.shared.syncWithPreferences()
                }
        }
    }

    private func resetPanelDefaults() {
        PanelLayout.resetItemOrder(key: DefaultsKey.panelControlOrder)
        controlOrderRaw = ""
        showSwitcher = true
        showAutoQuit = true
        showShelf = true
        showWindowMaximize = true
        showDockPreview = true
        showDockClick = true
        showDockClickHide = true
        showDockClickCycle = true
        showSpacesOrder = true
        showRadialMenu = true
        windowsExpanded = false
        inputExpanded = false
        filesExpanded = false
    }

    private func caption(_ text: String, needsAccessibility: Bool) -> String {
        needsAccessibility && !permissions.accessibility
            ? missingPermission(l10n.s.permissionAccessibility)
            : text
    }

    private func missingPermission(_ name: String) -> String {
        "\(l10n.s.permissionRequired): \(name)"
    }

    private func requestAccessibilityIfNeeded(_ enabled: Bool) {
        guard enabled, !permissions.accessibility else { return }
        grantAccessibility()
    }

    private func accessibilityPermissionAction(_ enabled: Bool) -> (() -> Void)? {
        guard enabled, !permissions.accessibility else { return nil }
        return { grantAccessibility() }
    }

    private var switcherShortcutDisplayString: String {
        (GlobalShortcut(storageValue: switcherShortcutStorage) ?? .switcherDefault).displayString
    }

    private var switcherIconRowOption: some View {
        HStack(spacing: 8) {
            let title = String(format: l10n.s.switcherIconRowMode, switcherShortcutDisplayString)
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Toggle(title, isOn: $switcherIconRowMode)
                .labelsHidden()
                .toggleStyle(PanelSwitchStyle())
                .controlSize(.mini)
                .disabled(switcherSimpleMode)
                .accessibilityHint(l10n.s.switcherIconRowModeCaption)
                .onChange(of: switcherIconRowMode) { _, _ in
                    AppSwitcher.shared.syncWithPreferences()
                }
        }
        .help(l10n.s.switcherIconRowModeCaption)
        .panelSubRowInsets()
    }

    private var switcherPermissionAction: (() -> Void)? {
        guard switcherEnabled else { return nil }
        if !permissions.accessibility {
            return { grantAccessibility() }
        }
        if switcherNeedsScreenRecording, !permissions.screenRecording {
            return { grantScreenRecording() }
        }
        return nil
    }

    private var dockPreviewPermissionAction: (() -> Void)? {
        guard dockPreviewEnabled else { return nil }
        if !permissions.accessibility {
            return { grantAccessibility() }
        }
        if !permissions.screenRecording {
            return { grantScreenRecording() }
        }
        return nil
    }

    private func grantAccessibility() {
        Permissions.shared.requestAccessibility()
        Permissions.shared.openAccessibilitySettings()
    }

    private func grantScreenRecording() {
        Permissions.shared.requestScreenRecording()
        Permissions.shared.openScreenRecordingSettings()
    }
}

// Internal (not private): the quick toggles tab builds its rows from the same
// component, so every action row in the panel looks and behaves the same.
struct UtilityActionButton: View {
    let title: String
    let caption: String
    let systemImage: String
    var badge: String? = nil
    var isEditing = false
    var showsDragHandle = false
    var visibility: Binding<Bool>? = nil
    var needsAttention = false
    /// The caption reports something happening now or warns about a side
    /// effect (a recording's time, a failed action, the Finder restarting),
    /// so it stays on the row the way a permission note does. Any other
    /// caption only describes the tool.
    var captionStaysVisible = false
    var permissionButtonTitle: String? = nil
    var permissionAction: (() -> Void)? = nil
    /// The feature's enabled global shortcut, shown as a quiet key hint so
    /// the panel row doubles as a reminder that the keyboard path exists.
    var shortcutHint: String? = nil
    var accessoryTitle: String? = nil
    var accessorySystemImage: String? = nil
    var accessoryAction: (() -> Void)? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Group {
            if isEditing {
                rowContent(showChevron: false)
                    .panelRowInsets()
            } else if PanelSurface.usesOwnWindow, permissionAction != nil || accessoryAction != nil {
                compactRow
            } else if permissionAction != nil || accessoryAction != nil {
                VStack(alignment: .leading, spacing: 7) {
                    if permissionAction != nil {
                        rowContent(showChevron: false)
                    } else {
                        mainButton
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        if permissionAction != nil {
                            permissionButton
                        }
                        accessoryButton
                    }
                    .padding(.leading, 31)
                }
                .panelRowInsets()
            } else {
                Button(action: action) {
                    rowContent(showChevron: true)
                        .panelRowInsets()
                        .background(PanelRowHighlight(isVisible: hovering))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
            }
        }
        .panelRowDescription(showsCaption ? nil : caption)
    }

    /// The panel is where tools are used, and the Features page and Settings
    /// explain them. A plain description waits in the tooltip and the
    /// VoiceOver help, so the list stays one line per tool. It comes back in
    /// edit mode, where deciding what to keep is the whole point.
    private var showsCaption: Bool {
        needsAttention || captionStaysVisible || isEditing
    }

    private var mainButton: some View {
        Button(action: action) {
            rowContent(showChevron: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// One line, like every other row: "Grant access" and the extra action
    /// ("Recent captures") are round glass buttons on the right, named in
    /// their tooltips, instead of labelled buttons stacked under the title.
    private var compactRow: some View {
        HStack(spacing: 8) {
            if permissionAction != nil {
                rowContent(showChevron: false)
            } else {
                Button(action: action) {
                    rowContent(showChevron: false)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let accessoryTitle, let accessoryAction {
                roundButton(accessorySystemImage ?? "clock", help: accessoryTitle,
                            tint: .white, action: accessoryAction)
            }
            if let permissionAction {
                roundButton("hand.raised.fill", help: permissionButtonTitle ?? "",
                            tint: .orange, action: permissionAction)
            } else {
                Button(action: action) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(height: PanelRowMetrics.rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .panelRowInsets()
        .background(PanelRowHighlight(isVisible: hovering && permissionAction == nil))
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private func roundButton(_ symbol: String, help: String, tint: Color,
                             action: @escaping () -> Void) -> some View {
        let icon = Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
#if compiler(>=6.2)
        Button(action: action) {
            // As tall as the row, so a row with a button is no taller than the rest.
            icon.frame(width: PanelRowMetrics.rowHeight, height: PanelRowMetrics.rowHeight)
        }
        .buttonStyle(GlassCircleButtonStyle())
        .environment(\.colorScheme, .dark)
        .help(help)
        .accessibilityLabel(help)
#else
        Button(action: action) { icon }
            .buttonStyle(.soft)
            .help(help)
            .accessibilityLabel(help)
#endif
    }

    @ViewBuilder
    private var accessoryButton: some View {
        if let accessoryTitle, let accessoryAction {
            Button(action: accessoryAction) {
                Label(accessoryTitle, systemImage: accessorySystemImage ?? "clock")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .buttonStyle(.soft)
            .controlSize(.mini)
        }
    }

    private func rowContent(showChevron: Bool) -> some View {
        HStack(spacing: PanelRowMetrics.iconSpacing) {
            if isEditing && showsDragHandle {
                PanelDragHandle()
            }
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: PanelRowMetrics.iconWidth)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isHiddenInEditor ? Color.secondary : Color.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let badge {
                        PanelBetaBadge(text: badge)
                    }
                }
                if showsCaption {
                    if needsAttention && PanelSurface.usesOwnWindow {
                        oneLineWarning
                    } else if PanelSurface.usesOwnWindow {
                        PanelOneLineText(text: caption)
                            .font(.system(size: 10))
                            .foregroundStyle(captionColor)
                    } else {
                        Text(caption)
                            .font(.system(size: 10))
                            .foregroundStyle(captionColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
            if isEditing, let visibility {
                if !visibility.wrappedValue {
                    PanelHiddenBadge()
                }
                PanelInlineHideButton(isVisible: visibility)
            } else {
                if let shortcutHint {
                    Text(shortcutHint)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    /// The permission warning on one line: whole if it fits, else only what
    /// comes before the colon ("Permission required"). The whole text is
    /// the tooltip either way.
    private var oneLineWarning: some View {
        let short = caption.split(separator: ":", maxSplits: 1).first.map(String.init) ?? caption
        return ViewThatFits(in: .horizontal) {
            Text(caption).fixedSize()
            Text(short).lineLimit(1)
        }
        .font(.system(size: 10))
        .foregroundStyle(captionColor)
        .help(caption)
    }

    private var permissionButton: some View {
        Button {
            permissionAction?()
        } label: {
            Label(permissionButtonTitle ?? "", systemImage: "hand.raised.fill")
                .font(.system(size: 10, weight: .semibold))
        }
        .buttonStyle(.soft)
        .controlSize(.mini)
    }

    private var iconColor: Color {
        if isHiddenInEditor { return .secondary }
        return needsAttention ? .orange : .accentColor
    }

    private var captionColor: Color {
        if isHiddenInEditor { return Color.secondary.opacity(0.55) }
        return needsAttention ? .orange : .secondary
    }

    private var isHiddenInEditor: Bool {
        isEditing && visibility?.wrappedValue == false
    }
}

/// A round glass button with an icon only; its name is the tooltip. The
/// panel rows use it for "Grant access", "Recent captures", "Settings…".
struct PanelRoundGlassButton: View {
    let systemImage: String
    let help: String
    var tint: Color = .white
    let action: () -> Void
    @Environment(\.notchPresentation) private var notchPresentation

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: PanelRowMetrics.rowHeight, height: PanelRowMetrics.rowHeight)
                .background(notchPresentation ? Color.white.opacity(0.1) : .clear, in: Circle())
        }
        .buttonStyle(GlassCircleButtonStyle(flat: notchPresentation))
        .help(help)
        .accessibilityLabel(help)
    }
}

/// The round glass button of the utility rows. The capsule buttons' rim (a
/// light top and bottom, dark sides) made a circle look taller than wide, so
/// here the light comes evenly round the edge, a little brighter at the top
/// left, the way light falls on a glass bead.
private struct GlassCircleButtonStyle: ButtonStyle {
    /// On the black island the button is a plain grey circle.
    var flat = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.04)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.12)],
                                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                                   lineWidth: 1))
                    .shadow(color: .black.opacity(0.14), radius: 3, y: 2)
                    .opacity(flat ? 0 : 1)
            }
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(configuration.isPressed ? .easeIn(duration: 0.12) : .spring(duration: 0.35, bounce: 0.45),
                       value: configuration.isPressed)
    }
}

/// A label kept to one line in the glass panel: whole when it fits, else
/// only what comes before a colon ("Permission required"), else cut with an
/// ellipsis. The whole text is always the tooltip.
struct PanelOneLineText: View {
    let text: String

    var body: some View {
        let short = text.contains(":")
            ? String(text.split(separator: ":", maxSplits: 1)[0])
            : text
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1).fixedSize()
            Text(short).lineLimit(1).truncationMode(.tail)
        }
        .help(text)
    }
}

/// Shared switch row used by Quick Controls and Quick toggles.
struct PanelToggleRow: View {
    let title: String
    let caption: String
    let systemImage: String
    @Binding var isOn: Bool
    var badge: String? = nil
    var isEditing = false
    var showsDragHandle = false
    var visibility: Binding<Bool>? = nil
    var isActive = false
    var activeText: String? = nil
    var needsAttention = false
    var permissionButtonTitle: String? = nil
    var permissionAction: (() -> Void)? = nil
    /// Optional inline action under the title (e.g. "Open the shelf (3)"),
    /// shown only outside edit mode.
    var accessoryTitle: String? = nil
    var accessoryAction: (() -> Void)? = nil

    var body: some View {
        rowContent
            .panelRowInsets()
            .panelRowDescription(showsCaption ? nil : caption)
    }

    /// Only a problem to fix is spelled out on the row, and every description
    /// in edit mode. Otherwise what the switch does is the tooltip, like on
    /// every other panel row.
    private var showsCaption: Bool {
        needsAttention || isEditing
    }

    private var rowContent: some View {
        HStack(spacing: PanelRowMetrics.iconSpacing) {
            if isEditing && showsDragHandle {
                PanelDragHandle()
            }
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: PanelRowMetrics.iconWidth)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if glass {
                        PanelOneLineText(text: title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isHiddenInEditor ? Color.secondary : Color.primary)
                    } else {
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isHiddenInEditor ? Color.secondary : Color.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let badge {
                        PanelBetaBadge(text: badge)
                    }
                }
                if showsCaption {
                    if glass {
                        PanelOneLineText(text: caption)
                            .font(.system(size: 10))
                            .foregroundStyle(captionColor)
                    } else {
                        Text(caption)
                            .font(.system(size: 10))
                            .foregroundStyle(captionColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if isActive, let activeText {
                    Label(activeText, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.green)
                        .lineLimit(1)
                }
                if !glass, needsAttention, let permissionAction {
                    Button {
                        permissionAction()
                    } label: {
                        Label(permissionButtonTitle ?? "", systemImage: "hand.raised.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .buttonStyle(.soft)
                    .controlSize(.mini)
                }
                if !glass, !isEditing, let accessoryTitle, let accessoryAction {
                    Button {
                        accessoryAction()
                    } label: {
                        Label(accessoryTitle, systemImage: "arrow.up.forward.square")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .buttonStyle(.soft)
                    .controlSize(.mini)
                }
            }
            Spacer(minLength: 0)
            if glass, !isEditing {
                // Glass panel: the row's actions as round buttons on the right,
                // before the switch, named in their tooltips.
                if let accessoryTitle, let accessoryAction {
                    PanelRoundGlassButton(systemImage: "arrow.up.forward", help: accessoryTitle,
                                          action: accessoryAction)
                }
                if needsAttention, let permissionAction {
                    PanelRoundGlassButton(systemImage: "hand.raised.fill",
                                          help: permissionButtonTitle ?? "",
                                          tint: .orange, action: permissionAction)
                }
            }
            trailingControl
        }
    }

    private var glass: Bool { PanelSurface.usesOwnWindow }

    @ViewBuilder
    private var trailingControl: some View {
        if isEditing, let visibility {
            if !visibility.wrappedValue {
                PanelHiddenBadge()
            }
            PanelInlineHideButton(isVisible: visibility)
        } else {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .controlSize(.small)
                .toggleStyle(PanelSwitchStyle())
                .accessibilityHint(showsCaption ? "" : caption)
        }
    }

    private var iconColor: Color {
        if isHiddenInEditor { return .secondary }
        if needsAttention { return .orange }
        return isOn ? .accentColor : .secondary
    }

    private var captionColor: Color {
        if isHiddenInEditor { return Color.secondary.opacity(0.55) }
        return needsAttention ? .orange : .secondary
    }

    private var isHiddenInEditor: Bool {
        isEditing && visibility?.wrappedValue == false
    }
}

// MARK: - Grouped rows

/// Spacing shared by the rows inside a `PanelRowGroup`. The insets match
/// the padding of the other panel cards, so a row's text lines up with
/// them, and separators start under the titles rather than the icons.
enum PanelRowMetrics {
    static let iconWidth: CGFloat = 22
    static let iconSpacing: CGFloat = 9
    static let dragHandleWidth: CGFloat = 16
    static let rowHeight: CGFloat = 26

    static func horizontalInset(island: Bool) -> CGFloat { island ? 12 : 10 }

    static func verticalInset(island: Bool) -> CGFloat { island ? 7 : 5 }

    /// Air between the card's edge and its first and last row.
    static let groupInset: CGFloat = 3

    static func separatorInset(island: Bool) -> CGFloat {
        horizontalInset(island: island) + iconWidth + iconSpacing
    }
}

/// One card for a list of panel rows with nothing drawn between them: a long list reads as one block instead of a stack of
/// separate boxes, and every row stays its own target.
struct PanelRowGroup<Item: Hashable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        if !items.isEmpty {
            rows
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items, id: \.self) { item in
                row(item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, PanelRowMetrics.groupInset)
        .panelCard(interactive: false, padded: false)
    }
}

/// The hover fill of a tappable row, inset from the group's edges so it
/// never crosses the rounded corners of the card around it.
struct PanelRowHighlight: View {
    let isVisible: Bool
    @Environment(\.notchPresentation) private var notchPresentation

    var body: some View {
        RoundedRectangle(cornerRadius: notchPresentation ? 14 : 11, style: .continuous)
            .fill((notchPresentation ? Color.white : Color.primary)
                .opacity(isVisible ? (notchPresentation ? 0.08 : 0.06) : 0))
            .padding(notchPresentation ? 4 : 3)
    }
}

private struct PanelRowInsets: ViewModifier {
    @Environment(\.notchPresentation) private var notchPresentation

    func body(content: Content) -> some View {
        content
            // Every row is as tall as the one with a round button.
            .frame(minHeight: PanelRowMetrics.rowHeight)
            .padding(.horizontal, PanelRowMetrics.horizontalInset(island: notchPresentation))
            .padding(.vertical, PanelRowMetrics.verticalInset(island: notchPresentation))
    }
}

private struct PanelSubRowInsets: ViewModifier {
    @Environment(\.notchPresentation) private var notchPresentation

    func body(content: Content) -> some View {
        content
            .padding(.leading, PanelRowMetrics.separatorInset(island: notchPresentation))
            .padding(.trailing, PanelRowMetrics.horizontalInset(island: notchPresentation))
            .padding(.bottom, PanelRowMetrics.verticalInset(island: notchPresentation))
    }
}

extension View {
    /// The padding a row gets inside a `PanelRowGroup`.
    func panelRowInsets() -> some View {
        modifier(PanelRowInsets())
    }

    /// An option that belongs to the row above it, such as the switcher's
    /// large icons, lined up under that row's title.
    func panelSubRowInsets() -> some View {
        modifier(PanelSubRowInsets())
    }

    /// A row's description as its tooltip, and through it the VoiceOver
    /// help, whenever the row does not print it. An empty help keeps the
    /// row one view while its caption comes and goes, so a switch that turns
    /// on into a permission note is not rebuilt mid-animation.
    func panelRowDescription(_ description: String?) -> some View {
        help(description ?? "")
    }
}

/// A small "Beta" pill, used to flag a control as still experimental.
struct PanelBetaBadge: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 8, weight: .bold))
            .tracking(0.4)
            .foregroundStyle(.orange)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule(style: .continuous).fill(Color.orange.opacity(0.16))
            )
            .overlay(
                Capsule(style: .continuous).strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.5)
            )
            .accessibilityLabel(text)
    }
}

// MARK: - Overlay scroll container

/// A vertical scroll container that always uses an overlay scroller, so it never
/// reserves a legacy gutter on the right (which, when the system is set to always
/// show scroll bars, would push the fixed-width panel content off-center). The
/// content is pinned to the full width and reports its natural height back after
/// every layout pass, so the popover sizes itself to fit and only scrolls once the
/// content is taller than the screen.
private struct OverlayScrollView<Content: View>: NSViewRepresentable {
    @Binding var measuredHeight: CGFloat
    let content: Content

    init(measuredHeight: Binding<CGFloat>, @ViewBuilder content: () -> Content) {
        _measuredHeight = measuredHeight
        self.content = content()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let host = HeightReportingHostingView(rootView: content)
        host.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = host
        let clip = scroll.contentView
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: clip.topAnchor),
            host.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: clip.trailingAnchor),
            host.widthAnchor.constraint(equalTo: clip.widthAnchor),
        ])
        context.coordinator.host = host
        installReporter(on: host)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        scroll.scrollerStyle = .overlay
        guard let host = context.coordinator.host else { return }
        host.rootView = content
        installReporter(on: host)               // re-bind to the latest measuredHeight
        let h = host.fittingSize.height          // catch content changes with no new layout pass
        if h > 1, abs(h - measuredHeight) > 0.5 {
            DispatchQueue.main.async { measuredHeight = h }
        }
    }

    /// Wire the hosting view to report its natural height into `measuredHeight`
    /// after every AppKit layout pass — including the frames of a collapse/expand
    /// animation — so the popover tracks the real content height instead of a
    /// single stale reading taken when SwiftUI happened to re-run updateNSView.
    /// The 0.5pt guard also breaks the measure → resize → measure feedback loop.
    private func installReporter(on host: HeightReportingHostingView<Content>) {
        let binding = $measuredHeight
        host.onLayout = { [weak host] in
            guard let host else { return }
            let h = host.fittingSize.height
            guard h > 1, abs(h - binding.wrappedValue) > 0.5 else { return }
            DispatchQueue.main.async { binding.wrappedValue = h }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var host: HeightReportingHostingView<Content>? }
}

/// An `NSHostingView` that fires `onLayout` after each AppKit layout pass. The
/// menu panel uses it because collapsing or expanding a section flips state inside
/// this view's own SwiftUI graph and never re-runs the surrounding `updateNSView`
/// — so the height has to be read from here, where the change actually lands.
private final class HeightReportingHostingView<Content: View>: NSHostingView<Content> {
    var onLayout: (() -> Void)?

    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        onLayout?()
    }
}

private struct MenuPanelHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private extension View {
    func reportHeight(_ height: Binding<CGFloat>) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(key: MenuPanelHeightPreferenceKey.self,
                                       value: proxy.size.height)
            }
        )
        .onPreferenceChange(MenuPanelHeightPreferenceKey.self) { value in
            guard abs(value - height.wrappedValue) > 0.5 else { return }
            DispatchQueue.main.async {
                height.wrappedValue = value
            }
        }
    }
}

private extension UpdateService.State {
    var showsMenuPanelBanner: Bool {
        guard UserDefaults.standard.bool(forKey: DefaultsKey.showUpdateInWindows) else { return false }
        switch self {
        case .available, .downloading, .installing:
            return true
        default:
            return false
        }
    }
}

// MARK: - Update banner

/// Discreet "update available" row shown above everything when a newer release
/// is found. Tapping it installs the update (which quits and relaunches).
struct UpdateBanner: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var updates = UpdateService.shared
    @AppStorage(DefaultsKey.showUpdateInWindows) private var showUpdateInWindows = false

    var body: some View {
        if showUpdateInWindows { banner }
    }

    @ViewBuilder private var banner: some View {
        switch updates.state {
        case let .available(version) where PanelSurface.usesOwnWindow:
#if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                glassCard(version: version)
            }
#endif
        case let .available(version):
            let isBeta = UpdateServiceSupport.SemanticVersion(raw: version)?.isPrerelease ?? false
            let tintColor: Color = isBeta ? .orange : .accentColor

            Button {
                appDelegate()?.showUpdatePreview()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(l10n.s.updateBannerTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        // The title above already says an update is waiting,
                        // so this line carries the version instead of saying
                        // the same words a second time.
                        Text("\(l10n.s.versionPrefix) \(version)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                    Text(l10n.s.updateBannerAction)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(tintColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.white))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(tintColor)
                )
            }
            .buttonStyle(.plain)
        case let .downloading(progress):
            progressRow(l10n.s.updateDownloading, fraction: progress)
        case .installing:
            progressRow(l10n.s.updateInstalling)
        default:
            EmptyView()
        }
    }

#if compiler(>=6.2)
    /// The banner as OpenMontage's subscribe card (OpenMontageSubscribeCard):
    /// a matte glass capsule, the app's mark in the gold ring where the avatar
    /// is, and the update action as the card's inner glass button.
    @available(macOS 26.0, *)
    private func glassCard(version: String) -> some View {
        typealias M = OMSubscribeMetrics
        // M1 with its rim, glow and veil quieter: at full strength the top and
        // bottom glow of so small a card stood out against the panel.
        var glass = OMGlassRecipe.matte
        glass.trim = 0.55
        return HStack(spacing: 0) {
            OMAvatarRing(logo: AnyView(BrandMark(width: M.pt(M.avatar) * 0.62)))
                .padding(.leading, M.pt((M.cardHeight - M.ring) / 2))
                .padding(.trailing, M.pt(M.avatarToNick))
            VStack(alignment: .leading, spacing: 1) {
                Text(l10n.s.updateBannerTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(l10n.s.versionPrefix) \(version)")
                    .font(.system(size: 11))
                    .opacity(0.85)
            }
            .omGlassText()
            Spacer(minLength: 8)
            Button {
                appDelegate()?.showUpdatePreview()
            } label: {
                Text(l10n.s.updateBannerAction)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.3), radius: M.pt(3), y: M.pt(1))
                    .padding(.horizontal, M.pt(M.buttonPadding) * 0.8)
            }
            .buttonStyle(OMGlassButtonStyle())
            .padding(.trailing, M.pt((M.cardHeight - M.buttonHeight) / 2))
        }
        .frame(height: M.pt(M.cardHeight))
        .omGlass(glass, in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { appDelegate()?.showUpdatePreview() }
        .environment(\.colorScheme, .dark)
    }
#endif

    /// With a known fraction the row shows a real bar and percentage; while
    /// the size is unknown (or for the install step) it keeps the spinner.
    private func progressRow(_ text: String, fraction: Double? = nil) -> some View {
        HStack(spacing: 8) {
            if fraction == nil {
                ProgressView().controlSize(.small)
            }
            Text(text).font(.system(size: 11.5, weight: .medium))
            if let fraction {
                ProgressView(value: fraction)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
                Text("\(Int(fraction * 100))%")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }
}

// MARK: - Keep awake

struct KeepAwakeCard: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var permissions = Permissions.shared
    @AppStorage(DefaultsKey.defaultDuration) private var defaultDuration: Int = 0
    @AppStorage(DefaultsKey.keepAwakeAutoStart) private var keepAwakeAutoStart = false
    @AppStorage(DefaultsKey.keepAwakeAllowDisplaySleep) private var keepAwakeAllowDisplaySleep = false
    @AppStorage(DefaultsKey.keepAwakeExternalDisplay) private var keepAwakeExternalDisplay = false
    @AppStorage(DefaultsKey.keepAwakeConnectedToPower) private var keepAwakeConnectedToPower = false
    @AppStorage(DefaultsKey.keepAwakeRunningApps) private var keepAwakeRunningApps = false
    @AppStorage(DefaultsKey.keepAwakePauseWhenLocked) private var keepAwakePauseWhenLocked = false
    @AppStorage(DefaultsKey.keepAwakeIconTint) private var keepAwakeIconTint = KeepAwakeIconTint.orange.rawValue
    @AppStorage(DefaultsKey.keepAwakeActiveIcon) private var keepAwakeActiveIcon = KeepAwakeActiveIcon.sfera.rawValue
    @AppStorage(DefaultsKey.keepAwakeMouseJiggleEnabled) private var keepAwakeMouseJiggle = false
    @AppStorage(DefaultsKey.keepAwakeMouseJiggleInterval) private var keepAwakeMouseJiggleInterval = 5
    @State private var optionsExpanded = false
    @State private var automationExpanded = false
    /// The panel's own list of duration chips ("15,30,60"), "-" for none;
    /// empty means the stock presets.
    @AppStorage("vorssaintPanelKeepAwakeDurations") private var durationsRaw = ""
    @State private var editingDurations = false
    @State private var addingDuration = false
    @State private var newHours = 0
    @State private var newMinutes = 45
    /// The last started end time, which the popover opens on.
    @AppStorage(DefaultsKey.keepAwakeUntilTime) private var savedUntilTime = 0.0
    /// An edit not started yet; only starting saves it, so the switch keeps
    /// restarting the session that actually ran.
    @State private var untilDraft: Date?

    /// Only the hour and minute matter; `resolvedUntilDate` picks the next one.
    private var untilTime: Binding<Date> {
        Binding(
            get: {
                untilDraft ?? (savedUntilTime > 0 ? Date(timeIntervalSinceReferenceDate: savedUntilTime)
                    : Date().addingTimeInterval(3600))
            },
            set: { untilDraft = $0 }
        )
    }
    var collapsible = true

    var body: some View {
        // The collapsible header supplies the "Keep awake" title, so the card's
        // first row is just the live status and the on/off switch.
        PanelSection(.keepAwake, title: l10n.s.keepAwakeTitle, collapsible: collapsible) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if PanelSurface.usesOwnWindow, awake.isActive, awake.endDate != nil {
                        // Glass panel: the extend chips start at the left edge,
                        // where the status was; the running chip shows the time.
                        HStack(spacing: 4) {
                            ForEach([15, 30, 60], id: \.self) { minutes in
                                Button("+" + DurationPicker.shortTitle(for: minutes, l10n.s, l10n.language)) {
                                    awake.extend(minutes: minutes)
                                }
                                .buttonStyle(KeepAwakeChipStyle())
                                .fixedSize()
                            }
                        }
                        Spacer(minLength: 4)
                    } else if awake.isActive, awake.endDate != nil {
                        // Beside the extend chips a narrow panel has no room for the
                        // status; the highlighted chip already shows the countdown
                        // or the end time.
                        ViewThatFits(in: .horizontal) {
                            statusLine.fixedSize()
                            Color.clear.frame(width: 0, height: 0)
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 4) {
                            ForEach([15, 30, 60], id: \.self) { minutes in
                                Button("+" + DurationPicker.shortTitle(for: minutes, l10n.s, l10n.language)) {
                                    awake.extend(minutes: minutes)
                                }
                                .buttonStyle(KeepAwakeChipStyle())
                                .fixedSize()
                            }
                        }
                    } else if PanelSurface.usesOwnWindow {
                        // Glass panel: one line, the whole status in the tooltip.
                        statusLine
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(statusHelp)
                        Spacer(minLength: 4)
                    } else {
                        // Without the extend chips a long status, such as the
                        // conditions of an automatic session, wraps instead.
                        statusLine
                        Spacer(minLength: 4)
                    }
                    if PanelSurface.usesOwnWindow {
                        editDurationsButton
                    }
                    Toggle(l10n.s.keepAwakeTitle, isOn: activeBinding)
                        .toggleStyle(PanelSwitchStyle())
                        .labelsHidden()
                }

                // One click starts (or switches) a session; clicking the
                // highlighted chip stops it. The switch reuses the last pick.
                // The menu bar panel is narrower than the island, so the row
                // folds into two rows of four when a single row would truncate.
                if PanelSurface.usesOwnWindow {
                    durationGrid
                } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        ForEach(DurationPicker.choices, id: \.self, content: durationChip)
                        untilChip
                    }
                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            ForEach(DurationPicker.choices.prefix(4), id: \.self, content: durationChip)
                        }
                        HStack(spacing: 4) {
                            ForEach(DurationPicker.choices.dropFirst(4), id: \.self, content: durationChip)
                            untilChip
                        }
                    }
                }
                }

                // Shown in both states so starting or stopping never changes
                // the card's height (the panel would jump). Battery protection
                // ends a session the moment it starts, so say why a chip
                // seems to do nothing.
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    if let percent = awake.batteryProtectionPercent() {
                        Label(batteryNote(percent), systemImage: "battery.25percent")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                    } else if !PanelSurface.usesOwnWindow {
                        Text(chipHint)
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }

                optionsDisclosure

                PanelGap()

                optionRow(title: l10n.s.clamshellTitle,
                          caption: clamshellCaption,
                          isOn: $awake.clamshellPreferred,
                          disabled: awake.clamshellSetupInProgress,
                          captionIsError: awake.clamshellSetupFailed)
            }
            .panelCard()
        }
        .onAppear {
            defaultDuration = Defaults.sanitizedDefaultDuration(defaultDuration)
            keepAwakeIconTint = Defaults.sanitizedKeepAwakeIconTint(keepAwakeIconTint).rawValue
            keepAwakeActiveIcon = Defaults.sanitizedKeepAwakeActiveIcon(keepAwakeActiveIcon).rawValue
            keepAwakeMouseJiggleInterval = Defaults.sanitizedKeepAwakeMouseJiggleInterval(keepAwakeMouseJiggleInterval)
        }
    }

    private var optionsDisclosure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                optionsExpanded.toggle()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: optionsExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text(l10n.s.keepAwakeOptions)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if optionsExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    KeepAwakeIconPicker(iconValue: $keepAwakeActiveIcon,
                                        tintValue: $keepAwakeIconTint,
                                        compact: true)
                    compactOptionToggle(
                        icon: "display",
                        title: displaySleepStrings.allowDisplaySleep,
                        isOn: $keepAwakeAllowDisplaySleep
                    )
                    compactOptionToggle(
                        icon: "play.circle",
                        title: l10n.s.keepAwakeAutoStart,
                        isOn: $keepAwakeAutoStart
                    )
                    automationDisclosure
                    compactOptionToggle(
                        icon: "cursorarrow.motionlines",
                        title: l10n.s.keepAwakeMouseJiggle,
                        isOn: $keepAwakeMouseJiggle,
                        errorText: mouseJiggleNeedsAccessibility ? mouseJiggleCaption : nil
                    )
                    if keepAwakeMouseJiggle {
                        mouseJiggleIntervalRow
                        if mouseJiggleNeedsAccessibility {
                            Button(l10n.s.permissionRequest) {
                                grantAccessibility()
                            }
                            .buttonStyle(.soft)
                            .controlSize(.small)
                        }
                    }
                }
                // Glass panel: flush with the chips above, not indented.
                .padding(.leading, PanelSurface.usesOwnWindow ? 0 : 19)
            }
        }
    }

    private var automationDisclosure: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button {
                automationExpanded.toggle()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 15)
                    Text(automationStrings.automationSection)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    automationSummaryBadges
                    Image(systemName: automationExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if automationExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    KeepAwakeAutomationEditor(compact: true)
                    compactOptionToggle(
                        icon: "lock.fill",
                        title: automationStrings.pauseWhenLockedToggle,
                        isOn: $keepAwakePauseWhenLocked
                    )
                }
                // A sub-tab's content starts under its title's text, leaving the
                // space under the bolt empty, so it reads as nested.
                .padding(.leading, 22)
            }
        }
    }

    @ViewBuilder
    private var automationSummaryBadges: some View {
        if !keepAwakeExternalDisplay,
           !keepAwakeConnectedToPower,
           !keepAwakeRunningApps,
           !keepAwakePauseWhenLocked {
            Text(automationStrings.automationOff)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.tertiary)
        } else {
            HStack(spacing: 4) {
                if keepAwakeExternalDisplay {
                    automationSystemBadge("display")
                }
                if keepAwakeConnectedToPower {
                    automationSystemBadge("powerplug.fill")
                }
                if keepAwakeRunningApps {
                    automationSystemBadge("app.fill")
                }
                if keepAwakePauseWhenLocked {
                    automationSystemBadge("lock.fill")
                }
            }
        }
    }

    private func automationSystemBadge(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: 17, height: 17)
            .background(Circle().fill(Color.accentColor.opacity(0.12)))
    }

    private func compactOptionToggle(icon: String,
                                     title: String,
                                     isOn: Binding<Bool>,
                                     errorText: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 15)
                if PanelSurface.usesOwnWindow {
                    PanelOneLineText(text: title)
                        .font(.system(size: 11, weight: .medium))
                } else {
                    Text(title)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle(title, isOn: isOn)
                    .toggleStyle(PanelSwitchStyle())
                    .controlSize(.mini)
                    .labelsHidden()
            }
            if let errorText {
                if PanelSurface.usesOwnWindow {
                    PanelOneLineText(text: errorText)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.red)
                        .padding(.leading, 22)
                } else {
                    Text(errorText)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.red)
                        .padding(.leading, 22)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var mouseJiggleIntervalRow: some View {
        HStack(spacing: 8) {
            Text(l10n.s.keepAwakeMouseJiggleInterval)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            KeepAwakeMouseJiggleIntervalPicker(selection: $keepAwakeMouseJiggleInterval)
        }
    }

    private var mouseJiggleNeedsAccessibility: Bool {
        keepAwakeMouseJiggle && !permissions.accessibility
    }

    private var mouseJiggleCaption: String {
        mouseJiggleNeedsAccessibility
            ? "\(l10n.s.permissionRequired): \(l10n.s.permissionAccessibility)"
            : l10n.s.keepAwakeMouseJiggleCaption
    }

    // MARK: Own duration chips (glass panel)

    /// The panel's duration chips, in minutes: the stock presets until the
    /// list is edited.
    private var panelDurations: [Int] {
        if durationsRaw.isEmpty { return DurationPicker.choices.filter { $0 > 0 } }
        return durationsRaw.split(separator: ",").compactMap { Int($0) }.filter { (1...1440).contains($0) }
    }

    private func saveDurations(_ minutes: [Int]) {
        let list = Array(Set(minutes)).sorted()
        durationsRaw = list.isEmpty ? "-" : list.map(String.init).joined(separator: ",")
    }

    /// Four even columns: the own times, then ∞ and "Until…", and in edit
    /// mode the chip that adds a time. Every chip is the same width, so the
    /// rows always line up however many times there are.
    private var durationGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 6) {
            ForEach(panelDurations, id: \.self) { minutes in
                durationChip(minutes)
                    .allowsHitTesting(!editingDurations)
                    .overlay(alignment: .topTrailing) {
                        if editingDurations {
                            removeDurationBadge(minutes)
                        }
                    }
            }
            durationChip(0)
                .disabled(editingDurations)
            untilChip
                .disabled(editingDurations)
            if editingDurations {
                addDurationChip
            }
        }
        .help(editingDurations ? "" : chipHint)
        .animation(.easeInOut(duration: 0.2), value: editingDurations)
        .animation(.easeInOut(duration: 0.2), value: durationsRaw)
    }

    /// The small round "remove" mark on a chip's corner in edit mode.
    private func removeDurationBadge(_ minutes: Int) -> some View {
        Button {
            saveDurations(panelDurations.filter { $0 != minutes })
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color(white: 0.32)))
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .offset(x: 5, y: -6)
        .help(durationEditStrings.remove)
        .accessibilityLabel(durationEditStrings.remove + " " + DurationPicker.title(for: minutes, l10n.s))
    }

    private var addDurationChip: some View {
        Button {
            addingDuration = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .bold))
        }
        .buttonStyle(KeepAwakeChipStyle())
        .help(durationEditStrings.add)
        .accessibilityLabel(durationEditStrings.add)
        .popover(isPresented: $addingDuration, arrowEdge: .bottom) {
            addDurationEditor
        }
    }

    private var addDurationEditor: some View {
        let total = newHours * 60 + newMinutes
        return VStack(alignment: .leading, spacing: 10) {
            Text(durationEditStrings.add)
                .font(.system(size: 12, weight: .semibold))
            Stepper(value: $newHours, in: 0...24) {
                Text("\(newHours) \(durationEditStrings.hours)").monospacedDigit()
            }
            Stepper(value: $newMinutes, in: 0...55, step: 5) {
                Text("\(newMinutes) \(durationEditStrings.minutes)").monospacedDigit()
            }
            HStack {
                Spacer()
                Button(durationEditStrings.addButton) {
                    saveDurations(panelDurations + [min(total, 1440)])
                    addingDuration = false
                }
                .buttonStyle(.softProminent)
                .controlSize(.small)
                .keyboardShortcut(.defaultAction)
                .disabled(total == 0 || panelDurations.contains(total))
            }
        }
        .font(.system(size: 12))
        .padding(12)
        .frame(width: 200)
    }

    /// Pencil left of the switch: turns the chips' edit mode on and off.
    @ViewBuilder
    private var editDurationsButton: some View {
        let title = editingDurations ? durationEditStrings.done : durationEditStrings.edit
        // Larger and bolder than the other round buttons' icons: a thin
        // pencil at 10 pt didn't read as "edit".
        let icon = Image(systemName: editingDurations ? "checkmark" : "pencil")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(editingDurations ? Color.accentColor : Color.white)
#if compiler(>=6.2)
        Button {
            editingDurations.toggle()
        } label: {
            icon.frame(width: 24, height: 24)
        }
        .buttonStyle(GlassCircleButtonStyle())
        .help(title)
        .accessibilityLabel(title)
#else
        Button { editingDurations.toggle() } label: { icon }
            .buttonStyle(.soft)
            .help(title)
#endif
    }

    private var durationEditStrings: (edit: String, done: String, remove: String, add: String,
                                      addButton: String, hours: String, minutes: String) {
        l10n.language == .ru || l10n.language == .uk
            ? ("Редактировать время", "Готово", "Убрать", "Своё время", "Добавить", "ч", "мин")
            : ("Edit times", "Done", "Remove", "Own time", "Add", "h", "min")
    }

    /// The status as plain text for its tooltip (the countdown is live on
    /// the row and needs none).
    private var statusHelp: String {
        guard awake.isActive else { return l10n.s.keepAwakeNormalRules }
        if awake.sessionTrigger == .automation {
            return automationStrings.activeStatus(for: awake.activeAutomationConditions)
        }
        return awake.endDate == nil ? l10n.s.keepAwakeUntilDisabled : ""
    }

    private var statusLine: some View {
        Group {
            if awake.isActive {
                if awake.sessionTrigger == .automation {
                    Text(automationStrings.activeStatus(for: awake.activeAutomationConditions))
                } else if let end = awake.endDate {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text("\(l10n.s.keepAwakeEndsIn) \(Self.remainingText(until: end))")
                    }
                } else {
                    Text(l10n.s.keepAwakeUntilDisabled)
                }
            } else {
                Text(l10n.s.keepAwakeNormalRules)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    private func durationChip(_ minutes: Int) -> some View {
        let selected = manualSession && awake.sessionMinutes == minutes
        return Button {
            if selected {
                awake.toggle()
            } else {
                awake.activate(minutes: minutes)
            }
        } label: {
            // Every timed chip reserves "0:00:00", so ViewThatFits measures the
            // countdown and neither a start nor an extend can overflow the row.
            ZStack {
                Text(DurationPicker.shortTitle(for: minutes, l10n.s, l10n.language))
                if minutes > 0 {
                    Text("0:00:00").hidden()
                }
            }
                .opacity(selected && awake.endDate != nil ? 0 : 1)
                .overlay {
                    if selected, let end = awake.endDate {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text(Self.countdownText(until: end))
                                .fixedSize()
                        }
                    }
                }
        }
        .buttonStyle(KeepAwakeChipStyle(isSelected: selected))
        .accessibilityLabel(DurationPicker.title(for: minutes, l10n.s))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var untilChip: some View {
        KeepAwakeEndTimePicker(selection: untilTime,
                               activeEnd: manualSession && awake.sessionMinutes == nil ? awake.endDate : nil,
                               onStop: { awake.toggle() }) {
            awake.activate(until: KeepAwakeAutomationSupport.resolvedUntilDate(picked: untilTime.wrappedValue, now: Date()))
            untilDraft = nil
        }
    }

    private var manualSession: Bool {
        awake.isActive && awake.sessionTrigger == .manual
    }

    /// "58:12" or "1:05:12" for the highlighted chip.
    static func countdownText(until end: Date) -> String {
        let total = max(0, Int(end.timeIntervalSinceNow))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }

    private func batteryNote(_ percent: Int) -> String {
        switch l10n.language {
        case .enUS: return "Battery at \(percent)%. Plug in or lower the battery limit to start"
        case .ptBR: return "Bateria em \(percent)%. Conecte o carregador ou reduza o limite de bateria para iniciar"
        case .tr: return "Pil %\(percent). Başlatmak için şarja takın veya pil sınırını düşürün"
        case .ru: return "Заряд \(percent)%. Подключите питание или снизьте порог заряда, чтобы начать"
        case .es: return "Batería al \(percent) %. Conecta el cargador o baja el límite de batería para empezar"
        case .sk: return "Batéria na \(percent) %. Pripojte napájanie alebo znížte limit batérie a spustite"
        case .de: return "Batterie bei \(percent) %. Zum Starten Netzteil anschließen oder Batteriegrenze senken"
        case .fr: return "Batterie à \(percent)\u{00A0}%. Brancher le chargeur ou baisser la limite de batterie pour démarrer"
        case .it: return "Batteria al \(percent)%. Collega l’alimentatore o abbassa il limite della batteria per iniziare"
        case .ja: return "バッテリー残量 \(percent)%。電源に接続するかバッテリーの下限を下げると開始できます"
        case .ko: return "배터리 \(percent)%. 전원을 연결하거나 배터리 한도를 낮추면 시작할 수 있습니다"
        case .uk: return "Заряд \(percent)%. Підключіть живлення або знизьте поріг заряду, щоб почати"
        case .zhHans: return "电量 \(percent)%。接通电源或调低电量下限即可开始"
        case .zhTW, .zhHK: return "電量 \(percent)%。接上電源或調低電量下限即可開始"
        }
    }

    private var chipHint: String {
        switch l10n.language {
        case .enUS: return "Click a chip to start. Click it again to stop"
        case .ptBR: return "Clique em um chip para iniciar. Clique de novo para parar"
        case .tr: return "Başlatmak için bir çipe tıklayın. Durdurmak için tekrar tıklayın"
        case .ru: return "Нажмите на чип, чтобы начать. Нажмите снова, чтобы остановить"
        case .es: return "Haz clic en un chip para empezar. Vuelve a hacer clic para detener"
        case .sk: return "Kliknutím na čip spustíte. Ďalším kliknutím zastavíte"
        case .de: return "Chip anklicken zum Starten. Erneut anklicken zum Beenden"
        case .fr: return "Cliquer sur une puce pour démarrer. Cliquer à nouveau pour arrêter"
        case .it: return "Fai clic su un chip per iniziare. Fai di nuovo clic per fermare"
        case .ja: return "チップをクリックで開始、もう一度クリックで停止"
        case .ko: return "칩을 클릭하면 시작하고, 다시 클릭하면 멈춥니다"
        case .uk: return "Натисніть на чип, щоб почати. Натисніть ще раз, щоб зупинити"
        case .zhHans: return "点按一个标签即可开始，再次点按即可停止"
        case .zhTW, .zhHK: return "點按一個標籤即可開始，再次點按即可停止"
        }
    }

    private var automationStrings: KeepAwakeAutomationStrings {
        FeatureStrings.keepAwakeAutomation(l10n.language)
    }

    private var displaySleepStrings: KeepAwakeDisplaySleepStrings {
        FeatureStrings.keepAwakeDisplaySleep(l10n.language)
    }

    private var clamshellCaption: String {
        if awake.clamshellSetupInProgress {
            return l10n.s.configuring
        }
        if awake.clamshellSetupFailed {
            return l10n.s.sudoersFailed
        }
        if awake.clamshellActive {
            return l10n.s.clamshellOnCaption
        }
        if awake.clamshellPreferred {
            return l10n.s.clamshellNeedsSession
        }
        return awake.passwordlessClamshell ? l10n.s.clamshellReady : l10n.s.clamshellNeedsPassword
    }

    private var activeBinding: Binding<Bool> {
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

    private func grantAccessibility() {
        Permissions.shared.requestAccessibility()
        Permissions.shared.openAccessibilitySettings()
    }

    private func optionRow(title: String,
                           caption: String?,
                           isOn: Binding<Bool>,
                           disabled: Bool,
                           captionIsError: Bool = false) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12))
                if let caption {
                    if PanelSurface.usesOwnWindow {
                        // One line in the glass panel; the whole text is the tooltip.
                        Text(caption)
                            .font(.system(size: 10))
                            .foregroundStyle(captionIsError ? Color.red : Color.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(caption)
                    } else {
                        Text(caption)
                            .font(.system(size: 10))
                            .foregroundStyle(captionIsError ? Color.red : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .toggleStyle(PanelSwitchStyle())
                .controlSize(.mini)
                .labelsHidden()
                .disabled(disabled)
        }
    }

    /// "1 h 05 min" style countdown, shared with the Energy page's status line.
    static func remainingText(until end: Date) -> String {
        let total = max(0, Int(end.timeIntervalSinceNow))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return String(format: "%d h %02d min", hours, minutes) }
        if minutes > 0 { return String(format: "%d min %02d s", minutes, seconds) }
        return "\(seconds) s"
    }
}

/// Session durations shared by the panel chips and Settings.
enum DurationPicker {
    /// The offered durations in minutes; 0 keeps the session open until it
    /// is switched off.
    static let choices = [15, 30, 60, 120, 240, 480, 0]

    static func title(for minutes: Int, _ s: Strings) -> String {
        switch minutes {
        case 15: return s.minutes15
        case 30: return s.minutes30
        case 60: return s.hour1
        case 120: return s.hours2
        case 240: return s.hours4
        case 480: return s.hours8
        default: return s.indefinite
        }
    }

    /// Chip-sized label ("15m", "1h" in English), localized by Foundation.
    static func shortTitle(for minutes: Int, _ s: Strings, _ language: AppLanguage) -> String {
        guard minutes > 0 else { return "∞" }
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = Locale(identifier: language.rawValue)
        formatter.calendar = calendar
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.hour, .minute]
        return formatter.string(from: TimeInterval(minutes * 60)) ?? title(for: minutes, s)
    }
}

/// Capsule chip used for the Keep awake presets and extensions.
struct KeepAwakeChipStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            // The glass panel's chips are 4 pt taller: at 22 they looked thin.
            .frame(minHeight: PanelSurface.usesOwnWindow ? 26 : 22)
            .frame(maxWidth: .infinity)
            .background(KeepAwakeChipBackground(isSelected: isSelected, isPressed: configuration.isPressed))
            .contentShape(Capsule())
    }
}

/// The chip's capsule: in the glass panel a small glass capsule like the
/// panel's buttons (the picked one filled with the accent under the same
/// rim), elsewhere the stock flat fill.
private struct KeepAwakeChipBackground: View {
    var isSelected: Bool
    var isPressed: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.notchPresentation) private var notchPresentation

    var body: some View {
        if PanelSurface.usesOwnWindow, colorScheme == .dark, !notchPresentation {
            Capsule()
                .fill(isSelected
                    ? AnyShapeStyle(Color.accentColor.opacity(isPressed ? 0.75 : 0.9))
                    : AnyShapeStyle(LinearGradient(colors: [.white.opacity(isPressed ? 0.16 : 0.11),
                                                            .white.opacity(isPressed ? 0.08 : 0.03)],
                                                   startPoint: .top, endPoint: .bottom)))
                .overlay(Capsule().strokeBorder(LinearGradient(stops: [
                    .init(color: .white.opacity(isSelected ? 0.5 : 0.38), location: 0),
                    .init(color: .white.opacity(0.04), location: 0.4),
                    .init(color: .white.opacity(0.04), location: 0.6),
                    .init(color: .white.opacity(0.16), location: 1),
                ], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1.5)
        } else {
            Capsule().fill(isSelected
                ? Color.accentColor.opacity(isPressed ? 0.8 : 1)
                : Color.primary.opacity(isPressed ? 0.16 : 0.07))
        }
    }
}

struct KeepAwakeMouseJiggleIntervalPicker: View {
    @Binding var selection: Int

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(Defaults.allowedKeepAwakeMouseJiggleIntervals, id: \.self) { minutes in
                Text(Self.label(for: minutes)).tag(minutes)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .controlSize(.small)
        .fixedSize()
    }

    static func label(for minutes: Int) -> String {
        L10n.shared.language == .ru ? "\(minutes) мин" : "\(minutes) min"
    }
}
