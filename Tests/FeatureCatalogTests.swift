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

enum FeatureCatalogTests {
    private final class InstallerFileManager: FileManager, @unchecked Sendable {
        let localApplications: URL
        var userApplications: URL?

        init(root: URL) {
            localApplications = root.appendingPathComponent("System/Applications", isDirectory: true)
            userApplications = root.appendingPathComponent("Home/Applications", isDirectory: true)
            super.init()
        }

        override func urls(for directory: SearchPathDirectory, in domain: SearchPathDomainMask) -> [URL] {
            guard directory == .applicationDirectory else { return [] }
            if domain == .localDomainMask { return [localApplications] }
            return userApplications.map { [$0] } ?? []
        }
    }

    static func run(_ suite: TestSuite) {
        func expectFormat(_ format: String, _ expected: [String], _ label: String,
                          file: StaticString = #filePath, line: UInt = #line) {
            let actual = TestFormat.parse(format)?.conversions ?? ["invalid format"]
            suite.expect(actual == expected, "\(label): got \(actual), expected \(expected)",
                         file: file, line: line)
        }
        // MARK: Cleaning-mode unlock gesture

        let escapeKeyCode: Int64 = 53

        // Five deliberate Escape taps unlock, on the fifth.
        var taps = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 2.0)
        var tapUnlock = false
        for (i, t) in [0.0, 0.3, 0.6, 0.9, 1.2].enumerated() {
            tapUnlock = taps.registerKeyDown(code: escapeKeyCode, time: t, isRepeat: false)
            if i < 4 { suite.expect(!tapUnlock, "no unlock before the fifth tap (\(i + 1))") }
        }
        suite.expect(tapUnlock, "five Escape taps unlock")
        suite.expect(taps.progress == 5, "progress reaches the threshold")

