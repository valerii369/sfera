// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import EventKit

struct NotchSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var notch = NotchService.shared
    @ObservedObject private var router = SettingsRouter.shared
    @AppStorage(DefaultsKey.notchGesturesEnabled) private var gesturesEnabled = true
    @AppStorage(DefaultsKey.notchNotificationsEnabled) private var notificationsEnabled = true
    @AppStorage(DefaultsKey.notchDismissNativeNotifications) private var dismissNativeNotifications = false
    @AppStorage(DefaultsKey.notchTimerEnabled) private var timerEnabled = true
    @AppStorage(DefaultsKey.notchTimerSoundEnabled) private var timerSoundEnabled = true
    @AppStorage(DefaultsKey.notchTimerLargeCapsule) private var timerLargeCapsule = false
    @AppStorage(DefaultsKey.notchHideTimerCountdown) private var hideTimerCountdown = false
    @AppStorage(DefaultsKey.notchAccessoriesEnabled) private var accessoriesEnabled = true
    @AppStorage(DefaultsKey.notchCalendarEnabled) private var calendarEnabled = true
    @AppStorage(DefaultsKey.notchCalendarCountdown) private var calendarCountdown = false
    @AppStorage(DefaultsKey.notchCalendarTimeLeft) private var calendarTimeLeft = false
    @AppStorage(DefaultsKey.notchCalendarWeekNumbers) private var calendarWeekNumbers = false
    @AppStorage(DefaultsKey.notchLyricsEnabled) private var lyricsEnabled = true
    @AppStorage(DefaultsKey.notchLyricsOnline) private var lyricsOnline = false
    @AppStorage(DefaultsKey.notchBrowserCovers) private var browserCovers = false
    @AppStorage(DefaultsKey.notchQueueEnabled) private var queueEnabled = true
    @AppStorage(DefaultsKey.notchLiveEqualizer) private var liveEqualizer = false
    @AppStorage(DefaultsKey.notchEnabled) private var enabled = false
    @AppStorage(DefaultsKey.notchDisplay) private var display = NotchDisplay.automatic.rawValue
    @AppStorage(DefaultsKey.notchSilhouette) private var silhouette = NotchSilhouette.capsule.rawValue
    @AppStorage(DefaultsKey.notchOpenOnHover) private var hover = false
    @AppStorage(DefaultsKey.notchShortcutEnabled) private var shortcutEnabled = false
    @AppStorage(DefaultsKey.notchHideInFullscreen) private var hideInFullscreen = false
    @AppStorage(DefaultsKey.notchHideUntilHover) private var hideUntilHover = false
    @AppStorage(DefaultsKey.notchHiddenShowsActivity) private var hiddenShowsActivity = false
    @AppStorage(DefaultsKey.notchCoversMenus) private var coversMenus = true
    @AppStorage(DefaultsKey.notchHoverDelay) private var hoverDelay = NotchSupport.defaultHoverDelay
    @AppStorage(DefaultsKey.notchCloseDelay) private var closeDelay = NotchSupport.defaultCloseDelay
    @AppStorage(DefaultsKey.notchReturnHome) private var returnHome = false
    @AppStorage(DefaultsKey.notchHomeModule) private var homeModule = NotchModule.controls.rawValue
    @AppStorage(DefaultsKey.notchOpensActivity) private var opensActivity = true
    @AppStorage(DefaultsKey.notchHiddenModules) private var hidden = ""
    @AppStorage(DefaultsKey.notchModuleOrder) private var order = ""
    @AppStorage(DefaultsKey.notchVolume) private var volume = true
    @AppStorage(DefaultsKey.notchInputSource) private var inputSource = true
    @AppStorage(DefaultsKey.notchMicrophone) private var microphone = true
    @AppStorage(DefaultsKey.notchBattery) private var battery = true
    @AppStorage(DefaultsKey.notchClipboard) private var clipboard = true
    @AppStorage(DefaultsKey.notchClipboardWindow) private var clipboardWindow = true
    @AppStorage(DefaultsKey.notchClipboardCardSize) private var clipboardCardSize = NotchClipboardCardSize.comfortable.rawValue
    @AppStorage(DefaultsKey.screenshotDefaultAction) private var captureAction = ""
    @AppStorage(DefaultsKey.notchCapture) private var capture = true
    @AppStorage(DefaultsKey.notchTrackChange) private var trackChange = true
    @AppStorage(DefaultsKey.notchShowPlayingMusic) private var showPlayingMusic = true
    @AppStorage(DefaultsKey.notchIncludeOtherPlayers) private var includeOtherPlayers = true
    @AppStorage(DefaultsKey.notchKeepPausedMusic) private var keepPausedMusic = false
    @AppStorage(DefaultsKey.notchMusicTallCapsule) private var musicTallCapsule = true
    @AppStorage(DefaultsKey.notchMusicButtonColor) private var musicButtonColor = NotchPlayerButtonColor.orange.rawValue
    @AppStorage(DefaultsKey.notchPreferredPlayer) private var preferredPlayer = NotchPreferredPlayer.automatic
    @AppStorage(DefaultsKey.notchIdleContent) private var idle = NotchIdleContent.music.rawValue
    @AppStorage(DefaultsKey.notchLowBatteryTint) private var lowBatteryTint = false
    @AppStorage(DefaultsKey.notchLowBatteryThreshold) private var lowBatteryThreshold = NotchSupport.defaultLowBatteryThreshold
    @AppStorage(DefaultsKey.notchLowBatteryEarly) private var earlyBatteryWarning = false
    @AppStorage(DefaultsKey.notchLowBatteryEarlyThreshold) private var earlyBatteryThreshold = NotchSupport.defaultEarlyBatteryThreshold
    @AppStorage(DefaultsKey.notchLowBatteryMenuBar) private var lowBatteryMenuBar = true
    @AppStorage(DefaultsKey.notchHiddenControls) private var hiddenControls = NotchControlItem.defaultHidden
    @AppStorage(DefaultsKey.notchControlOrder) private var controlOrder = ""
    @AppStorage(DefaultsKey.notchShowInCaptures) private var showInCaptures = true
    @AppStorage(DefaultsKey.notchLockScreen) private var lockScreen = false
    @AppStorage(DefaultsKey.notchLockSounds) private var lockSounds = false
    @AppStorage(DefaultsKey.notchSize) private var size = NotchSize.spacious.rawValue
    @AppStorage(DefaultsKey.notchOutlineEnabled) private var outlineEnabled = false
    @AppStorage(DefaultsKey.notchHideMenuBarGap) private var hideMenuBarGap = false
    @AppStorage(DefaultsKey.notchCustomWidth) private var customWidth = NotchSize.defaultWidth
    @AppStorage(DefaultsKey.notchCustomHeight) private var customHeight = NotchSize.defaultHeight
    @AppStorage(DefaultsKey.notchCameraFitWidth) private var cameraFitWidth = 0.0
    @AppStorage(DefaultsKey.notchCameraFitHeight) private var cameraFitHeight = 0.0
    @AppStorage(DefaultsKey.notchCapsuleFitWidth) private var capsuleFitWidth = 0.0
    @AppStorage(DefaultsKey.notchCapsuleFitHeight) private var capsuleFitHeight = 0.0
    @AppStorage(DefaultsKey.notchCapsuleFitDrop) private var capsuleFitDrop = 0.0
    @AppStorage(DefaultsKey.notchProXDR) private var proXDR = false
    @AppStorage(DefaultsKey.notchProXDRRimStrength) private var proXDRRim = 100.0
    @AppStorage(DefaultsKey.notchProXDRWidth) private var proXDRWidth = NotchProXDRFit.standardWidth
    @AppStorage(DefaultsKey.notchProXDRHeight) private var proXDRHeight = NotchProXDRFit.standardHeight
    @AppStorage(DefaultsKey.notchProXDRDrop) private var proXDRDrop = NotchProXDRFit.standardDrop
    @AppStorage(DefaultsKey.notchHapticFeedback) private var hapticFeedback = true
    @AppStorage(DefaultsKey.notchTranslucentBackground) private var translucentBackground = false
    @AppStorage(DefaultsKey.notchLiquidGlassEnabled) private var liquidGlass = false
    @AppStorage(DefaultsKey.notchShelf) private var shelfWindow = true
    @AppStorage(DefaultsKey.notchDragReveal) private var dragReveal = true
    @AppStorage(DefaultsKey.notchCaptureControls) private var captureControls = true
    @AppStorage(DefaultsKey.notchAppPanel) private var appPanel = false
    @AppStorage(DefaultsKey.notchHidesMenuBarIcon) private var hidesMenuBarIcon = false
    @AppStorage(DefaultsKey.notchKeepAwakeActivity) private var keepAwakeActivity = false
    @AppStorage(DefaultsKey.clipboardHistoryEnabled) private var clipboardHistoryEnabled = false
    @AppStorage(DefaultsKey.notchHoverExpands) private var hoverExpand = true
    @AppStorage(DefaultsKey.notchBarShowsName) private var barShowsName = true
    @AppStorage(DefaultsKey.notchBarGap) private var barGap = -1.0
    @State private var tab = NotchSettingsTab.sections
    /// The row chosen in the list: a section, or a quick button of the bar.
    @State private var selected = NotchQuickAction.module(.controls)
    @State private var signal: NotchSignalSample?
    @State private var draggingControl: NotchControlItem?
    @State private var preferredPlayers: [NotchPreferredPlayer.Choice]?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var text: NotchStrings { FeatureStrings.notch(l10n.language) }
    private var editor: NotchEditorStrings { FeatureStrings.notchEditor(l10n.language) }

    private var configuration: [String] {
        [String(enabled), String(calendarEnabled), String(calendarCountdown), String(calendarTimeLeft),
         String(notificationsEnabled), String(dismissNativeNotifications), String(gesturesEnabled),
         String(lyricsEnabled), String(lyricsOnline), String(queueEnabled), String(liveEqualizer),
         String(showPlayingMusic), String(includeOtherPlayers), String(keepPausedMusic), String(musicTallCapsule), musicButtonColor, idle, hiddenControls, controlOrder, size,
         String(timerEnabled), String(timerSoundEnabled), String(timerLargeCapsule), String(hideTimerCountdown),
         String(accessoriesEnabled), String(outlineEnabled), String(hideMenuBarGap),
         String(customWidth), String(customHeight), String(cameraFitWidth), String(cameraFitHeight),
         String(capsuleFitWidth), String(capsuleFitHeight), String(capsuleFitDrop), String(hapticFeedback),
         String(proXDR), String(proXDRRim), String(proXDRWidth), String(proXDRHeight), String(proXDRDrop),
         String(shelfWindow), String(dragReveal), String(captureControls), String(appPanel),
         String(hoverExpand), String(hideUntilHover), String(hiddenShowsActivity), String(hideInFullscreen), String(coversMenus),
         display, silhouette, String(hover), hidden, order, String(volume), String(inputSource),
         String(microphone), String(battery), String(clipboard), String(clipboardWindow), clipboardCardSize,
         String(capture), String(trackChange), captureAction, String(showInCaptures),
         String(returnHome), homeModule, String(opensActivity),
         String(keepAwakeActivity), String(shortcutEnabled), String(barShowsName), String(barGap)]
    }

    /// The page's first card already asks for the access the island needs.
    private var needsMenuAccess: Bool {
        enabled && AppFeature.notch.isAvailable && !(hover && hideUntilHover && !hiddenShowsActivity) && !notch.geometry.isNotched && !permissions.accessibility
    }

    private var ru: Bool { l10n.language == .ru }

    /// The section the picture and the options are about.
    private var selectedModule: NotchModule? { if case .module(let module) = selected { module } else { nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
            HStack(alignment: .center) {
                if PanelSurface.usesOwnWindow {
                    // Glass build: the page's explanation behind an "i".
                    HStack(spacing: 6) {
                        Text(text.title).font(.title2.bold())
                        SettingsInfoIcon(text: text.description)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        SettingsPageTitle(text.title, note: text.description)
                    }
                }
                Spacer(minLength: 12)
                Toggle(text.enable, isOn: $enabled).labelsHidden().toggleStyle(PanelSwitchStyle())
                    .disabled(!AppFeature.notch.isAvailable).accessibilityLabel(text.enable)
            }
            if needsMenuAccess {
                SettingsCard {
                    PermissionRow(kind: .accessibility)
                    SettingsNote(text.menuBarAccessHint)
                }
            }
            NotchSettingsTabRow(tab: $tab, language: l10n.language,
                                canOpen: enabled) { NotchService.shared.open() }
            GeometryReader { proxy in
                VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                    stage(width: proxy.size.width)
                    ScrollView {
                        Group {
                            switch tab {
                            case .sections: sectionsPage(width: proxy.size.width)
                            case .look: lookPage
                            case .closed: closedPage
                            case .opening: openingPage
                            }
                        }.padding(.bottom, SettingsMetrics.page)
                    }.id(tab)
                }
            }
        }
        .padding([.horizontal, .top], SettingsMetrics.page)
        .onChange(of: configuration) { _, _ in sync() }
        .onChange(of: browserCovers) { _, _ in NotchMusicService.shared.syncBrowserCovers() }
        .onChange(of: tab) { _, _ in draggingControl = nil; signal = nil }
        .onAppear(perform: consumeModuleHint)
        .onChange(of: router.notchModule) { _, _ in consumeModuleHint() }
    }

    /// The island itself above the options, always in sight.
    @ViewBuilder private func stage(width: CGFloat) -> some View {
        switch tab {
        case .sections, .look:
            NotchPicture(scene: .open(selectedModule ?? .controls, hidden: selectedModule.map { !isShown($0) } ?? false),
                       width: width) { selected = $0 }
        case .closed: NotchPicture(scene: .closed(signal), width: width)
        case .opening: EmptyView()
        }
    }

    /// A section of the island can ask for its own options; the hint is one-shot.
    private func consumeModuleHint() {
        guard let module = router.notchModule else { return }
        router.notchModule = nil
        showModule(module)
    }

    private func sync() {
        NotchService.shared.syncWithPreferences()
        if !NotchLyricsSupport.isEnabled() { NotchLyricsService.shared.stop() }
        NotchMusicService.shared.syncQueuePreference()
    }

    // MARK: Look

    private enum Shape { case pill, capsule, notch }

    private var shape: Shape {
        proXDR ? .pill : (NotchSilhouette(rawValue: silhouette) ?? .capsule) == .capsule && NotchSupport.hasDisplayWithoutNotch ? .capsule : .notch
    }

    private func setShape(_ shape: Shape) {
        proXDR = shape == .pill
        if shape != .pill { silhouette = (shape == .capsule ? NotchSilhouette.capsule : .notch).rawValue }
    }

    private var lookPage: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
            SettingsCard(title: ru ? "Форма" : "Shape") {
                HStack(spacing: 10) {
                    shapeChoice(.pill, ru ? "Капсула под строкой меню" : "Pill under the menu bar")
                    // Only a display without a camera can hold it in the bar.
                    if NotchSupport.hasDisplayWithoutNotch {
                        shapeChoice(.capsule, ru ? "Капсула в строке меню" : "Pill in the menu bar")
                    }
                    shapeChoice(.notch, NotchSupport.hasDisplayWithoutNotch ? text.notchShape : (ru ? "Вокруг камеры" : "Around the camera"))
                }
                SettingsNote(ru
                    ? "Капсула под строкой меню: строка становится чёрной, остров висит под ней и раскрывается вниз, как на iPhone. В двух других видах на экране с камерой остров всегда обнимает камеру."
                    : "Pill under the menu bar: the bar turns black and the island hangs below it, opening downward as on iPhone. With the other two, on a display with a camera the island always wraps it.")
                if !proXDR, NotchSupport.hasDisplayWithoutNotch {
                    // An island kept on a camera, or away with the lid closed,
                    // shows neither shape, so the card says where to change that.
                    if enabled, !NotchService.reachesDisplayWithoutNotch(NotchDisplay(rawValue: display) ?? .automatic) {
                        SettingsNote(text.withoutNotchUnreached)
                        Button(text.showOnAllDisplays) { display = NotchDisplay.all.rawValue }
                    }
                }
            }
            closedSizeCard
            SettingsCard(title: ru ? "Размер открытого острова" : "Open island size") {
                HStack(spacing: 10) {
                    choice(text.compact, symbol: "rectangle.compress.vertical", selected: size == NotchSize.compact.rawValue) { size = NotchSize.compact.rawValue }
                    choice(text.spacious, symbol: "rectangle.expand.vertical", selected: size == NotchSize.spacious.rawValue) { size = NotchSize.spacious.rawValue }
                    choice(text.custom, symbol: "arrow.up.left.and.arrow.down.right", selected: size == NotchSize.custom.rawValue) { size = NotchSize.custom.rawValue }
                }
                if size == NotchSize.custom.rawValue {
                    // One grid starts both sliders at the same edge in every language.
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                        dimensionSlider(text.width, value: $customWidth, range: NotchSize.widthRange, fallback: NotchSize.defaultWidth)
                        dimensionSlider(text.maximumHeight, value: $customHeight, range: NotchSize.heightRange, fallback: NotchSize.defaultHeight)
                    }
                    SettingsNote(text.sizeHint)
                }
            }
            SettingsCard(title: ru ? "Полоса разделов" : "Section bar") {
                switchRow("textformat", ru ? "Название открытого раздела" : "Name of the open section", isOn: $barShowsName)
                switchRow("arrow.up.and.down", ru ? "Отступ как над островом" : "Same space as above the island", isOn: barFollowsIsland)
                if barGap >= 0 {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                        GridRow {
                            Text(ru ? "Отступ" : "Space").fixedSize().accessibilityHidden(true)
                            Slider(value: $barGap, in: NotchSectionBar.gapRange, step: 1) { Text(ru ? "Отступ" : "Space") }.labelsHidden()
                            Text(Int(barGap), format: .number).monospacedDigit().foregroundStyle(.secondary).frame(width: 38)
                        }
                    }
                }
            }
            SettingsCard(title: ru ? "Фон и край" : "Background and edge") {
                if proXDR {
                    SettingsRow(symbol: "circle.dashed", title: ru ? "Светлая кромка" : "Light rim",
                                caption: ru ? "Чтобы капсулу было видно на тёмном экране. 0% – без кромки."
                                            : "So the pill shows on a dark screen. 0% draws none.") {
                        HStack(spacing: 10) {
                            Slider(value: $proXDRRim, in: 0...100, step: 5) { Text(ru ? "Светлая кромка" : "Light rim") }
                                .labelsHidden().frame(width: 200).accessibilityValue("\(Int(proXDRRim))%")
                            Text("\(Int(proXDRRim))%").monospacedDigit().foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                // Liquid Glass takes the open island's background when it is
                // on and is already see-through, so the switch reads on and
                // changes nothing then.
                switchRow("drop.halffull", text.translucentBackground,
                          caption: liquidGlassIsOn ? text.translucentBackgroundGlassHint : text.translucentBackgroundHint,
                          isOn: liquidGlassIsOn ? .constant(true) : $translucentBackground)
                    .disabled(liquidGlassIsOn)
                switchRow("capsule", text.showOutline, isOn: $outlineEnabled)
                    .disabled(liquidGlassIsOn)
            }
        }
    }

    /// The closed island's own size, in the terms of the shape it has.
    @ViewBuilder private var closedSizeCard: some View {
        let title = ru ? "Размер закрытого острова" : "Closed island size"
        switch shape {
        case .pill:
            SettingsCard(title: title) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    fitSlider(text.width, card: title, value: $proXDRWidth, range: NotchProXDRFit.widthRange, step: 2)
                    fitSlider(text.height, card: title, value: $proXDRHeight, range: NotchProXDRFit.heightRange, step: 1)
                    fitSlider(ru ? "Отступ сверху" : "From the top", card: title, value: $proXDRDrop, range: NotchProXDRFit.dropRange, step: 1)
                }
                HStack {
                    Spacer()
                    Button(ru ? "Стандартный размер" : "Standard size") {
                        proXDRWidth = NotchProXDRFit.standardWidth
                        proXDRHeight = NotchProXDRFit.standardHeight
                        proXDRDrop = NotchProXDRFit.standardDrop
                    }
                    .buttonStyle(.settings)
                    .disabled(proXDRWidth == NotchProXDRFit.standardWidth && proXDRHeight == NotchProXDRFit.standardHeight
                              && proXDRDrop == NotchProXDRFit.standardDrop)
                }
            }
        case .capsule, .notch:
            if shape == .capsule {
                SettingsCard(title: title) {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                        // Even widths keep the capsule centred on whole points.
                        fitSlider(text.width, card: text.capsuleFit, value: $capsuleFitWidth,
                                  range: NotchCapsuleFit.widthRange, step: 2)
                        fitSlider(text.height, card: text.capsuleFit, value: $capsuleFitHeight,
                                  range: NotchCapsuleFit.heightRange, step: 1)
                        fitSlider(text.fromTop, card: text.capsuleFit, value: $capsuleFitDrop,
                                  range: NotchCapsuleFit.dropRange, step: 1)
                    }
                    SettingsNote(text.capsuleFitHint)
                }
            }
            // Only a physical camera has an outline to match.
            if NotchSupport.hasNotchedDisplay {
                SettingsCard(title: text.cameraFit) {
                    switchRow("rectangle.topthird.inset.filled", text.hideMenuBarGap,
                              caption: text.hideMenuBarGapHint, isOn: $hideMenuBarGap)
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                        // Whole points keep the island centred on the camera's pixels.
                        fitSlider(text.width, card: text.cameraFit, value: $cameraFitWidth,
                                  range: NotchCameraFit.widthRange, step: 1)
                        fitSlider(text.height, card: text.cameraFit, value: $cameraFitHeight,
                                  range: NotchCameraFit.heightRange, step: 0.5)
                    }
                    SettingsNote(text.cameraFitHint)
                }
            }
        }
    }

    /// Turned off, the space starts from the one on screen now.
    private var barFollowsIsland: Binding<Bool> {
        Binding { barGap < 0 } set: {
            let range = NotchSectionBar.gapRange, now = Double(notch.pictureGeometry.automaticBarGap).rounded()
            barGap = $0 ? -1 : min(max(now, range.lowerBound), range.upperBound)
        }
    }

    private func shapeChoice(_ item: Shape, _ title: String) -> some View {
        let on = shape == item
        return Button { setShape(item) } label: {
            VStack(spacing: 10) {
                shapePicture(item)
                Text(title).font(.settingsBlock).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(SettingsMetrics.tile - SettingsMetrics.tilePicture)
            .foregroundStyle(on ? Color.settingsSelectedLabel : .primary)
            .background(on ? Color.settingsAccent.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous).strokeBorder(on ? Color.settingsAccent.opacity(0.7) : .clear, lineWidth: 1) }
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func shapePicture(_ item: Shape) -> some View {
        ZStack(alignment: .top) {
            SettingsArt.desk(dark: true)
            Color.black.opacity(item == .pill ? 1 : 0.3).frame(height: 14)
            switch item {
            case .pill: Capsule(style: .circular).fill(.black).overlay(Capsule(style: .circular).strokeBorder(.white.opacity(0.2), lineWidth: 0.75))
                    .frame(width: 46, height: 13).padding(.top, 19)
            case .capsule: Capsule(style: .circular).fill(.black).frame(width: 46, height: 10).padding(.top, 2)
            case .notch: UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6, style: .continuous)
                    .fill(.black).frame(width: 52, height: 16)
            }
        }
        .frame(height: 46)
        .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.tilePicture, style: .continuous))
        .accessibilityHidden(true)
    }

    /// Whether the open island draws Liquid Glass, by the island's own rule.
    /// Reduce Transparency keeps it black, so the switch then shows the saved
    /// choice as it does with the glass off.
    private var liquidGlassIsOn: Bool {
#if compiler(>=6.2)
        if #available(macOS 26, *) { return liquidGlass && !reduceTransparency }
#endif
        return false
    }

    // MARK: Sections

    /// The one list on the left, what is chosen in it on the right.
    private func sectionsPage(width: CGFloat) -> some View {
        HStack(alignment: .top, spacing: SettingsMetrics.cardGap) {
            NotchSectionsList(selected: $selected).frame(width: min(270, width * 0.44))
            Group {
                if let module = selectedModule { options(module) } else {
                    SettingsCard(title: selected.title(l10n)) {
                        SettingsNote(ru ? "Кнопка в полосе: срабатывает сразу по нажатию." : "A button in the bar: it acts at once.")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func options(_ module: NotchModule) -> some View {
        let available = module.isAvailable()
        return SettingsCard(title: module.title(l10n.language)) {
            SettingsNote(editor.summary(module))
            if !available {
                HStack(spacing: 10) {
                    Text(moduleFeature(module).map { $0.enableReason(l10n) } ?? text.disabled).foregroundStyle(.orange)
                    Button(editor.openFeatures) {
                        SettingsRouter.shared.request(FeatureSettingsDestination(.features), targetFeature: moduleFeature(module))
                    }.controlSize(.small)
                }
            } else if hasOptions(module) {
                moduleOptions(module)
            } else {
                Text(editor.noOptions).foregroundStyle(.secondary)
            }
        }
        .id(module)
    }

    private func isShown(_ module: NotchModule) -> Bool {
        module.isAvailable() && shows(module)
    }

    /// The mixer, the system page and the tools arrange themselves in the island.
    private func hasOptions(_ module: NotchModule) -> Bool {
        ![.jarvis].contains(module)
    }

    @ViewBuilder private func moduleOptions(_ module: NotchModule) -> some View {
        switch module {
        case .controls:
            Text(text.controlShortcuts).font(.settingsText)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 8)], spacing: 8) {
                ForEach(orderedShortcuts) { item in
                    PanelReorderableItem(item: item,
                        order: Binding(get: { orderedShortcuts }, set: { controlOrder = $0.map(\.rawValue).joined(separator: ",") }),
                        dragging: $draggingControl) {
                        toggleCard(item.title(l10n), symbol: item.symbol, value: controlBinding(item), available: item.isAvailable(),
                                   reason: controlReason(item), reservesReason: !orderedShortcuts.allSatisfy { $0.isAvailable() },
                                   unavailableAction: controlUnavailableAction(item))
                    }
                }
            }
            Divider()
            let activities = FeatureStrings.notchActivities(l10n.language)
            SettingsFeatureSwitchRow(symbol: NotchControlItem.keepAwake.symbol, title: activities.keepAwakeActivity,
                                     caption: activities.keepAwakeActivityHint, isOn: $keepAwakeActivity, feature: .keepAwake)
        case .music:
            let music = FeatureStrings.notchMusicExtras(l10n.language)
            switchRow("music.note", text.playingMusic, isOn: $showPlayingMusic)
            switchRow("play.rectangle", music.includeOtherPlayers, isOn: $includeOtherPlayers)
            switchRow("pause.circle", l10n.language == .ru ? "Не скрывать на паузе" : "Keep when paused",
                      caption: l10n.language == .ru
                        ? "Трек на паузе остаётся в закрытом острове, его можно сразу снова запустить. Выключено – остров пустеет, как обычно."
                        : "A paused song stays on the closed island, ready to play again. Off – the island empties as usual.",
                      isOn: $keepPausedMusic)
            switchRow("rectangle.expand.vertical", l10n.language == .ru ? "Высокий плеер" : "Tall player",
                      caption: l10n.language == .ru
                        ? "Режим Pro XDR: капсула музыки в 1,5 раза выше капсулы таймера, обложка и кнопки крупнее. Выключено – той же высоты, что крупный таймер."
                        : "Pro XDR: the music capsule is 1.5 times the timer capsule's height, with a larger cover and buttons. Off – the same height as the large timer.",
                      isOn: $musicTallCapsule)
            SettingsRow(symbol: "paintpalette", title: l10n.language == .ru ? "Цвет кнопок" : "Button colour") {
                HStack(spacing: 6) {
                    ForEach(NotchPlayerButtonColor.allCases) { choice in
                        let selected = musicButtonColor == choice.rawValue
                        Button { musicButtonColor = choice.rawValue } label: {
                            ZStack {
                                if let color = choice.color {
                                    Circle().fill(color)
                                } else {
                                    Circle().fill(AngularGradient(colors: [.orange, .pink, .purple, .blue, .green, .orange], center: .center))
                                }
                            }
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(.white.opacity(selected ? 0.95 : 0.18), lineWidth: selected ? 2 : 0.5).padding(selected ? -3 : 0))
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(choice.name(l10n.language == .ru))
                        .accessibilityLabel(choice.name(l10n.language == .ru))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            SettingsRow(symbol: "arrow.up.forward.app", title: music.preferredPlayer, caption: music.preferredPlayerHint) {
                SettingsMenuPicker(music.preferredPlayer, selection: $preferredPlayer) {
                    Text(music.automaticSource).tag(NotchPreferredPlayer.automatic)
                    ForEach(NotchPreferredPlayer.choices(in: preferredPlayers ?? [], including: preferredPlayer), id: \.bundleID) { app in
                        Text(app.name).tag(app.bundleID)
                    }
                }
            }
            .task {
                guard let choices = await NotchPreferredPlayer.loadInstalled(), !Task.isCancelled else { return }
                preferredPlayers = choices
            }
            SettingsFeatureSwitchRow(symbol: "text.quote", title: music.enableLyrics, isOn: $lyricsEnabled, feature: .notchLyrics)
            if lyricsEnabled, AppFeature.notchLyrics.isAvailable {
                switchRow("globe", music.online, caption: music.onlineHint, isOn: $lyricsOnline)
                    .padding(.leading, settingsRowTextInset)
            }
            switchRow("photo", music.browserCovers, caption: music.browserCoversHint, isOn: $browserCovers)
            SettingsFeatureSwitchRow(symbol: "list.bullet", title: music.enableQueue, caption: music.queueDescription,
                                     isOn: $queueEnabled, feature: .notchQueue)
            SettingsFeatureSwitchRow(symbol: "waveform", title: music.liveEqualizer,
                                     caption: NotchAudioLevelSupport.isSupported ? music.liveEqualizerHint : music.liveEqualizerUnavailable,
                                     isOn: $liveEqualizer, feature: .notchLiveEqualizer, enabled: NotchAudioLevelSupport.isSupported)
        case .notifications:
            let notifications = FeatureStrings.notchNotifications(l10n.language)
            switchRow("bell.slash", notifications.hideSystemBanner, caption: notifications.hideSystemBannerHint,
                      isOn: $dismissNativeNotifications)
            if notificationsEnabled, !permissions.accessibility { PermissionRow(kind: .accessibility) }
        case .downloads:
            NotchDownloadsSettingsControls()
                .toggleStyle(TrailingSwitchToggleStyle())
        case .calendar:
            let calendar = FeatureStrings.notchCalendar(l10n.language)
            SettingsNote(calendar.permission)
            if permissions.calendarAccess == .fullAccess {
                Label(l10n.s.permissionGranted, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button(calendar.allow, action: permissions.requestCalendar).disabled(permissions.requestingCalendar)
                Button(calendar.settings, action: permissions.openCalendarSettings)
            }
            Divider()
            switchRow("calendar.badge.clock", calendar.countdown, caption: calendar.countdownHint,
                      isOn: $calendarCountdown)
            switchRow("hourglass", calendar.timeLeft, caption: calendar.timeLeftHint, isOn: $calendarTimeLeft)
            switchRow("number", calendar.weekNumbers, isOn: $calendarWeekNumbers)
            if permissions.calendarAccess == .fullAccess { NotchCalendarSelection() }
        case .timer:
            let activities = FeatureStrings.notchActivities(l10n.language)
            switchRow("eye.slash", activities.hideTimerCountdown,
                      isOn: $hideTimerCountdown)
                .disabled(!AppFeature.notchTimer.isAvailable)
            switchRow("speaker.wave.2", activities.soundEnabled, isOn: $timerSoundEnabled)
                .disabled(!AppFeature.notchTimer.isAvailable)
            switchRow("capsule", l10n.language == .ru ? "Крупный вид" : "Large view",
                      caption: l10n.language == .ru
                        ? "Режим Pro XDR: запущенный таймер, Помодоро или секундомер показываются крупной капсулой с кнопками паузы и остановки, как на iPhone. Выключено – маленькая капсула."
                        : "Pro XDR: a running timer, Pomodoro or stopwatch shows as a large capsule with pause and stop, as on iPhone. Off – the small capsule.",
                      isOn: $timerLargeCapsule)
                .disabled(!AppFeature.notchTimer.isAvailable)
        case .files:
            destination(text.files, symbol: "tray.full", value: $shelfWindow, available: AppFeature.shelf.isAvailable)
            if shelfWindow { switchRow("hand.draw", text.dragReveal, isOn: $dragReveal) }
        case .clipboard:
            destination(FeatureStrings.clipboard(l10n.language).title, symbol: "doc.on.clipboard", value: $clipboardWindow, available: AppFeature.clipboardHistory.isAvailable)
            if clipboardWindow, AppFeature.clipboardHistory.isAvailable {
                let size = FeatureStrings.notchClipboardSize(l10n.language)
                SettingsRows {
                    // Read as the page reads it, so a value it does not know shows comfortable here too.
                    SettingsChoiceRow(symbol: "rectangle.compress.vertical", title: size.entrySize,
                                      selection: Binding(get: { NotchClipboardCardSize(stored: clipboardCardSize) },
                                                         set: { clipboardCardSize = $0.rawValue })) {
                        Text(size.compact).tag(NotchClipboardCardSize.compact)
                        Text(size.comfortable).tag(NotchClipboardCardSize.comfortable)
                    }
                    SettingsNote(size.hint)
                        .padding(.leading, settingsRowTextInset)
                }
            }
        case .captures:
            destination(ru ? "Кнопки съёмки" : "Capture controls", symbol: "camera.viewfinder", value: $captureControls)
            if AppFeature.screenshot.isAvailable {
                ScreenshotDefaultActionPicker(strings: FeatureStrings.screenshot(l10n.language), selection: $captureAction)
                    .padding(.leading, settingsRowTextInset)
            }
        case .jarvis:
            EmptyView()
        }
    }

    // MARK: Closed

    private var closedPage: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
            SettingsCard(title: ru ? "Всё время" : "All the time") {
                SettingsNote(ru ? "Что видно на закрытом острове, пока ничего не происходит. Музыка появляется, когда играет."
                                : "What the closed island shows while nothing happens. Music appears while it plays.")
                HStack(alignment: .top, spacing: 10) {
                    idleChoice(.none, title: text.idleNone,
                               symbol: "minus")
                    if PowerSampler.hasInternalBattery {
                        idleChoice(.battery, title: text.battery, symbol: "battery.75percent",
                                   reason: AppFeature.monitorPower.enableReason(l10n)) { AppFeature.monitorPower.showInFeatures() }
                    }
                    idleChoice(.music, title: text.music, symbol: "music.note",
                               reason: pageReason(.music, feature: nil), fix: pageAction(.music, feature: nil))
                }
                if restingChoice == .battery { lowBatteryControls }
            }
            SettingsCard(title: ru ? "На пару секунд" : "For a moment") {
                SettingsNote(ru ? "Остров ненадолго показывает, что изменилось. Наведите на строку, и пример появится на картинке сверху. Таймер и загрузки видны сами, пока включены их разделы."
                                : "The island briefly shows what has changed. Point at a row to see it in the picture above. The timer and downloads show by themselves while their sections are on.")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28), count: 2), spacing: SettingsMetrics.rowGap) {
                    signalRow(text.volume, "speaker.wave.2.fill", "45%", $volume, available: AppFeature.mixer.isAvailable,
                              reason: AppFeature.mixer.enableReason(l10n)) { AppFeature.mixer.showInFeatures() }
                    signalRow(l10n.s.mixerInputTitle, "mic.slash.fill", ru ? "Выкл." : "Off", $microphone, available: AppFeature.micMute.isAvailable,
                              reason: AppFeature.micMute.enableReason(l10n)) { AppFeature.micMute.showInFeatures() }
                    // A Mac without a battery has no battery notices.
                    if PowerSampler.hasInternalBattery {
                        signalRow(text.battery, "battery.25percent", "20%", $battery, available: AppFeature.monitorPower.isAvailable,
                                  reason: AppFeature.monitorPower.enableReason(l10n)) { AppFeature.monitorPower.showInFeatures() }
                    }
                    let accessories: AppFeature = AppFeature.monitorPower.isAvailable ? .notchAccessories : .monitorPower
                    signalRow(ru ? "Наушники и мыши" : FeatureStrings.notchActivities(l10n.language).accessories, "headphones", "80%", $accessoriesEnabled,
                              available: AppFeature.notchAccessories.isAvailable && AppFeature.monitorPower.isAvailable,
                              reason: accessories.enableReason(l10n)) { accessories.showInFeatures() }
                    signalRow(FeatureStrings.clipboard(l10n.language).title, "doc.on.clipboard", ru ? "Скопировано" : "Copied", $clipboard,
                              available: AppFeature.clipboardHistory.isAvailable && clipboardHistoryEnabled && NotchSupport.modules().contains(.clipboard),
                              reason: clipboardFeedbackReason) { openClipboardFeedbackSetup() }
                    signalRow(text.captures, "camera.viewfinder", ru ? "Снимок" : "Captured", $capture,
                              available: AppFeature.screenshot.isAvailable && NotchSupport.modules().contains(.captures),
                              reason: pageReason(.captures, feature: .screenshot), fix: pageAction(.captures, feature: .screenshot))
                    signalRow(text.newTrack, "music.note", ru ? "Новая песня" : "New song", $trackChange, available: NotchSupport.modules().contains(.music),
                              reason: pageReason(.music, feature: nil), fix: pageAction(.music, feature: nil))
                    signalRow(ru ? "Язык клавиатуры" : text.inputSource, "keyboard", ru ? "Русская" : "English", $inputSource, available: true, reason: "") {}
                }
                if enabled, volume, !permissions.accessibility, !needsMenuAccess { PermissionRow(kind: .accessibility) }
            }
            let locked = FeatureStrings.notchLockScreen(l10n.language)
            SettingsCard(title: locked.title) {
                switchRow("lock.display", locked.show, caption: locked.showHint, isOn: $lockScreen)
                switchRow("speaker.wave.2", locked.sounds, caption: locked.soundsHint, isOn: $lockSounds)
            }
            SettingsCard(title: ru ? "Соседство со строкой меню" : "Beside the menus") {
                switchRow("menubar.rectangle", text.coverMenus, caption: text.coverMenusHint, isOn: $coversMenus)
            }
        }
    }

    /// One kind of change with its switch. What it needs first is a click away.
    private func signalRow(_ title: String, _ symbol: String, _ sample: String, _ isOn: Binding<Bool>, available: Bool,
                           reason: String, fix: @escaping () -> Void) -> some View {
        let example = NotchSignalSample(symbol: symbol, text: sample)
        return HStack(spacing: 10) {
            Image(systemName: symbol).font(.settingsText).frame(width: 20)
                .foregroundStyle(available && isOn.wrappedValue ? Color.settingsAccent : .secondary)
            Text(title).lineLimit(1).foregroundStyle(available ? .primary : .secondary)
            Spacer(minLength: 6)
            if available {
                Toggle(title, isOn: isOn).labelsHidden().toggleStyle(PanelSwitchStyle())
            } else {
                Button(ru ? "Включить" : "Set up", action: fix).controlSize(.small).help(reason)
            }
        }
        .frame(height: SettingsMetrics.row)
        .contentShape(Rectangle())
        .onHover { over in if over { signal = example } else if signal == example { signal = nil } }
    }

    // MARK: Opening

    private var openingPage: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
            SettingsCard(title: ru ? "Как открывается" : "How it opens") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    choice(editor.clickOpen, symbol: "cursorarrow", selected: !hover) { hideUntilHover = false; hover = false }
                    choice(editor.hoverPreview, symbol: "rectangle.topthird.inset.filled", selected: hover && !hoverExpand && !hideUntilHover) { hideUntilHover = false; hover = true; hoverExpand = false }
                    choice(editor.hoverExpand, symbol: "arrow.up.left.and.arrow.down.right", selected: hover && hoverExpand && !hideUntilHover) { hideUntilHover = false; hover = true; hoverExpand = true }
                    choice(editor.hiddenUntilHover, symbol: "eye.slash", selected: hover && hideUntilHover) { hover = true; hoverExpand = true; hideUntilHover = true }
                }
                if hover && hideUntilHover {
                    switchRow("sparkles", editor.hiddenShowsActivity,
                              caption: hiddenShowsActivity ? editor.hiddenShowsActivityHint : nil, isOn: $hiddenShowsActivity)
                }
                if hover {
                    hoverDelayControl
                    if hoverExpand { closeDelayControl }
                }
            }
            SettingsCard(title: l10n.language == .ru ? "Жесты и клавиши" : "Gestures and keys") {
                switchRow("keyboard", l10n.s.quickToolShortcutToggle, isOn: $shortcutEnabled)
                if shortcutEnabled {
                    ShortcutPreferenceRow(role: .notch) {
                        NotchService.shared.syncWithPreferences()
                    }
                    .padding(.leading, settingsRowTextInset)
                    if notch.shortcutRegistrationFailed {
                        Text(l10n.s.shortcutUnavailable)
                            .font(.settingsSmall)
                            .foregroundStyle(.orange)
                            .padding(.leading, settingsRowTextInset)
                    }
                }
                SettingsFeatureSwitchRow(symbol: "hand.draw", title: FeatureStrings.notchGestures(l10n.language).title,
                                         caption: gesturesEnabled ? FeatureStrings.notchGestures(l10n.language).hint : nil,
                                         isOn: $gesturesEnabled, feature: .notchGestures)
                switchRow("waveform.path", text.hapticFeedback, isOn: $hapticFeedback)
            }
            SettingsCard(title: ru ? "Что открывается первым" : "What opens first") {
                SettingsRow(symbol: "arrow.uturn.backward", title: editor.reopening) {
                    SettingsMenuPicker(editor.reopening, selection: Binding(get: {
                        guard returnHome else { return "" }
                        return NotchModule(rawValue: homeModule) != nil
                            || NotchReopeningDestination(rawValue: homeModule) != nil
                            ? homeModule : NotchModule.controls.rawValue
                    }, set: { value in
                        returnHome = !value.isEmpty
                        if returnHome { homeModule = value }
                    })) {
                        Text(editor.lastPage).tag("")
                        Text(text.panel).tag(NotchReopeningDestination.appPanel.rawValue)
                        Text(text.sectionsTitle).tag(NotchReopeningDestination.explore.rawValue)
                        ForEach(NotchSupport.modules()) { module in
                            Text(module.title(l10n.language)).tag(module.rawValue)
                        }
                        if let saved = NotchModule(rawValue: homeModule), !NotchSupport.modules().contains(saved) {
                            Text(saved.title(l10n.language)).tag(homeModule).disabled(true)
                        }
                    }
                }
                switchRow("livephoto", editor.openActivity, caption: editor.openActivityHint, isOn: $opensActivity)
            }
            SettingsCard(title: text.display) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    // A mode this version no longer offers is treated as automatic, as the island does.
                    choice(text.automatic, symbol: "display.2",
                           selected: (NotchDisplay(rawValue: display) ?? .automatic) == .automatic) { display = NotchDisplay.automatic.rawValue }
                    choice(text.builtIn, symbol: "laptopcomputer", selected: display == NotchDisplay.builtIn.rawValue) { display = NotchDisplay.builtIn.rawValue }
                    choice(text.mainDisplay, symbol: "display", selected: display == NotchDisplay.main.rawValue) { display = NotchDisplay.main.rawValue }
                    choice(text.followPointer, symbol: "cursorarrow.motionlines",
                           selected: display == NotchDisplay.pointer.rawValue) { display = NotchDisplay.pointer.rawValue }
                    choice(text.allDisplays, symbol: "rectangle.on.rectangle",
                           selected: display == NotchDisplay.all.rawValue) { display = NotchDisplay.all.rawValue }
                }
                switchRow("arrow.up.left.and.arrow.down.right", text.hideInFullscreen, isOn: $hideInFullscreen)
                switchRow("camera.viewfinder", text.showInCaptures, isOn: $showInCaptures)
            }
            SettingsCard(title: ru ? "Главная панель" : "Main panel") {
                destination(text.panel, symbol: "bubble.middle.top", value: $appPanel)
                SettingsNote(editor.appPanelHint)
                switchRow("menubar.rectangle", editor.hideMenuBarIcon, caption: editor.hideMenuBarIconHint,
                          isOn: $hidesMenuBarIcon)
            }
        }
    }

    /// The resting charge can turn red once it runs low, and amber a little
    /// earlier, at levels the person picks.
    @ViewBuilder private var lowBatteryControls: some View {
        let strings = NotchLowBatteryStrings.localized(l10n.language)
        switchRow("battery.25percent", strings.title, caption: strings.caption, isOn: $lowBatteryTint)
        if lowBatteryTint {
            let red = NotchSupport.sanitizedLowBatteryThreshold(lowBatteryThreshold)
            levelSlider(strings.threshold, range: NotchSupport.batteryLevelScale,
                        value: Binding(get: { red },
                                       set: {
                                           lowBatteryThreshold = NotchSupport.sanitizedLowBatteryThreshold($0)
                                           // Raising red past amber carries amber along above it.
                                           earlyBatteryThreshold = NotchSupport.earlyBatteryThreshold(earlyBatteryThreshold,
                                                                                                     above: lowBatteryThreshold)
                                       }))
            switchRow("battery.50percent", strings.early, caption: strings.earlyCaption, isOn: $earlyBatteryWarning)
            if earlyBatteryWarning {
                // Both sliders share one fixed scale; amber stops just above red.
                levelSlider(strings.earlyThreshold, range: NotchSupport.batteryLevelScale,
                            value: Binding(get: { NotchSupport.earlyBatteryThreshold(earlyBatteryThreshold, above: red) },
                                           set: { earlyBatteryThreshold = NotchSupport.earlyBatteryThreshold($0, above: red) }))
            }
            switchRow("menubar.rectangle", strings.menuBar, isOn: $lowBatteryMenuBar)
        }
    }

    private func levelSlider(_ title: String, range: ClosedRange<Int>, value: Binding<Int>) -> some View {
        let formatted = "\(value.wrappedValue)%"
        let slider = Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) })
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(formatted).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: slider, in: Double(range.lowerBound)...Double(range.upperBound), step: 1) {
                Text(title)
            }.labelsHidden().accessibilityValue(formatted)
        }.padding(.leading, settingsRowTextInset)
    }

    private var hoverDelayControl: some View {
        delayControl(editor.activationTime, hint: editor.activationTimeHint, value: $hoverDelay,
                     range: NotchSupport.hoverDelayRange, sanitize: NotchSupport.sanitizedHoverDelay)
    }

    private var closeDelayControl: some View {
        delayControl(editor.closeTime, hint: editor.closeTimeHint, value: $closeDelay,
                     range: NotchSupport.closeDelayRange, sanitize: NotchSupport.sanitizedCloseDelay)
    }

    private func delayControl(_ title: String, hint: String, value stored: Binding<Double>,
                              range: ClosedRange<Double>, sanitize: @escaping (Double) -> Double) -> some View {
        let value = Binding(get: { sanitize(stored.wrappedValue) }, set: { stored.wrappedValue = sanitize($0) })
        let formatted = String(format: editor.activationTimeFormat, locale: Locale(identifier: l10n.language.rawValue), value.wrappedValue)
        return SettingsRows {
            HStack {
                Text(title)
                Spacer()
                Text(formatted).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: 0.05) {
                Text(title)
            }.labelsHidden().accessibilityValue(formatted)
            SettingsNote(hint)
        }
    }

    private func choice(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Small, even tiles in one row: icon, then a title kept to two lines.
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(height: 20)
                Text(title).font(.settingsBlock).lineLimit(2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 58).padding(.vertical, 8).padding(.horizontal, 6)
                .foregroundStyle(selected ? Color.settingsSelectedLabel : .primary)
                .background(selected ? Color.settingsAccent.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous).strokeBorder(selected ? Color.settingsAccent.opacity(0.7) : .clear, lineWidth: 1) }
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func showModule(_ module: NotchModule) {
        selected = .module(module)
        tab = .sections
    }

    /// A control that opens a page is off while that page is hidden, or while
    /// the feature behind it is disabled; the others follow their feature.
    private func controlReason(_ item: NotchControlItem) -> String {
        switch item.setupRequirement {
        case .feature(let feature): return feature.enableReason(l10n)
        case .page(let module, let feature): return pageReason(module, feature: feature)
        case .none: return text.disabled
        }
    }

    private func controlUnavailableAction(_ item: NotchControlItem) -> (() -> Void)? {
        switch item.setupRequirement {
        case .feature(let feature):
            return { feature.showInFeatures() }
        case .page(let module, let feature):
            return pageAction(module, feature: feature)
        case .none: return nil
        }
    }

    /// The one feature a page needs; Captures and System accept any of several.
    private func moduleFeature(_ module: NotchModule) -> AppFeature? {
        switch module {
        case .controls, .music, .captures, .jarvis: return nil
        case .clipboard: return .clipboardHistory
        case .files: return .shelf
        case .calendar: return .notchCalendar
        case .notifications: return .notchNotifications
        case .timer: return .notchTimer
        case .downloads: return .notchDownloads
        }
    }

    private func pageReason(_ module: NotchModule, feature: AppFeature?) -> String {
        if let feature, !feature.isAvailable { return feature.enableReason(l10n) }
        return editor.showPage(module.title(l10n.language))
    }

    /// Where pageReason leads: Features while the feature is uninstalled,
    /// otherwise the section on the Content tab.
    private func pageAction(_ module: NotchModule, feature: AppFeature?) -> () -> Void {
        {
            if let feature, !feature.isAvailable { feature.showInFeatures() }
            else { showModule(module) }
        }
    }

    private var clipboardFeedbackReason: String {
        let title = FeatureStrings.clipboard(l10n.language).title
        if !AppFeature.clipboardHistory.isAvailable { return AppFeature.clipboardHistory.enableReason(l10n) }
        if !clipboardHistoryEnabled { return editor.enableSetting(FeatureStrings.clipboard(l10n.language).enable) }
        return editor.showPage(title)
    }

    private func openClipboardFeedbackSetup() {
        if !AppFeature.clipboardHistory.isAvailable { AppFeature.clipboardHistory.showInFeatures() }
        else if !clipboardHistoryEnabled { router.request(AppFeature.clipboardHistory.settingsDestination) }
        else { showModule(.clipboard) }
    }

    private func toggleCard(_ title: String, symbol: String, value: Binding<Bool>, available: Bool, reason: String? = nil,
                            reservesReason: Bool = false, unavailableAction: (() -> Void)? = nil) -> some View {
        NotchEditorItem(symbol: symbol, title: title, included: value, available: available,
                        unavailableReason: available ? nil : reason ?? text.disabled,
                        unavailableAction: unavailableAction, reservesReason: reservesReason) {
            value.wrappedValue.toggle()
        }
    }

    /// What the closed island rests with while it is on, by its own rule. The
    /// island switch stands apart, so with the island off this still shows
    /// what it would rest with. A saved battery reading on a Mac without a
    /// battery rests with nothing.
    private var restingChoice: NotchIdleContent {
        let choice = NotchSupport.idleContent()
        return choice == .battery && !PowerSampler.hasInternalBattery ? .none : choice
    }

    /// A resting choice. One the island cannot rest with just now stays
    /// choosable, dimmed, with what brings it back under it. The choice the
    /// island rests with is marked, and a saved one that waits keeps a fainter
    /// mark.
    private func idleChoice(_ item: NotchIdleContent, title: String, symbol: String,
                            reason: String? = nil, fix: @escaping () -> Void = {}) -> some View {
        let waits = reason != nil && !NotchSupport.canRest(with: item)
        let marked = restingChoice == item || (waits && idle == item.rawValue)
        return VStack(spacing: 6) {
            Button { idle = item.rawValue } label: {
                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        if item != .none {
                            Image(systemName: symbol).font(.settingsSmall)
                            RoundedRectangle(cornerRadius: 4).fill(.black).frame(width: 20, height: 12)
                            if item == .battery { Text("76%").font(.system(size: 9, weight: .medium)) }
                            else { Image(systemName: item == .music ? "waveform" : "minus").font(.system(size: 9)) }
                        } else { Color.clear.frame(width: 50, height: 12) }
                    }.foregroundStyle(.white).padding(10).background(.black, in: Capsule(style: .circular))
                    Text(title).font(.settingsBlock)
                }.frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(marked ? Color.settingsAccent.opacity(0.12) : Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
            }.buttonStyle(.plain).accessibilityAddTraits(restingChoice == item ? .isSelected : [])
                // VoiceOver selects what the island rests with. A saved choice
                // that waits says it is hidden from the island, and the link
                // under it says why.
                .accessibilityValue(waits && idle == item.rawValue ? editor.hiddenInIsland : "")
                .opacity(waits ? 0.45 : 1)
            if waits, let reason {
                Button(reason, action: fix)
                    .buttonStyle(.plain)
                    .font(.settingsSmall)
                    .foregroundStyle(Color.settingsAccent)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func destination(_ title: String, symbol: String, value: Binding<Bool>, available: Bool = true) -> some View {
        SettingsChoiceRow(symbol: symbol, title: title, selection: value) {
            Text(text.title).tag(true)
            Text(editor.separate).tag(false)
        }.disabled(!available)
    }

    /// An option with its icon, one line and a switch, like every other page.
    private func switchRow(_ symbol: String, _ title: String, caption: String? = nil, isOn: Binding<Bool>) -> some View {
        SettingsRow(symbol: symbol, title: title, caption: caption) {
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(PanelSwitchStyle())
        }
    }

    private func dimensionSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, fallback: Double) -> some View {
        let bounded = Binding(get: { NotchSize.clamped(value.wrappedValue, to: range, fallback: fallback) },
                              set: { value.wrappedValue = NotchSize.clamped($0, to: range, fallback: fallback) })
        return GridRow {
            // The slider carries the name for VoiceOver.
            Text(title).fixedSize().accessibilityHidden(true)
            Slider(value: bounded, in: range, step: 10) { Text(title) }.labelsHidden()
            Text(Int(bounded.wrappedValue), format: .number)
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 38)
        }
    }

    /// A correction around zero, signed so the untouched value reads as none.
    private func fitSlider(_ title: String, card: String, value: Binding<Double>, range: ClosedRange<Double>,
                           step: Double) -> some View {
        let bounded = Binding(get: { NotchSize.clamped(value.wrappedValue, to: range, fallback: 0) },
                              set: { value.wrappedValue = NotchSize.clamped($0, to: range, fallback: 0) })
        let formatted = bounded.wrappedValue.formatted(.number.sign(strategy: .always(includingZero: false))
            .precision(.fractionLength(0...1)).locale(Locale(identifier: l10n.language.rawValue)))
        return GridRow {
            Text(title).fixedSize().accessibilityHidden(true)
            // Other cards have sliders with the same names.
            Slider(value: bounded, in: range, step: step) { Text("\(card), \(title)") }.labelsHidden()
                .accessibilityValue(formatted)
            Text(formatted).monospacedDigit().foregroundStyle(.secondary).frame(width: 38)
        }
    }
    private var orderedShortcuts: [NotchControlItem] {
        let stored = controlOrder.split(separator: ",").compactMap { NotchControlItem(rawValue: String($0)) }
        var seen = Set<NotchControlItem>()
        return (stored + NotchControlItem.allCases).filter {
            !$0.isLevel && $0 != .music && seen.insert($0).inserted
        }
    }

    private func controlBinding(_ item: NotchControlItem) -> Binding<Bool> {
        Binding {
            !hiddenControls.split(separator: ",").contains(Substring(item.rawValue))
        } set: { shown in
            var values = Set(hiddenControls.split(separator: ",").map(String.init))
            if shown { values.remove(item.rawValue) } else { values.insert(item.rawValue) }
            hiddenControls = values.sorted().joined(separator: ",")
        }
    }

    /// Read only: `NotchSectionBar.set` is what shows and hides a section.
    private func shows(_ module: NotchModule) -> Bool {
        (module != .timer || timerEnabled)
            && (module != .calendar || calendarEnabled) && (module != .notifications || notificationsEnabled)
            && !hidden.split(separator: ",").contains(Substring(module.rawValue))
    }

}

extension NotchControlItem: PanelOrderItem {}
