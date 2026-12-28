// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import VMStatisticsCompat

enum UpdateFeatureTests {
    static func run(_ suite: TestSuite) {
        for previous in [nil, "", "dev", "3.4.0-beta.7", "3.4.0"] as [String?] {
        }
        for (notchAvailable, brightnessAvailable, notchEnabled, notchBrightness, brightnessEnabled)
            in [(false, true, true, true, false), (true, false, true, true, false),
                (true, true, false, true, false), (true, true, true, false, false),
                (true, true, true, true, true)] {
        }
        func activeSet(_ permission: AppPermission,
                       available: Set<AppFeature> = Set(AppFeature.allCases),
                       on: Set<String> = [],
                       strings: [String: String] = [:]) -> Set<AppFeature> {
            Set(AppFeature.activeFeatures(using: permission,
                                          isAvailable: { available.contains($0) },
                                          boolFor: { on.contains($0) },
                                          stringFor: { strings[$0] }))
        }
        // MARK: Update installer helpers

        suite.expect(GlobalShortcutRole.activeRoles(isOn: { _ in false }).isEmpty,
               "no enabled gates means no active shortcuts")
        suite.expect(GlobalShortcutRole.activeRoles(isOn: { $0 == DefaultsKey.hotkeyEnabled })
                   == [.keepAwake],
               "keep awake activates on its own gate alone")
        suite.expect(!GlobalShortcutRole.activeRoles(isOn: { $0 == DefaultsKey.clipboardHistoryShortcutEnabled })
                   .contains(.clipboard),
               "the clipboard shortcut needs the feature on too")
        suite.expect(GlobalShortcutRole.activeRoles(isOn: {
                   $0 == DefaultsKey.clipboardHistoryEnabled
                       || $0 == DefaultsKey.clipboardHistoryShortcutEnabled
               }).contains(.clipboard),
               "the clipboard shortcut activates with both gates on")

        // macOS stores its own shortcuts as [character, key code, modifier mask],
        // the mask in NSEvent.ModifierFlags bits. 1 is S, 655360 is shift+option
        // — the combination "save picture of selected area as a file" carries
        // when someone moves it off its factory keys.
        func systemHotKey(_ id: String, enabled: Bool,
                          keyCode: Int, mask: Int, type: String = "standard") -> [String: Any] {
            [id: ["enabled": NSNumber(value: enabled),
                  "value": ["type": type,
                            "parameters": [NSNumber(value: 115),
                                           NSNumber(value: keyCode),
                                           NSNumber(value: mask)]]]]
        }
        let systemAreaShot = systemHotKey("30", enabled: true, keyCode: 1, mask: 655360)
        let optionShiftS = GlobalShortcut(keyCode: 1, modifiers: [.option, .shift])

        suite.expect(GlobalShortcut.matchesSystemShortcut(optionShiftS,
                                                    symbolicHotKeys: systemAreaShot),
               "a combination macOS already answers is reported as taken")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(.screenshotDefault,
                                                     symbolicHotKeys: systemAreaShot),
               "the default screenshot shortcut stays clear of the system list")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(
                    GlobalShortcut(keyCode: 1, modifiers: [.command, .shift]),
                    symbolicHotKeys: systemAreaShot),
               "the same key with other modifiers is a different shortcut")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(
                    optionShiftS,
                    symbolicHotKeys: systemHotKey("30", enabled: false, keyCode: 1, mask: 655360)),
               "a system shortcut the user switched off is not in the way")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(
                    GlobalShortcut(keyCode: 0xFFFF, modifiers: [.option, .shift]),
                    symbolicHotKeys: systemHotKey("30", enabled: true,
                                                  keyCode: 0xFFFF, mask: 655360)),
               "an entry with no key assigned matches nothing")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(
                    optionShiftS,
                    symbolicHotKeys: systemHotKey("30", enabled: true, keyCode: 1,
                                                  mask: 655360, type: "modifier")),
               "an entry that is not a plain key combination is left alone")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(
                    optionShiftS,
                    symbolicHotKeys: ["30": ["enabled": NSNumber(value: true)]]),
               "an entry with no parameters is ignored rather than guessed at")
        suite.expect(!GlobalShortcut.matchesSystemShortcut(optionShiftS, symbolicHotKeys: nil),
               "an unreadable system list reserves nothing")

        // The WindowServer table stores Carbon modifier bits. Arrow and F keys
        // carry the function-key bit there as well; it is a property of the key,
        // not a modifier the recorder ever records, so it must drop out.
        suite.expect(GlobalShortcutModifiers(
                    cgFlags: SpaceHopSupport.eventFlags(fromCarbonModifiers: 0x20000 | 0x100000))
               == [.shift, .command],
               "Carbon shift and command bits convert to the recorder's modifiers")
        suite.expect(GlobalShortcutModifiers(
                    cgFlags: SpaceHopSupport.eventFlags(fromCarbonModifiers: 0x40000 | 0x800000))
               == [.control],
               "the function-key bit on arrow and F keys is not a recorded modifier")

        // The live table is the authority. The preferences plist only lists
        // customised entries, so a factory ⌘⇧4 is absent from it and used to
        // pass the check while macOS still answered the key.
        let liveAreaShot = LiveSystemShortcut(
            id: 30, shortcut: GlobalShortcut(keyCode: 21, modifiers: [.command, .shift]), enabled: true)
        let liveSpotlightOff = LiveSystemShortcut(
            id: 64, shortcut: GlobalShortcut(keyCode: 49, modifiers: [.command]), enabled: false)
        // An unassigned row never reaches a real snapshot, but the matcher must refuse it even if one did.
        let liveUnassigned = LiveSystemShortcut(
            id: 99, shortcut: GlobalShortcut(keyCode: 0xFFFF, modifiers: [.command, .shift]), enabled: true)
        let liveTable = [liveAreaShot, liveSpotlightOff, liveUnassigned]
        suite.expect(GlobalShortcut.matchesLiveSystemShortcut(
                    GlobalShortcut(keyCode: 21, modifiers: [.command, .shift]), entries: liveTable),
               "a factory screenshot key macOS still answers is reported as taken")
        suite.expect(!GlobalShortcut.matchesLiveSystemShortcut(
                    GlobalShortcut(keyCode: 49, modifiers: [.command]), entries: liveTable),
               "a system shortcut switched off in the live table is not in the way")
        suite.expect(!GlobalShortcut.matchesLiveSystemShortcut(
                    GlobalShortcut(keyCode: 21, modifiers: [.command, .shift, .control]), entries: liveTable),
               "the same key with other modifiers is a different shortcut in the live table")
        suite.expect(!GlobalShortcut.matchesLiveSystemShortcut(
                    GlobalShortcut(keyCode: 0xFFFF, modifiers: [.command, .shift]), entries: liveTable),
               "an unassigned key code never matches a live entry")
        suite.expect(!GlobalShortcut.matchesLiveSystemShortcut(.screenshotDefault, entries: liveTable),
               "the default screenshot shortcut stays clear of the live table")
        suite.expect(!GlobalShortcut.matchesLiveSystemShortcut(
                    GlobalShortcut(keyCode: 21, modifiers: [.command, .shift]), entries: []),
               "an empty live table reserves nothing")

        // The decision between the two sources: a populated live table is the
        // authority; a missing or empty one hands the question to the plist.
        suite.expect(GlobalShortcut.conflictsWithSystemShortcut(optionShiftS,
                                                          liveEntries: nil,
                                                          symbolicHotKeys: systemAreaShot),
               "without the private calls the plist still answers")
        suite.expect(GlobalShortcut.conflictsWithSystemShortcut(optionShiftS,
                                                          liveEntries: [],
                                                          symbolicHotKeys: systemAreaShot),
               "an empty live read falls back to the plist instead of clearing everything")
        suite.expect(!GlobalShortcut.conflictsWithSystemShortcut(optionShiftS,
                                                           liveEntries: liveTable,
                                                           symbolicHotKeys: systemAreaShot),
               "a populated live table is the authority even where the plist disagrees")
        suite.expect(GlobalShortcut.conflictsWithSystemShortcut(
                    GlobalShortcut(keyCode: 21, modifiers: [.command, .shift]),
                    liveEntries: liveTable,
                    symbolicHotKeys: nil),
               "a live match needs no plist at all")

        let nativeShortcutRecordingCases: [(GlobalShortcutRole, Int32, GlobalShortcut)] = [
            (.switcher, 1, .switcherDefault),
            (.switcher, 2, GlobalShortcut(keyCode: Int64(kVK_Tab), modifiers: [.command, .shift])),
            (.switcherWindow, 27, .switcherWindowDefault),
            (.switcherWindow, 220, GlobalShortcut(keyCode: 94, modifiers: [.command, .shift])),
        ]
        for (role, id, shortcut) in nativeShortcutRecordingCases {
            let live = [LiveSystemShortcut(id: id, shortcut: shortcut, enabled: true)]
            let fallback = systemHotKey(String(id), enabled: true, keyCode: Int(shortcut.keyCode),
                                        mask: Int(shortcut.modifiers.cgFlags.rawValue))
            suite.expect(!GlobalShortcut.conflictsWithSystemShortcut(
                shortcut, liveEntries: live, symbolicHotKeys: nil, role: role),
                   "the switcher can record its own enabled native shortcut without system takeover")
            suite.expect(!GlobalShortcut.conflictsWithSystemShortcut(
                shortcut, liveEntries: [], symbolicHotKeys: fallback, role: role),
                   "the switcher shortcut exception also respects remapped keys in the fallback table")
            suite.expect(GlobalShortcut.conflictsWithSystemShortcut(
                shortcut, liveEntries: live, symbolicHotKeys: fallback, role: .screenshot),
                   "other tools cannot take the switcher's native shortcuts")
            let overlapping = live + [LiveSystemShortcut(id: 30, shortcut: shortcut, enabled: true)]
            suite.expect(GlobalShortcut.conflictsWithSystemShortcut(
                shortcut, liveEntries: overlapping, symbolicHotKeys: nil, role: role),
                   "the switcher still reports an unrelated system action assigned to the same keys")
        }
        suite.expect(GlobalShortcut.conflictsWithSystemShortcut(
            .switcherWindowDefault,
            liveEntries: [LiveSystemShortcut(id: 27, shortcut: .switcherWindowDefault, enabled: true)],
            symbolicHotKeys: nil, role: .switcher),
               "the native exception stays scoped to the corresponding switcher action")

        suite.expect(UpdateInstallerSupport.progressStepAdvanced(from: nil, to: 0.004),
               "the first known download fraction always publishes")
        suite.expect(!UpdateInstallerSupport.progressStepAdvanced(from: 0.011, to: 0.019),
               "fractions inside the same percent stay quiet")
        suite.expect(UpdateInstallerSupport.progressStepAdvanced(from: 0.019, to: 0.021),
               "crossing into the next percent publishes")
        suite.expect(!UpdateInstallerSupport.progressStepAdvanced(from: 0.5, to: 0.5),
               "an unchanged fraction stays quiet")

        let updateCeiling = UpdateInstallerSupport.downloadCeilingBytes
        suite.expect(UpdateInstallerSupport.downloadByteLimit(expectedBytes: 9_638_011) == 9_638_011,
               "a download stops at the size the release advertises")
        suite.expect(UpdateInstallerSupport.downloadByteLimit(expectedBytes: nil) == updateCeiling,
               "an asset with no size still stops at the ceiling")
        suite.expect(UpdateInstallerSupport.downloadByteLimit(expectedBytes: 0) == updateCeiling,
               "a zero size is not a limit of zero")
        suite.expect(UpdateInstallerSupport.downloadByteLimit(expectedBytes: updateCeiling + 1) == updateCeiling,
               "an advertised size beyond the ceiling cannot raise it")

        suite.expect(UpdateInstallerSupport.downloadIsUsable(status: 200,
                                                       receivedBytes: 9_638_011,
                                                       expectedBytes: 9_638_011),
               "a complete asset download is handed to the installer")
        suite.expect(!UpdateInstallerSupport.downloadIsUsable(status: 404,
                                                        receivedBytes: 1_200,
                                                        expectedBytes: 9_638_011),
               "an error page is refused whatever it contains")
        suite.expect(!UpdateInstallerSupport.downloadIsUsable(status: 200,
                                                        receivedBytes: 4_000_000,
                                                        expectedBytes: 9_638_011),
               "a truncated body is refused")
        suite.expect(!UpdateInstallerSupport.downloadIsUsable(status: 200,
                                                        receivedBytes: 0,
                                                        expectedBytes: nil),
               "an empty body is refused even with no advertised size")
        suite.expect(!UpdateInstallerSupport.downloadIsUsable(status: 200,
                                                        receivedBytes: updateCeiling + 1,
                                                        expectedBytes: nil),
               "a body past the ceiling is refused with no advertised size")
        suite.expect(UpdateInstallerSupport.downloadIsUsable(status: 200,
                                                       receivedBytes: 9_638_011,
                                                       expectedBytes: nil),
               "a plausible body with no advertised size is accepted")

        // The showcase loader is a @StateObject, so it can be released without
        // `.onDisappear` running. Its session holds the download delegate, and
        // that delegate's deinit is what deletes the scratch file, so the
        // release path has to invalidate the session too.
        let showcaseSource = (try? String(
            contentsOfFile: "Sources/Sfera/Services/Update/UpdateShowcaseMedia.swift",
            encoding: .utf8)) ?? ""
        let showcaseDeinitBody = (showcaseSource.components(separatedBy: "\n    deinit {")
            .dropFirst().first ?? "").components(separatedBy: "\n    }").first ?? ""
        suite.expect(showcaseDeinitBody.contains("session?.invalidateAndCancel()"),
               "a released showcase loader invalidates its session, freeing the delegate and its scratch file")
        suite.expect(!showcaseDeinitBody.contains("finishTasksAndInvalidate"),
               "a released showcase loader cancels its download instead of letting it finish")

        suite.expect(SettingsSearchSupport.matches(query: "", title: "Monitor"),
               "a blank settings search matches everything")
        suite.expect(SettingsSearchSupport.matches(query: "moni", title: "Monitor"),
               "settings search is case-insensitive prefix-friendly")
        suite.expect(SettingsSearchSupport.matches(query: "musica", title: "Música"),
               "settings search ignores accents")
        suite.expect(!SettingsSearchSupport.matches(query: "shelf", title: "Monitor"),
               "settings search filters out non-matches")
        suite.expect(SettingsSearchSupport.matches(query: "  switcher ", title: "Switcher"),
               "settings search trims surrounding whitespace")
        suite.expect(SettingsSearchSupport.filteredIndices(query: "mo",
                                                     sections: [["Monitor", "Shelf"], ["Mouse"]])
                   == [[0], [0]],
               "settings search keeps matching rows per section")
        suite.expect(SettingsSearchSupport.matches(query: "lid", title: "Energy",
                                             keywords: ["Keep going with the lid closed"]),
               "settings search finds a page by an option living inside it")
        suite.expect(!SettingsSearchSupport.matches(query: "lid", title: "Energy", keywords: []),
               "without keywords the same query stays a miss")
        suite.expect(SettingsSearchSupport.matches(
            query: "preview position",
            title: FeatureStrings.screenshot(.enUS).pageTitle,
            keywords: [FeatureStrings.screenshot(.enUS).previewPositionLabel]),
               "preview position is a searchable Screenshot keyword")
        suite.expect(SettingsSearchSupport.matches(query: "hide",
                                             title: Strings.enUS.tabSwitcher,
                                             keywords: [Strings.enUS.dockClickHide]),
               "Dock hiding is findable through a localized Settings keyword")
        let captureSearchKeywords = SettingsSearchSupport.screenCaptureKeywords(
            Strings.enUS, language: .enUS)
        suite.expect(SettingsSearchSupport.matches(
                    query: "screenshot",
                    title: FeatureStrings.screenshot(.enUS).screenCaptureTitle,
                    keywords: captureSearchKeywords)
                && SettingsSearchSupport.matches(
                    query: "screen recording",
                    title: FeatureStrings.screenshot(.enUS).screenCaptureTitle,
                    keywords: captureSearchKeywords)
                && SettingsSearchSupport.matches(
                    query: "line breaks",
                    title: FeatureStrings.screenshot(.enUS).screenCaptureTitle,
                    keywords: captureSearchKeywords),
               "Screen capture tools and their options find the one settings page")

        let menuBarDestination = FeatureSettingsDestination(
            .general, sectionAnchor: .panelConfiguration)
        let menuBarRow = SettingsSidebarItem(
            id: .setting(.panelConfiguration), destination: menuBarDestination,
            title: "Menu bar", icon: "menubar.rectangle")
        func pageRow(_ page: SettingsPage) -> SettingsSidebarItem {
            SettingsSidebarItem(id: .page(page), destination: FeatureSettingsDestination(page),
                                title: "\(page)", icon: "")
        }
        let shortcutPageItem = SettingsSearchItem(
            id: .page(.shortcuts), destination: FeatureSettingsDestination(.shortcuts),
            title: "Shortcuts", icon: "command")

        let monitorPage = SettingsSearchItem(id: .page(.monitor),
                                             destination: FeatureSettingsDestination(.monitor),
                                             title: "Monitor", icon: "display")
        let monitorCPUFeature = SettingsSearchSupport.featureItems(language: .enUS) {
            $0 == .monitorCPU ? "Generated CPU Monitor" : $0.rawValue
        }.first { $0.id == .feature(.monitorCPU) }!
        let multiFeatureMerged = SettingsSearchSupport.combinedItems(
            pageItems: [monitorPage], featureItems: [monitorCPUFeature])
        suite.expect(monitorPage.destination == monitorCPUFeature.destination
                && monitorCPUFeature.destination == AppFeature.monitorCPU.settingsDestination
                && monitorCPUFeature.destination.sectionAnchor == nil
                && multiFeatureMerged.map(\.id) == [.page(.monitor), .feature(.monitorCPU)],
               "the real shared Monitor destination does not merge a multi-feature page")

        // MARK: Settings search routing

        let genericFeaturesItem = SettingsSearchItem(id: .page(.features),
                                                     destination: FeatureSettingsDestination(.features),
                                                     title: "Features", icon: "square.grid.2x2")
        let genericFeaturesRoute = SettingsSearchSupport.route(for: genericFeaturesItem) { _ in true }
        suite.expect(genericFeaturesRoute.destination == FeatureSettingsDestination(.features)
                && genericFeaturesRoute.targetFeature == nil,
               "a generic Features selection carries no feature target")

        let hiddenPageItem = SettingsSearchItem(id: .page(.shelf),
                                                destination: FeatureSettingsDestination(.shelf),
                                                title: "Shelf", icon: "tray.full")
        let hiddenPageRoute = SettingsSearchSupport.route(for: hiddenPageItem) { _ in false }
        suite.expect(hiddenPageRoute.destination == FeatureSettingsDestination(.features)
                && hiddenPageRoute.targetFeature == nil,
               "a page result with no merged feature identity still falls back to Features generically")

        // Window Layout stays in the sidebar for the green button override alone;
        // its page row keeps Window Layout's identity from the merge.
        let windowLayoutPage = SettingsSearchItem(
            id: .page(.windowLayout), destination: FeatureSettingsDestination(.windowLayout),
            title: "Window Layout", icon: "rectangle.3.group",
            keywords: ["Snap to edges", "Keep full screen in these apps"],
            keywordFeatures: [.windowLayout, .windowMaximizer])
        let windowLayoutItems = SettingsSearchSupport.combinedItems(
            pageItems: [windowLayoutPage],
            featureItems: SettingsSearchSupport.featureItems(language: .enUS) { $0.rawValue })
        let mergedWindowLayout = windowLayoutItems.first { $0.id == .page(.windowLayout) }!
        let maximizerOnly: (AppFeature) -> Bool = { $0 == .windowMaximizer }
        let maximizerOnlyRoute = SettingsSearchSupport.route(for: mergedWindowLayout, isAvailable: maximizerOnly)
        let noneRoute = SettingsSearchSupport.route(for: mergedWindowLayout) { _ in false }
        suite.expect(mergedWindowLayout.feature == .windowLayout
                && maximizerOnlyRoute.destination == FeatureSettingsDestination(.windowLayout)
                && maximizerOnlyRoute.targetFeature == nil
                && noneRoute.destination == FeatureSettingsDestination(.features)
                && noneRoute.targetFeature == .windowLayout,
               "a page kept visible by another feature opens itself, and falls back to its hub row once hidden")
        let exceptionGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "keep full screen", items: windowLayoutItems, isAvailable: maximizerOnly)
        let snapGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "snap", items: windowLayoutItems, isAvailable: maximizerOnly)
        let pageGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "window layout", items: windowLayoutItems, isAvailable: maximizerOnly)
        suite.expect(exceptionGroups.map(\.id) == [.windowLayout]
                && exceptionGroups.first?.suggestions.map(\.title) == ["Keep full screen in these apps"]
                && snapGroups.isEmpty
                && pageGroups.first?.id == .windowLayout && pageGroups.first?.parentMatches == true
                && pageGroups.first.map { SettingsSearchSupport.route(for: $0.pageItem, isAvailable: maximizerOnly) }?
                    .destination == FeatureSettingsDestination(.windowLayout),
               "the maximizer alone keeps its settings and the page findable, without Window Layout's own settings")

        let keywordBeforePartialTitle = SettingsSearchItem(
            id: .page(.features), destination: FeatureSettingsDestination(.features),
            title: "Features", icon: "square.grid.2x2", keywords: ["Homebrew Packages"])

        let settingPage = SettingsSearchItem(
            id: .page(.energy), destination: FeatureSettingsDestination(.energy),
            title: "Energy", icon: "bolt.fill",
            keywords: ["Keep awake", "Show countdown", "Show remaining duration"])
        let settingGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "show", items: [settingPage], isAvailable: { _ in true })
        suite.expect(settingGroups.count == 1
                && settingGroups[0].id == .energy
                && !settingGroups[0].parentMatches
                && settingGroups[0].suggestions.map(\.title)
                    == ["Show countdown", "Show remaining duration"],
               "all matching setting labels are listed beneath their main page")
        suite.expect(SettingsSearchSupport.groupedMatchingItems(
                    query: " \n ", items: [settingPage],
                    isAvailable: { _ in true }).isEmpty,
               "a blank query does not replace the normal Settings sidebar with groups")

        let onlyScratchpadAvailable: (AppFeature) -> Bool = { $0 == .scratchpad }

        let freshSize = SettingsWindowSupport.initialContentSize(savedWidth: 0, savedHeight: 0,
                                                                 availableHeight: 1200)
        suite.expect(freshSize.width == 772 && freshSize.height == 838,
               "settings window opens at the tall default when nothing is saved")
        let clampedSize = SettingsWindowSupport.initialContentSize(savedWidth: 0, savedHeight: 0,
                                                                   availableHeight: 700)
        suite.expect(clampedSize.height == 700,
               "the tall default shrinks to what the screen fits")
        let tinyScreen = SettingsWindowSupport.initialContentSize(savedWidth: 0, savedHeight: 0,
                                                                  availableHeight: 400)
        suite.expect(tinyScreen.height == 528,
               "the default never goes below the design height")
        let savedSize = SettingsWindowSupport.initialContentSize(savedWidth: 900, savedHeight: 950,
                                                                 availableHeight: 700)
        suite.expect(savedSize.width == 900 && savedSize.height == 950,
               "a user-chosen size is restored as is")
        let bogusSaved = SettingsWindowSupport.initialContentSize(savedWidth: 300, savedHeight: 200,
                                                                  availableHeight: 1200)
        suite.expect(bogusSaved.width == 772 && bogusSaved.height == 838,
               "a saved size below the minimum falls back to the default")
        suite.expect(!SettingsWindowSupport.isValidContentSize(width: 300, height: 200),
               "sub-minimum sizes are rejected by isValidContentSize")
        suite.expect(SettingsWindowSupport.isValidContentSize(width: 772, height: 528),
               "exact minimum size is valid")
        suite.expect(SettingsWindowSupport.isValidContentSize(width: 1000, height: 800),
               "larger size is valid")
        let fullTourSize = CGSize(width: 600, height: 584)
        let tourSettingsSize = CGSize(width: 772, height: 750)
        let wideTourScreen = CGRect(x: -1600, y: 100, width: 1470, height: 900)
        let wideTourPlacement = SettingsWindowSupport.tourPlacement(
            settingsSize: tourSettingsSize, tourSize: fullTourSize, visibleFrame: wideTourScreen)
        suite.expect(!wideTourPlacement.settings.intersects(wideTourPlacement.tour)
                && wideTourPlacement.settings.maxX < wideTourPlacement.tour.minX,
               "the complete tour fits beside Settings on a wide display")
        suite.expect(wideTourScreen.contains(wideTourPlacement.settings)
                && wideTourScreen.contains(wideTourPlacement.tour),
               "tour placement respects external displays with offset coordinates")
        let smallTourScreen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let smallTourPlacement = SettingsWindowSupport.tourPlacement(
            settingsSize: tourSettingsSize, tourSize: fullTourSize, visibleFrame: smallTourScreen)
        suite.expect(smallTourScreen.contains(smallTourPlacement.settings)
                && smallTourScreen.contains(smallTourPlacement.tour)
                && smallTourPlacement.settings.size == tourSettingsSize
                && smallTourPlacement.tour.size == fullTourSize,
               "narrow displays keep the complete images and controls on screen without resizing")
        let tallTourPlacement = SettingsWindowSupport.tourPlacement(
            settingsSize: tourSettingsSize, tourSize: fullTourSize,
            visibleFrame: CGRect(x: 200, y: -1700, width: 1000, height: 1600))
        suite.expect(!tallTourPlacement.settings.intersects(tallTourPlacement.tour)
                && tallTourPlacement.tour.minY > tallTourPlacement.settings.maxY,
               "portrait displays stack the tour above Settings when both fit")
        let oversizedTourPlacement = SettingsWindowSupport.tourPlacement(
            settingsSize: CGSize(width: 1600, height: 1000), tourSize: fullTourSize,
            visibleFrame: smallTourScreen)
        suite.expect(smallTourScreen.contains(oversizedTourPlacement.tour)
                && oversizedTourPlacement.settings.maxY == smallTourScreen.maxY - 20,
               "an oversized Settings window cannot push the tour or its own title bar off screen")
        let preferredSettingsFrame = CGRect(x: -50, y: 100, width: 1000, height: 700)
        let overlappingPlacement = SettingsWindowSupport.panelPlacement(
            preferredFrame: preferredSettingsFrame,
            panelFrame: CGRect(x: 450, y: 500, width: 300, height: 300),
            visibleFrame: CGRect(x: 0, y: 0, width: 1200, height: 900))
        suite.expect(overlappingPlacement.closesPanel
                && overlappingPlacement.frame == CGRect(x: 20, y: 100, width: 1000, height: 700),
               "failed avoidance closes the panel and clamps the preferred settings frame")
        let separatePlacement = SettingsWindowSupport.panelPlacement(
            preferredFrame: CGRect(x: 600, y: 100, width: 800, height: 700),
            panelFrame: CGRect(x: 1200, y: 500, width: 300, height: 300),
            visibleFrame: CGRect(x: 0, y: 0, width: 1600, height: 900))
        suite.expect(!separatePlacement.closesPanel
                && separatePlacement.frame.maxX == 1172,
               "successful avoidance keeps the panel beside settings")
        let verticalPlacement = SettingsWindowSupport.panelPlacement(
            preferredFrame: CGRect(x: 100, y: 400, width: 1000, height: 300),
            panelFrame: CGRect(x: 450, y: 500, width: 300, height: 100),
            visibleFrame: CGRect(x: 0, y: 0, width: 1200, height: 900))
        suite.expect(!verticalPlacement.closesPanel
                && verticalPlacement.frame.maxY == 472,
               "vertical avoidance moves settings below the panel with the standard gap")

        suite.expect(UpdateInstallerSupport.shouldForceAdminInstall(afterFailureCode: "fail-copy"),
               "a copy failure retries through the admin prompt")
        suite.expect(UpdateInstallerSupport.shouldForceAdminInstall(afterFailureCode: "fail-swap"),
               "a swap failure retries through the admin prompt")
        suite.expect(!UpdateInstallerSupport.shouldForceAdminInstall(afterFailureCode: "fail-verify"),
               "a verification failure is not a permission problem")
        suite.expect(!UpdateInstallerSupport.shouldForceAdminInstall(afterFailureCode: nil),
               "no remembered failure means the normal path")

        let adminSource = AdminShell.appleScriptSource(
            command: #"printf "quoted" \ path"#,
            prompt: #"Approve "update" \ now"#)
        suite.expect(adminSource == #"do shell script "printf \"quoted\" \\ path" with administrator privileges with prompt "Approve \"update\" \\ now""#,
               "administrator source keeps commands and prompts inside AppleScript strings")
        var adminCompileError: NSDictionary?
        suite.expect(NSAppleScript(source: adminSource)?.compileAndReturnError(&adminCompileError) == true,
               "administrator source compiles in process")
        let inProcessScript = AppleScriptRunner.run(
            #"do shell script "/usr/bin/printf admin-probe""#)
        suite.expect(inProcessScript.ok && inProcessScript.output == "admin-probe",
               "in-process AppleScript executes a shell command and returns its output")
        let cancelledScript = AppleScriptRunner.runDetailed("error number -128")
        suite.expect(!cancelledScript.ok && cancelledScript.errorNumber == -128,
               "in-process AppleScript preserves cancellation as a failed request")

        let hiddenLayout = WindowLayoutAction.hiddenActions(from: "leftHalf, restore,bogus")
        suite.expect(hiddenLayout == [.leftHalf, .restore],
               "hidden layout actions parse names and drop unknown ones")
        suite.expect(WindowLayoutAction.hiddenActionsStorageValue([.restore, .leftHalf])
                   == "leftHalf,restore",
               "hidden layout actions serialize sorted for stable storage")
        suite.expect(WindowLayoutAction.hiddenActions(from: "").isEmpty,
               "an empty stored value hides nothing")

        suite.expect(UpdateInstallerSupport.shellSingleQuoted("/Applications/My App.app")
                   == "'/Applications/My App.app'",
               "shell quoting wraps paths with spaces")
        suite.expect(UpdateInstallerSupport.shellSingleQuoted("it's") == "'it'\\''s'",
               "shell quoting survives embedded single quotes")
        suite.expect(UpdateInstallerSupport.installFailureCode(fromMarker: "ok\n") == nil,
               "an ok marker is not a failure")
        suite.expect(UpdateInstallerSupport.installFailureCode(fromMarker: " fail-verify\n") == "fail-verify",
               "a fail marker surfaces its step code")
        suite.expect(UpdateInstallerSupport.installFailureCode(fromMarker: "") == nil,
               "an empty marker is not a failure")
        suite.expect(UpdateInstallerSupport.runsFromImmutableLocation(
                   appPath: "/private/var/folders/ab/xyz/T/AppTranslocation/1F2/d/Sfera.app",
                   volumeIsReadOnly: { _ in false }),
               "translocated apps are flagged as not updatable in place")
        suite.expect(UpdateInstallerSupport.runsFromImmutableLocation(appPath: "/Volumes/Sfera/Sfera.app",
                                                                volumeIsReadOnly: { _ in true }),
               "apps on a read-only volume (the DMG) are flagged as not updatable in place")
        suite.expect(!UpdateInstallerSupport.runsFromImmutableLocation(appPath: "/Volumes/ExternalSSD/Sfera.app",
                                                                 volumeIsReadOnly: { _ in false }),
               "apps on a writable external volume stay updatable in place")
        // A start in the middle of an install quits, and only then.
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("SferaInstallTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: support) }
        let result = UpdateInstallerSupport.resultURL(bundleID: "local.sfera.tests", support: support)!
        let progress = result.appendingPathExtension("progress")
        try? FileManager.default.createDirectory(at: result.deletingLastPathComponent(), withIntermediateDirectories: true)
        func running(_ step: String?, after seconds: TimeInterval = 0) -> Bool {
            try? FileManager.default.removeItem(at: progress)
            if let step { try? step.write(to: progress, atomically: true, encoding: .utf8) }
            return UpdateInstallerSupport.installIsRunning(result: result, now: Date().addingTimeInterval(seconds))
        }
        suite.expect(running(UpdateInstallerSupport.quittingStep) && running("fail-swap\n") && running("fail-copy\n", after: 50),
                     "the app opened while its installer works steps aside")
        suite.expect(!running(nil) && !running("ok\n") && !running("fail-swap\n", after: 61) && !UpdateInstallerSupport.installIsRunning(result: nil),
                     "the app opens as ever with no installer, after the swap, and a minute after an installer died")
        let plist = support.appendingPathComponent("A.app/Contents/Info.plist")
        try? FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        for version in ["1.0.12", "1.0.13"] {
            try? PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString": version], format: .xml, options: 0).write(to: plist)
            suite.expect(UpdateInstallerSupport.installedVersion(at: support.appendingPathComponent("A.app").path) == version,
                         "the version on disk is read afresh: \(version)")
        }
        let ownSigner = #"identifier "local.valerii.sfera" and certificate root = H"00ff""#
        let installerScript = UpdateInstallerSupport.installerScript(requirement: ownSigner)
        suite.expect(installerScript.contains("VERIFY_REQ='" + ownSigner + "'")
               && installerScript.contains(#"DMG_VERIFY_REQ='certificate root = H"00ff"'"#),
               "an update must carry the running app's identifier and signer")
        suite.expect(UpdateInstallerSupport.signerRequirement(from: "cdhash H\"00\"") == "never",
               "a build without a signer installs no update")
        for step in ["fail-dmg-verify", "fail-tempdir", "fail-mount", "fail-no-app-in-dmg",
                     "fail-copy", "fail-version", "fail-verify", "fail-swap", "note ok"] {
            suite.expect(installerScript.contains(step),
                   "installer script reports the \(step) step")
        }
        suite.expect(installerScript.contains("codesign -v -R='anchor apple generic' \"$APP\""),
               "a copy allowed by hand does not hold its update to Apple's check")
        suite.expect(installerScript.contains("spctl --status"),
               "installer script skips Gatekeeper assessment when the user disabled it")
        let dmgVerification = installerScript.range(of: "DMG_VERIFY_REQ")
        let dmgMount = installerScript.range(of: "/usr/bin/hdiutil attach")
        suite.expect(dmgVerification != nil && dmgMount != nil
               && dmgVerification!.lowerBound < dmgMount!.lowerBound,
               "installer verifies the release signer before mounting the DMG")
        suite.expect(installerScript.contains("BUNDLE_VERSION=")
               && installerScript.contains("\"$BUNDLE_VERSION\" = \"$EXPECTED_VERSION\""),
               "installer requires the signed app to match the offered release version")
        suite.expect(installerScript.contains("chown -R"),
               "an elevated install hands the bundle back to the user")
        suite.expect(installerScript.contains("update-old.$PID"),
               "the swap backup name is unique per run so a stale root-owned one never blocks it")
        suite.expect(installerScript.contains("STAGE=\"$DIR/.$NAME.update-new\""),
               "the staged copy is hidden so search never lists it under the staging name")
        suite.expect(installerScript.contains("/bin/rm -rf \"$STAGE\" \"$DEST.update-new\""),
               "a staged copy left under the old visible name is removed along with the hidden one")
        suite.expect(installerScript.contains("launchctl asuser"),
               "installer script relaunches as the user when running as root")
        suite.expect(installerScript.contains("$RESULT.progress") && installerScript.contains("finalize"),
               "installer markers stay in a progress file until the run finishes")
        suite.expect(installerScript.contains("/usr/bin/sudo -n -u \"#$ASUSER\" /bin/sh -c")
                && installerScript.contains("'/bin/echo \"$1\" > \"$2.progress\"' marker \"$1\" \"$RESULT\"")
                && installerScript.contains("/usr/bin/sudo -n -u \"#$ASUSER\" /bin/mv -f")
                && !installerScript.contains("note() { /bin/echo \"$1\" > \"$RESULT.progress\""),
               "elevated marker writes drop to the original user's credentials")
        let elevated = UpdateInstallerSupport.elevatedInstallCommand(
            appPath: "/Applications/Sfera.app",
            dmgPath: "/tmp/Sfera-update.dmg",
            pid: 123,
            resultPath: "/tmp/result",
            uid: 501,
            expectedVersion: "3.3.3")
        suite.expect(elevated.contains("POSIX::setsid()") && elevated.hasSuffix("&"),
               "elevated installer leaves this app's session so it outlives the app it replaces")
        suite.expect(elevated.contains("nohup"),
               "elevated installer keeps the nohup fallback if setsid is unavailable")
        suite.expect(elevated.contains("'/Applications/Sfera.app'"),
               "elevated installer passes the app path quoted for the shell")
        suite.expect(elevated.contains("'3.3.3'"),
               "elevated installer passes the expected version quoted for the shell")
        // The script travels inline and is long; it must be spelled once, with
        // both the setsid attempt and the fallback reusing the same "$@".
        suite.expect(elevated.components(separatedBy: "DMG_VERIFY_REQ=").count == 2
               && elevated.components(separatedBy: "\"$@\"").count == 3,
               "elevated installer names its arguments once and reuses them for the fallback")

        // The fallback branch has to be chosen on whether perl is there, never
        // on an exit code: perl execs the payload, so the status the shell sees
        // is the payload's own. Every `exit 1` inside the installer script would
        // otherwise start the whole installer a second time, as root.
        let detachRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("SferaDetachTests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: detachRoot, withIntermediateDirectories: true)
        let detachPayload = detachRoot.appendingPathComponent("payload.sh")
        let detachLedger = detachRoot.appendingPathComponent("runs")
        try? "#!/bin/sh\n/bin/echo ran >> \"$1\"\nexit 1\n"
            .write(to: detachPayload, atomically: true, encoding: .utf8)
        let detachCommand = DetachedProcess.detachedShellCommand(
            quotedArgv: ["/bin/sh", detachPayload.path, detachLedger.path]
                .map(UpdateInstallerSupport.shellSingleQuoted)
                .joined(separator: " "))
        let foregroundDetachCommand = String(detachCommand.dropLast(2))
        let detachResult = BoundedProcessRunner.run(
            "/bin/sh", ["-c", foregroundDetachCommand], timeout: 2, maxOutputBytes: 1_024)
        suite.expect(!detachResult.timedOut && detachResult.status == 1,
                     "the foreground form of the detached command observes its payload exit")
        func detachedRunCount() -> Int {
            (try? String(contentsOf: detachLedger, encoding: .utf8))?
                .split(separator: "\n").count ?? 0
        }
        suite.expect(detachedRunCount() == 1, "a detached command starts its payload once")
        try? FileManager.default.removeItem(at: detachRoot)

        // A detached spawn is only detached if the child really is its own
        // session leader; `nohup` alone leaves it in ours.
        do {
            let child = try DetachedProcess.spawn("/bin/sleep", ["30"])
            suite.expect(getsid(child) == child,
                   "a detached child is its own session leader")
            suite.expect(getsid(child) != getsid(0),
                   "a detached child is not in this process's session")
            kill(child, SIGKILL)
            var reaped: Int32 = 0
            waitpid(child, &reaped, 0)
        } catch {
            suite.expect(false, "detached spawn failed: \(error.localizedDescription)")
        }

        // A child built to outlive this app must not carry this app's open
        // descriptors with it: the app is gone before the child does its work,
        // so anything it inherited is held open by a process nobody can see or
        // close. `Process` gave its children a clean table; these children get
        // the same. 0/1/2 must still be open (on /dev/null), or the child's
        // first open() takes stdout's slot.
        let fdRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("SferaDetachFDTests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: fdRoot, withIntermediateDirectories: true)
        let fdHolder = fdRoot.appendingPathComponent("holder")
        let fdReport = fdRoot.appendingPathComponent("report")
        // Opened WITHOUT O_CLOEXEC, the way a plain open() anywhere in the app
        // leaves it — that is the descriptor that must not travel.
        let holderDescriptor = open(fdHolder.path, O_RDWR | O_CREAT | O_TRUNC, 0o644)
        suite.expect(holderDescriptor >= 3, "fd probe holds a descriptor above stdio")
        do {
            let probe = "{ /bin/echo leaked >&\(holderDescriptor); } 2>/dev/null; INHERITED=$?; "
                + "{ /bin/echo stdio; } 2>/dev/null; STDIO=$?; "
                + "/bin/echo \"$INHERITED $STDIO\" > \(UpdateInstallerSupport.shellSingleQuoted(fdReport.path))"
            let child = try DetachedProcess.spawn("/bin/sh", ["-c", probe])
            var reaped: Int32 = 0
            waitpid(child, &reaped, 0)
            let report = ((try? String(contentsOf: fdReport, encoding: .utf8)) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let status = report.split(separator: " ").map(String.init)
            suite.expect(status.count == 2 && status[0] != "0",
                   "a detached child does not inherit this app's open descriptors (probe: \"\(report)\")")
            suite.expect(((try? String(contentsOf: fdHolder, encoding: .utf8)) ?? "").isEmpty,
                   "a detached child cannot write through a descriptor this app opened")
            suite.expect(status.count == 2 && status[1] == "0",
                   "a detached child still has stdout open (probe: \"\(report)\")")
        } catch {
            suite.expect(false, "detached fd probe failed: \(error.localizedDescription)")
        }
        close(holderDescriptor)
        try? FileManager.default.removeItem(at: fdRoot)

        // MARK: - UpdateServiceSupport & SemVer channel reconciliation

        let vStable = UpdateServiceSupport.SemanticVersion(raw: "3.3.3")
        suite.expect(vStable?.major == 3 && vStable?.minor == 3 && vStable?.patch == 3 && !vStable!.isPrerelease,
               "parses standard stable version")

        let vBeta = UpdateServiceSupport.SemanticVersion(raw: "v3.3.4-beta.1")
        suite.expect(vBeta?.major == 3 && vBeta?.minor == 3 && vBeta?.patch == 4 && vBeta!.isPrerelease,
               "parses beta version with leading v")

        let vBuild = UpdateServiceSupport.SemanticVersion(raw: "3.3.4-rc.2+20260822")
        suite.expect(vBuild?.major == 3 && vBuild?.minor == 3 && vBuild?.patch == 4 && vBuild!.isPrerelease,
               "parses version with build metadata")

        // SemVer 2.0.0 ordering rules
        suite.expect(UpdateServiceSupport.isNewer("3.3.4", than: "3.3.3"),
               "newer major/minor/patch stable is newer")
        suite.expect(!UpdateServiceSupport.isNewer("3.3.3", than: "3.3.4"),
               "older stable is not newer")
        suite.expect(UpdateServiceSupport.isNewer("3.3.4-beta.1", than: "3.3.3"),
               "beta of higher version is newer than older stable")
        suite.expect(UpdateServiceSupport.isNewer("3.3.4-beta.2", than: "3.3.4-beta.1"),
               "beta.2 is newer than beta.1 of the same cycle")
        suite.expect(UpdateServiceSupport.isNewer("3.3.4-rc.1", than: "3.3.4-beta.2"),
               "rc.1 is newer than beta.2")
        suite.expect(UpdateServiceSupport.isNewer("3.3.4", than: "3.3.4-beta.2"),
               "final stable release is newer than beta of same version")
        suite.expect(UpdateServiceSupport.isNewer("3.3.4", than: "3.3.4-rc.1"),
               "final stable release is newer than rc of same version")
        suite.expect(!UpdateServiceSupport.isNewer("3.3.3", than: "3.3.4-beta.1"),
               "older stable is never newer than a beta of higher version (no downgrade)")
        suite.expect(!UpdateServiceSupport.isNewer("3.3.4-beta.1", than: "3.3.4"),
               "beta is not newer than the released final version")

        suite.expect(UpdateServiceSupport.isNewer("3.4.0-beta.2.1", than: "3.4.0-beta.2")
               && !UpdateServiceSupport.isNewer("3.4.0-beta.2", than: "3.4.0-beta.2.1")
               && UpdateServiceSupport.isNewer("3.4.0-beta.3", than: "3.4.0-beta.2.1")
               && UpdateServiceSupport.isNewer("3.4.0", than: "3.4.0-beta.2.1"),
               "beta hotfixes follow their parent beta and precede the next beta and stable version")
        let betaHotfix = UpdateServiceSupport.ReleaseCandidate(
            tagName: "v3.4.0-beta.2.1", isPrerelease: true, isDraft: false,
            dmgURL: URL(string: "https://example.com/update.dmg"), dmgExpectedBytes: 1000, body: "Hotfix")
        suite.expect(UpdateServiceSupport.selectUpdate(from: [betaHotfix], currentVersion: "3.4.0-beta.2",
                                                 includeBetas: true)?.tagName == betaHotfix.tagName
               && UpdateServiceSupport.selectUpdate(from: [betaHotfix], currentVersion: "3.3.5",
                                                     includeBetas: false) == nil,
               "the beta channel offers the hotfix while the stable channel ignores it")

        // Release candidate selection
        let dummyDMG = URL(string: "https://github.com/valerii369/sfera/releases/download/v3.3.4/Sfera.dmg")!
        let dummyBetaDMG = URL(string: "https://github.com/valerii369/sfera/releases/download/v3.3.4-beta.1/Sfera.dmg")!

        let candidateList = [
            UpdateServiceSupport.ReleaseCandidate(tagName: "v3.3.4-beta.1", isPrerelease: true, isDraft: false, dmgURL: dummyBetaDMG, dmgExpectedBytes: 1000, body: "Beta notes"),
            UpdateServiceSupport.ReleaseCandidate(tagName: "v3.3.3", isPrerelease: false, isDraft: false, dmgURL: dummyDMG, dmgExpectedBytes: 1000, body: "Stable notes"),
            UpdateServiceSupport.ReleaseCandidate(tagName: "v3.3.5-beta.1", isPrerelease: true, isDraft: true, dmgURL: dummyBetaDMG, dmgExpectedBytes: 1000, body: "Draft notes")
        ]

        let selectedStable = UpdateServiceSupport.selectUpdate(from: candidateList, currentVersion: "3.3.2", includeBetas: false)
        suite.expect(selectedStable?.tagName == "v3.3.3", "stable channel only picks stable releases")

        let selectedBeta = UpdateServiceSupport.selectUpdate(from: candidateList, currentVersion: "3.3.2", includeBetas: true)
        suite.expect(selectedBeta?.tagName == "v3.3.4-beta.1", "beta channel picks highest non-draft release")

        let selectedFromHigherBeta = UpdateServiceSupport.selectUpdate(from: candidateList, currentVersion: "3.3.4-beta.1", includeBetas: false)
        suite.expect(selectedFromHigherBeta == nil, "user on beta turning off betas does not downgrade to older stable")

        let knownDigest = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        suite.expect(UpdateServiceSupport.sha256Matches(Data("abc".utf8), expectedHex: knownDigest),
               "update media accepts its pinned SHA-256 digest")
        suite.expect(!UpdateServiceSupport.sha256Matches(Data("altered".utf8), expectedHex: knownDigest),
               "update media rejects content that does not match its pinned digest")
        suite.expect(!UpdateServiceSupport.sha256Matches(Data("abc".utf8), expectedHex: "invalid"),
               "update media rejects a malformed pinned digest")

        // Defaults registered
        suite.expect(Defaults.registeredDefaults[DefaultsKey.includeBetaUpdates] as? Bool == false,
               "includeBetaUpdates defaults to false in registeredDefaults")

        let testDefaults = UserDefaults(suiteName: "local.valerii.sfera.tests.betaActivation")!
        testDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.betaActivation")
        Defaults.activateBetaChannelIfRunningBeta(in: testDefaults, version: "3.3.3-beta.1")
        suite.expect(testDefaults.bool(forKey: DefaultsKey.includeBetaUpdates) == true,
               "beta channel is activated automatically on a beta build")
        testDefaults.set(false, forKey: DefaultsKey.includeBetaUpdates)
        Defaults.activateBetaChannelIfRunningBeta(in: testDefaults, version: "3.3.3-beta.1")
        suite.expect(testDefaults.bool(forKey: DefaultsKey.includeBetaUpdates) == false,
               "manual opt-out on a beta build is preserved across launches")

        // Stable version does not activate beta channel
        let stableDefaults = UserDefaults(suiteName: "local.valerii.sfera.tests.stableActivation")!
        stableDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.stableActivation")
        Defaults.activateBetaChannelIfRunningBeta(in: stableDefaults, version: "3.3.3")
        suite.expect(stableDefaults.object(forKey: DefaultsKey.includeBetaUpdates) == nil,
               "stable release does not touch beta channel default")
        stableDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.stableActivation")
        testDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.betaActivation")

        // Localization completeness & formatting
        let originalLanguage = L10n.shared.language
        for language in AppLanguage.allCases {
            L10n.shared.language = language
            let s = L10n.shared.s
            suite.expect(!s.includeBetaUpdatesToggle.isEmpty, "\(language.rawValue) includeBetaUpdatesToggle non-empty")
            suite.expect(!s.includeBetaUpdatesCaption.isEmpty, "\(language.rawValue) includeBetaUpdatesCaption non-empty")
            suite.expect(!s.betaBadgeLabel.isEmpty, "\(language.rawValue) betaBadgeLabel non-empty")
            suite.expect(!s.includeBetaUpdatesCaption.contains("—"), "\(language.rawValue) has no em dash")
        }
        L10n.shared.language = originalLanguage

        // MARK: Launch at login reconciliation

        suite.expect(LaunchAtLoginSupport.startupAction(wanted: true, registration: .off,
                                                  locationIsUnstable: false) == .register,
               "a lost registration the user wants is redone at startup")
        suite.expect(LaunchAtLoginSupport.startupAction(wanted: true, registration: .off,
                                                  locationIsUnstable: true) == .none,
               "no registration is redone from an unstable location")
        suite.expect(LaunchAtLoginSupport.startupAction(wanted: true, registration: .enabled,
                                                  locationIsUnstable: false) == .none
                && LaunchAtLoginSupport.startupAction(wanted: true, registration: .enabled,
                                                      locationIsUnstable: true) == .none,
               "a healthy registration is left alone")
        suite.expect(LaunchAtLoginSupport.startupAction(wanted: false, registration: .enabled,
                                                  locationIsUnstable: false) == .adoptEnabled
                && LaunchAtLoginSupport.startupAction(wanted: false, registration: .enabled,
                                                      locationIsUnstable: true) == .adoptEnabled,
               "an enable made outside the app becomes the stored choice")
        suite.expect(LaunchAtLoginSupport.startupAction(wanted: false, registration: .off,
                                                  locationIsUnstable: false) == .none
                && LaunchAtLoginSupport.startupAction(wanted: false, registration: .off,
                                                      locationIsUnstable: true) == .none,
               "startup never turns launch at login on for a user who never asked")
        suite.expect(LaunchAtLoginSupport.startupAction(wanted: true, registration: .needsApproval,
                                                  locationIsUnstable: false) == .none
                && LaunchAtLoginSupport.startupAction(wanted: false, registration: .needsApproval,
                                                      locationIsUnstable: false) == .none,
               "an item awaiting approval in System Settings is never registered over (issue #260)")
        // `SMAppService.Status` cannot be driven without a real login item, so
        // what the service does with the third state is pinned by source. Both
        // needles are public symbols, not a line's spelling.
        let launchAtLoginSource = (try? String(
            contentsOfFile: "Sources/Sfera/Services/LaunchAtLogin.swift",
            encoding: .utf8)) ?? ""
        suite.expect(launchAtLoginSource.contains(".requiresApproval"),
               "an approval-pending login item is read as its own state")
        suite.expect(launchAtLoginSource.contains("throw NeedsApprovalError()"),
               "turning launch at login on says so when only approval is missing")

        // MARK: Release notes parsing

        let changelog = """
        # Changelog

        ## [2.17.2] - 2026-06-17

        ### Summary
        This update keeps **Shelf** clear
        and the update window centered.

        ### Fixed
        - **Shelf** no longer shows an extra outline.
        - The update window opens centered
          on the visible screen.

        ### Added
        - Coffee shortcut in the menu panel.
        ![Menu bar temperature metrics](Resources/Images/menu-bar-temperature-metrics.png)

        ### Website
        - Official site: [sfera.invalid](https://sfera.invalid).

        ## [2.17.1] - 2026-06-17

        ### Fixed
        - Older release note.
        """
        let notes = ReleaseNotes.notes(for: "2.17.2", changelog: changelog)
        suite.expect(notes.version == "2.17.2", "release notes version is parsed")
        suite.expect(notes.date == "2026-06-17", "release notes date is parsed")
        suite.expect(notes.sections.count == 3, "release notes keep sections for the requested version")
        suite.expect(notes.sections.first?.title == "Summary", "release notes first section title is parsed")
        suite.expect(notes.sections.first?.paragraphItems.first == "This update keeps Shelf clear and the update window centered.",
               "release notes parse summary paragraphs")
        suite.expect(notes.sections.dropFirst().first?.title == "Fixed", "release notes fixed section title is parsed")
        suite.expect(notes.sections.dropFirst().first?.bulletItems.first == "Shelf no longer shows an extra outline.",
               "release notes strip simple markdown emphasis")
        suite.expect(notes.sections.dropFirst().first?.bulletItems.dropFirst().first == "The update window opens centered on the visible screen.",
               "release notes join continuation lines")
        suite.expect(notes.sections.last?.bulletItems == ["Coffee shortcut in the menu panel."],
               "release notes stop before the next version")
        suite.expect(notes.sections.last?.items.last == .image(ReleaseNoteImage(alt: "Menu bar temperature metrics",
                                                                          path: "Resources/Images/menu-bar-temperature-metrics.png")),
               "release notes parse changelog images")
        suite.expect(!notes.sections.contains(where: { $0.title == "Website" }),
               "release notes hide website sections from the feature list")
        suite.expect(ReleaseChangeKind(section: "Новое") == .new && ReleaseChangeKind(section: "Изменено") == .changed
                     && ReleaseChangeKind(section: "Исправлено") == .fixed && ReleaseChangeKind(section: "Коротко") == nil
                     && ReleaseNotes.isSummary("Коротко") && ReleaseNotes.isSummary("Summary") && !ReleaseNotes.isSummary("Fixed"),
                     "the page's Russian section names read like the changelog's own")
        let previewBodyWithoutSummaryHeading = """
        ## [2.17.3]

        A short release summary from the GitHub release body.

        ### Fixed
        - Preview bullet.
        """
        let previewNotes = ReleaseNotes.notes(for: "2.17.3", changelog: previewBodyWithoutSummaryHeading)
        suite.expect(previewNotes.sections.first?.title == "Summary",
               "release notes preserve an unheaded release-body summary paragraph")
        suite.expect(previewNotes.sections.first?.paragraphItems.first == "A short release summary from the GitHub release body.",
               "release notes keep summary text before the first subsection")
        let githubReleaseBodyWithFooter = """
        ### Fixed
        - Update preview stays focused on changes.

        Signed with an Apple Developer ID and notarized by Apple, so it downloads and opens normally. Requires macOS 14 or later. Open the .dmg below and drag Sfera Guro to Applications.
        """
        let inAppUpdateBody = ReleaseNotes.inAppUpdateNotes(from: githubReleaseBodyWithFooter) ?? ""
        suite.expect(!inAppUpdateBody.contains("Signed with an Apple Developer ID"),
               "in-app update notes remove the GitHub installation footer")
        let githubPreviewNotes = ReleaseNotes.notes(for: "2.17.4",
                                                    changelog: "## [2.17.4]\n\n" + inAppUpdateBody)
        suite.expect(githubPreviewNotes.sections.first?.bulletItems == ["Update preview stays focused on changes."],
               "in-app update notes keep release changes after removing the footer")
        let unreleasedChangelog = """
        ## [Unreleased]

        ### Added
        - Feature pending release.

        ## [2.17.4] - 2026-06-18

        ### Fixed
        - Shipped fix.
        """
        let unreleasedNotes = ReleaseNotes.notes(for: "Unreleased", changelog: unreleasedChangelog)
        suite.expect(unreleasedNotes.version == "Unreleased" && unreleasedNotes.date == nil
               && unreleasedNotes.sections.first?.bulletItems == ["Feature pending release."],
               "release notes parse unreleased blocks without dates")
        suite.expect(ReleaseNotes.allVersions(changelog: unreleasedChangelog) == ["2.17.4"],
               "allVersions excludes the unreleased header")
        suite.expect(ReleaseNotes.rawNotes(for: "dev", changelog: unreleasedChangelog).contains("Feature pending release."),
               "rawNotes for dev falls back to the unreleased block")

        // MARK: App updates

        func caskUpdate(_ token: String, installed: String, current: String,
                        pinned: Bool = false) -> HomebrewPackageUpdate {
            HomebrewPackageUpdate(kind: .cask, name: token, installedVersions: [installed],
                                  currentVersion: current, isPinned: pinned)
        }
        let caskRecords = [
            HomebrewCaskRecord(token: "editor", displayName: "Editor",
                               installedVersion: "1.129.0", appFileNames: ["Editor.app"]),
            HomebrewCaskRecord(token: "chat", displayName: "Chat",
                               installedVersion: "0.0.374", appFileNames: ["Chat.app"]),
            HomebrewCaskRecord(token: "installer", displayName: "Installer",
                               installedVersion: "26.078", appFileNames: []),
        ]
        let exactPathRecord = HomebrewCaskRecord(token: "editor", displayName: "Editor",
                                                 installedVersion: "1.0",
                                                 appFileNames: ["Editor.app"],
                                                 appPaths: ["/Users/test/Applications/Editor.app"])

        let universalStoreBody = Data(#"""
        {"results":{
        }}
        """#.utf8)

        let appcast = Data(#"""
        <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
          <item><sparkle:version>110</sparkle:version><sparkle:shortVersionString>1.1</sparkle:shortVersionString><sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion><enclosure url="https://example.com/app.zip" /></item>
          <item><sparkle:version>200</sparkle:version><sparkle:shortVersionString>2.0</sparkle:shortVersionString><sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion><enclosure url="https://example.com/new.zip" /></item>
          <item><sparkle:channel>beta</sparkle:channel><enclosure sparkle:version="300" sparkle:shortVersionString="3.0" url="https://example.com/beta.zip" /></item>
          <item><enclosure sparkle:version="400" sparkle:shortVersionString="4.0" sparkle:os="windows" url="https://example.com/app.exe" /></item>
          <item><sparkle:deltas><enclosure sparkle:version="500" sparkle:deltaFrom="100" url="https://example.com/app.delta" /></sparkle:deltas></item>
        </channel></rss>
        """#.utf8)
        let manifest = Data("version: 1.2\nfiles:\n  - url: app.zip\nminimumSystemVersion: 24.0.0\n".utf8)

        let onlineCatalogBody = Data(#"""
        [
          {"token":"notes-stable","version":"2.0,revision","artifacts":[{"uninstall":[{"quit":"com.example.notes"}]},{"app":["Notes.app"],"target":"/Applications/Notes.app"}],"depends_on":{"macos":{">=":["14"]}}},
          {"token":"notes-preview","version":"3.0","artifacts":[{"uninstall":[{"quit":["com.example.notes.preview"]}]},{"app":["Notes.app"]}],"depends_on":{"macos":{">=":["14"]}}},
          {"token":"writer","version":"2.0","artifacts":[{"app":["Writer Source.app",{"target":"Writer.app"}],"target":"/Applications/Writer.app"}]},
          {"token":"duplicate-one","version":"2.0","artifacts":[{"uninstall":[{"quit":"com.example.one"}]},{"app":["Duplicate.app"]}]},
          {"token":"duplicate-two","version":"2.0","artifacts":[{"uninstall":[{"quit":"com.example.two"}]},{"app":["Duplicate.app"]}]},
          {"token":"future","version":"4.0","artifacts":[{"app":["Future.app"]}],"depends_on":{"macos":{">=":["26"]}}},
          {"token":"exact","version":"5.0","artifacts":[{"app":["Exact.app"]}],"depends_on":{"macos":{"==":["15"]}}},
          {"token":"rolling","version":"latest","artifacts":[{"app":["Rolling.app"]}]},
          {"token":"case-sensitive","version":"2.0","artifacts":[{"app":["Case.app"]}]},
          {"token":"older","version":"1.0","artifacts":[{"app":["Older.app"]}]},
          {"token":"own-tool","version":"9.0","artifacts":[{"app":["Own.app"]}]}
        ]
        """#.utf8)

        let expandedCatalogBody = Data(#"""
        [
          {"token":"installer","version":"2.0","artifacts":[{"pkg":["installer.pkg"]},{"uninstall":[{"quit":["com.example.installer","com.example.installer.helper"],"delete":["/Applications/Installed.app","/Applications/Wild*.app","/tmp/Other.app"]}]}]},
          {"token":"renamed","version":"2.0","artifacts":[{"app":["Original.app"]},{"uninstall":[{"quit":"com.example.renamed"}]}]},
          {"token":"unrelated","version":"9.0","artifacts":[{"app":["Unrelated.app"]},{"uninstall":[{"quit":"com.example.other"}]}]},
          {"token":"companion","version":"99.0","artifacts":[{"app":["Companion.app"]},{"uninstall":[{"quit":["com.example.companion","com.example.renamed"]}]}]}
        ]
        """#.utf8)

        let discoveredPaths = InstalledApps.applicationScanPaths(
            folderPaths: ["/Applications/Editor.app",
                          "/System/Applications/System Utility.app",
                          "/Applications/Editor.app"],
            spotlightPaths: ["/Users/test/Tools/Side App.app",
                             "/Users/test/.Trash/Old.app",
                             "/Users/test/Library/Services/Helper.app",
                             "/Users/test/Projects/Sample/build/Debug.app",
                             "/Users/test/Tools/Container.app/Contents/Helper.app",
                             "/Volumes/Installer/Sample.app"],
            homeDirectory: "/Users/test")
        suite.expect(discoveredPaths == ["/Applications/Editor.app", "/Users/test/Tools/Side App.app"],
               "shared app discovery keeps installed apps and rejects system, transient, nested and duplicate copies")
        // Xcode keeps the tools people open in its own Contents/Applications
        // folder and Simulator in Contents/Developer/Applications. Those count
        // as apps; helpers elsewhere in a bundle do not.
        let bundleFixture = FileManager.default.temporaryDirectory
            .appendingPathComponent("sfera-bundled-apps-\(UUID().uuidString)", isDirectory: true)
        let host = bundleFixture.appendingPathComponent("Host.app", isDirectory: true)
        let tool = host.appendingPathComponent("Contents/Applications/Tool.app", isDirectory: true)
        let simulator = host.appendingPathComponent("Contents/Developer/Applications/Simulator.app",
                                                    isDirectory: true)
        let plain = bundleFixture.appendingPathComponent("Plain.app", isDirectory: true)
        for folder in [tool, simulator, plain, host.appendingPathComponent("Contents/Library/LoginItems/Helper.app")] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        FileManager.default.createFile(
            atPath: host.appendingPathComponent("Contents/Applications/ReadMe.txt").path, contents: Data())
        suite.expect(InstalledApps.bundledApplications(in: host).map(\.standardizedFileURL.path)
                == [tool.standardizedFileURL.path, simulator.standardizedFileURL.path]
                && InstalledApps.bundledApplications(in: plain).isEmpty,
               "an app's Contents/Applications and Contents/Developer/Applications tools are found and its helpers are not")
        // The walk itself adds them only for the search that asks, so every
        // picker that acts on whole apps keeps listing whole apps only.
        func scannedPaths(includeBundled: Bool) -> Set<String> {
            Set(InstalledApps.installedApplications(includeBundledApplications: includeBundled,
                                                    roots: [bundleFixture])
                .map { $0.url.resolvingSymlinksInPath().standardizedFileURL.path })
        }
        let wholeApps = Set([host, plain].map { $0.resolvingSymlinksInPath().standardizedFileURL.path })
        let shippedTools = Set([tool, simulator].map { $0.resolvingSymlinksInPath().standardizedFileURL.path })
        suite.expect(scannedPaths(includeBundled: true) == wholeApps.union(shippedTools)
                && scannedPaths(includeBundled: false) == wholeApps,
               "the app scan lists the tools an app ships only when asked and never its helpers")
        try? FileManager.default.removeItem(at: bundleFixture)

        let noon = Date(timeIntervalSince1970: 1_800_000_000)

        suite.expect(HomebrewCommandBuilder.upgradeCasks(brewPath: "/opt/x/brew", tokens: [])?.arguments == nil
                && HomebrewCommandBuilder.upgradeCasks(brewPath: "/opt/x/brew",
                                                       tokens: ["; rm -rf /"])?.arguments == nil,
               "an upgrade with nothing valid to name builds no command")
        suite.expect(HomebrewCommandBuilder.upgradeCasks(brewPath: "/opt/x/brew",
                                                   tokens: ["chat", "--force", "editor"])?.arguments
                == ["upgrade", "--cask", "--greedy", "chat", "editor"],
               "only real package names reach the upgrade command")
        suite.expect(HomebrewCommandBuilder.outdatedCasksIncludingSelfUpdating(brewPath: "/opt/x/brew").arguments
                == ["outdated", "--cask", "--greedy", "--json=v2"],
               "the update check asks for the apps that carry their own updater too")
        let caskJSON = #"{"formulae":[],"casks":[{"token":"editor","name":["Editor"],"installed":"1.129.0","artifacts":[{"app":["Source.app",{"target":"Editor.app"}],"target":"/Applications/Editor.app"},{"zap":[]}]},{"token":"tapped-tool","full_token":"example/tap/tapped-tool","name":["Tapped Tool"],"installed":"1.0.0","artifacts":[{"app":["Tapped Tool.app"]}]}]}"#
        let parsedRecords = HomebrewParser.parseInstalledCaskRecords(caskJSON)
        suite.expect(parsedRecords.count == 2 && parsedRecords[0].appFileNames == ["Editor.app"]
                && parsedRecords[0].appPaths == ["/Applications/Editor.app"]
                && parsedRecords[0].displayName == "Editor"
                && parsedRecords[0].installedVersion == "1.129.0",
               "an installed package is traced to the final app name after a rename")
        suite.expect(parsedRecords.first { $0.token == "tapped-tool" }?.displayName == "Tapped Tool",
               "parseInstalledCaskRecords keeps the short token brew outdated reports for a cask from a tap")
        suite.expect(HomebrewParser.parseInstalledCaskRecords("garbage").isEmpty,
               "unreadable package output yields no records")
        let managedPackage = HomebrewOwnershipSupport.packageManagingApplication(
            atPath: "/Applications/Editor.app",
            installed: parsedRecords
        )
        suite.expect(managedPackage?.name == "editor" && managedPackage?.kind == .cask,
               "the exact installed app path resolves to its package")
        let legacyRecord = HomebrewCaskRecord(token: "legacy-tool",
                                              displayName: "Legacy Tool",
                                              installedVersion: "2.0",
                                              appFileNames: ["Legacy Tool.app"])
        suite.expect(HomebrewOwnershipSupport.packageManagingApplication(
            atPath: "/Users/test/Applications/Legacy Tool.app",
            installed: [legacyRecord]
        ) == nil,
        "package uninstall requires exact path ownership even when the catalog omits its target")
        suite.expect(HomebrewOwnershipSupport.packageManagingApplication(
            atPath: "/Applications/Legacy Tool.app",
            installed: [legacyRecord, legacyRecord]
        ) == nil,
        "ambiguous package ownership is never used for uninstall")

    }
}