        // Wiping other keys cannot make progress toward unlock.
        var wipe = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 2.0)
        var wipeUnlock = false
        for (i, code) in [Int64(10), 11, 12, 13, 14, 15, 16, 17].enumerated() {
            if wipe.registerKeyDown(code: code, time: Double(i) * 0.1, isRepeat: false) { wipeUnlock = true }
        }
        suite.expect(!wipeUnlock, "wiping other keys never unlocks")
        suite.expect(wipe.progress == 0, "other keys make no unlock progress")

        // A different key mid-streak resets the count completely.
        var streak = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 2.0)
        _ = streak.registerKeyDown(code: escapeKeyCode, time: 0.0, isRepeat: false)
        _ = streak.registerKeyDown(code: escapeKeyCode, time: 0.2, isRepeat: false)
        _ = streak.registerKeyDown(code: escapeKeyCode, time: 0.4, isRepeat: false)
        _ = streak.registerKeyDown(code: 8, time: 0.6, isRepeat: false)
        suite.expect(streak.progress == 0, "a different key mid-streak clears progress")

        // Auto-repeat (holding Escape) is ignored, so resting on it can't unlock.
        var held = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 2.0)
        var heldUnlock = false
        for i in 0..<10 {
            if held.registerKeyDown(code: escapeKeyCode, time: Double(i) * 0.1, isRepeat: true) { heldUnlock = true }
        }
        suite.expect(!heldUnlock, "auto-repeat never unlocks")
        suite.expect(held.progress == 0, "auto-repeat does not advance progress")

        // A pause longer than the window restarts the count.
        var paused = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 2.0)
        _ = paused.registerKeyDown(code: escapeKeyCode, time: 0.0, isRepeat: false)
        _ = paused.registerKeyDown(code: escapeKeyCode, time: 0.5, isRepeat: false)
        suite.expect(paused.progress == 2, "presses within the window accumulate")
        _ = paused.registerKeyDown(code: escapeKeyCode, time: 10.0, isRepeat: false)
        suite.expect(paused.progress == 1, "a pause beyond the window restarts the count")

        // reset() clears everything.
        var cleared = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 2.0)
        _ = cleared.registerKeyDown(code: escapeKeyCode, time: 0.0, isRepeat: false)
        _ = cleared.registerKeyDown(code: escapeKeyCode, time: 0.2, isRepeat: false)
        suite.expect(cleared.progress == 2, "progress accumulates before reset")
        cleared.reset()
        suite.expect(cleared.progress == 0, "reset clears progress")
        let afterReset2 = cleared.registerKeyDown(code: escapeKeyCode, time: 0.4, isRepeat: false)
        suite.expect(!afterReset2 && cleared.progress == 1, "after reset Escape starts fresh at 1")

        // Modifiers are the keys nearest Escape, so a cloth reaches them first.
        // They arrive as flags-changed events, which the tap feeds here too, and
        // one physical press reports twice — once down, once up. Both are resets.
        var smeared = CleaningUnlockCounter(requiredKeyCode: escapeKeyCode, threshold: 5, pressWindow: 6.0)
        let leftShiftKeyCode: Int64 = 56
        var smearedUnlock = false
        for t in [0.0, 0.5, 1.0, 1.5] {
            if smeared.registerKeyDown(code: escapeKeyCode, time: t, isRepeat: false) { smearedUnlock = true }
        }
        suite.expect(smeared.progress == 4, "four Escapes stop one short of the threshold")
        _ = smeared.registerKeyDown(code: leftShiftKeyCode, time: 2.0, isRepeat: false)
        suite.expect(smeared.progress == 0, "a modifier going down clears the Escape count")
        _ = smeared.registerKeyDown(code: leftShiftKeyCode, time: 2.1, isRepeat: false)
        suite.expect(smeared.progress == 0, "the modifier's release resets again, idempotently")
        if smeared.registerKeyDown(code: escapeKeyCode, time: 2.5, isRepeat: false) { smearedUnlock = true }
        suite.expect(!smearedUnlock && smeared.progress == 1,
               "four Escapes with a modifier in between never unlock; the next Escape starts at 1")

        // User-requested teardown waits only for real releases corresponding
        // to mouse-down events observed while Cleaning Mode was active.
        var cleaningMouseGate = CleaningMouseReleaseGate()
        cleaningMouseGate.buttonDown(0)
        suite.expect(!cleaningMouseGate.requestDeactivation(),
               "cleaning teardown waits when the primary button went down while the overlay was active")
        suite.expect(!cleaningMouseGate.buttonUp(1),
               "an unrelated release cannot complete a pending cleaning teardown")
        suite.expect(cleaningMouseGate.buttonUp(0),
               "the matching physical release completes the pending cleaning teardown")
        suite.expect(cleaningMouseGate.deactivationPending,
               "the cleaning unlock request remains pending until teardown runs")
        suite.expect(cleaningMouseGate.requestDeactivation(),
               "cleaning teardown is immediate when no tracked button is held")

        cleaningMouseGate.reset()
        cleaningMouseGate.buttonDown(0)
        cleaningMouseGate.buttonDown(2)
        suite.expect(!cleaningMouseGate.requestDeactivation(),
               "cleaning teardown waits for every tracked mouse button")
        suite.expect(!cleaningMouseGate.buttonUp(0),
               "releasing one of several held buttons keeps cleaning teardown pending")
        suite.expect(cleaningMouseGate.buttonUp(2),
               "the last matching release completes a multi-button cleaning teardown")

        cleaningMouseGate.reset()
        cleaningMouseGate.buttonDown(0)
        suite.expect(!cleaningMouseGate.buttonUp(0),
               "a normal click completed before deactivation never schedules teardown by itself")
        suite.expect(cleaningMouseGate.requestDeactivation(),
               "a completed click leaves no stale held-button state")
        cleaningMouseGate.buttonDown(0)
        _ = cleaningMouseGate.requestDeactivation()
        cleaningMouseGate.reset()
        suite.expect(cleaningMouseGate.pressedButtons.isEmpty && !cleaningMouseGate.deactivationPending,
               "forced cleaning teardown clears tracked mouse lifecycle state")

        var queuedCleaningMouseGate = CleaningMouseReleaseGate()
        suite.expect(queuedCleaningMouseGate.requestDeactivation(),
               "cleaning teardown can be queued when no button is held")
        queuedCleaningMouseGate.buttonDown(0)
        suite.expect(queuedCleaningMouseGate.deactivationPending
                && !queuedCleaningMouseGate.pressedButtons.isEmpty,
               "a new press before queued teardown is still tracked")
        suite.expect(!queuedCleaningMouseGate.buttonUp(1),
               "an unrelated release cannot finish a newly tracked press")
        suite.expect(queuedCleaningMouseGate.buttonUp(0),
               "the new press must receive its matching release")
        queuedCleaningMouseGate.buttonDown(2)
        suite.expect(queuedCleaningMouseGate.deactivationPending
                && !queuedCleaningMouseGate.pressedButtons.isEmpty,
               "a press after the last release still postpones queued teardown")
        suite.expect(queuedCleaningMouseGate.buttonUp(2),
               "the final new press also needs its matching release")

        var disabledTapMouseGate = CleaningMouseReleaseGate()
        disabledTapMouseGate.buttonDown(0)
        _ = disabledTapMouseGate.requestDeactivation()
        disabledTapMouseGate.invalidateTrackedPresses()
        suite.expect(disabledTapMouseGate.pressedButtons.isEmpty
                && disabledTapMouseGate.deactivationPending,
               "a tap gap forgets stale presses without losing the unlock request")
        disabledTapMouseGate.buttonDown(1)
        suite.expect(!disabledTapMouseGate.buttonUp(0),
               "a release from before the tap gap cannot finish a new press")
        suite.expect(disabledTapMouseGate.buttonUp(1),
               "a fresh press after the tap gap still needs its own release")

        var expiredWaitGate = CleaningMouseReleaseGate()
        expiredWaitGate.buttonDown(1)
        suite.expect(!expiredWaitGate.requestDeactivation() && expiredWaitGate.releaseWaitExpired()
                && expiredWaitGate.pressedButtons.isEmpty && expiredWaitGate.deactivationPending,
               "an unlock stops waiting for a release that never arrives once the wait runs out")
        var idleWaitGate = CleaningMouseReleaseGate()
        idleWaitGate.buttonDown(0)
        suite.expect(!idleWaitGate.releaseWaitExpired() && idleWaitGate.pressedButtons == [0],
               "the wait limit leaves presses alone when no unlock was asked for")
        suite.expect(CleaningMouseReleaseGate.releaseWaitLimit > 0 && CleaningMouseReleaseGate.releaseWaitLimit <= 10,
               "a pending cleaning unlock has a short maximum wait")

        // The counters above build their own windows, so nothing else here
        // fails if the shipped constant regresses. Pin it at the source: the
        // 2s window made the gesture impossible for anyone pressing Escape
        // slower than once per two seconds (#697).
        let cleaningSource = (try? String(
            contentsOfFile: "Sources/Sfera/Services/CleaningMode/CleaningModeManager.swift",
            encoding: .utf8)) ?? ""
        let cleaningCode = cleaningSource
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        suite.expect(!cleaningCode.isEmpty && cleaningCode.contains("pressWindow: 6.0"),
               "the shipped unlock counter keeps the forgiving 6s press window")

        suite.expect(!cleaningCode.contains("CGEvent(mouseEventSource:"),
               "Cleaning Mode never synthesizes a global mouse release")
        suite.expect(!cleaningCode.contains("pressedMouseButtons")
                && !cleaningCode.contains("CGEventSource.buttonState"),
               "Cleaning Mode does not infer ownership from a global button-state snapshot")
        suite.expect(cleaningCode.contains("let shouldFinishUserDeactivation = mouseReleaseGate.deactivationPending")
                && cleaningCode.contains("mouseReleaseGate.invalidateTrackedPresses()")
                && cleaningCode.contains("if shouldFinishUserDeactivation {"),
               "disabled-tap recovery invalidates stale mouse state and preserves a pending user unlock")
        suite.expect(cleaningCode.contains("self.mouseReleaseGate.deactivationPending,")
                && cleaningCode.contains("self.mouseReleaseGate.pressedButtons.isEmpty else { return }"),
               "queued cleaning teardown rechecks the current press state")
        suite.expect(cleaningCode.contains("armReleaseDeadline()\n        guard mouseReleaseGate.requestDeactivation()")
                && cleaningCode.contains("releaseDeadline?.cancel()"),
               "every user unlock arms the release deadline and teardown cancels it")

        // The counter above cannot see how events reach it, and the real HID
        // gesture is not reproducible headlessly. Pin the two properties of the
        // tap's handler the counter depends on: modifiers reach it (they arrive
        // as .flagsChanged, never as key-downs, and are the keys nearest
        // Escape), and every ordinary event is still swallowed. The sole
        // fail-open return belongs to a disabled tap in an inactive or
        // untrusted session, where keeping input locked would strand the user.
        let cleaningLines = cleaningSource.components(separatedBy: "\n")
        let handlerStart = cleaningLines.firstIndex { $0.contains("private func handle(type:") }
        let handlerEnd = handlerStart.flatMap { start in
            cleaningLines[(start + 1)...].firstIndex { $0.hasPrefix("    private func ") }
        } ?? cleaningLines.count
        var modifiersReachCounter = false
        var leakedEvents: [String] = []
        var passThroughReturns = 0
        for (index, line) in cleaningLines[(handlerStart ?? handlerEnd)..<handlerEnd].enumerated()
        where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
            let number = (handlerStart ?? 0) + index + 1
            if line.contains("type == .flagsChanged") {
                // Read to the end of that branch: the call has to be inside it.
                var cursor = (handlerStart ?? 0) + index + 1
                while cursor < handlerEnd, !cleaningLines[cursor].trimmingCharacters(in: .whitespaces).hasPrefix("}") {
                    if cleaningLines[cursor].contains("registerUnlockKeyDown(") { modifiersReachCounter = true }
                    cursor += 1
                }
            }
            if line.contains("return Unmanaged.passUnretained(event)") {
                passThroughReturns += 1
            } else if line.contains("return"), !line.contains("return nil") {
                leakedEvents.append("CleaningModeManager.swift:\(number)")
            }
        }
        suite.expect(modifiersReachCounter,
               "flags-changed events feed the unlock counter, so modifiers reset the Escape count")
        suite.expect(handlerStart != nil
               && leakedEvents.isEmpty
               && passThroughReturns == 2
               && cleaningCode.contains("if handleMouseButton(type: type, event: event)"),
               "the cleaning tap swallows locked input while mouse events and disabled-session recovery pass through: \(leakedEvents)")
        suite.expect(cleaningCode.contains("self.deactivate(restoreSuspendedFeatures: false)")
                && cleaningCode.contains("shouldRestoreSuspendedFeaturesOnSessionReturn = true")
                && cleaningCode.contains("self.resumeSuspendedFeatures()")
                && cleaningCode.contains("guard restoreSuspendedFeatures else {"),
               "Cleaning Mode restores suspended taps only after its login session returns")

        func systemKeyData(keyCode: Int, state: Int, repeatFlag: Bool = false) -> Int {
            Int((UInt32(keyCode) << 16) | (UInt32(state) << 8) | (repeatFlag ? 1 : 0))
        }

        let brightnessDown = CleaningSystemKeyEvent.decode(
            subtype: CleaningSystemKeyEvent.auxiliaryControlButtonsSubtype,
            data1: systemKeyData(keyCode: 3, state: CleaningSystemKeyEvent.keyDownState)
        )
        suite.expect(brightnessDown?.isKeyDown == true && brightnessDown?.isRepeat == false,
               "brightness key down is decoded from system-defined events")

        let volumeUpRepeat = CleaningSystemKeyEvent.decode(
            subtype: CleaningSystemKeyEvent.auxiliaryControlButtonsSubtype,
            data1: systemKeyData(keyCode: 0, state: CleaningSystemKeyEvent.keyDownState, repeatFlag: true)
        )
        suite.expect(volumeUpRepeat?.isKeyDown == true && volumeUpRepeat?.isRepeat == true,
               "system-defined auto-repeat is preserved")

        let mediaNextUp = CleaningSystemKeyEvent.decode(
            subtype: CleaningSystemKeyEvent.auxiliaryControlButtonsSubtype,
            data1: systemKeyData(keyCode: 17, state: CleaningSystemKeyEvent.keyUpState)
        )
        suite.expect(mediaNextUp?.isKeyDown == false,
               "system-defined key up is decoded without advancing unlock")

        let powerKey = CleaningSystemKeyEvent.decode(
            subtype: CleaningSystemKeyEvent.powerKeySubtype,
            data1: 0
        )
        suite.expect(powerKey?.isKeyDown == true && powerKey?.isRepeat == false,
               "power and lock key system events are recognized")

        let unrelatedSystemEvent = CleaningSystemKeyEvent.decode(subtype: 99, data1: 0)
        suite.expect(unrelatedSystemEvent == nil, "unrelated system-defined events do not count as unlock keys")

        // MARK: Music launch blocker

        func musicKeyData(keyCode: Int, state: Int = 10, repeatFlag: Bool = false) -> Int {
            Int((UInt32(keyCode) << 16) | (UInt32(state) << 8) | (repeatFlag ? 1 : 0))
        }
        for age in [0.0, 0.3, 2, 2.1, 100, .infinity] {
        }
        for age in [0.0, 0.1, 0.5] {
        }
        for now in [-1.0, .nan, .infinity, -.infinity] {
        }
        for trigger in [-1.0, 11, .nan, .infinity, -.infinity] {
        }
        for age in [-1.0, .nan, -.infinity] {
        }

        // MARK: Features hub catalog

        // The custom build adds Edge Light (energy) and the side panel (edgeDock, island).
        suite.expect(AppFeature.allCases.count == 40, "feature catalog has 40 features")
        suite.expect(Set(AppFeature.allCases.map(\.rawValue)).count == AppFeature.allCases.count,
               "feature ids are unique")
        suite.expect(AppFeature.allCases.map(\.rawValue) == [
            "switcher", "dockPreview", "dockClick", "windowMaximizer", "windowLayout", "autoQuit", "spacesOrder",
            "clipboardHistory", "pastePlain", "shelf",
            "mixer", "micMute",
            "keepAwake", "edgeLight",
            "screenOCR", "cleaningMode",
            "cleaner", "uninstaller", "screenshot",
            "radialMenu", "scratchpad", "screenRecorder", "wallpaper", "notch", "notchCalendar", "notchNotifications", "notchGestures", "notchTimer", "notchAccessories", "notchLyrics", "notchQueue", "notchLiveEqualizer", "notchDownloads", "edgeDock",
            "monitorCPU", "monitorGPU", "monitorMemory", "monitorNetwork", "monitorDisk", "monitorPower",], "feature ids are stable (they persist inside availability keys)")

        suite.expect(AppFeature.switcher.availabilityKey == "featureAvailable.switcher",
               "availability key derives from the raw value")

        let installSuiteName = "local.valerii.sfera.tests.feature-install.\(UUID().uuidString)"
        if let installDefaults = UserDefaults(suiteName: installSuiteName) {
            func savedValues() -> [String: Any] {
                installDefaults.persistentDomain(forName: installSuiteName) ?? [:]
            }
            for feature in AppFeature.allCases
            where !feature.enabledKeys.isEmpty && feature != .notchLiveEqualizer {
                feature.enableOnFirstInstall(in: installDefaults, savedValues: savedValues())
                suite.expect(feature.enabledKeys.contains {
                    savedValues()[$0] as? Bool == true
                }, "a new \(feature.rawValue) install saves an enabled main control")
                for key in feature.enabledKeys { installDefaults.removeObject(forKey: key) }
            }
            AppFeature.notchLiveEqualizer.enableOnFirstInstall(in: installDefaults,
                                                                savedValues: savedValues())
            suite.expect(savedValues()[DefaultsKey.notchLiveEqualizer] == nil,
                   "installing the live equalizer leaves its audio recording switch off")
            AppFeature.windowLayout.enableOnFirstInstall(in: installDefaults,
                                                          savedValues: savedValues())
            suite.expect(installDefaults.bool(forKey: DefaultsKey.windowLayoutShortcutsEnabled),
                   "a new window layout install enables its shortcuts")
            installDefaults.set(false, forKey: DefaultsKey.autoQuitEnabled)
            AppFeature.autoQuit.enableOnFirstInstall(in: installDefaults, savedValues: savedValues())
            suite.expect(!installDefaults.bool(forKey: DefaultsKey.autoQuitEnabled),
                   "reinstalling Quit on close preserves an explicit off choice")
            installDefaults.set(true, forKey: DefaultsKey.dockClickHide)
            AppFeature.dockClick.enableOnFirstInstall(in: installDefaults, savedValues: savedValues())
            suite.expect(!installDefaults.bool(forKey: DefaultsKey.dockClickMinimize),
                   "a saved alternative does not activate another Dock click action")
            installDefaults.removePersistentDomain(forName: installSuiteName)
        } else {
            suite.expect(false, "feature install defaults suite can be created")
        }
        let runtimeSource = (try? String(contentsOfFile: "Sources/Sfera/App/FeatureRuntime.swift",
                                         encoding: .utf8)) ?? ""
        suite.expect(runtimeSource.contains(
            "setAvailable(AppFeature.allCases, available, enablingFirstInstalls: false)"),
               "install all makes features available without switching on their behavior")

        // Most updating installs never saved an availability, so this list is
        // what they have: a feature leaving it would vanish for all of them.
        let installedOnUpdate: Set<String> = [
            "switcher", "dockPreview", "dockClick", "windowMaximizer", "windowLayout", "autoQuit",
            "clipboardHistory", "pastePlain", "shelf",
            "mixer", "micMute",
            "keepAwake",
            "screenOCR", "cleaningMode",
            "cleaner", "uninstaller", "screenshot", "radialMenu",
            "scratchpad", "screenRecorder",
            "notch", "notchCalendar", "notchNotifications", "notchGestures", "notchTimer", "notchAccessories",
            "notchLyrics", "notchQueue", "notchLiveEqualizer", "notchDownloads", "edgeDock",
            "monitorCPU", "monitorGPU", "monitorMemory", "monitorNetwork", "monitorDisk", "monitorPower",
        ]
        suite.expect(AppFeature.availabilityDefaults.count == AppFeature.allCases.count
                && Set(AppFeature.allCases.filter {
                    (AppFeature.availabilityDefaults[$0.availabilityKey] as? Bool) == true
                }.map(\.rawValue)) == installedOnUpdate
                && AppFeature.allCases.allSatisfy {
                    AppFeature.availabilityDefaults[$0.availabilityKey] as? Bool == $0.installedByDefault
                },
               "every feature an update already had stays installed and every other one ships uninstalled")
        let linearScrollSuiteName = "local.valerii.sfera.tests.linear-scroll-availability.\(UUID().uuidString)"
        if let linearDefaults = UserDefaults(suiteName: linearScrollSuiteName) {
            linearDefaults.removePersistentDomain(forName: linearScrollSuiteName)
        } else {
            suite.expect(false, "linear scrolling availability suite can be created")
        }

        let watchSuiteName = "local.valerii.sfera.tests.notch-watch-availability.\(UUID().uuidString)"
        if let watchDefaults = UserDefaults(suiteName: watchSuiteName) {
            watchDefaults.set(true, forKey: AppFeature.notch.availabilityKey)
            let isAvailable: (AppFeature) -> Bool = { feature in
                watchDefaults.object(forKey: feature.availabilityKey) as? Bool
                    ?? (AppFeature.availabilityDefaults[feature.availabilityKey] as? Bool ?? false)
            }
            watchDefaults.removePersistentDomain(forName: watchSuiteName)
        } else {
            suite.expect(false, "Watch availability suite can be created")
        }

        // The Features page offers installed switches that were never turned
        // on. Only switches nothing else leans on qualify, and only while
        // they are off and were never saved.
        let offeredWhenUnused = AppFeature.offeredWhenNeverSwitchedOn
        let everythingInstalled: (AppFeature) -> Bool = { _ in true }
        suite.expect(AppFeature.neverSwitchedOn(isAvailable: everythingInstalled, boolFor: { _ in false },
                                                isSaved: { _ in false }) == offeredWhenUnused,
               "an install where nothing was ever switched on offers the whole list")
        suite.expect(!AppFeature.neverSwitchedOn(isAvailable: everythingInstalled,
                                                 boolFor: { $0 == DefaultsKey.dockClickHide },
                                                 isSaved: { _ in false }).contains(.dockClick),
               "any one switch that is on keeps a feature with several switches")
        suite.expect(!AppFeature.neverSwitchedOn(isAvailable: { $0 != .windowMaximizer }, boolFor: { _ in false },
                                                 isSaved: { _ in false }).contains(.windowMaximizer),
               "an uninstalled feature is never offered")
        // The scroll axes migration saves the horizontal switch on every Mac
        // at launch, before any registered default exists.
        let migratedAxesSuiteName = "local.valerii.sfera.tests.never-switched-on.\(UUID().uuidString)"
        if let migratedAxesDefaults = UserDefaults(suiteName: migratedAxesSuiteName) {
            let migrated = migratedAxesDefaults.persistentDomain(forName: migratedAxesSuiteName) ?? [:]
            migratedAxesDefaults.removePersistentDomain(forName: migratedAxesSuiteName)
        } else {
            suite.expect(false, "never switched on migration suite can be created")
        }
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.featureHubKeptFeatures),
               "features someone chose to keep travel in backups, so a restored Mac never offers them again")
        let hubUndoSource = (try? String(contentsOfFile: "Sources/Sfera/UI/Settings/FeatureHubSettings.swift",
                                         encoding: .utf8)) ?? ""
        suite.expect(hubUndoSource.contains("setAvailable(batch, true, enablingFirstInstalls: false)"),
               "undoing the offer reinstalls without switching on what was never on")
        suite.expect(FeatureGroup.allCases.map { AppFeature.features(in: $0).count }.reduce(0, +)
                == AppFeature.allCases.count,
               "every feature belongs to exactly one group")
        suite.expect(!FeatureGroup.allCases.contains { AppFeature.features(in: $0).isEmpty },
               "no hub group is empty")
        suite.expect(AppFeature.dynamicIslandExtensions
                == Array(AppFeature.features(in: .dynamicIsland).dropFirst()),
               "the Dynamic Island's extensions are every other feature of its section")
        suite.expect(AppPermission.allCases.map(\.rawValue) == [
            "accessibility", "screenRecording", "fullDiskAccess", "filesAndFolders", "notifications",
            "automationFinder", "automationTerminal", "automationPlayback", "audioCapture", "microphone",
            "appManagement", "calendar",
        ], "permission portal contains every supported permission")
        let onboardingViewSource = (try? String(
            contentsOfFile: "Sources/Sfera/UI/Onboarding/OnboardingView.swift",
            encoding: .utf8)) ?? ""
        let additionalPermissionsAlignment =
            #"DisclosureGroup\(isExpanded: \$showingOtherPermissions\) \{\s+"#
            + #"VStack\(alignment: \.leading, spacing: 14\)"#
        suite.expect(onboardingViewSource.range(
            of: additionalPermissionsAlignment,
            options: .regularExpression) != nil,
               "the additional onboarding permission rows share one leading edge")
        suite.expect(FeaturePreset.essential.features.flatMap(\.onboardingPermissions).isEmpty,
               "the essential first-run choice asks for no broad permission")
        suite.expect(Set(FeaturePreset.windows.features.flatMap(\.onboardingPermissions))
                == [.accessibility, .screenRecording],
               "the windows first-run choice explains exactly its two broad permissions")
        suite.expect(AppFeature.screenshot.permissions == [.screenRecording]
                && AppFeature.screenshot.onboardingPermissions == [.screenRecording],
               "screenshots only need the screen recording grant")
        suite.expect(AppFeature.screenRecorder.onboardingPermissions
                == [.screenRecording, .accessibility],
               "the recorder choice explains both permissions it needs")

        // MARK: Hardware-gated installs

        let featureHubSource = (try? String(
            contentsOfFile: "Sources/Sfera/UI/Settings/FeatureHubSettings.swift",
            encoding: .utf8)) ?? ""
        let onboardingFeatureSource = (try? String(
            contentsOfFile: "Sources/Sfera/UI/Onboarding/OnboardingView.swift",
            encoding: .utf8)) ?? ""
        suite.expect(featureHubSource.contains("installBlockedReason")
                && onboardingFeatureSource.contains("installBlockedReason"),
               "both feature pickers refuse an unsupported install from the same rule")
        suite.expect(featureHubSource.contains("installableCount"),
               "the hub counts against what this Mac can install, so install-all can finish")
        // The first top-level member opened by `declaration`, with comment lines
        // and whitespace dropped, so a layout check reads structure only.
        func compactMember(_ declaration: String, in source: String) -> String {
            let code = source
                .components(separatedBy: declaration).dropFirst().first?
                .components(separatedBy: "\n    }\n").first ?? ""
            return code.split(separator: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                .joined()
                .filter { !$0.isWhitespace }
        }
        // Issue #2270: nested in the page's plain stack, the lazy stack resized
        // it as group cards came into view and could keep redoing its layout
        // until Settings froze. A source check on the page's `content` with
        // comment lines dropped: it keeps that structure from coming back, not
        // the scrolling itself, which only a scroll run shows.
        let compactHubContent = compactMember("private var content: some View {", in: featureHubSource)
        suite.expect(compactHubContent.components(separatedBy: "LazyVStack(").count == 2
                && compactHubContent.contains("ScrollView{LazyVStack("),
               "the hub's one lazy stack is its scroll view's own content, never nested in another stack")
        // A lazy stack on the Monitor page re-measures and re-anchors its rows
        // without settling once the Bars options make the menu bar card taller,
        // which hangs Settings on the first scroll. The same kind of source
        // check: it keeps the eager stack and the preview above the scroll
        // view, not the scrolling itself.
        let monitorSettingsSource = (try? String(
            contentsOfFile: "Sources/Sfera/UI/Settings/MonitorSettings.swift",
            encoding: .utf8)) ?? ""
        let compactMonitorBody = compactMember("var body: some View {", in: monitorSettingsSource)
        let monitorPreviewAboveScroll: Bool = {
            guard let preview = compactMonitorBody.range(of: "MenuBarMetricsPreview()"),
                  let scroll = compactMonitorBody.range(of: "ScrollView{VStack(") else { return false }
            return preview.upperBound <= scroll.lowerBound
        }()
        suite.expect(compactMonitorBody.hasPrefix("VStack(spacing:0){")
                && monitorPreviewAboveScroll
                && !compactMonitorBody.contains("LazyVStack("),
               "the Monitor page lays its rows out eagerly, with the live preview above its scroll view")
        var readControllerPower = false
        func controllerPower() -> Bool { readControllerPower = true; return false }
        suite.expect(!readControllerPower,
               "a launch owing no restore never reads the Bluetooth controller")


        let installerInfo: [String: Any] = [
            "images": [[
                "image-path": "/Users/test/Downloads/App.dmg",
                "system-entities": [[
                    "dev-entry": "/dev/disk9s1",
                    "mount-point": "/private/tmp/Installer Mount",
                ]],
            ]],
        ]
        if let installerData = try? PropertyListSerialization.data(fromPropertyList: installerInfo,
                                                                    format: .xml,
                                                                    options: 0) {
        } else {
            suite.expect(false, "disk image installer plist fixture can be encoded")
        }
        let installerFixture = FileManager.default.temporaryDirectory
            .appendingPathComponent("vorss-installer-\(UUID().uuidString)", isDirectory: true)
        let installerFM = InstallerFileManager(root: installerFixture)
        let installerApp = URL(fileURLWithPath: "/Volumes/Installer/Example.app")
        let missingUserDestination = installerFM.userApplications!
            .appendingPathComponent("Example.app", isDirectory: true)
        suite.expect(!installerFM.fileExists(atPath: installerFixture.path),
               "detecting an install candidate never creates the home Applications folder")
        installerFM.userApplications = nil

        // MARK: Fan Control safety policy

        // Apple M4 Pro (Mac16,8) under load: the base M4 set tops out at Tp0Y,
        // 10 °C below the core that Tpx5 repeats.
        let m4ProPlatform = TemperatureSensorSelector.platform(brandString: "Apple M4 Pro")

        let watchdogEnd = Date(timeIntervalSince1970: 2_000)

        for language in AppLanguage.allCases {
        }

        let legacyFanSnapshot = Data(#"{"fans":[],"isCooling":false}"#.utf8)

        let fanMigrationSuite = "local.valerii.sfera.tests.fan-migration.\(UUID().uuidString)"
        if let fanMigration = UserDefaults(suiteName: fanMigrationSuite) {
            fanMigration.set(true, forKey: DefaultsKey.monitorShowFanControlBeta)

            fanMigration.removePersistentDomain(forName: fanMigrationSuite)
            fanMigration.set(false, forKey: DefaultsKey.monitorShowFanControlBeta)

            fanMigration.removePersistentDomain(forName: fanMigrationSuite)
            fanMigration.set(true, forKey: DefaultsKey.monitorShowFanControlBeta)
            fanMigration.removePersistentDomain(forName: fanMigrationSuite)
        } else {
            suite.expect(false, "fan visibility migration suite can be created")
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

        suite.expect(PermissionPollingSupport.interval(visibleSurfaceCount: 0,
                                                 accessibilityIsNeeded: false,
                                                 screenRecordingIsNeeded: false,
                                                 accessibilityIsGranted: false,
                                                 screenRecordingIsGranted: false) == nil,
               "permissions keep no background timer without a live feature or visible surface")
        suite.expect(PermissionPollingSupport.interval(visibleSurfaceCount: 1,
                                                 accessibilityIsNeeded: false,
                                                 screenRecordingIsNeeded: false,
                                                 accessibilityIsGranted: true,
                                                 screenRecordingIsGranted: true) == 2.5,
               "a visible permission surface refreshes grants promptly")
        suite.expect(PermissionPollingSupport.interval(visibleSurfaceCount: 0,
                                                 accessibilityIsNeeded: true,
                                                 screenRecordingIsNeeded: false,
                                                 accessibilityIsGranted: false,
                                                 screenRecordingIsGranted: true) == 2.5,
               "a live feature waiting for its grant refreshes promptly")
        suite.expect(PermissionPollingSupport.interval(visibleSurfaceCount: 0,
                                                 accessibilityIsNeeded: true,
                                                 screenRecordingIsNeeded: false,
                                                 accessibilityIsGranted: true,
                                                 screenRecordingIsGranted: true) == 60,
               "a granted live feature keeps only the slow revocation watch")
        let windowLayoutPollingKeys = [
            DefaultsKey.windowLayoutShortcutsEnabled,
            DefaultsKey.windowGestureEnabled,
            DefaultsKey.windowEdgeSnapEnabled,
        ]
        suite.expect(!AppFeature.windowLayout.monitorsPermissionChanges(
                   edgeSnapDisabledZones: WindowEdgeSnapZone.disabledZonesStorageValue(
                       WindowEdgeSnapZone.allEnabled
                   ),
                   boolFor: { $0 == DefaultsKey.windowEdgeSnapEnabled }
               ),
               "Window Layout does not poll permissions when every snap zone is off")

        func radialMenuUsesAccessibility(_ profile: RadialMenuProfile, legacyItems: [RadialMenuItem]) -> Bool {
            let stored = [DefaultsKey.radialMenuProfiles: RadialMenuSupport.encodeProfiles([profile]),
                          DefaultsKey.radialMenuItems: RadialMenuSupport.encode(legacyItems)]
            return AppFeature.activeFeatures(using: .accessibility,
                                             isAvailable: { _ in true },
                                             boolFor: { $0 == DefaultsKey.radialMenuEnabled },
                                             stringFor: { _ in nil },
                                             dataFor: { stored[$0] ?? nil })
                .contains(.radialMenu)
        }
        let appItem = RadialMenuItem(kind: .app, payload: "/Applications/Safari.app")
        let shortcutItem = RadialMenuItem(kind: .shortcut, payload: "control+option+command:49")
        suite.expect(radialMenuUsesAccessibility(
                    RadialMenuProfile(mouseButton: RadialMenuMouseTrigger.back.rawValue, items: [appItem]),
                    legacyItems: [appItem])
                && !radialMenuUsesAccessibility(RadialMenuProfile(items: [appItem]), legacyItems: [shortcutItem]),
               "radial menu accessibility follows the saved profiles, not the pre-profile wheel")
        suite.expect(activeSet(.accessibility, on: [DefaultsKey.keepAwakeMouseJiggleEnabled]).contains(.keepAwake),
               "keep awake uses accessibility only with the mouse jiggle on")
        suite.expect(!activeSet(.accessibility).contains(.keepAwake),
               "keep awake without jiggle does not use accessibility")
        suite.expect(activeSet(.accessibility).contains(.screenRecorder),
               "the recorder uses accessibility for anonymous typing timing while active")
        suite.expect(activeSet(.accessibility, on: [DefaultsKey.preciseVolumeRollerEnabled]).contains(.mixer),
               "mixer uses accessibility only for precise volume roller")
        suite.expect(!activeSet(.accessibility).contains(.mixer),
               "mixer without precise volume roller does not use accessibility")

        suite.expect(activeSet(.screenRecording, on: [DefaultsKey.switcherEnabled])
                == [.switcher, .screenOCR, .screenshot, .screenRecorder],
               "switcher with previews uses screen recording; OCR, screenshots and recordings are on demand")
        suite.expect(activeSet(.screenRecording,
                         on: [DefaultsKey.switcherEnabled, DefaultsKey.switcherSimpleMode])
                == [.screenOCR, .screenshot, .screenRecorder],
               "simple-mode switcher stops using screen recording")
        suite.expect(activeSet(.screenRecording,
                         on: [DefaultsKey.switcherSimpleMode, DefaultsKey.dockPreviewEnabled])
                .contains(.dockPreview),
               "dock preview keeps screen recording in use regardless of switcher mode")
        suite.expect(AppFeature.dockClick.enabledKeys == [DefaultsKey.dockClickMinimize,
                                                    DefaultsKey.dockClickHide,
                                                    DefaultsKey.dockClickCycleWindows],
               "the Dock click feature tracks every action that can keep its shared tap alive")

        suite.expect(activeSet(.notifications) == [],
               "no alerts and no schedule means notifications are unused")
        suite.expect(activeSet(.notifications, on: [DefaultsKey.monitorAlertCPUTemperature]) == [.monitorCPU],
               "a CPU temperature alert marks the CPU monitor as notifying")
        suite.expect(activeSet(.notifications, on: [DefaultsKey.monitorAlertBatteryTemperature]) == [.monitorPower],
               "a battery temperature alert marks the power monitor as notifying")
        suite.expect(activeSet(.notifications,
                         available: Set(AppFeature.allCases).subtracting([.monitorCPU]),
                         on: [DefaultsKey.monitorAlertCPU]) == [],
               "an alert whose metric is unavailable does not notify")
        suite.expect(activeSet(.notifications, on: [DefaultsKey.cleanerScheduleNotify],
                         strings: [DefaultsKey.cleanerScheduleFrequency: "weekly"]) == [.cleaner],
               "a scheduled cleaner with notice enabled uses notifications")
        suite.expect(activeSet(.notifications, on: [DefaultsKey.cleanerScheduleNotify],
                         strings: [DefaultsKey.cleanerScheduleFrequency: "off"]) == [],
               "an unscheduled cleaner does not use notifications")
        suite.expect(activeSet(.notifications,
                         on: [DefaultsKey.whatsAppDownloadsAutomaticEnabled,
                              DefaultsKey.whatsAppDownloadsNotify]) == [],
               "WhatsApp cleanup notifications stay unused until that cleaner is turned on")
        suite.expect(activeSet(.notifications,
                         on: [DefaultsKey.whatsAppDownloadsEnabled,
                              DefaultsKey.whatsAppDownloadsAutomaticEnabled,
                              DefaultsKey.whatsAppDownloadsNotify]) == [.cleaner],
               "WhatsApp cleanup only uses notifications for an opted-in automatic summary")
        suite.expect(activeSet(.notifications,
                         on: [DefaultsKey.whatsAppOrganizerEnabled,
                              DefaultsKey.whatsAppDownloadsNotify]) == [],
               "the experimental WhatsApp organizer stays silent until that cleaner is turned on")
        suite.expect(activeSet(.notifications,
                         on: [DefaultsKey.whatsAppDownloadsEnabled,
                              DefaultsKey.whatsAppOrganizerEnabled,
                              DefaultsKey.whatsAppDownloadsNotify]) == [.cleaner],
               "the experimental WhatsApp organizer can offer an undo notification")
        suite.expect(activeSet(.filesAndFolders) == [],
               "WhatsApp Downloads folder access stays unused until that cleaner is turned on")
        suite.expect(activeSet(.filesAndFolders, on: [DefaultsKey.whatsAppDownloadsEnabled]) == [.cleaner],
               "the cleaner owns WhatsApp Downloads folder access")

        suite.expect(activeSet(.fullDiskAccess) == [.cleaner, .uninstaller],
               "cleaner and uninstaller are on-demand full disk users")
        suite.expect(activeSet(.audioCapture) == [.mixer], "the mixer is the only audio capture user")
        suite.expect(activeSet(.audioCapture, available: Set(AppFeature.allCases).subtracting([.mixer])) == [],
               "audio capture reads as unused once the mixer is off in the hub")
        suite.expect(activeSet(.audioCapture, on: [DefaultsKey.recorderSystemAudio]) == [.mixer, .screenRecorder],
               "the recorder uses audio capture only while the Mac's sound is a chosen source")
        suite.expect(activeSet(.microphone).isEmpty
                && activeSet(.microphone, on: [DefaultsKey.recorderMicrophone]) == [.screenRecorder],
               "the recorder uses microphone access only when that optional source is on")

        suite.expect(!AppFeature.anyMonitorAlertEnabled(isAvailable: { _ in true }, boolFor: { _ in false }),
               "no alert keys means no monitor alerts")
        suite.expect(AppFeature.anyMonitorAlertEnabled(isAvailable: { _ in true },
                                                 boolFor: { $0 == DefaultsKey.monitorAlertDisk }),
               "one alert on an available metric arms the alert service")
        suite.expect(AppFeature.anyMonitorAlertEnabled(isAvailable: { _ in true },
                                                 boolFor: {
                                                     $0 == DefaultsKey.monitorAlertBatteryTemperature
                                                 }),
               "a battery temperature alert arms the alert service")
        suite.expect(!AppFeature.anyMonitorAlertEnabled(isAvailable: { $0 != .monitorPower },
                                                  boolFor: {
                                                      $0 == DefaultsKey.monitorAlertBatteryTemperature
                                                  }),
               "a battery temperature alert stays disarmed without the power metric")
        suite.expect(!AppFeature.anyMonitorAlertEnabled(isAvailable: { $0 != .monitorDisk },
                                                  boolFor: { $0 == DefaultsKey.monitorAlertDisk }),
               "an alert with its metric off in the hub stays disarmed")

        suite.expect(GlobalShortcutRole.activeRoles(isOn: { _ in true }).count
                == GlobalShortcutRole.allCases.count,
               "the availability-free overload keeps every enabled current role")
        suite.expect(!GlobalShortcutRole.activeRoles(isOn: { _ in true },
                                               isAvailable: { $0 != .shelf }).contains(.shelf),
               "a role leaves the shortcuts page when its feature is off in the hub")
        suite.expect(GlobalShortcutRole.activeRoles(isOn: { _ in true },
                                              isAvailable: { $0 != .switcher })
                .allSatisfy { $0 != .switcher && $0 != .switcherWindow },
               "both switcher roles follow the switcher feature")
        suite.expect(GlobalShortcutRole.availableRoles(isAvailable: { $0 != .switcher })
                .allSatisfy { $0 != .switcher && $0 != .switcherWindow },
               "the shortcut editor lists installed roles even without reading enable keys")

        let shortcutsPage = ShortcutsPage(state: Expansion())

        let superSpace = GlobalShortcut(keyCode: Int64(kVK_Space), modifiers: .validMask)
        let customSuperSpace = GlobalShortcut(keyCode: Int64(kVK_Space),
                                              modifiers: [.control, .option, .command])

        // MARK: Features hub strings

        for language in AppLanguage.allCases {
            let hub = FeatureStrings.hub(language)
            suite.expect(hub.activeCountFormat.contains("%1$d") && hub.activeCountFormat.contains("%2$d"),
                   "count format keeps positional specifiers (\(language.rawValue))")
        }
        for language in AppLanguage.allCases {
            let clipboard = FeatureStrings.clipboard(language)
            expectFormat(clipboard.deleteSelectedFormat, ["d"],
                         "\(language.rawValue) clipboard bulk-delete format")
        }
        suite.expect(FeatureStrings.hub(.ptBR).pageTitle == "Recursos"
                && FeatureStrings.hub(.enUS).pageTitle == "Features",
               "hub page title reads naturally in the owner languages")
        for language in AppLanguage.allCases {
            suite.expect(FeatureStrings.backup(language).description.contains(
                FeatureStrings.scratchpad(language).pageTitle),
                   "every backup description accounts for the Scratchpad text (\(language.rawValue))")
        }

        // pid 1 -> 10 -> {20, 21} -> 30, with 40 on an unrelated branch, 50
        // its own parent and 21 <-> 22 pointing at each other.
        let processTable: [(pid: pid_t, ppid: pid_t)] = [
            (10, 1), (20, 10), (21, 10), (30, 20), (40, 1), (50, 50), (22, 21), (21, 22),
        ]

        for language in AppLanguage.allCases {
            let shortcutValues = Mirror(reflecting: FeatureStrings.shortcuts(language)).children
                .compactMap { $0.value as? String }
            suite.expect(shortcutValues.allSatisfy { !$0.contains("—") }
                    && FeatureStrings.shortcuts(language).superKeyAlternativeFormat.contains("%@"),
                   "shortcut editor strings keep their format and avoid em-dashes (\(language.rawValue))")
            suite.expect(FeatureStrings.feedback(language).charactersFormat.contains("%d"),
                   "feedback character format keeps its placeholder (\(language.rawValue))")
            suite.expect(FeatureStrings.radialMenu(language).mediaOpenAppFormat.contains("%@"),
                   "Now Playing keeps the app-name placeholder (\(language.rawValue))")
            suite.expect(FeatureStrings.scratchpad(language).deletePadMessageFormat.contains("%@")
                    && FeatureStrings.scratchpad(language).padLimitFormat.contains("%d"),
                   "scratchpad dialog formats keep their placeholders (\(language.rawValue))")
            suite.expect(FeatureStrings.recorder(language).countdownSecondsFormat.contains("%d"),
                   "recorder countdown format keeps its specifier (\(language.rawValue))")
            suite.expect(FeatureStrings.recorder(language).frameRateFormat.contains("%d"),
                   "recorder frame rate format keeps its specifier (\(language.rawValue))")
            suite.expect(FeatureStrings.recorder(language).savedHUDFormat.contains("%@"),
                   "recorder saved format keeps its specifier (\(language.rawValue))")
            suite.expect(FeatureStrings.screenshot(language).delaySecondsFormat.contains("%d"),
                   "screenshot delay format keeps its specifier (\(language.rawValue))")
            suite.expect(FeatureStrings.screenshot(language).savedHUDFormat.contains("%@"),
                   "screenshot saved format keeps its specifier (\(language.rawValue))")
            suite.expect(FeatureStrings.screenshot(language).savedAndCopiedHUDFormat.contains("%@"),
                   "screenshot saved-and-copied format keeps its specifier (\(language.rawValue))")
            suite.expect(FeatureStrings.screenshot(language).fileNumberNextFormat.contains("%d"),
                   "screenshot next-number format keeps its specifier (\(language.rawValue))")
            let strings: Strings = {
                switch language {
                case .enUS: return .enUS
                case .ptBR: return .ptBR
                case .tr: return .tr
                case .ru: return .ru
                case .es: return .es
                case .sk: return .sk
                case .de: return .de
                case .fr: return .fr
                case .it: return .it
                case .ja: return .ja
                case .ko: return .ko
                case .uk: return .uk
                case .zhHans: return .zhHans
                case .zhTW: return .zhTW
                case .zhHK: return .zhHK
                }
            }()
            suite.expect(!strings.obPurposeTitle.isEmpty && !strings.obPurposeBody.isEmpty
                    && !strings.obPurposeSkip.isEmpty,
                   "the purpose step speaks \(language.rawValue)")
            suite.expect(!strings.urlCleanerRulesTitle.isEmpty
                    && !strings.urlCleanerRulesAllSites.isEmpty
                    && !strings.urlCleanerRulesCaption.isEmpty
                    && !strings.urlCleanerRulesAddSite.isEmpty
                    && !strings.urlCleanerRulesParameterPlaceholder.isEmpty
                    && !strings.urlCleanerRulesAddButton.isEmpty
                    && !strings.urlCleanerRulesRemoveButton.isEmpty
                    && !strings.urlCleanerRulesCountSingular.isEmpty
                    && strings.urlCleanerRulesCountPluralFormat.contains("%d")
                    && strings.urlCleanerRemovedFormat.contains("%@"),
                   "the URL cleaner rule list speaks \(language.rawValue)")
        }

        // MARK: Hub presets and energy badges

        suite.expect(FeaturePreset.allCases.count == 3,
               "three starting points, not another wall of decisions")
        suite.expect(FeaturePreset.allCases.allSatisfy { !$0.features.isEmpty },
               "every preset installs something")
        suite.expect(FeaturePreset.essential.features.contains(.mixer)
                && FeaturePreset.essential.features.contains(.keepAwake)
                && FeaturePreset.essential.features.contains(.monitorPower),
               "the essential preset covers mixer, monitor and keep awake")
        suite.expect(FeaturePreset.windows.features.allSatisfy { $0.group == .windowsDock },
               "the windows preset stays inside the windows and Dock group")
        suite.expect(FeaturePreset.battery.features.allSatisfy {
                   $0.energyProfile != .mouse && $0.energyProfile != .pointer
                       && $0.energyProfile != .keyboard
                       && $0.energyProfile != .inputs
               },
               "battery and quiet installs nothing that listens to input")
        suite.expect(FeaturePreset.battery.features.allSatisfy {
                   !$0.permissions.contains(.accessibility)
               },
               "battery and quiet needs no accessibility permission at all")
        let firstRunSuiteName = "local.valerii.sfera.tests.first-run.\(UUID().uuidString)"
        if let firstRunDefaults = UserDefaults(suiteName: firstRunSuiteName) {
            firstRunDefaults.register(defaults: AppFeature.availabilityDefaults)
            FeaturePreset.prepareFirstRunAvailability(in: firstRunDefaults)
            suite.expect(Set(AppFeature.allCases.filter {
                firstRunDefaults.bool(forKey: $0.availabilityKey)
            }) == FeaturePreset.essential.features,
            "a clean install loads only the essential feature set before onboarding")

            for feature in AppFeature.allCases {
                firstRunDefaults.set(true, forKey: feature.availabilityKey)
            }
            firstRunDefaults.set(2, forKey: DefaultsKey.onboardingStep)
            FeaturePreset.prepareFirstRunAvailability(in: firstRunDefaults)
            suite.expect(AppFeature.allCases.allSatisfy {
                firstRunDefaults.bool(forKey: $0.availabilityKey)
            }, "an interrupted onboarding keeps the feature selection already applied")
            firstRunDefaults.removePersistentDomain(forName: firstRunSuiteName)
        } else {
            suite.expect(false, "first-run defaults suite can be created")
        }
        for preset in FeaturePreset.allCases {
            suite.expect(preset.enableKeys.allSatisfy { key in
                       preset.features.contains { $0.enabledKeys.contains(key) }
                   },
                   "preset enable keys belong to its own features (\(preset.rawValue))")
        }
        let previousWindowGestureEnergy = UserDefaults.standard.object(
            forKey: DefaultsKey.windowGestureEnabled
        )
        let previousWindowDirectionalEnergy = UserDefaults.standard.object(
            forKey: DefaultsKey.windowDirectionalEnabled
        )
        let previousWindowDirectionalShortcut = UserDefaults.standard.object(
            forKey: DefaultsKey.windowDirectionalShortcut
        )
        UserDefaults.standard.set(false, forKey: DefaultsKey.windowDirectionalEnabled)
        UserDefaults.standard.set(true, forKey: DefaultsKey.windowGestureEnabled)
        suite.expect(AppFeature.windowLayout.energyProfile == .pointer,
               "window dragging reports trackpad and mouse pointer input")
        if let previousWindowGestureEnergy {
            UserDefaults.standard.set(previousWindowGestureEnergy,
                                      forKey: DefaultsKey.windowGestureEnabled)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.windowGestureEnabled)
        }
        let previousWindowEdgeSnapEnergy = UserDefaults.standard.object(
            forKey: DefaultsKey.windowEdgeSnapEnabled
        )
        let previousWindowEdgeSnapZones = UserDefaults.standard.object(
            forKey: DefaultsKey.windowEdgeSnapDisabledZones
        )
        UserDefaults.standard.set(false, forKey: DefaultsKey.windowGestureEnabled)
        UserDefaults.standard.set(true, forKey: DefaultsKey.windowEdgeSnapEnabled)
        UserDefaults.standard.set("", forKey: DefaultsKey.windowEdgeSnapDisabledZones)
        suite.expect(AppFeature.windowLayout.energyProfile == .pointer,
               "edge snapping reports its trackpad and mouse listener")
        UserDefaults.standard.set(
            WindowEdgeSnapZone.disabledZonesStorageValue(WindowEdgeSnapZone.allEnabled),
            forKey: DefaultsKey.windowEdgeSnapDisabledZones
        )
        suite.expect(AppFeature.windowLayout.energyProfile == .idle,
               "edge snapping keeps no pointer listener when every visual zone is off")
        UserDefaults.standard.set(true, forKey: DefaultsKey.windowDirectionalEnabled)
        UserDefaults.standard.set("modifiers:control+command",
                                  forKey: DefaultsKey.windowDirectionalShortcut)
        suite.expect(AppFeature.windowLayout.energyProfile == .inputs,
               "a modifier-only pointer layout trigger passively observes keyboard and pointer input")
        UserDefaults.standard.set(true, forKey: DefaultsKey.windowGestureEnabled)
        suite.expect(AppFeature.windowLayout.energyProfile == .inputs,
               "window layout reports mouse and keyboard when pointer and modifier taps both run")
        UserDefaults.standard.set(false, forKey: DefaultsKey.windowGestureEnabled)
        UserDefaults.standard.set(GlobalShortcut.windowDirectionalDefault.storageValue,
                                  forKey: DefaultsKey.windowDirectionalShortcut)
        suite.expect(AppFeature.windowLayout.energyProfile == .idle,
               "a key-based pointer layout trigger keeps no event tap at rest")
        if let previousWindowEdgeSnapZones {
            UserDefaults.standard.set(previousWindowEdgeSnapZones,
                                      forKey: DefaultsKey.windowEdgeSnapDisabledZones)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.windowEdgeSnapDisabledZones)
        }
        if let previousWindowEdgeSnapEnergy {
            UserDefaults.standard.set(previousWindowEdgeSnapEnergy,
                                      forKey: DefaultsKey.windowEdgeSnapEnabled)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.windowEdgeSnapEnabled)
        }
        if let previousWindowGestureEnergy {
            UserDefaults.standard.set(previousWindowGestureEnergy,
                                      forKey: DefaultsKey.windowGestureEnabled)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.windowGestureEnabled)
        }
        if let previousWindowDirectionalShortcut {
            UserDefaults.standard.set(previousWindowDirectionalShortcut,
                                      forKey: DefaultsKey.windowDirectionalShortcut)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.windowDirectionalShortcut)
        }
        if let previousWindowDirectionalEnergy {
            UserDefaults.standard.set(previousWindowDirectionalEnergy,
                                      forKey: DefaultsKey.windowDirectionalEnabled)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.windowDirectionalEnabled)
        }
        let radialMenuEnergyKeys = [DefaultsKey.radialMenuProfiles, DefaultsKey.radialMenuMouseButton]
        let previousRadialMenuEnergy = radialMenuEnergyKeys.map { UserDefaults.standard.object(forKey: $0) }
        func radialMenuEnergy(_ profiles: [RadialMenuProfile]?,
                              legacyButton: RadialMenuMouseTrigger) -> FeatureEnergyProfile {
            UserDefaults.standard.set(profiles.flatMap(RadialMenuSupport.encodeProfiles),
                                      forKey: DefaultsKey.radialMenuProfiles)
            UserDefaults.standard.set(legacyButton.rawValue, forKey: DefaultsKey.radialMenuMouseButton)
            return AppFeature.radialMenu.energyProfile
        }
        suite.expect(radialMenuEnergy([RadialMenuProfile(mouseButton: RadialMenuMouseTrigger.back.rawValue)],
                                      legacyButton: .off) == .mouse
                && radialMenuEnergy([RadialMenuProfile(trackpadTap: true)], legacyButton: .off) == .mouse
                && radialMenuEnergy([RadialMenuProfile()], legacyButton: .back) == .idle,
               "radial menu energy follows the saved profiles and their trackpad tap, not the pre-profile button")
        suite.expect(radialMenuEnergy(nil, legacyButton: .back) == .mouse
                && radialMenuEnergy(nil, legacyButton: .off) == .idle,
               "without saved profiles the pre-profile button still decides radial menu energy")
        for (key, value) in zip(radialMenuEnergyKeys, previousRadialMenuEnergy) {
            UserDefaults.standard.set(value, forKey: key)
        }

        // MARK: Settings page visibility

        func pageVisible(_ page: SettingsPage, available: Set<AppFeature>) -> Bool {
            FeatureVisibilitySupport.isPageVisible(page) { available.contains($0) }
        }
        let allFeatures = Set(AppFeature.allCases)
        suite.expect(!pageVisible(.monitor, available: allFeatures.subtracting(Set(FeatureVisibilitySupport.monitorFeatures))),
               "monitor page hides with every metric off")
        suite.expect(pageVisible(.monitor, available: [.monitorNetwork]), "one metric keeps the monitor page")
        suite.expect(pageVisible(.general, available: []) && pageVisible(.about, available: [])
                && pageVisible(.shortcuts, available: []),
               "app pages never hide")
        suite.expect(!pageVisible(.shelf, available: allFeatures.subtracting([.shelf])),
               "single-feature pages follow their feature")
        suite.expect(!pageVisible(.cleaner,
                            available: allFeatures.subtracting([.cleaner])),
               "cleaner settings, including WhatsApp downloads, follow the cleaner module")
        suite.expect(AppFeature.allCases.allSatisfy { feature in
            let destination = feature.settingsDestination
            let gate = FeatureVisibilitySupport.features(for: destination.page)
            return gate.isEmpty || gate.contains(feature)
        }, "every feature destination is either always visible or gated by that feature")
        suite.expect(AppFeature.allCases.allSatisfy { $0.settingsDestination.hasValidSectionAnchor },
               "every feature anchor belongs to its destination page")
        suite.expect(AppFeature.dockPreview.settingsDestination
                == FeatureSettingsDestination(.dock, sectionAnchor: .dock)
                && AppFeature.dockClick.settingsDestination
                == FeatureSettingsDestination(.dock, sectionAnchor: .dockClick)
                && FeatureVisibilitySupport.features(for: .switcher) == [.switcher]
                && pageVisible(.dock, available: [.dockClick])
                && !pageVisible(.switcher, available: [.dockPreview, .dockClick]),
               "Dock Preview and Dock clicks have their own page, apart from the switcher")
        func dockNeedsAccessibility(available: Set<AppFeature>, on: Set<String>) -> Bool {
            FeatureVisibilitySupport.isPermissionNeeded(
                on: .dock, activeFeatures: Array(activeSet(.accessibility, available: available, on: on)))
        }
        suite.expect([DefaultsKey.dockClickMinimize, DefaultsKey.dockClickHide, DefaultsKey.dockClickCycleWindows]
                .allSatisfy { dockNeedsAccessibility(available: [.dockClick], on: [$0]) }
                && dockNeedsAccessibility(available: [.dockPreview], on: [DefaultsKey.dockPreviewEnabled])
                && !dockNeedsAccessibility(available: [.dockPreview], on: [DefaultsKey.dockClickMinimize])
                && !dockNeedsAccessibility(available: allFeatures, on: [DefaultsKey.switcherEnabled]),
               "the Dock page asks for Accessibility while Dock Preview or any Dock click action is on")
        suite.expect(AppFeature.windowMaximizer.settingsDestination
                == FeatureSettingsDestination(.windowLayout, sectionAnchor: .windowMaximizer)
                && pageVisible(.windowLayout, available: [.windowMaximizer])
                && !pageVisible(.windowLayout,
                                available: allFeatures.subtracting([.windowLayout, .windowMaximizer])),
               "the green button override and its exception list keep the window layout page on their own")
        suite.expect(AppFeature.cleaningMode.settingsDestination
                == FeatureSettingsDestination(.quickTools, sectionAnchor: .cleaningMode),
               "cleaning mode lands on Quick Tools cleaning mode section")
        let settingsRouter = SettingsRouter.shared
        let companionRouter = SettingsRouter()
        var settingsRequestCount = 0
        var settingsRequestsPublishedReady = true
        let settingsRequestObservation = settingsRouter.$requestID
            .dropFirst()
            .sink { requestID in
                settingsRequestCount += 1
                settingsRequestsPublishedReady =
                    settingsRequestsPublishedReady
                    && settingsRouter.pendingDestinationRequest?.id == requestID
            }
        let repeatedDestination = FeatureSettingsDestination(.quickTools, sectionAnchor: .screenOCR)
        settingsRouter.request(repeatedDestination)
        let firstSettingsRequestID = settingsRouter.requestID
        settingsRouter.request(repeatedDestination)
        suite.expect(settingsRouter.destination == repeatedDestination
                && settingsRouter.page == repeatedDestination.page,
               "a Settings destination request selects its page and preserves its anchor")
        suite.expect(settingsRequestCount == 2 && settingsRouter.requestID != firstSettingsRequestID,
               "repeated requests for the same Settings destination remain observable")
        suite.expect(settingsRequestsPublishedReady,
               "a Settings request is ready to consume when its request identity is published")
        let repeatedSettingsRequestID = settingsRouter.requestID
        settingsRouter.consumeDestinationRequest(id: firstSettingsRequestID)
        suite.expect(settingsRouter.pendingDestinationRequest?.id == repeatedSettingsRequestID,
               "consuming an older Settings request cannot clear a newer request")
        settingsRouter.consumeDestinationRequest(id: repeatedSettingsRequestID)
        suite.expect(settingsRouter.pendingDestinationRequest == nil,
               "a handled Settings destination request is cleared")

        let featuresDestination = FeatureSettingsDestination(.features)
        settingsRouter.request(featuresDestination, targetFeature: .cleaner)
        let firstFeatureTargetRequestID = settingsRouter.requestID
        suite.expect(settingsRouter.pendingFeatureTarget?.id == firstFeatureTargetRequestID
                && settingsRouter.pendingFeatureTarget?.feature == .cleaner,
               "requesting Features with a target feature publishes a matching feature-target request")
        settingsRouter.request(featuresDestination, targetFeature: .cleaner)
        let secondFeatureTargetRequestID = settingsRouter.requestID
        suite.expect(secondFeatureTargetRequestID != firstFeatureTargetRequestID
                && settingsRouter.pendingFeatureTarget?.id == secondFeatureTargetRequestID,
               "repeated requests for the same target feature remain observable")
        settingsRouter.consumeFeatureTarget(id: firstFeatureTargetRequestID)
        suite.expect(settingsRouter.pendingFeatureTarget?.id == secondFeatureTargetRequestID,
               "consuming an older feature-target request cannot clear a newer target")
        settingsRouter.consumeFeatureTarget(id: secondFeatureTargetRequestID)
        suite.expect(settingsRouter.pendingFeatureTarget == nil,
               "a handled feature-target request is cleared")
        settingsRouter.request(featuresDestination, targetFeature: .uninstaller)
        suite.expect(settingsRouter.pendingFeatureTarget?.feature == .uninstaller,
               "requesting a different target feature is observable")
        settingsRouter.request(repeatedDestination)
        suite.expect(settingsRouter.pendingFeatureTarget == nil,
               "a later generic request clears any unconsumed feature target so it cannot leak into unrelated navigation")

        settingsRouter.cleanerTool = "tool-id"
        settingsRouter.request(FeatureSettingsDestination(.cleaner))
        suite.expect(settingsRouter.page == .cleaner && settingsRouter.cleanerTool == "tool-id",
               "requesting Cleaner Settings preserves its one-shot tool hint")
        settingsRouter.consumeDestinationRequest(id: settingsRouter.requestID)
        settingsRouter.cleanerTool = nil
        settingsRouter.page = .general
        withExtendedLifetime(settingsRequestObservation) {}

        let historyRouter = SettingsRouter()
        let initialHistoryRequestID = historyRouter.requestID
        historyRouter.goBack()
        historyRouter.goForward()
        suite.expect(historyRouter.page == .general
                && historyRouter.requestID == initialHistoryRequestID,
               "an empty Settings history does not navigate or publish requests")
        historyRouter.page = .about
        historyRouter.request(repeatedDestination)
        historyRouter.goBack()
        suite.expect(historyRouter.page == .about
                && historyRouter.destination == FeatureSettingsDestination(.about),
               "Settings Back includes direct sidebar-style page assignments")
        historyRouter.goBack()
        suite.expect(historyRouter.page == .general,
               "Settings Back reaches the initial page")
        let oldestHistoryRequestID = historyRouter.requestID
        historyRouter.goBack()
        suite.expect(historyRouter.requestID == oldestHistoryRequestID,
               "Settings Back stops at the oldest visit")
        historyRouter.goForward()
        suite.expect(historyRouter.page == .about,
               "Settings Forward retraces the visited pages")
        historyRouter.goForward()
        suite.expect(historyRouter.destination == repeatedDestination
                && historyRouter.pendingDestinationRequest?.destination == repeatedDestination,
               "Settings history restores section anchors with a fresh focus request")
        let newestHistoryRequestID = historyRouter.requestID
        historyRouter.goForward()
        suite.expect(historyRouter.requestID == newestHistoryRequestID,
               "Settings Forward stops at the newest visit")

        historyRouter.goBack()
        suite.expect(historyRouter.page == .about,
               "repeated page selections and same-page section requests do not duplicate history")
        historyRouter.goForward()
        historyRouter.goBack()
        historyRouter.page = .shortcuts
        let branchedHistoryRequestID = historyRouter.requestID
        historyRouter.goForward()
        suite.expect(historyRouter.page == .shortcuts
                && historyRouter.requestID == branchedHistoryRequestID,
               "a new sidebar visit after Back discards forward history")
        historyRouter.goBack()
        historyRouter.request(FeatureSettingsDestination(.features), targetFeature: .cleaner)
        historyRouter.goForward()
        suite.expect(historyRouter.page == .features,
               "a destination request after Back also discards forward history")
        historyRouter.page = .advanced
        suite.expect(historyRouter.destination == FeatureSettingsDestination(.advanced)
                && historyRouter.pendingDestinationRequest == nil
                && historyRouter.pendingFeatureTarget == nil,
               "direct page navigation synchronizes the destination and clears stale reveal requests")

        let generalToolRouter = SettingsRouter()
        let mixerDestination = FeatureSettingsDestination(.general, sectionAnchor: .mixer)
        let musicBlockingDestination = FeatureSettingsDestination(.general, sectionAnchor: .micMute)
        generalToolRouter.request(mixerDestination)
        generalToolRouter.request(musicBlockingDestination)
        generalToolRouter.request(musicBlockingDestination)
        generalToolRouter.goBack()
        suite.expect(generalToolRouter.destination == mixerDestination,
               "Settings Back returns to the previous General tool")
        generalToolRouter.goBack()
        suite.expect(generalToolRouter.destination == FeatureSettingsDestination(.general),
               "Settings Back returns from a General tool to the General overview")
        generalToolRouter.goForward()
        generalToolRouter.goForward()
        suite.expect(generalToolRouter.destination == musicBlockingDestination,
               "Settings Forward retraces General tools")
        generalToolRouter.page = .energy
        generalToolRouter.request(FeatureSettingsDestination(.energy, sectionAnchor: .keepAwake))
        generalToolRouter.goBack()
        suite.expect(generalToolRouter.destination == FeatureSettingsDestination(.energy),
               "Settings Back returns to the previous Energy tool, one visit at a time")

        let hiddenHistoryRouter = SettingsRouter()
        hiddenHistoryRouter.page = .dock
        hiddenHistoryRouter.page = .about
        hiddenHistoryRouter.goBack(isPageVisible: { $0 != .dock })
        suite.expect(hiddenHistoryRouter.page == .general,
               "Settings Back skips pages whose features are no longer available")
        hiddenHistoryRouter.goForward(isPageVisible: { $0 != .dock })
        suite.expect(hiddenHistoryRouter.page == .about,
               "skipping a hidden page preserves forward history")
        let visibleHistoryRequestID = hiddenHistoryRouter.requestID
        hiddenHistoryRouter.goBack(isPageVisible: { _ in false })
        suite.expect(hiddenHistoryRouter.page == .about
                && hiddenHistoryRouter.requestID == visibleHistoryRequestID,
               "Settings history stays put when no earlier page is visible")
        hiddenHistoryRouter.cleanerTool = "stale-tool"
        hiddenHistoryRouter.goBack()
        suite.expect(hiddenHistoryRouter.page == .dock
                && hiddenHistoryRouter.cleanerTool == nil,
               "history can revisit re-enabled pages without replaying a stale Cleaner tool hint")

        let toolHistoryRouter = SettingsRouter()
        toolHistoryRouter.page = .about
        toolHistoryRouter.goBack()
        toolHistoryRouter.goForward()
        suite.expect(toolHistoryRouter.page == .about && toolHistoryRouter.sidebarFeature == nil,
               "visiting a generic page clears the previous tool selection")

    }
}
