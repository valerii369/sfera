// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// Folder looks go on and come off without touching what is in the folders,
/// and the island's one list keeps its bar and its sections together.
enum IconStudioTests {
    static func run(_ suite: TestSuite) {
        MainActor.assumeIsolated {
            looks(suite)
            folders(suite)
            sections(suite)
        }
    }

    @MainActor private static func looks(_ suite: TestSuite) {
        suite.expect(FolderArt.looks.allSatisfy { FolderArt.Look(id: $0.id) == $0 } && Set(FolderArt.looks.map(\.id)).count == 12,
                     "every folder look is found again by its id")
        suite.expect(FolderArt.Look(id: "matte") == nil && FolderArt.Look(id: "wood.plain") == nil, "an unknown look is no look")
        for id in ["classic", "soft.strong", "own:Моя"] {
            suite.expect(IconStudio.Choice(id: id)?.id == id, "the choice \(id) is found again by its id")
        }
        // A blue folder and the grey one of tinted icons end up equally black.
        for colour in [NSColor(red: 0.42, green: 0.80, blue: 0.96, alpha: 1), NSColor(white: 0.62, alpha: 1)] {
            let drawn = FolderArt.draw(FolderArt.Look(.soft, .strong), from: folder(colour))
            let rep = drawn.map { NSBitmapImageRep(cgImage: $0) }
            let middle = rep?.colorAt(x: 512, y: 640)
            suite.expect(rep?.pixelsWide == 1024 && (middle?.brightnessComponent ?? 1) < 0.25 && (middle?.alphaComponent ?? 0) > 0.99,
                         "a folder of any colour is drawn black")
        }
        suite.expect(FolderArt.draw(FolderArt.Look(.matte, .plain), from: NSImage(size: NSSize(width: 64, height: 64), flipped: false) { _ in true }) == nil,
                     "a picture with no folder in it draws nothing")
        let apps = ["Google Chrome", "zoom.us", "Telegram", "Telegram Lite", "ChatGPT"].map { URL(fileURLWithPath: "/Applications/\($0).app") }
        suite.expect(IconStudio.match("Chrome", in: apps)?.lastPathComponent == "Google Chrome.app"
                     && IconStudio.match("Zoom", in: apps)?.lastPathComponent == "zoom.us.app"
                     && IconStudio.match("Telegram", in: apps)?.lastPathComponent == "Telegram.app"
                     && IconStudio.match("Chat", in: apps) == nil,
                     "a picture finds its program by the whole name first, then by a word of it")
        suite.expect(!IconStudio.isChangeable(URL(fileURLWithPath: "/System/Applications/Mail.app")), "a program of macOS is left alone")
    }

