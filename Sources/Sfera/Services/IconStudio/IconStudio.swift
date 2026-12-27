// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import Combine
import CryptoKit

/// Folder and program icons: the looks, where they go, and the way back.
/// Nothing changes until a look is applied; what stood there before is kept.
@MainActor
final class IconStudio: ObservableObject {
    static let shared = IconStudio()

    /// What a folder can wear.
    enum Choice: Hashable, Identifiable {
        case classic, look(FolderArt.Look), own(String)

        var id: String {
            switch self {
            case .classic: return "classic"
            case .look(let look): return look.id
            case .own(let name): return "own:" + name
            }
        }

        init?(id: String) {
            if id == "classic" { self = .classic }
            else if id.hasPrefix("own:") { self = .own(String(id.dropFirst(4))) }
            else if let look = FolderArt.Look(id: id) { self = .look(look) }
            else { return nil }
        }
    }

    struct Program: Identifiable, Equatable {
        let id: String
        let name: String
        let url: URL
        var isOn: Bool
    }

    @Published private(set) var pictures: [String: NSImage] = [:]
    @Published private(set) var own: [String] = []
    @Published private(set) var places: [URL] = []
    @Published private(set) var counts: [URL: Int] = [:]
    @Published private(set) var programs: [Program] = []
    @Published private(set) var working = false
    @Published private(set) var canUndo = false
    /// Folders macOS would not let the app change.
    @Published private(set) var refused = 0
    /// macOS keeps programs from being changed until it is allowed.
    @Published private(set) var needsPermission = false
    @Published var chosen: Choice?
    @Published var keepsNew = false {
        didSet {
            guard keepsNew != oldValue else { return }
            defaults.set(keepsNew, forKey: DefaultsKey.folderIconKeepsNew)
            watch()
        }
    }

    private let defaults: UserDefaults
    private let files = FileManager.default
    private let home: URL
    private var watchers: [DispatchSourceFileSystemObject] = []
    private var pending: Task<Void, Never>?
    private var launches: NSObjectProtocol?
    /// The look the folders wear now, once one was applied.
    @Published private(set) var applied: Choice?

