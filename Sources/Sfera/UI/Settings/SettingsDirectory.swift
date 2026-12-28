// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// One Settings page as the sidebar and the command bar present it.
struct SettingsDirectoryItem: Identifiable {
    let page: SettingsPage
    let title: String
    let icon: String
    /// Labels of options living inside the page, so a search finds a page by
    /// what it contains, in the user's language.
    var keywords: [String] = []
    /// Feature ownership for keyword rows on shared pages. `nil` means the
    /// setting belongs to the page itself and remains searchable whenever the
    /// page is visible.
    var keywordFeatures: [AppFeature?] = []
    var id: SettingsPage { page }

    init(page: SettingsPage, title: String, icon: String,
         keywords: [String] = [],
         featureKeywords: [(feature: AppFeature, titles: [String])] = []) {
        self.page = page
        self.title = title
        self.icon = icon
        self.keywords = keywords + featureKeywords.flatMap(\.titles)
        keywordFeatures = Array(repeating: nil, count: keywords.count)
            + featureKeywords.flatMap { entry in
                Array(repeating: Optional(entry.feature), count: entry.titles.count)
            }
    }
}

/// The single map of the Settings window: sections, pages, icons and search
/// keywords. The sidebar draws its tool list from these pages; the command bar
/// searches them. One list, so a page added here is findable everywhere.
enum SettingsDirectory {
    /// The sidebar: a page a row, by what one comes for. A page of several
    /// tools shows them as cards; search still finds each by its name.
    static func sidebarSections(_ s: Strings,
                                language: AppLanguage,
                                isAvailable: (AppFeature) -> Bool) -> [SettingsSidebarSection] {
        let ru = language == .ru
        let pages = Dictionary(uniqueKeysWithValues: sections(s, language: language).flatMap(\.items).map { ($0.page, $0) })
        func row(_ page: SettingsPage, title: String? = nil, anchor: SettingsSectionAnchor? = nil) -> SettingsSidebarItem? {
            guard let item = pages[page], FeatureVisibilitySupport.isPageVisible(page, isAvailable: isAvailable) else { return nil }
            return SettingsSidebarItem(id: .page(page), destination: FeatureSettingsDestination(page, sectionAnchor: anchor),
                                       title: title ?? item.title, icon: item.icon)
        }
        let menuBar = SettingsSidebarItem(
            id: .setting(.panelConfiguration),
            destination: FeatureSettingsDestination(.general, sectionAnchor: .panelConfiguration),
            title: s.menuBarSection, icon: "menubar.rectangle")
        let mixer = isAvailable(.mixer) ? SettingsSidebarItem(
            id: .feature(.mixer), destination: AppFeature.mixer.settingsDestination,
            title: AppFeature.mixer.hubTitle(s, hub: FeatureStrings.hub(language)), icon: AppFeature.mixer.symbolName) : nil
        let groups: [(String, [SettingsSidebarItem?])] = [
            (ru ? "Главное" : "Main", [row(.general), row(.notch), row(.sidePanel), menuBar, row(.monitor), JarvisControl.isHere ? row(.jarvis) : nil, row(.ai)]),
            (ru ? "Инструменты" : "Tools", [
                row(.screenshot, title: ru ? "Снимки и запись" : nil), row(.clipboard), row(.shelf), row(.quickTools),
                row(.energy, title: s.keepAwakeTitle), mixer, row(.radialMenu)]),
            (ru ? "Окна" : "Windows", [row(.switcher), row(.dock), row(.windowLayout), row(.autoQuit)]),
            (ru ? "Порядок на Mac" : "Tidy Mac", [row(.icons), row(.cleaner), row(.uninstaller)]),
            (ru ? "Приложение" : "App", [row(.features), row(.shortcuts), row(.advanced), row(.about)]),
        ]
        return groups.enumerated().compactMap { index, group in
            let items = group.1.compactMap { $0 }
            return items.isEmpty ? nil : SettingsSidebarSection(id: index, title: group.0, items: items)
        }
    }

    static func sidebarItems(_ s: Strings,
                             language: AppLanguage,
                             isAvailable: (AppFeature) -> Bool) -> [SettingsSidebarItem] {
        sidebarSections(s, language: language,
                        isAvailable: isAvailable).flatMap(\.items)
    }