    /// Two walls and a flap a little lighter, as the system draws them.
    private static func folder(_ colour: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 1024, height: 1024), flipped: true) { _ in
            colour.blended(withFraction: 0.25, of: .black)?.setFill()
            NSBezierPath(roundedRect: NSRect(x: 43, y: 135, width: 938, height: 700), xRadius: 60, yRadius: 60).fill()
            NSGradient(starting: colour, ending: colour.blended(withFraction: 0.15, of: .black) ?? colour)?
                .draw(in: NSBezierPath(roundedRect: NSRect(x: 43, y: 269, width: 938, height: 620), xRadius: 60, yRadius: 60), angle: 90)
            return true
        }
    }

    @MainActor private static func folders(_ suite: TestSuite) {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("sfera-icons-\(UUID().uuidString)", isDirectory: true)
        let name = "local.valerii.sfera.tests.icons.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else { return suite.expect(false, "test settings open") }
        defer { try? files.removeItem(at: root); defaults.removePersistentDomain(forName: name) }
        let desk = root.appendingPathComponent("Desk", isDirectory: true)
        for folder in ["Plain", "Dressed/Deep", "Tool.app"] {
            try? files.createDirectory(at: desk.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try? Data("text".utf8).write(to: desk.appendingPathComponent("Plain/note.txt"))
        let plain = desk.appendingPathComponent("Plain"), dressed = desk.appendingPathComponent("Dressed")
        let red = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        NSWorkspace.shared.setIcon(red, forFile: dressed.path, options: [])
        func hasIcon(_ url: URL) -> Bool { files.fileExists(atPath: url.appendingPathComponent("Icon\r").path) }
        func middle(_ url: URL) -> NSColor? {
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            var frame = NSRect(x: 0, y: 0, width: 64, height: 64)
            return icon.cgImage(forProposedRect: &frame, context: nil, hints: nil).map { NSBitmapImageRep(cgImage: $0) }
                .flatMap { $0.colorAt(x: $0.pixelsWide / 2, y: $0.pixelsHigh * 5 / 8)?.usingColorSpace(.deviceRGB) }
        }

        let studio = IconStudio(defaults: defaults, home: root.appendingPathComponent("Store"), places: [desk])
        suite.expect(studio.chosen == .look(FolderArt.standard) && studio.applied == nil, "the default look is offered, and nothing wears it yet")
        suite.expect(Set(studio.folders(in: desk).map(\.lastPathComponent)) == ["Plain", "Dressed"], "programs and deeper folders are left alone")
        studio.addOwn({ let url = root.appendingPathComponent("Green.png")
            let green = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { NSColor.green.setFill(); $0.fill(); return true }
            try? green.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])?.write(to: url)
            return url }())
        suite.expect(studio.chosen == .own("Green") && !hasIcon(plain), "a look only chosen changes nothing")
        wait { await studio.apply() }
        suite.expect(hasIcon(plain) && (middle(plain)?.greenComponent ?? 0) > 0.8 && (middle(dressed)?.greenComponent ?? 0) > 0.8 && studio.refused == 0,
                     "the look goes on every folder of the place")
        suite.expect((try? String(contentsOf: plain.appendingPathComponent("note.txt"), encoding: .utf8)) == "text"
                     && !hasIcon(dressed.appendingPathComponent("Deep")) && !hasIcon(desk.appendingPathComponent("Tool.app")),
                     "what is in the folders stays as it was")
        // One look in place of another: the new one shows, and the folder keeps its date.
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        try? files.setAttributes([.modificationDate: day], ofItemAtPath: plain.path)
        studio.chosen = .look(FolderArt.standard)
        wait { await studio.apply() }
        suite.expect(hasIcon(plain) && (middle(plain)?.greenComponent ?? 1) < 0.4 && (middle(dressed)?.greenComponent ?? 1) < 0.4 && studio.refused == 0,
                     "a second look replaces the first")
        let kept = (try? files.attributesOfItem(atPath: plain.path)[.modificationDate]) as? Date
        suite.expect(abs((kept ?? .distantPast).timeIntervalSince(day)) < 1, "a folder keeps its date when its look changes")
        studio.chosen = .classic
        wait { await studio.apply() }
        suite.expect(!hasIcon(plain) && !hasIcon(dressed), "the standard folder takes every look off")
        wait { await studio.undo() }
        suite.expect(!hasIcon(plain) && hasIcon(dressed) && (middle(dressed)?.redComponent ?? 0) > 0.8 && !studio.canUndo,
                     "putting back gives each folder the icon it had before the first change")
        studio.chosen = .own("Green")
        wait { await studio.apply() }
        let renamed = desk.appendingPathComponent("Renamed")
        try? files.moveItem(at: dressed, to: renamed)
        try? files.removeItem(at: plain)
        wait { await studio.apply() }
        wait { await studio.undo() }
        suite.expect((middle(renamed)?.redComponent ?? 0) > 0.8 && (middle(renamed)?.greenComponent ?? 1) < 0.3 && !studio.canUndo,
                     "a renamed folder gets its own icon back, and one thrown away is forgotten")
    }

    @MainActor private static func wait(_ work: @escaping @MainActor () async -> Void) {
        var done = false
        Task { @MainActor in await work(); done = true }
        let limit = Date().addingTimeInterval(20)
        while !done, Date() < limit { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02)) }
    }

    @MainActor private static func sections(_ suite: TestSuite) {
        let name = "local.valerii.sfera.tests.sections.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else { return suite.expect(false, "test settings open") }
        defer { defaults.removePersistentDomain(forName: name) }
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        for key in [DefaultsKey.notchTimerEnabled, DefaultsKey.notchCalendarEnabled] { defaults.set(true, forKey: key) }
        defaults.set("notifications,captures", forKey: DefaultsKey.notchHiddenModules)
        defaults.set("timer,controls,music", forKey: DefaultsKey.notchBarItems)
        let timer = NotchQuickAction.module(.timer), microphone = NotchQuickAction.control(.microphone)
        NotchSectionBar.set(timer, on: false, in: defaults)
        suite.expect(!NotchSectionBar.actions(in: defaults).contains(timer) && !NotchSupport.modules(in: defaults).contains(.timer)
                     && NotchSectionBar.left(in: defaults).contains(.timer), "a section switched off leaves the bar and the island")
        NotchSectionBar.set(microphone, on: true, in: defaults)
        NotchSectionBar.set(timer, on: true, in: defaults)
        suite.expect(NotchSectionBar.actions(in: defaults) == [.module(.controls), .module(.music), microphone, timer]
                     && NotchSupport.modules(in: defaults).contains(.timer), "a section switched on comes back at the end")
        suite.expect(Array(NotchSupport.modules(in: defaults).prefix(3)) == [.controls, .music, .timer], "the island follows the bar's order")
        for action in [NotchQuickAction.module(.controls), .module(.music), microphone, timer] { NotchSectionBar.set(action, on: false, in: defaults) }
        suite.expect(NotchSectionBar.actions(in: defaults) == [timer], "the last one stays")
        defaults.set("controls,files,music,timer", forKey: DefaultsKey.notchBarItems)
        defaults.set("notifications,captures", forKey: DefaultsKey.notchHiddenModules)
        defaults.set(false, forKey: AppFeature.shelf.availabilityKey)
        NotchSectionBar.move(timer, to: .module(.controls), in: defaults)
        NotchSectionBar.set(microphone, on: true, in: defaults)
        defaults.set(true, forKey: AppFeature.shelf.availabilityKey)
        suite.expect(NotchSectionBar.actions(in: defaults) == [timer, .module(.controls), .module(.files), .module(.music), microphone],
                     "a section whose feature is off keeps its place while the others change")
    }
}
