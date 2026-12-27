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

enum UtilitiesFeatureTests {
    static func run(_ suite: TestSuite) {
        // MARK: Port manager parser

        let lsofFixture = """
        p123
        cExample Server
        PTCP
        n127.0.0.1:3000
        n127.0.0.1:3000
        n[::1]:3000
        n*:3001
        p456
        cOther Server
        PTCP
        n*:3000
        """

        let invalidEndpointFixture = """
        p789
        cNo Port Process
        PTCP
        n*:4000
        n127.0.0.1
        """

        // MARK: Port manager all-interfaces marker (issue #1785)

        let exposedFixture = """
        p321
        cDev Server
        PTCP
        n*:5173
        n0.0.0.0:8000
        n[::]:8001
        n127.0.0.1:8002
        n[::1]:8003
        n192.168.1.20:8004
        n[fe80::1]:8005
        """

        // MARK: Port manager browser destinations (issue #1787)

        for (address, expected) in [
            ("*:3000", "http://localhost:3000"),
            ("0.0.0.0:3000", "http://127.0.0.1:3000"),
            ("[::]:3000", "http://[::1]:3000"),
            ("127.0.0.1:3000", "http://127.0.0.1:3000"),
            ("[::1]:3000", "http://[::1]:3000"),
            ("192.168.1.20:3000", "http://192.168.1.20:3000"),
            ("[fe80::1%en0]:3000", "http://[fe80::1%25en0]:3000"),
        ] {
        }
        for (address, port) in [("", 3000), ("127.0.0.1", 3000), (":3000", 3000), ("*:0", 0), ("*:65536", 65536)] {
        }

        let fixedDate = Date(timeIntervalSince1970: 1_752_000_000)

        // MARK: Snippet library (issue #340)

        let roleDefaults = GlobalShortcutRole.allCases.map(\.defaultShortcut)
        suite.expect(Set(roleDefaults).count == roleDefaults.count,
               "no two shortcut roles ship the same default combination")

        // MARK: Radial menu (issue #220)

        typealias Capsule = CapsuleMenuLayout
        for count in 1...12 {
            for back in [false, true] {
                let cells = count + (back ? 1 : 0)
                suite.expect((0..<cells).allSatisfy { cell in
                    let expected: Capsule.Cell = back ? (cell == 0 ? .back : .item(cell - 1)) : .item(cell)
                    return Capsule.cell(dx: Capsule.offset(cell: cell, of: cells), dy: 0, items: count, back: back) == expected
                }, "every cell of a capsule of \(cells) answers at its own middle")
                let edge = Capsule.width(cells: cells) / 2
                suite.expect(Capsule.cell(dx: edge + 1, dy: 0, items: count, back: back) == nil
                        && Capsule.cell(dx: -edge - 1, dy: 0, items: count, back: back) == nil
                        && Capsule.cell(dx: edge, dy: 0, items: count, back: back) == .item(count - 1),
                       "past the capsule's ends nothing is picked")
            }
        }
        suite.expect(Capsule.cell(dx: 0, dy: Capsule.height / 2 + 10, items: 5, back: false) == .item(2)
                && Capsule.cell(dx: 0, dy: Capsule.height / 2 + 10, items: 5, back: false, reach: 0) == nil
                && Capsule.cell(dx: 0, dy: Capsule.height, items: 5, back: false) == nil
                && Capsule.cell(dx: 0, dy: 0, items: 0, back: false) == nil,
               "a hand a little off the row still picks, a click there closes")
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        for point in [CGPoint(x: 0, y: 0), CGPoint(x: 1440, y: 900), CGPoint(x: 700, y: 450)] {
            let middle = Capsule.center(point, cells: 13, in: screen)
            suite.expect(middle.x - Capsule.width(cells: 13) / 2 >= 0 && middle.x + Capsule.width(cells: 13) / 2 <= 1440
                    && middle.y - Capsule.height / 2 >= 0
                    && middle.y + Capsule.height / 2 + Capsule.nameGap + Capsule.nameHeight <= 900,
                   "the longest capsule and its name stay on screen")
        }

        let starter = RadialMenuSupport.starterItems
        suite.expect(starter.count == 5 && RadialMenuSupport.sanitized(starter) == starter,
               "the starter wheel is already clean")
        suite.expect(starter.allSatisfy { !$0.effectiveSymbolName.isEmpty },
               "every starter slice has a symbol to draw")
        suite.expect(RadialMenuSupport.symbolNames.count >= 80
                && Set(RadialMenuSupport.symbolNames).count == RadialMenuSupport.symbolNames.count
                && RadialMenuSupport.symbolNames.contains("speaker.wave.2.fill")
                && RadialMenuSupport.symbolNames.contains("square.and.arrow.up"),
               "the radial editor offers a broad, duplicate-free built-in symbol catalog")
        suite.expect(RadialMenuSupport.decode(nil) == starter,
               "a fresh install decodes to the starter wheel")
        suite.expect(RadialMenuSupport.decode(RadialMenuSupport.encode([])) == [],
               "an emptied wheel stays empty instead of reseeding")

        let sampleWheel = [
            RadialMenuItem(kind: .app, name: "  Editor  ", payload: "/Applications/Editor.app"),
            RadialMenuItem(kind: .url, payload: "example.com/page"),
            RadialMenuItem(kind: .shortcut, payload: "control+option+command:49"),
            RadialMenuItem(kind: .submenu, name: "More", children: [
                RadialMenuItem(kind: .media, payload: "playPause"),
                RadialMenuItem(kind: .submenu, children: [RadialMenuItem(kind: .media, payload: "nextTrack")]),
            ]),
        ]
        let cleaned = RadialMenuSupport.sanitized(sampleWheel)
        suite.expect(cleaned.count == 4 && cleaned[0].name == "Editor"
                && cleaned[1].payload == "https://example.com/page",
               "sanitizing trims names and completes bare links")
        suite.expect(cleaned[3].children.count == 1 && cleaned[3].children[0].kind == .media,
               "submenus keep their actions but never nest another submenu")
        suite.expect(RadialMenuSupport.decode(RadialMenuSupport.encode(cleaned)) == cleaned,
               "radial menu items round-trip through persistence")
        let fullSubmenu = [RadialMenuItem(kind: .submenu, name: "Pack", children: (0 ..< 5).map {
            RadialMenuItem(kind: .url, payload: "example.com/\($0)")
        })]
        suite.expect(RadialMenuSupport.decode(RadialMenuSupport.encode(fullSubmenu)).first?.children.count == 5,
               "a submenu keeps every action through persistence, not just two")
        suite.expect(RadialMenuSupport.sanitized([
            RadialMenuItem(kind: .app, payload: ""),
            RadialMenuItem(kind: .url, payload: "not a link"),
            RadialMenuItem(kind: .shortcut, payload: "garbage"),
            RadialMenuItem(kind: .tool, payload: "unknownTool"),
            RadialMenuItem(kind: .windowLayout, payload: "unknownLayout"),
            RadialMenuItem(kind: .media, payload: "unknownKey"),
        ]).isEmpty,
               "slices that cannot run are dropped instead of rendering dead")
        suite.expect(RadialMenuSupport.sanitized((0 ..< 20).map {
            RadialMenuItem(kind: .url, payload: "example.com/\($0)")
        }).count == RadialMenuSupport.maxItemsPerWheel,
               "a wheel never holds more than 12 slices")
        let lossyJSON = """
        [{"kind":"media","payload":"playPause"},{"kind":"teleport","payload":"x"}]
        """
        suite.expect(RadialMenuSupport.decode(Data(lossyJSON.utf8)).count == 1,
               "unknown kinds from newer versions drop just that slice")

        suite.expect(RadialMenuSupport.normalizedURL("https://a.example/x") == "https://a.example/x"
                && RadialMenuSupport.normalizedURL("mailto:someone@example.com") == "mailto:someone@example.com"
                && RadialMenuSupport.normalizedURL("   ") == nil
                && RadialMenuSupport.normalizedURL("two words") == nil,
               "link normalization keeps schemes and rejects non-links")
        suite.expect(RadialMenuSupport.normalizedURL("tel:5551234") == "tel:5551234"
                && RadialMenuSupport.normalizedURL("example.com:8080/x") == "https://example.com:8080/x"
                && RadialMenuSupport.normalizedURL("localhost:3000") == "https://localhost:3000",
               "digit-after-colon means a port only when the prefix looks like a host")
        suite.expect(RadialMenuSupport.needsAccessibility([starter[3]]) == false
                && RadialMenuSupport.needsAccessibility(starter)
                && RadialMenuSupport.needsAccessibility([
                    RadialMenuItem(kind: .windowLayout, payload: WindowLayoutAction.leftThird.rawValue),
                ])
                && RadialMenuSupport.needsAccessibility([
                    RadialMenuItem(kind: .submenu, children: [RadialMenuItem(kind: .shortcut, payload: "command:8")]),
                ]),
               "keyboard and window actions need Accessibility, submenus included")
        let nowPlayingItem = RadialMenuItem(kind: .media, payload: RadialMenuMediaKey.nowPlaying.rawValue)
        suite.expect(!RadialMenuSupport.needsAccessibility([nowPlayingItem])
                && RadialMenuSupport.containsNowPlaying([nowPlayingItem])
                && RadialMenuSupport.containsNowPlaying([
                    RadialMenuItem(kind: .submenu, children: [nowPlayingItem]),
                ]),
               "Now Playing is found inside wheels without claiming a key-posting permission")
        let radialLayout = RadialMenuItem(kind: .windowLayout,
                                          payload: WindowLayoutAction.leftThird.rawValue)
        suite.expect(RadialMenuSupport.sanitized([radialLayout]) == [radialLayout]
                && radialLayout.windowLayoutAction == .leftThird
                && radialLayout.effectiveSymbolName == WindowLayoutAction.leftThird.symbolName
                && WindowLayoutAction.allCases.allSatisfy { !$0.symbolName.isEmpty }
                && RadialMenuSupport.usesWindowLayout([
                    RadialMenuItem(kind: .submenu, children: [radialLayout]),
                ]),
               "window-layout slices keep a valid placement and its automatic icon")
        suite.expect(RadialMenuMediaKey.playPause.auxKeyType == 16
                && RadialMenuMediaKey.previousTrack.auxKeyType == 20
                && RadialMenuMediaKey.nextTrack.auxKeyType == 19
                && RadialMenuMediaKey.nowPlaying.auxKeyType == nil,
               "media slices post the aux codes of the physical keys")
        let nowPlayingInfo: [String: Any] = [
            RadialNowPlayingSupport.titleKey: " Midnight City ",
            RadialNowPlayingSupport.artistKey: "M83",
            RadialNowPlayingSupport.albumKey: "Hurry Up, We're Dreaming",
            RadialNowPlayingSupport.artworkDataKey: Data([1, 2, 3]),
            RadialNowPlayingSupport.playbackRateKey: 1.0,
        ]
        suite.expect(RadialNowPlayingSupport.playbackIsActive(remoteIsPlaying: nil, info: nowPlayingInfo)
                && RadialNowPlayingSupport.playbackIsActive(remoteIsPlaying: true, info: [:])
                && !RadialNowPlayingSupport.playbackIsActive(remoteIsPlaying: false, info: nowPlayingInfo),
               "Now Playing accepts the remote state or a positive playback rate")
        let nowPlayingSnapshot = RadialNowPlayingSupport.snapshot(
            info: nowPlayingInfo,
            isPlaying: true,
            appBundleIdentifier: " com.apple.Music ",
            appPID: 42)
        suite.expect(nowPlayingSnapshot?.title == "Midnight City"
                && nowPlayingSnapshot?.artist == "M83"
                && nowPlayingSnapshot?.album == "Hurry Up, We're Dreaming"
                && nowPlayingSnapshot?.artworkData == Data([1, 2, 3])
                && nowPlayingSnapshot?.appBundleIdentifier == "com.apple.Music"
                && nowPlayingSnapshot?.appPID == 42
                && nowPlayingSnapshot?.radialLabel == "Midnight City\nM83",
               "Now Playing metadata is sanitized into the radial label and floating card")
        suite.expect(RadialNowPlayingSupport.snapshot(info: nowPlayingInfo,
                                                isPlaying: false,
                                                appBundleIdentifier: "com.apple.Music",
                                                appPID: 42) == nil
                && RadialNowPlayingSupport.snapshot(info: [:],
                                                    isPlaying: true,
                                                    appBundleIdentifier: nil,
                                                    appPID: 0) == nil,
               "paused or ownerless metadata degrades to Nothing Playing")
        let adapterLine = Data("""
            {"kMRMediaRemoteNowPlayingInfoTitle":"Midnight City","kMRMediaRemoteNowPlayingInfoArtist":"M83",\
            "kMRMediaRemoteNowPlayingInfoPlaybackRate":1,"artworkBase64":"AQID","pid":42,\
            "displayID":"com.apple.Music","isPlaying":true}
            """.utf8)
        let adapterReply = RadialNowPlayingSupport.adapterReply(from: adapterLine)
        suite.expect(adapterReply?.info[RadialNowPlayingSupport.titleKey] as? String == "Midnight City"
                && adapterReply?.info[RadialNowPlayingSupport.artistKey] as? String == "M83"
                && adapterReply?.info[RadialNowPlayingSupport.artworkDataKey] as? Data == Data([1, 2, 3])
                && (adapterReply?.info[RadialNowPlayingSupport.playbackRateKey] as? NSNumber)?.doubleValue == 1
                && adapterReply?.pid == 42
                && adapterReply?.displayID == "com.apple.Music"
                && adapterReply?.isPlaying == true,
               "the Now Playing adapter line is read back into the MediaRemote keys the snapshot builder takes")
        let adapterPaused = RadialNowPlayingSupport.adapterReply(
            from: Data(#"{"kMRMediaRemoteNowPlayingInfoTitle":"Midnight City","isPlaying":false}"#.utf8))
        suite.expect(adapterPaused?.pid == 0 && adapterPaused?.displayID == nil && adapterPaused?.isPlaying == false
                && RadialNowPlayingSupport.snapshot(
                    info: adapterPaused?.info ?? [:],
                    isPlaying: RadialNowPlayingSupport.playbackIsActive(remoteIsPlaying: adapterPaused?.isPlaying,
                                                                       info: adapterPaused?.info ?? [:]),
                    appBundleIdentifier: adapterPaused?.displayID,
                    appPID: adapterPaused?.pid ?? 0) == nil,
               "a paused adapter reply degrades to Nothing Playing through the same path as before")
        suite.expect(RadialNowPlayingSupport.adapterReply(from: Data(#"{"error":"MRMediaRemoteGetNowPlayingInfo unavailable"}"#.utf8)) == nil
                && RadialNowPlayingSupport.adapterReply(from: Data("[1,2]".utf8)) == nil
                && RadialNowPlayingSupport.adapterReply(from: Data("perl: cannot load".utf8)) == nil
                && RadialNowPlayingSupport.adapterReply(from: Data(#"{"artworkBase64":"***"}"#.utf8))?
                    .info[RadialNowPlayingSupport.artworkDataKey] == nil,
               "an adapter error, a non-object, shell noise or bad base64 never become a snapshot")
        let adapterAfterWarning = RadialNowPlayingSupport.adapterReply(from: Data("""
            perl: warning: Setting locale failed.
            perl: warning: Falling back to the standard locale ("C").
            {"kMRMediaRemoteNowPlayingInfoTitle":"Midnight City","pid":42,"isPlaying":true}

            """.utf8))
        suite.expect(adapterAfterWarning?.info[RadialNowPlayingSupport.titleKey] as? String == "Midnight City"
                && adapterAfterWarning?.pid == 42 && adapterAfterWarning?.isPlaying == true,
               "a perl warning on the shared stderr pipe ahead of the adapter's JSON line still parses")
        let nowPlayingBuildScript = (try? String(contentsOfFile: "build.sh", encoding: .utf8)) ?? ""
        suite.expect(nowPlayingBuildScript.contains("Sources/NowPlayingAdapter/NowPlayingAdapter.swift")
                && nowPlayingBuildScript.contains("Resources/now-playing.pl")
                && nowPlayingBuildScript.contains("Contents/Frameworks/$NOW_PLAYING_ADAPTER"),
               "build.sh compiles the Now Playing adapter and stages the library and its perl loader")
        suite.expect(!RadialMenuTool.shelf.isRunnable(isFeatureAvailable: { _ in true },
                                                boolFor: { _ in false })
                && RadialMenuTool.shelf.isRunnable(isFeatureAvailable: { _ in true },
                                                   boolFor: { $0 == DefaultsKey.shelfEnabled })
                && !RadialMenuTool.shelf.isRunnable(isFeatureAvailable: { _ in false },
                                                    boolFor: { _ in true })
                && RadialMenuTool.cleaningMode.isRunnable(isFeatureAvailable: { _ in true },
                                                          boolFor: { _ in false }),
               "Shelf wheel slices follow the Shelf master switch without affecting on-demand tools")

        // MARK: Radial menu profiles

        let allColors = RadialMenuColor.allCases
        suite.expect(allColors.count == 12
                && Set(allColors.map(\.rawValue)).count == 12
                && allColors.allSatisfy { $0.id == $0.rawValue },
               "twelve distinct radial menu accent colors")
        let enStrings = FeatureStrings.radialMenu(.enUS)
        suite.expect(RadialMenuColor.accent.title(enStrings) == "Accent"
                && RadialMenuColor.blue.title(enStrings) == "Blue"
                && RadialMenuColor.purple.title(enStrings) == "Purple"
                && RadialMenuColor.pink.title(enStrings) == "Pink"
                && RadialMenuColor.red.title(enStrings) == "Red"
                && RadialMenuColor.orange.title(enStrings) == "Orange"
                && RadialMenuColor.yellow.title(enStrings) == "Yellow"
                && RadialMenuColor.green.title(enStrings) == "Green"
                && RadialMenuColor.mint.title(enStrings) == "Mint"
                && RadialMenuColor.cyan.title(enStrings) == "Cyan"
                && RadialMenuColor.indigo.title(enStrings) == "Indigo"
                && RadialMenuColor.graphite.title(enStrings) == "Graphite",
               "radial menu color titles localize properly")

        let allPresets = RadialMenuProfilePreset.allCases
        suite.expect(allPresets.count == 5
                && Set(allPresets.map(\.rawValue)).count == 5
                && allPresets.allSatisfy { $0.id == $0.rawValue },
               "five distinct radial profile presets")

        let customProfile = RadialMenuProfile(
            id: UUID(),
            name: " Media Wheel ",
            color: .purple,
            shortcut: "control+command:49",
            mouseButton: RadialMenuMouseTrigger.back.rawValue,
            items: RadialMenuProfilePreset.media.makeItems()
        )
        suite.expect(customProfile.displayName(enStrings) == " Media Wheel ",
               "profile custom name is displayed")
        let blankNamedProfile = RadialMenuProfile(name: "", color: .accent)
        suite.expect(blankNamedProfile.displayName(enStrings) == enStrings.presetGeneral,
               "blank profile name falls back to General preset title")

        let encodedProfilesData = RadialMenuSupport.encodeProfiles([customProfile])
        let decodedProfiles = RadialMenuSupport.decodeProfiles(encodedProfilesData)
        suite.expect(decodedProfiles.count == 1
                && decodedProfiles[0].id == customProfile.id
                && decodedProfiles[0].name == "Media Wheel"
                && decodedProfiles[0].color == .purple
                && decodedProfiles[0].shortcut == "control+command:49"
                && decodedProfiles[0].mouseButton == RadialMenuMouseTrigger.back.rawValue
                && decodedProfiles[0].items.count == 4,
               "profile encodes and decodes accurately with trimmed name")

        let renamedPresetProfile = RadialMenuProfilePreset.media.createProfile(name: "Renamed")
        let presetRoundTrip = RadialMenuSupport.decodeProfiles(
            RadialMenuSupport.encodeProfiles([renamedPresetProfile]))
        suite.expect(renamedPresetProfile.preset == RadialMenuProfilePreset.media.rawValue
                && presetRoundTrip.first?.preset == RadialMenuProfilePreset.media.rawValue,
               "a wheel keeps the starter set it came from, whatever it is renamed to")
        let profileWithoutPreset = Data("""
        [{"id":"\(UUID().uuidString)","name":"Old Wheel","color":"accent",\
        "shortcut":"","mouseButton":"off","items":[]}]
        """.utf8)
        suite.expect(RadialMenuSupport.decodeProfiles(profileWithoutPreset).first?.preset == nil,
               "a wheel saved before the starter set was recorded decodes without one")

        let dupID = UUID()
        let dups = [
            RadialMenuProfile(id: dupID, name: "First"),
            RadialMenuProfile(id: dupID, name: "Duplicate"),
            RadialMenuProfile(id: UUID(), name: "  Trim Me  ", shortcut: "invalidShortcutFormat"),
        ]
        let sanitizedDups = RadialMenuSupport.sanitizedProfiles(dups)
        suite.expect(sanitizedDups.count == 2
                && sanitizedDups[0].name == "First"
                && sanitizedDups[1].name == "Trim Me"
                && sanitizedDups[1].shortcut.isEmpty,
               "sanitized profiles deduplicate IDs, trim names, and drop invalid shortcuts")

        let emptySanitized = RadialMenuSupport.sanitizedProfiles([])
        suite.expect(emptySanitized.count == 1
                && emptySanitized[0].color == .accent
                && !emptySanitized[0].shortcut.isEmpty
                && emptySanitized[0].items.count == 5,
               "sanitizing empty profile list provides one default starter profile")

        let appOnlyProfile = RadialMenuProfile(
            mouseButton: RadialMenuMouseTrigger.off.rawValue,
            items: [RadialMenuItem(kind: .app, payload: "/Applications/Safari.app")]
        )
        suite.expect(!RadialMenuSupport.needsAccessibility([appOnlyProfile]),
               "app-only profile without mouse button does not need Accessibility")
        let mouseProfile = RadialMenuProfile(
            mouseButton: RadialMenuMouseTrigger.forward.rawValue,
            items: [RadialMenuItem(kind: .app, payload: "/Applications/Safari.app")]
        )
        suite.expect(RadialMenuSupport.needsAccessibility([mouseProfile]),
               "profile with mouse trigger needs Accessibility")
        let shortcutProfile = RadialMenuProfile(
            mouseButton: RadialMenuMouseTrigger.off.rawValue,
            items: [RadialMenuItem(kind: .shortcut, payload: "command:8")]
        )
        suite.expect(RadialMenuSupport.needsAccessibility([shortcutProfile]),
               "profile with keyboard shortcut slice needs Accessibility")

        let profileTestDefaults = UserDefaults(suiteName: "local.valerii.sfera.tests.radialProfiles")!
        profileTestDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.radialProfiles")
        profileTestDefaults.set(true, forKey: AppFeature.radialMenu.availabilityKey)
        profileTestDefaults.set(true, forKey: DefaultsKey.radialMenuEnabled)

        let profileA = RadialMenuProfile(
            name: "Work",
            mouseButton: RadialMenuMouseTrigger.back.rawValue
        )
        let profileB = RadialMenuProfile(
            name: "Fun",
            mouseButton: RadialMenuMouseTrigger.button(4).rawValue
        )
        profileTestDefaults.set(RadialMenuSupport.encodeProfiles([profileA, profileB]), forKey: DefaultsKey.radialMenuProfiles)

        suite.expect(RadialMenuSupport.claimsMouseButton(4, defaults: profileTestDefaults),
               "claims button 4 from profile B")
        suite.expect(!RadialMenuSupport.claimsMouseButton(5, defaults: profileTestDefaults),
               "does not claim unclaimed button 5")

        profileTestDefaults.set(false, forKey: DefaultsKey.radialMenuEnabled)

        // A wheel answers to the combination saved in its own profile, and the
        // role key it migrated from only seeds the first one. Both sides of a
        // collision check have to read the profiles.
        profileTestDefaults.removeObject(forKey: DefaultsKey.radialMenuProfiles)
        suite.expect(RadialMenuSupport.profileShortcuts(defaults: profileTestDefaults) == [.radialMenuDefault],
               "before a profile is saved the wheel answers to the shortcut it migrates from")
        let wheelShortcut = GlobalShortcut(keyCode: Int64(kVK_ANSI_W), modifiers: [.control, .option])
        let workWheel = RadialMenuProfile(name: "Work", shortcut: wheelShortcut.storageValue)
        let spareWheel = RadialMenuProfile(name: "Spare")
        profileTestDefaults.set(RadialMenuSupport.encodeProfiles([workWheel, spareWheel]),
                                forKey: DefaultsKey.radialMenuProfiles)
        let wheelShortcuts = { RadialMenuSupport.profileShortcuts(defaults: profileTestDefaults) }
        suite.expect(wheelShortcuts() == [wheelShortcut],
               "saved wheels answer to their own shortcuts and a wheel without one claims nothing")
        func roleConflict(_ shortcut: GlobalShortcut, radialMenuOn: Bool = true) -> GlobalShortcutRole? {
            GlobalShortcutRole.conflict(for: shortcut, excluding: .keepAwake,
                                        isOn: { radialMenuOn || $0 != DefaultsKey.radialMenuEnabled },
                                        isAvailable: { _ in true },
                                        radialMenuShortcuts: wheelShortcuts)
        }
        suite.expect(roleConflict(wheelShortcut) == .radialMenu,
               "another shortcut row refuses a combination a wheel opens on")
        suite.expect(roleConflict(.radialMenuDefault) == nil,
               "the migration seed stops reserving a combination no wheel uses")
        suite.expect(roleConflict(wheelShortcut, radialMenuOn: false) == nil,
               "a switched-off radial menu reserves none of its wheels")
        suite.expect(RadialMenuSupport.profile(using: wheelShortcut, in: [workWheel, spareWheel],
                                               excluding: spareWheel.id) == workWheel
                && RadialMenuSupport.profile(using: wheelShortcut, in: [workWheel, spareWheel],
                                             excluding: workWheel.id) == nil,
               "a wheel's shortcut is refused on the other wheels and kept on its own")

        // The Keyboard Shortcuts page lists these same combinations for the
        // radial menu. Its old recorder wrote the role key, which only counts
        // until a wheel is saved.
        let seedShortcut = GlobalShortcut(keyCode: Int64(kVK_ANSI_R), modifiers: [.control, .command])
        profileTestDefaults.set(seedShortcut.storageValue, forKey: DefaultsKey.radialMenuShortcut)
        suite.expect(wheelShortcuts() == [wheelShortcut],
               "a role key changed after the wheels were saved leaves their shortcuts as they are")
        profileTestDefaults.removeObject(forKey: DefaultsKey.radialMenuProfiles)
        suite.expect(wheelShortcuts() == [seedShortcut],
               "until a wheel is saved the role key is the shortcut the page lists")
        let shortcutsPageCode = ((try? String(
            contentsOfFile: "Sources/Sfera/UI/Settings/ShortcutsSettings.swift",
            encoding: .utf8)) ?? "")
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        let featureRowsCode = shortcutsPageCode
            .components(separatedBy: "private func featureRows(").dropFirst().first?
            .components(separatedBy: "\n    }\n").first ?? ""
        let radialRowCode = shortcutsPageCode
            .components(separatedBy: "private struct RadialMenuShortcutsRow").dropFirst().first?
            .components(separatedBy: "\n}\n").first ?? ""
        let radialRowComesFirst = featureRowsCode.range(of: "if feature == .radialMenu {").flatMap { radial in
            featureRowsCode.range(of: "roleRow(").map { radial.lowerBound < $0.lowerBound }
        } ?? false
        suite.expect(radialRowComesFirst
                && radialRowCode.contains("RadialMenuSupport.profileShortcuts()")
                && radialRowCode.contains(".manageButton")
                && !radialRowCode.contains("ShortcutRecorderButton"),
               "the Keyboard Shortcuts page shows the wheels' shortcuts and links to their page instead of recording the role key")
        profileTestDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.radialProfiles")

        let testImage = NSImage(size: NSSize(width: 16, height: 16))
        testImage.lockFocus()
        NSColor.red.set()
        NSRect(x: 0, y: 0, width: 16, height: 16).fill()
        testImage.unlockFocus()
        let samplePNG = RadialMenuFaviconFetcher.scaledPNGData(from: testImage, targetSize: 32)
        suite.expect(samplePNG != nil && (samplePNG?.count ?? 0) > 0, "scaledPNGData produces valid PNG")
        suite.expect(samplePNG.map { RadialMenuFaviconFetcher.sourceDimensionsAreSafe($0) } == true
               && !RadialMenuFaviconFetcher.sourceDimensionsAreSafe(Data("not an image".utf8)),
               "favicon decoding accepts bounded images and rejects invalid payloads")

        // The event taps read the cheap answer on every side-button event, so
        // it has to agree with the full decode, custom icons and all.
        let iconProfile = RadialMenuProfile(
            name: "Icons",
            mouseButton: RadialMenuMouseTrigger.button(6).rawValue,
            items: [RadialMenuItem(kind: .app,
                                   payload: "/Applications/Safari.app",
                                   customIconData: samplePNG)]
        )
        let iconProfilesData = RadialMenuSupport.encodeProfiles([iconProfile, profileA])
        let fullyDecodedButtons = RadialMenuSupport.decodeProfiles(iconProfilesData)
            .compactMap { RadialMenuMouseTrigger.sanitized($0.mouseButton).buttonNumber }

        let legacyButtonDefaults = UserDefaults(suiteName: "local.valerii.sfera.tests.radialLegacyButton")!
        legacyButtonDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.radialLegacyButton")
        legacyButtonDefaults.set(RadialMenuMouseTrigger.forward.rawValue,
                                 forKey: DefaultsKey.radialMenuMouseButton)
        legacyButtonDefaults.removePersistentDomain(forName: "local.valerii.sfera.tests.radialLegacyButton")

        var reorderItems = [
            RadialMenuItem(kind: .app, name: "A"),
            RadialMenuItem(kind: .app, name: "B"),
            RadialMenuItem(kind: .app, name: "C"),
        ]
        let itemToMove = reorderItems[0]
        let targetItem = reorderItems[2]
        if let from = reorderItems.firstIndex(where: { $0.id == itemToMove.id }),
           let to = reorderItems.firstIndex(where: { $0.id == targetItem.id }) {
            reorderItems.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
        suite.expect(reorderItems.map(\.name) == ["B", "C", "A"],
               "radial items can be reordered correctly by drag target")

        var swapItems = [
            RadialMenuItem(kind: .app, name: "A"),
            RadialMenuItem(kind: .app, name: "B"),
            RadialMenuItem(kind: .app, name: "C"),
            RadialMenuItem(kind: .app, name: "D"),
        ]
        let firstToSwap = swapItems[0]
        let secondToSwap = swapItems[2]
        if let from = swapItems.firstIndex(where: { $0.id == firstToSwap.id }),
           let to = swapItems.firstIndex(where: { $0.id == secondToSwap.id }) {
            swapItems.swapAt(from, to)
        }
        suite.expect(swapItems.map(\.name) == ["C", "B", "A", "D"],
               "radial items can be swapped directly without displacing intermediate items")

        // The cheap read and the full decode can disagree on a corrupt blob,
        // so only one of them may decide whether the click is passed on: once
        // the button is claimed, nothing past that point hands an event back,
        // or the down and the up split.
        let radialServiceCode = ((try? String(
            contentsOfFile: "Sources/Sfera/Services/RadialMenu/RadialMenuService.swift",
            encoding: .utf8)) ?? "")
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        let radialClaimedClick = radialServiceCode
            .components(separatedBy: "if type == .otherMouseDown {")
            .dropFirst().first?
            .components(separatedBy: "private func hotkeyPressed").first ?? ""
        suite.expect(!radialClaimedClick.isEmpty && !radialClaimedClick.contains("passUnretained"),
               "a claimed side button keeps both halves of its click whatever the full decode says")
        suite.expect(RadialMenuSupport.sessionMoveMask.contains(.mouseMoved)
                && RadialMenuSupport.sessionMoveMask.contains(.leftMouseDragged)
                && RadialMenuSupport.sessionMoveMask.contains(.otherMouseDragged),
               "radial menu highlighting follows plain moves and held left or extra mouse buttons")

        // The tap is the only thing that ends a button-held wheel, so handing
        // it back on resign has to end the session too; a wheel left open
        // across the switch would come back in hold phase with no release
        // coming for it.
        let radialSessionResign = radialServiceCode
            .components(separatedBy: "SessionActivity.shared.onChange")
            .dropFirst().first?
            .components(separatedBy: "var sessionActive").first ?? ""
        suite.expect(radialSessionResign.contains("endSession()"),
               "the radial menu ends its session when the mouse tap is handed back on resign")
        suite.expect(RadialMenuFaviconFetcher.faviconURL(
            for: "https://example.com:8443/path?q=1#part")?.absoluteString
                == "https://example.com:8443/favicon.ico"
               && RadialMenuFaviconFetcher.faviconURL(for: "not a url") == nil,
               "favicon download stays on the website origin and preserves its port")

        let itemWithFavicon = RadialMenuItem(kind: .url, name: "Site", payload: "https://example.com", customIconData: samplePNG)
        let encodedFaviconData = RadialMenuSupport.encode([itemWithFavicon])
        let decodedFaviconItem = RadialMenuSupport.decode(encodedFaviconData).first
        suite.expect(decodedFaviconItem?.customIconData == samplePNG,
               "customIconData survives encode and decode")

        let oversizedData = Data(repeating: 0xFF, count: 70_000)
        let itemWithOversizedIcon = RadialMenuItem(kind: .url, name: "Site", payload: "https://example.com", customIconData: oversizedData)
        let sanitizedOversized = RadialMenuSupport.sanitized([itemWithOversizedIcon]).first
        suite.expect(sanitizedOversized?.customIconData == nil,
               "sanitized drops oversized customIconData")

        let invalidImageData = Data([0x00, 0x01, 0x02, 0x03])
        let itemWithInvalidIcon = RadialMenuItem(kind: .url, name: "Site", payload: "https://example.com", customIconData: invalidImageData)
        let sanitizedInvalid = RadialMenuSupport.sanitized([itemWithInvalidIcon]).first
        suite.expect(sanitizedInvalid?.customIconData == nil,
               "sanitized drops corrupted customIconData that cannot form an NSImage")

        // MARK: Dock click with AX-blind apps (issue #200)

        suite.expect(DockClickSupport.effectiveHasUnminimized(unminimizedCount: 2,
                                                        minimizedCount: 0,
                                                        windowServerSeesWindows: false),
               "AX-visible windows count as always")
        suite.expect(DockClickSupport.effectiveHasUnminimized(unminimizedCount: 0,
                                                        minimizedCount: 0,
                                                        windowServerSeesWindows: true),
               "an AX-blind app with on-screen windows still minimizes")
        suite.expect(!DockClickSupport.effectiveHasUnminimized(unminimizedCount: 0,
                                                         minimizedCount: 3,
                                                         windowServerSeesWindows: true),
               "minimized-only apps keep the restore path")
        suite.expect(!DockClickSupport.effectiveHasUnminimized(unminimizedCount: 0,
                                                         minimizedCount: 0,
                                                         windowServerSeesWindows: false),
               "a truly windowless app passes the click through")
        suite.expect(!DockClickSupport.isDragMovement(from: CGPoint(x: 100, y: 100),
                                                to: CGPoint(x: 103, y: 103)),
               "click jitter stays a click")
        suite.expect(!DockClickSupport.isDragMovement(from: CGPoint(x: 100, y: 100),
                                                to: CGPoint(x: 106, y: 100)),
               "movement at the slop boundary still counts as a click")
        suite.expect(DockClickSupport.isDragMovement(from: CGPoint(x: 100, y: 100),
                                               to: CGPoint(x: 105, y: 105)),
               "a real drag crosses the slop and hands the press to the Dock")
        suite.expect(DockClickSupport.isDragMovement(from: CGPoint(x: 100, y: 100),
                                               to: CGPoint(x: 100, y: 93)),
               "vertical pulls count as drags too")

        // MARK: Dock click restore order (issue #357)

        // The AX array order is deliberately unhelpful in these cases: the
        // captured WindowServer stacking is what has to decide the outcome.
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 20], frontToBack: [10, 20]) == [1, 0],
               "the window that was frontmost is restored last so it lands on top")
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 20], frontToBack: [20, 10]) == [0, 1],
               "the batch follows the captured stacking, not the order it arrived in")
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 20, 30], frontToBack: [20, 30, 10]) == [0, 2, 1],
               "a three window batch rebuilds the captured stacking bottom up")
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 20, 10, 20], frontToBack: [10, 20]) == [1, 0],
               "the same window captured twice is restored once, in its captured slot")
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 40], frontToBack: [10, 20]) == [1, 0],
               "a window missing from the capture counts as rearmost and restores first")
        suite.expect(DockClickSupport.restoreSequence(ids: [10], frontToBack: [10]) == [0],
               "a single window restores as itself")
        suite.expect(DockClickSupport.restoreSequence(ids: [], frontToBack: []).isEmpty,
               "an empty batch stays empty")
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 20, 30],
                                                frontToBack: [],
                                                preferredFront: 20) == [0, 2, 1],
               "with no capture the app's main window is moved to the end")
        suite.expect(DockClickSupport.restoreSequence(ids: [10, 20], frontToBack: [], preferredFront: nil) == [0, 1],
               "with nothing to go on the batch keeps the order it arrived in")
        suite.expect(DockClickSupport.restoreSequence(ids: [nil, nil], frontToBack: []) == [0, 1],
               "unresolvable windows are never deduped away")

        // MARK: Dock tiles for apps that run as several processes

        func pid(of tile: String, in pairings: [DockTilePairing<String>]) -> pid_t? {
            pairings.first { $0.tile == tile }?.pid
        }
        // Listed newest first on purpose: the workspace's own order is what used
        // to decide this, and it must not.
        let twoInstances = [DockAppInstance(pid: 9123, launchTime: 200),
                            DockAppInstance(pid: 8566, launchTime: 100)]
        let firstLook = DockClickSupport.pairTiles(["left", "right"], instances: twoInstances, previous: [])
        suite.expect(pid(of: "left", in: firstLook) == 8566,
                     "on a first look the first tile means the oldest instance, not the first one listed")
        suite.expect(pid(of: "right", in: firstLook) == 9123,
                     "on a first look the second tile means the next instance by launch time")
        suite.expect(DockClickSupport.pairTiles(["only"], instances: [DockAppInstance(pid: 42, launchTime: 1)],
                                                previous: []) == [DockTilePairing(tile: "only", pid: 42, launchTime: 1)],
                     "an ordinary single process app pairs its one tile with itself")
        suite.expect(DockClickSupport.pairTiles(["left"], instances: [], previous: []).isEmpty,
                     "a tile whose app is not running pairs with nothing")

        // A dragged tile comes back as a new element; the one that stayed put
        // keeps its element. The Dock keeps both bound to their processes.
        let afterDrag = DockClickSupport.pairTiles(["dragged", "left"], instances: twoInstances,
                                                   previous: firstLook)
        suite.expect(pid(of: "left", in: afterDrag) == 8566,
                     "a tile that stayed put keeps its process after another tile moves past it")
        suite.expect(pid(of: "dragged", in: afterDrag) == 9123,
                     "a dragged tile, back as a new element, keeps the process whose tile went away")

        let afterQuit = DockClickSupport.pairTiles(["left", "right"],
                                                   instances: [DockAppInstance(pid: 8566, launchTime: 100),
                                                               DockAppInstance(pid: 7001, launchTime: 300)],
                                                   previous: firstLook)
        suite.expect(pid(of: "left", in: afterQuit) == 8566 && pid(of: "right", in: afterQuit) == 7001,
                     "a tile whose process quit goes to the instance that has no tile yet")
        suite.expect(pid(of: "right", in: DockClickSupport.pairTiles(
                        ["left", "right"], instances: [DockAppInstance(pid: 8566, launchTime: 100)],
                        previous: firstLook)) == nil,
                     "a tile with no instance left to take stays unpaired, so the click goes to the Dock")

        // The system hands a pid to a new process once the old one is gone. A
        // remembered pairing only holds for the process it was made with.
        let reusedPID = DockClickSupport.pairTiles(
            ["pinned", "extra"],
            instances: [DockAppInstance(pid: 300, launchTime: 500),
                        DockAppInstance(pid: 100, launchTime: 900)],
            previous: [DockTilePairing(tile: "pinned", pid: 100, launchTime: 100)])
        suite.expect(pid(of: "pinned", in: reusedPID) == 300 && pid(of: "extra", in: reusedPID) == 100,
                     "a tile paired with a process that quit does not pass to a new one reusing its pid")

        // A partial read cannot tell a missed tile from one that went away.
        let partialRead = DockClickSupport.pairTiles(["left", "new"], instances: twoInstances + [
            DockAppInstance(pid: 7001, launchTime: 300)], previous: firstLook, complete: false)
        suite.expect(pid(of: "left", in: partialRead) == 8566,
                     "a partial read keeps a pairing that still holds")
        suite.expect(pid(of: "new", in: partialRead) == nil,
                     "a partial read pairs no new tile, so it cannot take the process of a tile it missed")

        // While an instance launches or quits, its tile and its process come
        // and go at different moments, and an order taken then would be
        // remembered wrong.
        let threeInstances = [DockAppInstance(pid: 30, launchTime: 300),
                              DockAppInstance(pid: 10, launchTime: 100),
                              DockAppInstance(pid: 20, launchTime: 200)]
        let twoTiles = DockClickSupport.pairTiles(["left", "right"], instances: threeInstances, previous: [])
        suite.expect(pid(of: "left", in: twoTiles) == nil && pid(of: "right", in: twoTiles) == nil,
                     "an instance whose tile has not appeared yet stops tiles pairing by order")
        let quitting = DockClickSupport.pairTiles(["a", "b", "c"],
                                                  instances: [DockAppInstance(pid: 20, launchTime: 200),
                                                              DockAppInstance(pid: 30, launchTime: 300)],
                                                  previous: [])
        suite.expect(quitting.isEmpty,
                     "a tile still showing an instance that just quit stops tiles pairing by order")
        let keptWhileQuitting = DockClickSupport.pairTiles(["left", "right", "late"], instances: twoInstances,
                                                           previous: firstLook)
        suite.expect(pid(of: "left", in: keptWhileQuitting) == 8566 && pid(of: "late", in: keptWhileQuitting) == nil,
                     "pairings that still hold keep working while the counts differ")
        suite.expect(!DockClickSupport.canPairByOrder(tileCount: 3, instanceCount: 2, complete: true)
                        && !DockClickSupport.canPairByOrder(tileCount: 2, instanceCount: 2, complete: false)
                        && DockClickSupport.canPairByOrder(tileCount: 2, instanceCount: 2, complete: true),
                     "only a whole read with as many running tiles as instances is remembered")

        suite.expect(pid(of: "middle", in: DockClickSupport.pairTiles(
                        ["left", "middle", "right"],
                        instances: [DockAppInstance(pid: 300, launchTime: 100),
                                    DockAppInstance(pid: 100, launchTime: 100),
                                    DockAppInstance(pid: 200, launchTime: 100)],
                        previous: [])) == 200,
                     "instances sharing a launch time keep a stable order by pid")
        suite.expect(pid(of: "left", in: DockClickSupport.pairTiles(
                        ["left", "right"],
                        instances: [DockAppInstance(pid: 700, launchTime: 50),
                                    DockAppInstance(pid: 600, launchTime: nil)],
                        previous: [])) == 600,
                     "an instance with no launch time sorts oldest and keeps the first tile")
        suite.expect(pid(of: "right", in: DockClickSupport.pairTiles(
                        ["left", "right"],
                        instances: [DockAppInstance(pid: 700, launchTime: nil),
                                    DockAppInstance(pid: 600, launchTime: nil)],
                        previous: [])) == 700,
                     "with no launch times at all pid order stands in for launch order")

        // An instance started by running its executable directly has no
        // launch date; its process start time keeps it in its real place.
        let openedEarlier = DockClickSupport.launchTime(
            processStartMicroseconds: nil, launchDate: Date(timeIntervalSince1970: 1_700_000_000))
        let startedDirectlyLater = DockClickSupport.launchTime(
            processStartMicroseconds: 1_700_000_060_000_000, launchDate: nil)
        suite.expect(pid(of: "left", in: DockClickSupport.pairTiles(
                        ["left", "right"],
                        instances: [DockAppInstance(pid: 2, launchTime: startedDirectlyLater),
                                    DockAppInstance(pid: 1, launchTime: openedEarlier)],
                        previous: [])) == 1,
                     "a newer instance started without Launch Services does not take the first tile")
        suite.expect(DockClickSupport.launchTime(
                        processStartMicroseconds: 1_700_000_000_500_000,
                        launchDate: Date(timeIntervalSince1970: 1_800_000_000))
                        == Date(timeIntervalSince1970: 1_700_000_000.5).timeIntervalSinceReferenceDate,
                     "the process start time wins over the launch date and keeps its microseconds")
        suite.expect(DockClickSupport.launchTime(processStartMicroseconds: nil, launchDate: nil) == nil,
                     "an instance with neither time stays unknown")

        // A tile kept in the Dock after its instance quit stays next to the
        // tile of the instance left, reading not running.
        var otherTilesRead = false
        let runningTile = DockClickSupport.soleInstanceIsBehindTile(
            tileReadsRunning: true, anotherTileReadsRunning: { otherTilesRead = true; return true })
        suite.expect(runningTile && !otherTilesRead,
                     "a tile that reads running stands for the one instance, with no read of the other tiles")
        suite.expect(!DockClickSupport.soleInstanceIsBehindTile(tileReadsRunning: false,
                                                                anotherTileReadsRunning: { true }),
                     "a tile kept after its instance quit leaves the instance left to that instance's tile")
        suite.expect(DockClickSupport.soleInstanceIsBehindTile(tileReadsRunning: false,
                                                               anotherTileReadsRunning: { false }),
                     "a tile that reads not running keeps the one instance while no other tile reads running")

        // MARK: Quick toggles

        suite.expect(Defaults.sanitizedDiskExclusionList(["  Backup  ", "backup", "", "  ", "Photos", "PHOTOS"])
                == ["Backup", "Photos"],
               "sanitized disk exclusion list trims and deduplicates case-insensitively")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.diskEjectExcludedVolumes] is [String],
               "disk eject exclusions are registered as an empty string array")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.diskEjectExcludedVolumes),
               "disk eject exclusions travel in backups")

        // MARK: A sleeping clock
        for shareService in ["Sources/Sfera/Services/QuickTools/ScreenshotShareService.swift",
                             "Sources/Sfera/Services/Recorder/RecordingShareService.swift"] {
            let shareCode = ((try? String(contentsOfFile: shareService, encoding: .utf8)) ?? "")
                .components(separatedBy: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                .joined(separator: "\n")
            suite.expect(shareCode.contains("NSWorkspace.didWakeNotification"),
                   "\(shareService) recomputes share link expiry on wake, which its sleeping clock missed")
        }

    }
}