    /// Destination-aware rows for focused Settings and Command Bar search.
    static func searchItems(_ s: Strings,
                            language: AppLanguage) -> [SettingsSearchItem] {
        let pageItems = sections(s, language: language)
            .flatMap(\.items).map { item in
                SettingsSearchItem(id: .page(item.page),
                                   destination: FeatureSettingsDestination(item.page),
                                   title: item.title,
                                   icon: item.icon,
                                   keywords: item.keywords,
                                   keywordFeatures: item.keywordFeatures)
            }
        let hub = FeatureStrings.hub(language)
        let featureItems = SettingsSearchSupport.featureItems(language: language) { feature in
            feature.hubTitle(s, hub: hub)
        }
        var items = SettingsSearchSupport.combinedItems(pageItems: pageItems,
                                                        featureItems: featureItems)
        items.append(SettingsSearchItem(
            id: .setting(.panelConfiguration),
            destination: FeatureSettingsDestination(
                .general, sectionAnchor: .panelConfiguration),
            title: s.menuBarSection, icon: "menubar.rectangle",
            keywords: [s.showMenuBarIcon, FeatureStrings.generalSettings(language).menuBarIconTitle, "SF Symbols"]))
        return items
    }

    static func sections(_ s: Strings,
                         language: AppLanguage)
        -> [(title: String, items: [SettingsDirectoryItem])] {
        let categories = FeatureStrings.settingsCategories(language)
        return [
            (categories.essentials, [
                SettingsDirectoryItem(page: .general, title: s.tabGeneral, icon: "gearshape",
                                       keywords: [s.launchAtLogin, s.languageLabel,
                                                  FeatureStrings.appearance(language).label,
                                                  FeatureStrings.appearance(language).dark]),
                // Searching any feature name lands here even when the feature
                // is hidden, so the hub is always the way back.
                SettingsDirectoryItem(page: .features, title: FeatureStrings.hub(language).pageTitle,
                                       icon: "square.grid.2x2",
                                       featureKeywords: AppFeature.allCases.map {
                                        ($0, [$0.hubTitle(s, hub: FeatureStrings.hub(language))])
                                       }),
                SettingsDirectoryItem(page: .energy, title: s.tabEnergy, icon: "bolt.fill",
                                       featureKeywords: [
                                        (.keepAwake, [s.keepAwakeTitle, s.clamshellTitle,
                                                      s.defaultDurationLabel, s.showCountdown,
                                                      s.keepAwakeActiveIconLabel,
                                                      s.keepAwakeActiveIconCoffee,
                                                      s.keepAwakeActiveIconEye,
                                                      FeatureStrings.keepAwakeAutomation(language)
                                                        .externalDisplayToggle,
                                                      FeatureStrings.keepAwakeAutomation(language)
                                                        .powerToggle,
                                                      FeatureStrings.keepAwakeAutomation(language)
                                                        .pauseWhenLockedToggle,
                                                      FeatureStrings.keepAwakeDisplaySleep(language)
                                                        .allowDisplaySleep]),
                                        (.edgeLight, [FeatureStrings.edgeLight(language).title, "EdgeGlow"]),
                                       ]),
                SettingsDirectoryItem(page: .monitor, title: s.tabMonitor, icon: "chart.line.uptrend.xyaxis",
                                       keywords: [s.menuBarSpacingLabel, s.menuBarHideIconToggle],
                                       featureKeywords: [
                                        (.monitorMemory, [s.monitorMemoryPressureDot]),
                                        (.monitorNetwork, [FeatureStrings.monitorLayout(language).networkSpeedUnit]),
                                       ]),
            ]),
            (categories.windowsControls, [
                SettingsDirectoryItem(page: .switcher, title: s.tabSwitcher, icon: "rectangle.on.rectangle",
                                       featureKeywords: [
                                        (.switcher, [s.switcherEnable, s.switcherInstantSelection,
                                                     s.switcherWindowlessApps,
                                                     s.switcherShowShortcutHints, s.switcherMaxColumns,
                                                     FeatureStrings.switcherAppRules(language).listTitle,
                                                     FeatureStrings.switcherAppRules(language)
                                                        .showWithoutWindows,
                                                     FeatureStrings.switcherAppRules(language).windowsOnly,
                                                     FeatureStrings.switcherAppRules(language).hidden,
                                                     FeatureStrings.windowPreviewExclusions(language).listTitle]),
                                       ]),
                SettingsDirectoryItem(page: .dock, title: FeatureStrings.settingsPages(language).dockTitle,
                                       icon: "dock.rectangle",
                                       featureKeywords: [
                                        (.dockPreview, [s.dockPreviewName, s.dockPreviewEnable,
                                                        s.dockPreviewOpenDelay,
                                                        s.dockPreviewBackgroundOpacity,
                                                        s.dockPreviewQuitAppOnClose,
                                                        s.dockPreviewKeepDockVisible,
                                                        s.dockPreviewOrderByCreation,
                                                        FeatureStrings.windowPreviewExclusions(language).listTitle]),
                                        (.dockClick, [FeatureStrings.hub(language).titleDockClick,
                                                      s.dockClickMinimize, s.dockClickHide,
                                                      s.dockClickCycleWindows]),
                                        (.spacesOrder, [s.spacesOrderName]),
                                       ]),
                SettingsDirectoryItem(page: .windowLayout,
                                      title: FeatureStrings.windowLayout(language).title,
                                      icon: "rectangle.3.group",
                                      featureKeywords: [
                                        (.windowLayout, [s.dockClickCycleWindows,
                                                         FeatureStrings.windowLayout(language).edgeSnapEnable,
                                                         FeatureStrings.windowLayout(language).gestureEnable,
                                                         FeatureStrings.windowLayout(language).gestureResize,
                                                         FeatureStrings.windowLayoutIgnoredApps(language).listTitle]),
                                        (.windowMaximizer,
                                         [s.windowMaximizeName,
                                          FeatureStrings.windowMaximizerExclusions(language).listTitle]),
                                      ]),
                SettingsDirectoryItem(page: .autoQuit, title: language == .ru ? "Автозакрытие" : s.autoQuitName,
                                      icon: "xmark.rectangle", keywords: [s.autoQuitName, s.autoQuitEnable]),
            ]),
            (categories.files, [
                SettingsDirectoryItem(page: .clipboard, title: FeatureStrings.clipboard(language).title,
                                       icon: "doc.on.clipboard",
                                       featureKeywords: [
                                        (.clipboardHistory, [FeatureStrings.clipboard(language).limit,
                                                             FeatureStrings.clipboardRetention(language).title,
                                                             FeatureStrings.clipboard(language).historyLayout,
                                                             FeatureStrings.clipboard(language).skipSensitive,
                                                             FeatureStrings.clipboard(language).autoClearEnable,
                                                             FeatureStrings.clipboard(language).autoClearOnSleep,
                                                             FeatureStrings.clipboard(language)
                                                                .autoClearOnDisplaySleep,
                                                             FeatureStrings.clipboard(language)
                                                                .autoClearOnScreenLock,
                                                             FeatureStrings.clipboardIgnoredApps(language)
                                                                .listTitle]),
                                        (.pastePlain, [s.pastePlainName]),
                                       ]),
                SettingsDirectoryItem(page: .shelf, title: s.shelfName, icon: "tray.full",
                                      keywords: [s.shelfEnable, s.shelfDropZoneToggle, s.shelfEdgeToggle,
                                                 s.shelfClearOnClose, s.shelfShortcutFinderSelection,
                                                 FeatureStrings.notch(language).title,
                                                 FeatureStrings.notchEditor(language).separate]),
            ]),
            // Everything about the apps installed on the Mac lives together:
            // what is out of date, what is junk and what should go.
            (categories.appManagement, [
                SettingsDirectoryItem(page: .cleaner, title: s.cleanerName, icon: "sparkles",
                                      keywords: [s.cleanerScheduleTitle,
                                                 FeatureStrings.whatsAppDownloads(language).title,
                                                 FeatureStrings.whatsAppDownloads(language).automatic,
                                                 FeatureStrings.whatsAppDownloads(language).fileTypes]),
                SettingsDirectoryItem(page: .uninstaller, title: s.uninstallerName, icon: "trash"),
            ]),
            (categories.utilities, [
                SettingsDirectoryItem(page: .notch,
                                      title: FeatureStrings.notch(language).title,
                                      icon: "macbook",
                                      keywords: [FeatureStrings.notch(language).description,
                                                 FeatureStrings.notchEditor(language).hideMenuBarIcon,
                                                 FeatureStrings.notchActivities(language).keepAwakeActivity,
                                                 FeatureStrings.notchActivities(language).hideTimerCountdown,
                                                 FeatureStrings.notchCalendar(language).weekNumbers,
                                                 "notch", "camera", "music", "clipboard",
                                                 FeatureStrings.notchLockScreen(language).title,
                                                 FeatureStrings.notchLockScreen(language).sounds]
                                          // The fit card only appears with a camera housing to fit.
                                          + (NotchSupport.hasNotchedDisplay ? [FeatureStrings.notch(language).cameraFit] : [])
                                          + (NotchSupport.hasDisplayWithoutNotch
                                             ? [FeatureStrings.notch(language).withoutNotch,
                                                FeatureStrings.notch(language).capsuleFit] : [])),
                SettingsDirectoryItem(page: .sidePanel, title: language == .ru ? "Боковая панель" : "Side panel", icon: "sidebar.right",
                                      keywords: language == .ru
                                          ? ["Фокус", "Вода", "Состояние", "Финансы", "Поступления", "Стикеры", "Работа с собой", "Аватар", "Напоминания"]
                                          : ["Focus", "Water", "State", "Finance", "Payments", "Stickers", "Self-work", "Avatar", "Reminders"]),
                SettingsDirectoryItem(page: .quickTools, title: s.quickToolsTab, icon: "wand.and.rays",
                                       featureKeywords: [
                                        (.micMute, [s.micMuteName, s.micMuteMenuBarToggle]),
                                        (.wallpaper,
                                         [FeatureStrings.wallpaper(language).pageTitle]),
                                        (.scratchpad, [FeatureStrings.scratchpad(language).pageTitle]),
                                        (.cleaningMode, [s.cleaningMenuItem, s.cleaningKeepScreenVisibleToggle]),
                                       ]),
                SettingsDirectoryItem(page: .screenshot,
                                       title: FeatureStrings.screenshot(language).screenCaptureTitle,
                                       icon: "camera.viewfinder",
                                       featureKeywords: SettingsSearchSupport
                                        .screenCaptureFeatureKeywords(s, language: language)),
                SettingsDirectoryItem(page: .radialMenu,
                                      title: FeatureStrings.radialMenu(language).pageTitle,
                                      icon: "ellipsis.rectangle",
                                      keywords: [FeatureStrings.radialMenu(language).addButton,
                                                 FeatureStrings.radialMenu(language).kindApp,
                                                 FeatureStrings.radialMenu(language).kindMedia,
                                                 FeatureStrings.radialMenu(language).kindSubmenu,
                                                 FeatureStrings.radialMenu(language).mouseTriggerRequirement]),
            ]),
            (categories.app, [
                SettingsDirectoryItem(page: .shortcuts, title: s.shortcutsPageTitle, icon: "command",
                                      keywords: [s.hotkeyToggle]),
                SettingsDirectoryItem(page: .icons, title: language == .ru ? "Папки и значки" : "Folders and icons", icon: "folder.fill",
                                      keywords: language == .ru ? ["иконки", "чёрные папки", "тёмные значки"] : ["black folders", "dark icons"]),
                SettingsDirectoryItem(page: .jarvis, title: language == .ru ? "Джарвис" : "Jarvis", icon: "waveform"),
                SettingsDirectoryItem(page: .ai, title: language == .ru ? "Нейросети" : "Neural networks", icon: "brain",
                                      keywords: ["Claude", "ChatGPT", "Codex", "MCP"]),
                SettingsDirectoryItem(page: .advanced, title: language == .ru ? "Данные и сброс" : "Data and reset", icon: "externaldrive",
                                      keywords: [s.tabAdvanced, FeatureStrings.backup(language).title, s.advancedResetSection,
                                                 language == .ru ? "Загрузить записи с сайта" : "Load records from the site"]),
                SettingsDirectoryItem(page: .about, title: s.tabAbout, icon: "info.circle",
                                      keywords: [s.reviewIntro, s.reviewHighlights]),
            ]),
        ]
    }
}