    init(defaults: UserDefaults = .standard, home: URL? = nil, places: [URL]? = nil) {
        self.defaults = defaults
        self.home = home ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory).appendingPathComponent(AppDataFolder.name + "/Значки", isDirectory: true)
        let stored = (defaults.stringArray(forKey: DefaultsKey.folderIconPlaces) ?? []).map { URL(fileURLWithPath: $0, isDirectory: true) }
        self.places = places ?? (stored.isEmpty ? files.urls(for: .desktopDirectory, in: .userDomainMask) : stored)
        applied = defaults.string(forKey: DefaultsKey.folderIconLook).flatMap(Choice.init(id:))
        chosen = applied ?? .look(FolderArt.standard)
        keepsNew = defaults.bool(forKey: DefaultsKey.folderIconKeepsNew)
        canUndo = !ledger.isEmpty
    }

    /// At the app's start: new folders keep getting the look, and a program
    /// that lost its icon in an update gets it back.
    func start() {
        watch()
        guard launches == nil, !programsOn.isEmpty else { return }
        restorePrograms()
        launches = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restorePrograms() }
            }
    }

    // MARK: Pictures

    private var ownFolder: URL { home.appendingPathComponent("Папки", isDirectory: true) }
    private var programFolder: URL { home.appendingPathComponent("Программы", isDirectory: true) }
    private var earlierFolder: URL { home.appendingPathComponent("Прежние", isDirectory: true) }

    /// The folder macOS shows by itself.
    private lazy var systemFolder: NSImage = {
        let icon = NSWorkspace.shared.icon(for: .folder)
        icon.size = NSSize(width: 1024, height: 1024)
        return icon
    }()

    func loadPictures() {
        own = images(in: ownFolder).map { $0.deletingPathExtension().lastPathComponent }
        if pictures["classic"] == nil { pictures["classic"] = systemFolder }
        for name in own where pictures["own:" + name] == nil {
            pictures["own:" + name] = NSImage(contentsOf: ownFolder.appendingPathComponent(name + ".png"))
        }
        let folder = systemFolder
        let missing = FolderArt.looks.filter { pictures[$0.id] == nil }
        guard !missing.isEmpty else { return }
        Task.detached(priority: .userInitiated) {
            for look in missing {
                guard let drawn = FolderArt.draw(look, from: folder) else { continue }
                let image = NSImage(cgImage: drawn, size: NSSize(width: 512, height: 512))
                await MainActor.run { self.pictures[look.id] = image }
            }
        }
    }

    private func images(in folder: URL) -> [URL] {
        ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
            .filter { ["png", "icns", "tiff", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// A square PNG of any picture, so what is kept is always the same kind.
    private func save(_ image: NSImage, to url: URL) -> Bool {
        let side = 1024
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep), image.size.width > 0, image.size.height > 0 else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        let scale = CGFloat(side) / max(image.size.width, image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        image.draw(in: NSRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2, width: size.width, height: size.height))
        NSGraphicsContext.restoreGraphicsState()
        try? files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    func addOwn(_ url: URL) {
        guard let image = NSImage(contentsOf: url) else { return }
        let base = url.deletingPathExtension().lastPathComponent
        var name = base, n = 2
        while files.fileExists(atPath: ownFolder.appendingPathComponent(name + ".png").path) { name = "\(base) \(n)"; n += 1 }
        guard save(image, to: ownFolder.appendingPathComponent(name + ".png")) else { return }
        loadPictures()
        chosen = .own(name)
    }

    func removeOwn(_ name: String) {
        try? files.trashItem(at: ownFolder.appendingPathComponent(name + ".png"), resultingItemURL: nil)
        pictures["own:" + name] = nil
        if chosen == .own(name) { chosen = applied == .own(name) ? .look(FolderArt.standard) : applied }
        loadPictures()
    }

    // MARK: Folders

    func addPlace(_ url: URL) {
        guard !places.contains(url.standardizedFileURL) else { return }
        places.append(url.standardizedFileURL)
        savePlaces()
    }

    func removePlace(_ url: URL) {
        guard places.count > 1 else { return }
        places.removeAll { $0 == url }
        savePlaces()
    }

    private func savePlaces() {
        defaults.set(places.map(\.path), forKey: DefaultsKey.folderIconPlaces)
        count()
        watch()
    }

    func count() { for place in places { counts[place] = folders(in: place).count } }

    /// The plain folders right inside a place. Programs and other packages,
    /// links and hidden folders are left alone.
    func folders(in place: URL) -> [URL] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isHiddenKey]
        return ((try? files.contentsOfDirectory(at: place, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? [])
            .filter {
                guard let v = try? $0.resourceValues(forKeys: keys) else { return false }
                return v.isDirectory == true && v.isPackage != true && v.isSymbolicLink != true && v.isHidden != true
            }
    }

    private func hasIcon(_ url: URL) -> Bool { files.fileExists(atPath: url.appendingPathComponent("Icon\r").path) }

    /// Path → the file with the icon that stood there before, or "" for none.
    private var ledger: [String: String] {
        get { defaults.dictionary(forKey: DefaultsKey.folderIconEarlier) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: DefaultsKey.folderIconEarlier); canUndo = !newValue.isEmpty }
    }

    /// Path → a bookmark of the folder, which follows it when it is renamed or moved.
    private var marks: [String: Data] {
        get { defaults.dictionary(forKey: DefaultsKey.folderIconMarks) as? [String: Data] ?? [:] }
        set { defaults.set(newValue, forKey: DefaultsKey.folderIconMarks) }
    }

    /// Brings the ledger up to where the folders are now. A folder that was
    /// thrown away leaves it; one on a disk that is not here waits.
    private func relocate() {
        let before = ledger
        var kept = before, marked = marks
        for (path, earlier) in before {
            if files.fileExists(atPath: path) {
                if marked[path] == nil { marked[path] = try? URL(fileURLWithPath: path).bookmarkData() }
                continue
            }
            var stale = false
            let found = marked[path].flatMap {
                try? URL(resolvingBookmarkData: $0, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale)
            }
            if let found, files.fileExists(atPath: found.path) {
                if kept[found.path] == nil { kept[found.path] = earlier; marked[found.path] = try? found.bookmarkData() }
            } else if !files.fileExists(atPath: (path as NSString).deletingLastPathComponent) { continue }
            kept[path] = nil
            marked[path] = nil
        }
        marks = marked
        if kept != before { ledger = kept }
    }

    /// Kept once, before the first change: a later look never replaces it.
    private func keepEarlier(_ url: URL) -> Bool {
        var kept = ledger
        guard kept[url.path] == nil else { return true }
        if hasIcon(url) {
            let name = SHA256.hash(data: Data(url.path.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + ".png"
            guard save(NSWorkspace.shared.icon(forFile: url.path), to: earlierFolder.appendingPathComponent(name)) else { return false }
            kept[url.path] = name
        } else { kept[url.path] = "" }
        ledger = kept
        marks[url.path] = try? url.bookmarkData()
        return true
    }

    private func picture(_ choice: Choice) -> NSImage? {
        switch choice {
        case .classic: return nil
        case .own(let name): return NSImage(contentsOf: ownFolder.appendingPathComponent(name + ".png"))
        case .look(let look):
            if let ready = pictures[look.id] { return ready }
            return FolderArt.draw(look, from: systemFolder).map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) }
        }
    }

    func apply() async {
        guard let choice = chosen, !working else { return }
        applied = choice
        defaults.set(choice.id, forKey: DefaultsKey.folderIconLook)
        await dress(places.flatMap(folders(in:)), choice)
        watch()
    }

    private func dress(_ folders: [URL], _ choice: Choice) async {
        let image = picture(choice)
        guard image != nil || choice == .classic else { return }
        working = true
        refused = 0
        relocate()
        var ready: [(folder: URL, image: NSImage?)] = []
        for folder in folders where choice != .classic || hasIcon(folder) {
            if keepEarlier(folder) { ready.append((folder, image)) } else { refused += 1 }
        }
        refused += ready.count - (await put(ready)).count
        working = false
    }

    /// Finder notices a folder's first icon but not one put in place of another:
    /// it goes on showing the old. So the old ones come off first, and the new
    /// ones follow once Finder has seen that. The folders keep their dates.
    /// Gives back the folders that changed.
    private func put(_ items: [(folder: URL, image: NSImage?)]) async -> [URL] {
        let dates = items.map { try? files.attributesOfItem(atPath: $0.folder.path)[.modificationDate] as? Date }
        var cleared = Set<URL>()
        for item in items where item.image != nil && hasIcon(item.folder) {
            if NSWorkspace.shared.setIcon(nil, forFile: item.folder.path, options: []) { cleared.insert(item.folder) }
            await Task.yield()
        }
        if !cleared.isEmpty { try? await Task.sleep(for: .seconds(1)) }
        var done: [URL] = []
        for (item, date) in zip(items, dates) {
            if NSWorkspace.shared.setIcon(item.image, forFile: item.folder.path, options: []) { done.append(item.folder) }
            if let date { try? files.setAttributes([.modificationDate: date], ofItemAtPath: item.folder.path) }
            await Task.yield()
        }
        return done
    }

    /// Every folder gets back exactly what it had before the first change.
    func undo() async {
        guard !working else { return }
        working = true
        refused = 0
        keepsNew = false
        relocate()
        var ready: [(folder: URL, image: NSImage?)] = []
        for (path, earlier) in ledger {
            // Its disk is not connected: it is put back another time.
            guard files.fileExists(atPath: path) else { refused += 1; continue }
            let image = earlier.isEmpty ? nil : NSImage(contentsOf: earlierFolder.appendingPathComponent(earlier))
            if !earlier.isEmpty, image == nil { refused += 1; continue }
            ready.append((URL(fileURLWithPath: path, isDirectory: true), image))
        }
        let done = await put(ready)
        refused += ready.count - done.count
        for folder in done { ledger[folder.path] = nil; marks[folder.path] = nil }
        applied = nil
        chosen = .look(FolderArt.standard)
        defaults.removeObject(forKey: DefaultsKey.folderIconLook)
        working = false
    }

    /// New folders in the chosen places get the look by themselves.
    private func watch() {
        watchers.forEach { $0.cancel() }
        watchers = []
        guard keepsNew, let applied, applied != .classic else { return }
        for place in places {
            let descriptor = open(place.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.dressNew() } }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            watchers.append(source)
        }
        dressNew()
    }

    /// A moment later, so a folder just made can still be given its name.
    private func dressNew() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.keepsNew, !self.working, let applied = self.applied, applied != .classic else { return }
            let fresh = self.places.flatMap(self.folders(in:)).filter { !self.hasIcon($0) }
            if !fresh.isEmpty { await self.dress(fresh, applied) }
            self.count()
        }
    }

    // MARK: Programs

    private var programsOn: [String] {
        get { defaults.stringArray(forKey: DefaultsKey.programIconsOn) ?? [] }
        set { defaults.set(newValue, forKey: DefaultsKey.programIconsOn) }
    }

    private func programPicture(_ id: String) -> URL { programFolder.appendingPathComponent(id + ".png") }

    func image(for program: Program) -> NSImage? { NSImage(contentsOf: programPicture(program.id)) }

    /// Programs a picture has been given for. System programs stay out: macOS
    /// keeps them on a sealed disk.
    func loadPrograms() {
        programs = images(in: programFolder).compactMap { picture in
            let id = picture.deletingPathExtension().lastPathComponent
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id), Self.isChangeable(url) else { return nil }
            return Program(id: id, name: files.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""), url: url, isOn: hasIcon(url))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        // One that wears its picture already is looked after from now on.
        // Its icon may be one the person made: a copy is kept with the earlier ones.
        for program in programs where program.isOn && !programsOn.contains(program.id) {
            let copy = earlierFolder.appendingPathComponent("\(program.name) (\(program.id)).png")
            if !files.fileExists(atPath: copy.path) { _ = save(NSWorkspace.shared.icon(forFile: program.url.path), to: copy) }
        }
        let kept = Set(programsOn).union(programs.filter(\.isOn).map(\.id)).sorted()
        if kept != programsOn { programsOn = kept }
    }

    static func isChangeable(_ url: URL) -> Bool { !url.resolvingSymlinksInPath().path.hasPrefix("/System/") }

    func setProgram(_ program: Program, on: Bool) {
        let done = NSWorkspace.shared.setIcon(on ? image(for: program) : nil, forFile: program.url.path, options: [])
        needsPermission = !done
        if done {
            programsOn = on ? Array(Set(programsOn + [program.id])).sorted() : programsOn.filter { $0 != program.id }
            if on { start() }
        }
        loadPrograms()
    }

    func addProgram(_ app: URL, picture: URL) {
        guard Self.isChangeable(app), let id = Bundle(url: app)?.bundleIdentifier, let image = NSImage(contentsOf: picture),
              save(image, to: programPicture(id)) else { return }
        loadPrograms()
        renew([app])
    }

    /// Programs that wear a picture already get the one just added for them.
    private func renew(_ apps: [URL]) {
        let worn = apps.filter(hasIcon).compactMap { app in
            Bundle(url: app)?.bundleIdentifier.flatMap { NSImage(contentsOf: programPicture($0)) }.map { (folder: app, image: Optional($0)) }
        }
        guard !worn.isEmpty else { return }
        Task {
            needsPermission = await put(worn).count < worn.count
            loadPrograms()
        }
    }

    func removeProgram(_ program: Program) {
        if program.isOn { setProgram(program, on: false) }
        guard !hasIcon(program.url) else { return }
        try? files.trashItem(at: programPicture(program.id), resultingItemURL: nil)
        loadPrograms()
    }

    /// A folder of pictures named after programs. Gives back how many fitted.
    @discardableResult func addSet(_ folder: URL) -> Int {
        let installed = Self.installedPrograms()
        var fitted: [URL] = []
        for picture in images(in: folder) {
            guard let app = Self.match(picture.deletingPathExtension().lastPathComponent, in: installed),
                  let id = Bundle(url: app)?.bundleIdentifier, let image = NSImage(contentsOf: picture),
                  save(image, to: programPicture(id)) else { continue }
            fitted.append(app)
        }
        loadPrograms()
        renew(fitted)
        return fitted.count
    }

    private static func installedPrograms() -> [URL] {
        let roots = [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        return roots.flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .filter { $0.pathExtension == "app" && isChangeable($0) }
    }

    /// "Chrome" is Google Chrome and "Zoom" is zoom.us; an exact name wins.
    nonisolated static func match(_ name: String, in apps: [URL]) -> URL? {
        func plain(_ s: String) -> String { s.lowercased().replacingOccurrences(of: ".app", with: "") }
        let wanted = plain(name)
        let named = apps.map { ($0, plain($0.deletingPathExtension().lastPathComponent)) }
        return named.first { $0.1 == wanted }?.0
            ?? named.first { $0.1.split { !$0.isLetter && !$0.isNumber }.contains(Substring(wanted)) }?.0
    }

    /// Refused once, it waits for the person: each try would make macOS
    /// show its warning again.
    private func restorePrograms() {
        for id in programsOn where !needsPermission {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id), !hasIcon(url),
                  let image = NSImage(contentsOf: programPicture(id)) else { continue }
            needsPermission = !NSWorkspace.shared.setIcon(image, forFile: url.path, options: [])
        }
    }

    func openPermission() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") else { return }
        NSWorkspace.shared.open(url)
    }

    /// The Dock keeps old icons until it starts again.
    func refreshDock() {
        if let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first { kill(dock.processIdentifier, SIGTERM) }
    }
}
