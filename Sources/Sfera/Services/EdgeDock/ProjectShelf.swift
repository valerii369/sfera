// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The side panel's «Полка»: a place per project or collection, with
// everything it needs — links, folders, apps, notes — kept in folders of its
// own, and a project's steps, which are the same steps «Фокус» shows.
// (Not the island's file shelf: that one holds files dropped on the island.)

/// A project has steps and is finished when they are done; a collection has
/// none and keeps what one comes back to, ranked by value.
enum ProjectShelfKind: String, Codable {
    case project, collection
}

/// Something kept on a shelf: a page, a file, a folder, an app, or a note.
struct ProjectShelfItem: Codable, Identifiable, Equatable {
    var id = UUID()
    /// A web address or a file path; never set, a note.
    var url: String?
    var title: String
    /// A note's own words; its title is `title`.
    var body: String?
    /// Its value in a collection, 1–10.
    var rating: Int?
    /// How many times it was opened from the shelf.
    var opens: Int?
    var added = Date()

    var isNote: Bool { url == nil }
    var isFile: Bool { url?.hasPrefix("/") == true }
    var link: TaskLink? { url.map { TaskLink(url: $0, title: title) } }

    var kind: ProjectShelfItemKind {
        guard let url else { return .note }
        if isFile {
            if url.hasSuffix(".app") { return .app }
            var folder: ObjCBool = false
            if FileManager.default.fileExists(atPath: url, isDirectory: &folder), folder.boolValue { return .folder }
            return .file
        }
        switch TaskLink(url: url).kind {
        case .youtube: return .youtube
        case .doc: return .doc
        case .web: return .web
        }
    }

    /// The second line: where it is.
    var place: String {
        guard let url else { return "" }
        if isFile { return (url as NSString).abbreviatingWithTildeInPath }
        return TaskLink(url: url).host
    }
}

enum ProjectShelfItemKind {
    case youtube, doc, web, folder, file, app, note
}

struct ProjectShelfFolder: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var folded: Bool?
    var items: [ProjectShelfItem] = []
}

/// A part of a project («Сайт», «Видео»): its own steps, its own progress.
struct ProjectShelfBlock: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var created = Date()
    /// Its steps shown in its card.
    var open: Bool?
}

/// One card on a project's page: a block, or the steps in none.
enum ProjectShelfBlockPage: Equatable {
    case block(UUID)
    case loose
}

struct ProjectShelf: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var kind: ProjectShelfKind
    var color: Int = 0
    var folders: [ProjectShelfFolder] = []
    /// A project's blocks; older shelves have none.
    var blocks: [ProjectShelfBlock]?
    /// Its blocks as shown: the newest first.
    var blockList: [ProjectShelfBlock] { (blocks ?? []).sorted { $0.created > $1.created } }
    /// The card of steps in no block, open.
    var looseOpen: Bool?
    /// What the project is about, point by point: a short title and its own
    /// words. Kept in order, never among the steps of «Фокус».
    var points: [ProjectShelfItem]?
    var pointList: [ProjectShelfItem] { points ?? [] }
    var pointsFolded: Bool?
    /// A finished project: kept, out of the way.
    var finished: Date?
    var created = Date()

    var tint: Color { ProjectShelf.palette[min(max(color, 0), ProjectShelf.palette.count - 1)].color }

    static let palette: [(color: Color, ru: String, en: String)] = [
        (.orange, "Оранжевый", "Orange"),
        (Color(red: 0.4, green: 0.82, blue: 0.6), "Зелёный", "Green"),
        (Color(red: 1, green: 0.8, blue: 0.3), "Жёлтый", "Yellow"),
        (Color(red: 0.62, green: 0.52, blue: 1), "Фиолетовый", "Violet"),
        (Color(red: 0.4, green: 0.7, blue: 1), "Голубой", "Blue"),
        (Color(red: 1, green: 0.42, blue: 0.5), "Розовый", "Rose"),
    ]
}

// MARK: - Store

final class ProjectShelfStore: ObservableObject {
    static let shared = ProjectShelfStore()

    @Published private(set) var shelves: [ProjectShelf] = []
    /// The tab on the page: projects or libraries.
    @Published var tab: ProjectShelfKind = .project {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: DefaultsKey.projectShelfTab) }
    }
    /// Each tab's last shelf.
    @Published private var openProject: UUID? {
        didSet { UserDefaults.standard.set(openProject?.uuidString, forKey: DefaultsKey.projectShelfProject) }
    }
    @Published private var openLibrary: UUID? {
        didSet { UserDefaults.standard.set(openLibrary?.uuidString, forKey: DefaultsKey.projectShelfLibrary) }
    }

    private var file: URL? { DataFiles.folder?.appendingPathComponent("shelves.json") }

    private init() {
        if case .loaded(let saved) = SafeData.load([ProjectShelf].self, from: file) { shelves = saved }
        let defaults = UserDefaults.standard
        tab = ProjectShelfKind(rawValue: defaults.string(forKey: DefaultsKey.projectShelfTab) ?? "") ?? .project
        openProject = defaults.string(forKey: DefaultsKey.projectShelfProject).flatMap(UUID.init(uuidString:))
        openLibrary = defaults.string(forKey: DefaultsKey.projectShelfLibrary).flatMap(UUID.init(uuidString:))
    }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(shelves) { SafeData.save(data, to: file) }
    }

    // The newest first, the ones made before this order too.
    var projects: [ProjectShelf] { newestFirst(shelves.filter { $0.kind == .project && $0.finished == nil }) }
    var collections: [ProjectShelf] { newestFirst(shelves.filter { $0.kind == .collection }) }
    private func newestFirst(_ list: [ProjectShelf]) -> [ProjectShelf] { list.sorted { $0.created > $1.created } }
    var finished: [ProjectShelf] {
        shelves.filter { $0.finished != nil }.sorted { ($0.finished ?? .distantPast) > ($1.finished ?? .distantPast) }
    }

    /// The open tab's shelf: the last one opened there, or its first.
    var current: ProjectShelf? {
        if tab == .project {
            if let openProject, let shelf = shelf(openProject), shelf.kind == .project { return shelf }
            return projects.first ?? finished.first
        }
        if let openLibrary, let shelf = shelf(openLibrary), shelf.kind == .collection { return shelf }
        return collections.first
    }

    /// A shelf on the page, its own tab chosen.
    func open(_ id: UUID) {
        guard let shelf = shelf(id) else { return }
        if shelf.kind == .project { openProject = id } else { openLibrary = id }
        if tab != shelf.kind { tab = shelf.kind }
    }

    func shelf(_ id: UUID) -> ProjectShelf? { shelves.first { $0.id == id } }

    private func amend(_ id: UUID, _ change: (inout ProjectShelf) -> Void) {
        guard let index = shelves.firstIndex(where: { $0.id == id }) else { return }
        change(&shelves[index])
        save()
    }

    private func amendFolder(_ shelf: UUID, _ folder: UUID, _ change: (inout ProjectShelfFolder) -> Void) {
        amend(shelf) { s in
            guard let index = s.folders.firstIndex(where: { $0.id == folder }) else { return }
            change(&s.folders[index])
        }
    }

    // Shelves

    @discardableResult
    func create(name: String, kind: ProjectShelfKind, color: Int) -> UUID {
        let ru = L10n.shared.language == .ru
        let first = kind == .project ? (ru ? "Материалы" : "Materials") : (ru ? "Разное" : "Misc")
        let shelf = ProjectShelf(name: name, kind: kind, color: color, folders: [ProjectShelfFolder(name: first)])
        // The newest first, in the list of projects or libraries.
        shelves.insert(shelf, at: 0)
        save()
        open(shelf.id)
        return shelf.id
    }

    func rename(_ id: UUID, _ name: String) { amend(id) { $0.name = name } }
    func setColor(_ id: UUID, _ color: Int) { amend(id) { $0.color = color } }
    func setFinished(_ id: UUID, _ finished: Bool) { amend(id) { $0.finished = finished ? Date() : nil } }

    /// The shelf and what it keeps go; its steps stay in «Фокус», without it.
    func delete(_ id: UUID) {
        TaskStore.shared.detach(shelf: id)
        shelves.removeAll { $0.id == id }
        if openProject == id { openProject = nil }
        if openLibrary == id { openLibrary = nil }
        save()
    }

    // Folders

    // Blocks

    @discardableResult
    func addBlock(_ shelf: UUID, name: String) -> UUID {
        let block = ProjectShelfBlock(name: name, open: true)
        // On top, where it was named.
        amend(shelf) { $0.blocks = [block] + ($0.blocks ?? []) }
        return block.id
    }

    func renameBlock(_ shelf: UUID, _ block: UUID, _ name: String) {
        amend(shelf) { s in
            if let i = s.blocks?.firstIndex(where: { $0.id == block }) { s.blocks?[i].name = name }
        }
    }

    func isOpen(_ shelf: ProjectShelf, _ page: ProjectShelfBlockPage) -> Bool {
        switch page {
        case .block(let id): return shelf.blockList.first { $0.id == id }?.open ?? false
        case .loose: return shelf.looseOpen ?? false
        }
    }

    func setOpen(_ shelf: UUID, _ page: ProjectShelfBlockPage, _ open: Bool) {
        amend(shelf) { s in
            switch page {
            case .block(let id):
                if let i = s.blocks?.firstIndex(where: { $0.id == id }) { s.blocks?[i].open = open }
            case .loose:
                s.looseOpen = open
            }
        }
    }

    /// A block with its steps to another project, on top and open.
    func moveBlock(_ block: UUID, from shelf: UUID, to other: UUID) {
        guard shelf != other, var moved = self.shelf(shelf)?.blocks?.first(where: { $0.id == block }),
              self.shelf(other) != nil else { return }
        moved.open = true
        // There first, so at no moment is it in neither.
        amend(other) { $0.blocks = [moved] + ($0.blocks ?? []) }
        TaskStore.shared.moveSteps(ofBlock: block, from: shelf, to: other)
        amend(shelf) { $0.blocks?.removeAll { $0.id == block } }
    }

    func deleteBlock(_ shelf: UUID, _ block: UUID) {
        amend(shelf) { $0.blocks?.removeAll { $0.id == block } }
    }

    func addFolder(_ shelf: UUID, name: String) {
        amend(shelf) { $0.folders.insert(ProjectShelfFolder(name: name), at: 0) }
    }
    func renameFolder(_ shelf: UUID, _ folder: UUID, _ name: String) { amendFolder(shelf, folder) { $0.name = name } }
    func toggleFolder(_ shelf: UUID, _ folder: UUID) { amendFolder(shelf, folder) { $0.folded = !($0.folded ?? false) } }
    func deleteFolder(_ shelf: UUID, _ folder: UUID) { amend(shelf) { $0.folders.removeAll { $0.id == folder } } }

    // Items

    /// A page, file, folder or app; a page's name is read after.
    func add(_ shelf: UUID, _ folder: UUID, url: URL, title: String? = nil) {
        let address = url.isFileURL ? url.path : url.absoluteString
        var name = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if name.isEmpty, url.isFileURL {
            name = url.deletingPathExtension().lastPathComponent
            if url.pathExtension != "app" { name = url.lastPathComponent }
        }
        let item = ProjectShelfItem(url: address, title: name)
        amendFolder(shelf, folder) { $0.items.insert(item, at: 0); $0.folded = nil }
        guard name.isEmpty, !url.isFileURL else { return }
        Task { @MainActor in
            let read = await TaskLinkTitle.read(url)
            self.amendItem(shelf, item.id) { found in
                guard found.title.isEmpty else { return }
                found.title = read ?? TaskLink(url: address).name
            }
        }
    }

    /// A new, empty note, opened at once to be written.
    @discardableResult
    func addNote(_ shelf: UUID, _ folder: UUID) -> UUID {
        let note = ProjectShelfItem(url: nil, title: "", body: "")
        amendFolder(shelf, folder) { $0.items.insert(note, at: 0); $0.folded = nil }
        return note.id
    }

    /// A project's next point, last in its list.
    @discardableResult
    func addPoint(_ shelf: UUID, title: String = "", body: String = "") -> UUID {
        let point = ProjectShelfItem(url: nil, title: title, body: body)
        amend(shelf) { $0.points = $0.pointList + [point]; $0.pointsFolded = nil }
        return point.id
    }

    func togglePoints(_ shelf: UUID) { amend(shelf) { $0.pointsFolded = !($0.pointsFolded ?? false) } }

    /// Something in a folder, or one of the project's points.
    func item(_ shelf: UUID, _ id: UUID) -> ProjectShelfItem? {
        guard let shelf = self.shelf(shelf) else { return nil }
        return shelf.folders.lazy.flatMap(\.items).first { $0.id == id } ?? shelf.pointList.first { $0.id == id }
    }

    func amendItem(_ shelf: UUID, _ item: UUID, _ change: (inout ProjectShelfItem) -> Void) {
        amend(shelf) { s in
            for f in s.folders.indices {
                if let i = s.folders[f].items.firstIndex(where: { $0.id == item }) { change(&s.folders[f].items[i]) }
            }
            if let i = s.points?.firstIndex(where: { $0.id == item }) { change(&s.points![i]) }
        }
    }

    func removeItem(_ shelf: UUID, _ item: UUID) {
        amend(shelf) { s in
            for f in s.folders.indices { s.folders[f].items.removeAll { $0.id == item } }
            s.points?.removeAll { $0.id == item }
        }
    }

    func setRating(_ shelf: UUID, _ item: UUID, _ value: Int?) { amendItem(shelf, item) { $0.rating = value } }

    func move(_ shelf: UUID, _ item: UUID, to folder: UUID) {
        guard self.shelf(shelf)?.folders.contains(where: { $0.id == folder }) == true else { return }
        amend(shelf) { s in
            var moved: ProjectShelfItem?
            for f in s.folders.indices {
                if let i = s.folders[f].items.firstIndex(where: { $0.id == item }) { moved = s.folders[f].items.remove(at: i) }
            }
            if let moved, let t = s.folders.firstIndex(where: { $0.id == folder }) { s.folders[t].items.insert(moved, at: 0) }
        }
    }

    /// Opened from the shelf: counted, then shown where it belongs.
    func open(_ shelf: UUID, _ item: ProjectShelfItem) {
        guard let url = item.url else { return }
        amendItem(shelf, item.id) { $0.opens = ($0.opens ?? 0) + 1 }
        if item.isFile {
            NSWorkspace.shared.open(URL(fileURLWithPath: url))
        } else if let address = TaskLink.normalized(url) {
            NSWorkspace.shared.open(address)
        }
    }

    /// A folder's items as shown: the newest first; in a collection, the most
    /// valued first and the newest first among equals.
    func items(_ folder: ProjectShelfFolder, byValue: Bool) -> [ProjectShelfItem] {
        folder.items.sorted { a, b in
            let ra = byValue ? a.rating ?? 0 : 0, rb = byValue ? b.rating ?? 0 : 0
            return ra != rb ? ra > rb : a.added > b.added
        }
    }

    /// Files, folders or apps chosen in the open panel.
    static func choose(apps: Bool, done: @escaping ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = !apps
        panel.allowsMultipleSelection = true
        if apps {
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.allowedContentTypes = [.application]
        }
        // Modal, so the side panel stays out while the files are chosen.
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        done(panel.urls)
    }
}

// MARK: - Steps

extension TaskStore {
    /// A block's steps, or with `block` nil those in no block (or in one
    /// since deleted): open ones in the order added, done ones below.
    func steps(of shelf: ProjectShelf, block: UUID?) -> [DayTask] {
        let known = Set(shelf.blockList.map(\.id))
        let list = tasks.filter { task in
            guard task.shelfID == shelf.id, task.parentID == nil else { return false }
            if let block { return task.blockID == block }
            return task.blockID.map { !known.contains($0) } ?? true
        }
        let open = list.filter { !$0.isDone(on: today) }.sorted { $0.created < $1.created }
        let done = list.filter { $0.isDone(on: today) }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
        return open + done
    }

    /// How much of a step is done: by its actions' weights, else whole once ticked.
    func stepShare(_ task: DayTask) -> Double {
        if hasChildren(task.id) { return progress(task.id).share }
        return task.isDone(on: today) ? 1 : 0
    }

    /// Steps done, all of them, and the share done: each step by its weight,
    /// and inside it by its actions' weights.
    func stepCounts(_ list: [DayTask]) -> (done: Int, total: Int, share: Double) {
        let done = list.filter { $0.isDone(on: today) }.count
        let all = list.reduce(0) { $0 + $1.effectiveWeight }
        let share = all > 0 ? list.reduce(0) { $0 + Double($1.effectiveWeight) * stepShare($1) } / Double(all) : 0
        return (done, list.count, share)
    }

    /// A step's part of its block, by weight.
    func blockShare(of task: DayTask, in list: [DayTask]) -> Double {
        let all = list.reduce(0) { $0 + $1.effectiveWeight }
        return all > 0 ? Double(task.effectiveWeight) / Double(all) : 0
    }

    /// The whole project: steps done of all, and its share as the mean of
    /// its blocks' shares (the steps in no block count as one more).
    func projectCounts(_ shelf: ProjectShelf) -> (done: Int, total: Int, share: Double) {
        let groups = (shelf.blockList.map { steps(of: shelf, block: $0.id) } + [steps(of: shelf, block: nil)])
            .filter { !$0.isEmpty }
        let counts = groups.map(stepCounts)
        let share = counts.isEmpty ? 0 : counts.reduce(0) { $0 + $1.share } / Double(counts.count)
        return (counts.reduce(0) { $0 + $1.done }, counts.reduce(0) { $0 + $1.total }, share)
    }

    /// The whole project, all its blocks together.
    func stepCounts(of shelf: UUID) -> (done: Int, total: Int, share: Double) {
        stepCounts(tasks.filter { $0.shelfID == shelf && $0.parentID == nil })
    }

    /// A new step of a project's block; «Фокус» shows it too, among the near ones.
    @discardableResult
    func addStep(_ shelf: UUID, block: UUID?, title: String, minutes: Int?) -> UUID {
        let id = add(title: title, minutes: minutes, daily: false)
        amend(id) { $0.shelfID = shelf; $0.blockID = block }
        return id
    }

    /// A shelf gone: its steps stay, without it.
    func detach(shelf: UUID) {
        for task in tasks where task.shelfID == shelf { amend(task.id) { $0.shelfID = nil; $0.blockID = nil } }
    }
}

// MARK: - Small views

/// An item's kind, drawn as the step links are.
struct ProjectShelfGlyph: View {
    let kind: ProjectShelfItemKind
    var size: CGFloat = 22

    var body: some View {
        Group {
            switch kind {
            case .youtube: TaskLinkGlyph(kind: .youtube, size: size * 0.62)
            case .doc: TaskLinkGlyph(kind: .doc, size: size * 0.62)
            case .web: TaskLinkGlyph(kind: .web, size: size * 0.62)
            case .folder: symbol("folder.fill", Color(red: 0.45, green: 0.75, blue: 1))
            case .file: symbol("doc.fill", .white.opacity(0.7))
            case .app: symbol("app.dashed", .white.opacity(0.8))
            case .note: symbol("note.text", Color(red: 1, green: 0.82, blue: 0.35))
            }
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(.white.opacity(0.06)))
    }

    private func symbol(_ name: String, _ tint: Color) -> some View {
        Image(systemName: name).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(tint)
    }
}

/// An app's own icon in place of the glyph.
struct ProjectShelfItemIcon: View {
    let item: ProjectShelfItem
    var size: CGFloat = 22

    var body: some View {
        if item.kind == .app, let path = item.url {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable().interpolation(.high)
                .frame(width: size, height: size)
        } else {
            ProjectShelfGlyph(kind: item.kind, size: size)
        }
    }
}

/// An item's value: ten marks like a step's weight, in rose; a click on a
/// mark sets it, a click on the set one clears it.
struct ProjectShelfRating: View {
    let value: Int?
    let set: (Int?) -> Void
    @State private var hover: Int?

    static let rose = Color(red: 1, green: 0.36, blue: 0.45)

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...10, id: \.self) { mark in
                let shown = hover ?? value ?? 0
                Capsule()
                    .fill(mark <= shown ? Self.rose.opacity(0.35 + 0.065 * Double(mark)) : .white.opacity(0.13))
                    .frame(width: 2.2, height: 10)
                    .frame(width: 4.2, height: 22)
                    .contentShape(Rectangle())
                    .onHover { inside in if inside { hover = mark } else if hover == mark { hover = nil } }
                    .onTapGesture {
                        // A collection re-sorts at once: the row moves away from the pointer.
                        hover = nil
                        set(value == mark ? nil : mark)
                    }
            }
        }
        .help(L10n.shared.language == .ru ? "Ценность: клик по палочке" : "Value: click a mark")
    }
}

/// A project's own capsule after a step's title in «Фокус»: a click opens
/// its shelf.
struct ProjectShelfCapsule: View {
    let shelf: ProjectShelf
    @State private var hover = false

    var body: some View {
        Button {
            ProjectShelfStore.shared.open(shelf.id)
            EdgeDockService.shared.openPage(.projects)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "books.vertical.fill").font(.system(size: 8, weight: .semibold))
                Text(shelf.name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(shelf.tint)
            .padding(.horizontal, 6)
            .frame(height: 17)
            .background(Capsule().fill(shelf.tint.opacity(hover ? 0.2 : 0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(L10n.shared.language == .ru ? "Открыть полку «\(shelf.name)»" : "Open the «\(shelf.name)» shelf")
        .fixedSize()
    }
}

// MARK: - Side panel page

struct ProjectShelfHeadHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
struct ProjectShelfListHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct EdgeDockProjectsView: View {
    var preview = false
    @ObservedObject private var store = ProjectShelfStore.shared
    @ObservedObject private var tasks = TaskStore.shared
    @ObservedObject private var timer = NotchTimerService.shared
    @AppStorage(DefaultsKey.projectShelfByValue) private var byValue = true
    private var ru: Bool { L10n.shared.language == .ru }

    /// A new shelf being named.
    @State private var creating: ProjectShelfKind?
    @State private var draftName = ""
    @State private var draftColor = 0
    /// The shelf's name being changed.
    @State private var renaming = false
    /// A folder being named: a new one (its shelf's id) or one renamed.
    @State private var folderDraftFor: UUID?
    @State private var renamingFolder: UUID?
    @State private var folderName = ""
    /// The folder a link or a note is being added to.
    @State private var linkFor: UUID?
    /// The note open on the page, in place of the list.
    @State private var openNote: UUID?
    /// The points showing their words.
    @State private var openPoints: Set<UUID> = []
    /// An item's name being changed.
    @State private var editingItem: UUID?
    @State private var itemText = ""
    /// The card a new step is being typed in; its minutes and weight chosen.
    @State private var stepIn: ProjectShelfBlockPage?
    @State private var stepTitle = ""
    @State private var stepMinutes: Int?
    @State private var stepWeight = 5
    @State private var editingStep: UUID?
    /// A new block being named, or one renamed.
    @State private var blockDraft = false
    @State private var renamingBlock: UUID?
    @State private var blockName = ""
    @State private var timerOff = false
    @FocusState private var focused: Bool

    @State private var headHeight: CGFloat = 70
    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            head
                .background(GeometryReader { g in Color.clear.preference(key: ProjectShelfHeadHeightKey.self, value: g.size.height) })
            if let shelf = store.current, let id = openNote, let note = store.item(shelf.id, id) {
                // A note takes the page's whole height, as the draft does.
                ProjectShelfNoteView(shelfID: shelf.id, note: note, point: shelf.pointList.contains { $0.id == id },
                                     ru: ru) { closeNote(shelf.id) }
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let creating { createCard(creating) }
                    if let shelf = store.current, creating == nil {
                        content(shelf)
                    } else if creating == nil {
                        empty
                    }
                }
                .background(GeometryReader { g in Color.clear.preference(key: ProjectShelfListHeightKey.self, value: g.size.height) })
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            // `--open-shelf-note`: the open shelf's first note, to look at it.
            if CommandLine.arguments.contains("--open-shelf-note"), openNote == nil, let shelf = store.current {
                openNote = shelf.folders.lazy.flatMap(\.items).first { $0.isNote }?.id
            }
        }
        .onChange(of: openNote) { _, _ in reportHeight() }
        // Another project picked: its overview first.
        .onChange(of: store.current?.id) { _, _ in
            stepIn = nil; editingStep = nil; renamingBlock = nil; blockDraft = false; openNote = nil
        }
        .onPreferenceChange(ProjectShelfHeadHeightKey.self) { headHeight = $0; reportHeight() }
        .onPreferenceChange(ProjectShelfListHeightKey.self) { listHeight = $0; reportHeight() }
    }

    private func reportHeight() {
        guard !preview else { return }
        // An open note asks for a roomy page; the list asks for what it holds.
        if openNote != nil {
            EdgeDockService.shared.shelfContentChanged((headHeight + 8 + 420).rounded(.up))
            return
        }
        guard listHeight > 0 else { return }
        EdgeDockService.shared.shelfContentChanged((headHeight + 8 + listHeight + 2).rounded(.up))
    }

    // MARK: Head

    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(ru ? "Полка" : "Shelf").font(.system(size: 14, weight: .semibold))
                Spacer()
                ProjectShelfTabSwitch(tab: Binding(get: { store.tab }, set: { kind in
                    reset(); creating = nil; store.tab = kind
                }), ru: ru)
            }
            .frame(height: 28)
            if timerOff {
                Text(ru ? "Включите «Таймер» в настройках Dynamic Island, чтобы шаги шли в острове."
                        : "Turn on the Timer in the Dynamic Island settings to count steps down in the island.")
                    .font(.system(size: 10.5)).foregroundStyle(.orange.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let shelf = store.current, creating == nil, openNote == nil {
                HStack(spacing: 8) {
                    if renaming {
                        nameField(text: $draftName, prompt: ru ? "Название полки" : "Shelf name") {
                            let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !name.isEmpty { store.rename(shelf.id, name) }
                            renaming = false
                        } cancel: { renaming = false }
                    } else {
                        picker(shelf)
                        Spacer(minLength: 6)
                        if shelf.kind == .project {
                            progress(shelf)
                        } else {
                            StickerIcon(symbol: "arrow.up.arrow.down",
                                        help: byValue ? (ru ? "Сейчас по ценности. Нажмите — по порядку добавления" : "By value now. Click: as added")
                                                      : (ru ? "Сейчас по порядку добавления. Нажмите — по ценности" : "As added now. Click: by value"),
                                        size: 28, active: byValue) { byValue.toggle() }
                        }
                        if shelf.kind == .project {
                            NotchMenuButton(title: ru ? "Добавить" : "Add", items: [], cornerRadius: 14, fresh: { addMenu }) {
                                circle("plus")
                            }
                        } else {
                            StickerIcon(symbol: "folder.badge.plus", help: ru ? "Новая папка" : "New folder", size: 28) {
                                reset(); folderName = ""; folderDraftFor = shelf.id
                            }
                        }
                        NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 14, fresh: { shelfMenu }) {
                            circle("ellipsis")
                        }
                    }
                }
                .frame(height: 30)
            }
        }
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: 28, height: 28)
            .background(Circle().fill(.white.opacity(0.08)))
            .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
            .contentShape(Circle())
    }

    private func picker(_ shelf: ProjectShelf) -> some View {
        NotchMenuButton(title: ru ? "Полки" : "Shelves", items: [], cornerRadius: 15, fresh: { pickerMenu }) {
            HStack(spacing: 7) {
                Circle().fill(shelf.tint).frame(width: 8, height: 8)
                Text(shelf.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if shelf.finished != nil {
                    Text(ru ? "завершён" : "finished").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
                }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(Capsule().fill(.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(shelf.tint.opacity(0.45), lineWidth: 1))
            .contentShape(Capsule())
        }
        // A long name gives way to the progress and the buttons beside it.
        .help(shelf.name)
    }

    private func progress(_ shelf: ProjectShelf) -> some View {
        let count = tasks.projectCounts(shelf)
        let share = count.share
        return HStack(spacing: 6) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 2.5)
                Circle().trim(from: 0, to: share)
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 16, height: 16)
            Text(count.total == 0 ? (ru ? "шагов нет" : "no steps")
                 : (ru ? "\(count.done) из \(count.total) · \(Int((share * 100).rounded()))%"
                       : "\(count.done) of \(count.total) · \(Int((share * 100).rounded()))%"))
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
        }
        .fixedSize()
    }

    // MARK: Menus

    private var pickerMenu: [NotchMenuItem] {
        var items: [NotchMenuItem] = []
        let current = store.current?.id
        func add(_ title: String, _ list: [ProjectShelf], count: (ProjectShelf) -> String) {
            guard !list.isEmpty else { return }
            items.append(NotchMenuItem(title: title, enabled: false))
            for shelf in list {
                items.append(NotchMenuItem(title: "\(shelf.name)   \(count(shelf))", checked: shelf.id == current,
                                           symbol: "circle.fill") { store.open(shelf.id); reset() })
            }
        }
        if store.tab == .project {
            add(ru ? "Проекты" : "Projects", store.projects) { shelf in
                let c = tasks.stepCounts(of: shelf.id)
                return ru ? "\(c.done) из \(c.total)" : "\(c.done) of \(c.total)"
            }
            add(ru ? "Завершённые" : "Finished", store.finished) { _ in "" }
            items.append(.separator)
            items.append(NotchMenuItem(title: ru ? "Новый проект" : "New project", symbol: "plus") { startCreating(.project) })
        } else {
            add(ru ? "Библиотеки" : "Libraries", store.collections) { shelf in
                let n = shelf.folders.reduce(0) { $0 + $1.items.count }
                return ru ? "\(n) \(Self.plural(n, "ссылка", "ссылки", "ссылок"))" : "\(n) links"
            }
            items.append(.separator)
            items.append(NotchMenuItem(title: ru ? "Новая библиотека" : "New library", symbol: "plus") { startCreating(.collection) })
        }
        return items
    }

    private var addMenu: [NotchMenuItem] {
        guard let shelf = store.current else { return [] }
        var items: [NotchMenuItem] = []
        if shelf.kind == .project {
            items.append(NotchMenuItem(title: ru ? "Блок" : "Block", symbol: "square.stack") {
                reset(); blockName = ""; blockDraft = true
            })
            items.append(NotchMenuItem(title: ru ? "Пункт" : "Point", symbol: "list.number") {
                reset(); openNote = store.addPoint(shelf.id)
            })
        }
        items.append(NotchMenuItem(title: ru ? "Папка" : "Folder", symbol: "folder.badge.plus") {
            reset(); folderName = ""; folderDraftFor = shelf.id
        })
        return items
    }

    private var shelfMenu: [NotchMenuItem] {
        guard let shelf = store.current else { return [] }
        var items: [NotchMenuItem] = [
            NotchMenuItem(title: ru ? "Переименовать" : "Rename", symbol: "pencil") {
                reset(); draftName = shelf.name; renaming = true
            },
            .separator,
        ]
        for (index, entry) in ProjectShelf.palette.enumerated() {
            items.append(NotchMenuItem(title: ru ? entry.ru : entry.en, checked: shelf.color == index, symbol: "circle.fill") {
                store.setColor(shelf.id, index)
            })
        }
        items.append(.separator)
        if shelf.kind == .project {
            if shelf.finished == nil {
                items.append(NotchMenuItem(title: ru ? "Завершить проект" : "Finish the project", symbol: "checkmark.circle") {
                    store.setFinished(shelf.id, true)
                })
            } else {
                items.append(NotchMenuItem(title: ru ? "Вернуть в работу" : "Back to work", symbol: "arrow.uturn.backward") {
                    store.setFinished(shelf.id, false)
                })
            }
        }
        items.append(NotchMenuItem(title: ru ? "Удалить полку…" : "Delete the shelf…", symbol: "trash") { confirmDelete(shelf) })
        return items
    }

    private func folderMenu(_ shelf: ProjectShelf, _ folder: ProjectShelfFolder) -> [NotchMenuItem] {
        var items: [NotchMenuItem] = []
        if let copied = TaskLink.onClipboard() {
            let host = TaskLink(url: copied.isFileURL ? copied.path : copied.absoluteString).host
            items.append(NotchMenuItem(title: ru ? "Вставить ссылку · \(host)" : "Paste link · \(host)", symbol: "doc.on.clipboard") {
                store.add(shelf.id, folder.id, url: copied)
            })
        }
        items.append(NotchMenuItem(title: ru ? "Ссылка…" : "Link…", symbol: "link") { reset(); linkFor = folder.id })
        items.append(NotchMenuItem(title: ru ? "Папка или файл…" : "Folder or file…", symbol: "folder") {
            ProjectShelfStore.choose(apps: false) { urls in for url in urls { store.add(shelf.id, folder.id, url: url) } }
        })
        items.append(NotchMenuItem(title: ru ? "Приложение…" : "App…", symbol: "app") {
            ProjectShelfStore.choose(apps: true) { urls in for url in urls { store.add(shelf.id, folder.id, url: url) } }
        })
        items.append(NotchMenuItem(title: ru ? "Заметка" : "Note", symbol: "note.text") {
            reset()
            openNote = store.addNote(shelf.id, folder.id)
        })
        return items
    }

    private func folderMoreMenu(_ shelf: ProjectShelf, _ folder: ProjectShelfFolder) -> [NotchMenuItem] {
        [
            NotchMenuItem(title: ru ? "Переименовать" : "Rename", symbol: "pencil") {
                reset(); folderName = folder.name; renamingFolder = folder.id
            },
            NotchMenuItem(title: ru ? "Удалить папку…" : "Delete the folder…", symbol: "trash") { confirmDelete(shelf, folder) },
        ]
    }

    private func itemMenu(_ shelf: ProjectShelf, _ item: ProjectShelfItem) -> [NotchMenuItem] {
        var items: [NotchMenuItem] = [
            item.isNote
                ? NotchMenuItem(title: ru ? "Открыть заметку" : "Open the note", symbol: "note.text") { reset(); openNote = item.id }
                : NotchMenuItem(title: ru ? "Переименовать" : "Rename", symbol: "pencil") { reset(); itemText = item.title; editingItem = item.id },
        ]
        if let url = item.url {
            items.append(NotchMenuItem(title: ru ? "Скопировать адрес" : "Copy the address", symbol: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url, forType: .string)
            })
            if item.isFile {
                items.append(NotchMenuItem(title: ru ? "Показать в Finder" : "Show in Finder", symbol: "magnifyingglass") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: url)])
                })
            }
        }
        let others = shelf.folders.filter { folder in !folder.items.contains { $0.id == item.id } }
        if !others.isEmpty {
            items.append(.separator)
            for folder in others {
                items.append(NotchMenuItem(title: ru ? "В папку «\(folder.name)»" : "To «\(folder.name)»", symbol: "folder") {
                    store.move(shelf.id, item.id, to: folder.id)
                })
            }
        }
        items.append(.separator)
        items.append(NotchMenuItem(title: item.isNote ? (ru ? "Удалить заметку…" : "Delete the note…") : (ru ? "Убрать с полки" : "Remove"),
                                   symbol: "trash") { removeItem(shelf, item) })
        return items
    }

    private func stepMenu(_ shelf: ProjectShelf, _ task: DayTask) -> [NotchMenuItem] {
        var items: [NotchMenuItem] = [
        ]
        if let copied = TaskLink.onClipboard() {
            let host = TaskLink(url: copied.isFileURL ? copied.path : copied.absoluteString).host
            items.append(NotchMenuItem(title: ru ? "Вставить ссылку · \(host)" : "Paste link · \(host)", symbol: "doc.on.clipboard") {
                tasks.addLink(task.id, url: copied)
            })
        }
        items.append(NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") {
            reset(); stepTitle = task.title; stepMinutes = task.minutes; stepWeight = task.effectiveWeight; editingStep = task.id
        })
        items.append(.separator)
        // Into another block, or out of them all.
        let known = Set(shelf.blockList.map(\.id))
        let here = task.blockID.flatMap { known.contains($0) ? $0 : nil }
        let targets = shelf.blockList.filter { $0.id != here }
        if !targets.isEmpty || here != nil {
            func go(_ block: UUID?) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    tasks.move(task.id, to: .project(shelf.id, block: block))
                    store.setOpen(shelf.id, block.map { .block($0) } ?? .loose, true)
                }
            }
            var places = targets.map { block in NotchMenuItem(title: block.name) { go(block.id) } }
            if here != nil {
                if !places.isEmpty { places.append(.separator) }
                places.append(NotchMenuItem(title: ru ? "Без блока" : "No block") { go(nil) })
            }
            items.append(NotchMenuItem(title: here == nil ? (ru ? "В блок" : "To a block") : (ru ? "В другой блок" : "To another block"),
                                       symbol: "square.stack", children: places))
        }
        items += StepMoves.items(for: task, onShelf: true) {}
        items.append(.separator)
        items.append(NotchMenuItem(title: ru ? "Удалить шаг" : "Delete the step", symbol: "trash") { tasks.delete(task.id) })
        return items
    }

    private func blockMenu(_ shelf: ProjectShelf, _ page: ProjectShelfBlockPage) -> [NotchMenuItem] {
        var items: [NotchMenuItem] = []
        if let id = blockID(page), let block = shelf.blockList.first(where: { $0.id == id }) {
            items.append(NotchMenuItem(title: ru ? "Переименовать блок" : "Rename the block", symbol: "pencil") {
                reset(); blockName = block.name; renamingBlock = block.id
            })
            let others = store.projects.filter { $0.id != shelf.id }
            if !others.isEmpty {
                items.append(NotchMenuItem(title: ru ? "В другой проект" : "To another project", symbol: "square.stack.3d.up",
                                           children: others.map { other in
                    NotchMenuItem(title: other.name) {
                        withAnimation(.easeInOut(duration: 0.2)) { store.moveBlock(block.id, from: shelf.id, to: other.id) }
                    }
                }))
            }
            items.append(.separator)
            items.append(NotchMenuItem(title: ru ? "Удалить блок…" : "Delete the block…", symbol: "trash") {
                confirmDelete(shelf, block: block)
            })
        }
        return items
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ shelf: ProjectShelf) -> some View {
        if shelf.kind == .project {
            if !shelf.pointList.isEmpty { pointsSection(shelf) }
            blocksOverview(shelf)
        }
        // Named where it will appear: the first of the folders.
        if let folderDraftFor, folderDraftFor == shelf.id {
            nameField(text: $folderName, prompt: ru ? "Название папки" : "Folder name") {
                let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.addFolder(shelf.id, name: name) }
                self.folderDraftFor = nil
            } cancel: { self.folderDraftFor = nil }
            .padding(.bottom, 4)
        }
        ForEach(shelf.folders) { folder in
            folderSection(shelf, folder)
        }
        if shelf.folders.isEmpty, shelf.kind == .collection {
            Text(ru ? "Добавьте папку через +" : "Add a folder with +")
                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                .frame(maxWidth: .infinity).padding(.top, 20)
        }
    }

    /// The open tab has nothing yet: what it is for, and one button.
    private var empty: some View {
        let project = store.tab == .project
        return VStack(spacing: 12) {
            Image(systemName: project ? "scope" : "books.vertical")
                .font(.system(size: 26, weight: .light)).foregroundStyle(.white.opacity(0.5))
            Text(project ? (ru ? "Проектов пока нет" : "No projects yet") : (ru ? "Библиотек пока нет" : "No libraries yet"))
                .font(.system(size: 13, weight: .semibold))
            Text(project
                 ? (ru ? "Проект — дело, которое нужно закончить: его шаги и всё для него."
                       : "A project: something to finish, its steps and all it needs.")
                 : (ru ? "Библиотека — то, к чему возвращаетесь: практики, видео, полезные ссылки."
                       : "A library: what you come back to: practices, videos, useful links."))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            pill(project ? (ru ? "Создать проект" : "Create a project") : (ru ? "Создать библиотеку" : "Create a library"),
                 accent: true) { startCreating(project ? .project : .collection) }
        }
        .padding(.horizontal, 16).padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    private func pill(_ title: String, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: 28)
                .background(Capsule().fill(.white.opacity(accent ? 0.14 : 0.08)))
                .overlay(Capsule().strokeBorder(accent ? Color.orange.opacity(0.2) : .white.opacity(0.12), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func createCard(_ kind: ProjectShelfKind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(kind == .project ? (ru ? "НОВЫЙ ПРОЕКТ" : "NEW PROJECT") : (ru ? "НОВАЯ БИБЛИОТЕКА" : "NEW LIBRARY"))
                .font(.system(size: 10, weight: .bold)).tracking(0.6).foregroundStyle(.white.opacity(0.45))
            TextField(ru ? "Название" : "Name", text: $draftName)
                .textFieldStyle(.plain).font(.system(size: 13, weight: .semibold))
                .focused($focused)
                .onSubmit(finishCreating)
                .onExitCommand { creating = nil }
            HStack(spacing: 7) {
                ForEach(ProjectShelf.palette.indices, id: \.self) { index in
                    let c = ProjectShelf.palette[index].color
                    Circle().fill(c).frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(.white.opacity(draftColor == index ? 0.9 : 0), lineWidth: 1.5).padding(-3))
                        .frame(width: 22, height: 22).contentShape(Circle())
                        .onTapGesture { draftColor = index }
                }
                Spacer()
            }
            HStack(spacing: 8) {
                Spacer()
                pill(ru ? "Отмена" : "Cancel") { creating = nil }
                pill(ru ? "Создать" : "Create", accent: true) { finishCreating() }
                    .disabled(draftName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(12)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.orange.opacity(0.2), lineWidth: 1))
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    // Points

    /// The project's points by number; a click shows a point's words below it.
    private func pointsSection(_ shelf: ProjectShelf) -> some View {
        let open = !(shelf.pointsFolded ?? false)
        return VStack(alignment: .leading, spacing: 6) {
            sectionHeader(open: open, icon: "list.number", tint: shelf.tint, name: ru ? "Пункты" : "Points",
                          count: shelf.pointList.count, toggle: { store.togglePoints(shelf.id) }) {
                Button { reset(); openNote = store.addPoint(shelf.id) } label: { glyph("plus") }
                    .buttonStyle(.plain)
                    .padding(.horizontal, -6)
                    .help(ru ? "Новый пункт" : "New point")
            }
            if open {
                VStack(spacing: 6) {
                    ForEach(Array(shelf.pointList.enumerated()), id: \.element.id) { index, point in
                        ProjectShelfPointRow(number: index + 1, point: point, tint: shelf.tint, open: openPoints.contains(point.id), ru: ru,
                                             toggle: {
                            withAnimation(.easeInOut(duration: 0.2)) { openPoints.formSymmetricDifference([point.id]) }
                        }, edit: { reset(); openNote = point.id }, menu: { pointMenu(shelf, point) })
                    }
                }
                .padding(.bottom, 4)
            }
        }
    }

    private func pointMenu(_ shelf: ProjectShelf, _ point: ProjectShelfItem) -> [NotchMenuItem] {
        [
            NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { reset(); openNote = point.id },
            .separator,
            NotchMenuItem(title: ru ? "Удалить пункт…" : "Delete the point…", symbol: "trash") { removeItem(shelf, point) },
        ]
    }

    // Blocks

    /// A project's page: a card for each block; a click opens its steps in place.
    @ViewBuilder
    private func blocksOverview(_ shelf: ProjectShelf) -> some View {
        let loose = tasks.steps(of: shelf, block: nil)
        if blockDraft {
            nameField(text: $blockName, prompt: ru ? "Название блока" : "Block name") {
                let name = blockName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.addBlock(shelf.id, name: name) }
                blockDraft = false
            } cancel: { blockDraft = false }
        }
        if shelf.blockList.isEmpty, loose.isEmpty, !blockDraft, shelf.pointList.isEmpty {
            Text(ru ? "Разбейте проект на блоки, например «Сайт» и «Видео». В блоке шаги, у шага — действия."
                    : "Split the project into blocks, say «Site» and «Video». A block holds steps, a step its actions.")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.bottom, 2)
        }
        ForEach(shelf.blockList) { block in
            blockCard(shelf, .block(block.id), name: block.name)
        }
        if !loose.isEmpty || stepIn == .loose {
            blockCard(shelf, .loose, name: ru ? "Без блока" : "No block")
        }
        if !blockDraft, shelf.blockList.isEmpty {
            Button { reset(); blockName = ""; blockDraft = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                    Text(ru ? "Новый блок" : "New block").font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity).frame(height: 34)
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(.white.opacity(0.13), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        Color.clear.frame(height: 6)
    }

    /// A block: its row, a card with its progress (and next step when folded);
    /// open, its steps hanging on a branch below, as tasks in «Фокус».
    private func blockCard(_ shelf: ProjectShelf, _ page: ProjectShelfBlockPage, name: String) -> some View {
        let list = tasks.steps(of: shelf, block: blockID(page))
        let count = tasks.stepCounts(list)
        let open = store.isOpen(shelf, page) || stepIn == page
        let next = list.first { !$0.isDone(on: tasks.today) }
        let line = count.total == 0 ? (ru ? "Шагов пока нет" : "No steps yet")
            : next.map { (ru ? "Дальше: " : "Next: ") + $0.title } ?? (ru ? "Все шаги сделаны" : "All steps done")
        let renaming = renamingBlock != nil && renamingBlock == blockID(page)
        let toggle = {
            withAnimation(.easeInOut(duration: 0.22)) {
                if open, stepIn == page { stepIn = nil }
                store.setOpen(shelf.id, page, !open)
            }
        }
        return VStack(alignment: .leading, spacing: 0) {
            if renaming, let id = blockID(page) {
                nameField(text: $blockName, prompt: ru ? "Название блока" : "Block name") {
                    let name = blockName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { store.renameBlock(shelf.id, id, name) }
                    renamingBlock = nil
                } cancel: { renamingBlock = nil }
            } else {
                HStack(spacing: 10) {
                    Button(action: toggle) {
                        HStack(spacing: 10) {
                            ProjectShelfRing(share: count.share, size: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(page == .loose ? 0.7 : 1)).lineLimit(1)
                                HStack(spacing: 5) {
                                    if count.total > 0 {
                                        Text(ru ? "\(count.done) из \(count.total)" : "\(count.done) of \(count.total)")
                                        Text("·")
                                        Text("\(Int((count.share * 100).rounded()))%").foregroundStyle(.orange)
                                    }
                                    if !open {
                                        if count.total > 0 { Text("·") }
                                        Text(line).lineLimit(1).truncationMode(.tail)
                                    }
                                }
                                .font(.system(size: 10.5)).monospacedDigit()
                                .foregroundStyle(.white.opacity(0.55))
                            }
                            Spacer(minLength: 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 12) {
                        Button { startStep(shelf, page) } label: { glyph("plus") }
                            .buttonStyle(.plain)
                            .padding(.horizontal, -6)
                            .help(ru ? "Новый шаг" : "New step")
                        if blockID(page) != nil {
                            NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12, fresh: { blockMenu(shelf, page) }) {
                                glyph("ellipsis")
                            }
                            .padding(.horizontal, -6)
                        }
                        Button(action: toggle) {
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.55))
                                .rotationEffect(.degrees(open ? 0 : -90))
                                .frame(width: 26, height: 26).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, -6)
                        .help(open ? (ru ? "Свернуть" : "Fold") : (ru ? "Показать шаги" : "Show the steps"))
                    }
                    .padding(.trailing, 2)
                }
                .frame(minHeight: 54)
                .padding(.horizontal, 10)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.6))
            }
            if open {
                // Two levels as in «Фокус»: a branch from the block's ring to
                // each step, and from a step's ring to each of its actions.
                let entries = (stepIn == page ? 1 : 0) + list.count + (list.isEmpty && stepIn != page ? 1 : 0)
                VStack(alignment: .leading, spacing: 0) {
                    if stepIn == page {
                        branched(last: entries == 1, x: 20, elbow: 24, top: 6) { stepEditor(shelf, task: nil) }
                    }
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, task in
                        let at = index + (stepIn == page ? 1 : 0)
                        branched(last: at == entries - 1, x: 20, elbow: 24, top: at == 0 ? 6 : 3) {
                            stepItem(shelf, task, in: list)
                        }
                    }
                    if list.isEmpty, stepIn != page {
                        branched(last: true, x: 20, top: 6) {
                            Text(ru ? "Шагов пока нет — «+» справа у блока" : "No steps yet: the + beside the block")
                                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.42))
                                .frame(height: 30)
                        }
                    }
                }
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
    }

    /// One step: alone, or with its actions on a branch below it.
    @ViewBuilder
    private func stepItem(_ shelf: ProjectShelf, _ task: DayTask, in list: [DayTask]) -> some View {
        if editingStep == task.id {
            stepEditor(shelf, task: task)
        } else {
            stepRow(shelf, task, in: list)
        }
    }

    /// Ten small numbers: how big something is next to the others.
    private func weightChips(_ label: String, _ value: Binding<Int>) -> some View {
        HStack(spacing: 2) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
            Spacer(minLength: 4)
            ForEach(1...10, id: \.self) { n in
                let chosen = value.wrappedValue == n
                Button { value.wrappedValue = n } label: {
                    Text("\(n)")
                        .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                        .frame(width: 19, height: 19)
                        .choice(chosen, in: Circle())
                        .foregroundStyle(.white.opacity(chosen ? 1 : 0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .help(ru ? "Вес: насколько это большое по сравнению с остальными" : "Weight: how big it is next to the others")
    }

    private func blockID(_ page: ProjectShelfBlockPage) -> UUID? {
        if case .block(let id) = page { return id }
        return nil
    }

    /// A step's own row, a card as a task in «Фокус»: a tick, or a ring once
    /// it has actions; play, its weight in the block, …, and + or the fold.
    private func stepRow(_ shelf: ProjectShelf, _ task: DayTask, in list: [DayTask]) -> some View {
        let done = task.isDone(on: tasks.today)
        let running = timer.task?.id == task.id && timer.session.hasSession && !timer.session.completed
        let parent = tasks.hasChildren(task.id)
        let progress = tasks.progress(task.id)
        return HStack(spacing: 10) {
            if parent {
                // Done by its actions, as in «Фокус»: a ring, not a tick.
                ZStack {
                    ProjectShelfRing(share: progress.share, size: 18)
                    if progress.total > 0, progress.done == progress.total {
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.orange)
                    }
                }
                .help(ru ? "Действия этого шага — в «Фокусе»; шаг закроется, когда все они отмечены"
                         : "Its actions are in «Фокус»; the step is done once all of them are")
            } else {
                Button { tasks.toggle(task.id) } label: {
                    ZStack {
                        Circle().strokeBorder(done ? Color.orange : .white.opacity(0.35), lineWidth: 1.5)
                        if done {
                            Circle().fill(Color.orange)
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                        }
                    }
                    .frame(width: 18, height: 18).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(done ? (ru ? "Снять отметку" : "Untick") : (ru ? "Отметить выполненным" : "Mark done"))
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .semibold))
                        .strikethrough(done)
                        .foregroundStyle(.white.opacity(done ? 0.4 : 1))
                        .lineLimit(1).truncationMode(.tail)
                        .help(task.title)
                    if let links = task.links, !links.isEmpty {
                        TaskLinkMark(links: links, ru: ru) { tasks.removeLink(task.id, $0.id) }.fixedSize()
                    }
                }
                HStack(spacing: 5) {
                    if parent {
                        Text(ru ? "\(progress.done) из \(progress.total)" : "\(progress.done) of \(progress.total)")
                        Text("·")
                        Text("\(Int((progress.share * 100).rounded()))%").foregroundStyle(.orange)
                    }
                    if let minutes = task.minutes {
                        if parent { Text("·") }
                        Text(ru ? "\(minutes) мин" : "\(minutes) min")
                    }
                    if !parent, task.minutes == nil {
                        Text(ru ? "\(Int((tasks.blockShare(of: task, in: list) * 100).rounded()))% блока"
                                : "\(Int((tasks.blockShare(of: task, in: list) * 100).rounded()))% of the block")
                    }
                }
                .font(.system(size: 10.5)).monospacedDigit()
                .foregroundStyle(running ? .orange : .white.opacity(0.55))
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 9) {
                if running {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(NotchTimerSupport.clockText(for: timer.session, at: timer.now))
                            .font(.system(size: 12.5, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
                    }
                }
                if task.minutes != nil, !done {
                    Button { timerOff = !tasks.play(task) } label: {
                        let paused = running && timer.session.isPaused
                        Image(systemName: running && !paused ? "pause.fill" : "play.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(running ? .black : .orange)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(running ? Color.orange : .white.opacity(0.08)))
                            .overlay(Circle().strokeBorder(.white.opacity(running ? 0 : 0.14), lineWidth: 0.75))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(running ? (ru ? "Пауза" : "Pause")
                          : (ru ? "Запустить в острове" : "Start in the island"))
                }
                if !running {
                    TaskWeightMeter(weight: task.effectiveWeight)
                        .help(ru ? "Вес шага в блоке: \(Int((tasks.blockShare(of: task, in: list) * 100).rounded()))% блока"
                                 : "The step's weight: \(Int((tasks.blockShare(of: task, in: list) * 100).rounded()))% of the block")
                }
                NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12, fresh: { stepMenu(shelf, task) }) {
                    glyph("ellipsis")
                }
                .padding(.horizontal, -6)
            }
            .padding(.trailing, 2)
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 10)
        .background(.white.opacity(running ? 0.08 : 0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(running ? Color.orange.opacity(0.45) : .white.opacity(0.065), lineWidth: running ? 1 : 0.5))
    }

    private func stepEditor(_ shelf: ProjectShelf, task: DayTask?) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField(ru ? "Что сделать" : "What to do", text: $stepTitle)
                .textFieldStyle(.plain).font(.system(size: 12.5, weight: .semibold))
                .focused($focused)
                .onSubmit { saveStep(shelf, task) }
                .onExitCommand { stepIn = nil; editingStep = nil }
            HStack(spacing: 4) {
                chip("—", on: stepMinutes == nil) { stepMinutes = nil }
                ForEach(TaskStore.minuteChoices, id: \.self) { m in
                    chip("\(m)", on: stepMinutes == m) { stepMinutes = m }
                }
                Text(ru ? "мин" : "min").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
            }
            weightChips(ru ? "Вес в блоке" : "Weight", $stepWeight)
            HStack(spacing: 8) {
                Spacer()
                pill(ru ? "Отмена" : "Cancel") { stepIn = nil; editingStep = nil }
                pill(task == nil ? (ru ? "Добавить" : "Add") : (ru ? "Сохранить" : "Save"), accent: true) { saveStep(shelf, task) }
            }
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.orange.opacity(0.2), lineWidth: 1))
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 10.5, weight: .medium)).monospacedDigit()
                .foregroundStyle(.white.opacity(on ? 1 : 0.7))
                .padding(.horizontal, 6).frame(minWidth: 22).frame(height: 20)
                .background(Capsule().fill(.white.opacity(on ? 0.14 : 0.05)))
                .overlay(Capsule().strokeBorder(on ? Color.orange.opacity(0.2) : .clear, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // Folders

    @ViewBuilder
    private func folderSection(_ shelf: ProjectShelf, _ folder: ProjectShelfFolder) -> some View {
        let folded = folder.folded ?? false
        VStack(alignment: .leading, spacing: 6) {
            if renamingFolder == folder.id {
                nameField(text: $folderName, prompt: ru ? "Название папки" : "Folder name") {
                    let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { store.renameFolder(shelf.id, folder.id, name) }
                    renamingFolder = nil
                } cancel: { renamingFolder = nil }
            } else {
                sectionHeader(open: !folded, icon: "folder.fill", tint: Color(red: 0.45, green: 0.75, blue: 1),
                              name: folder.name, count: folder.items.count,
                              toggle: { store.toggleFolder(shelf.id, folder.id) }) {
                    NotchMenuButton(title: ru ? "Добавить" : "Add", items: [], cornerRadius: 12,
                                    fresh: { folderMenu(shelf, folder) }) { glyph("plus") }
                        .padding(.horizontal, -6)
                    NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12,
                                    fresh: { folderMoreMenu(shelf, folder) }) { glyph("ellipsis") }
                        .padding(.horizontal, -6)
                }
            }
            if !folded {
                let items = store.items(folder, byValue: shelf.kind == .collection && byValue)
                let linking = linkFor == folder.id
                let entries = (linking ? 1 : 0) + items.count + (items.isEmpty && !linking ? 1 : 0)
                VStack(alignment: .leading, spacing: 0) {
                    if linking {
                        branched(last: entries == 1, x: 12, top: 0) {
                            TaskLinkField(ru: ru) { url, title in
                                store.add(shelf.id, folder.id, url: url, title: title)
                                linkFor = nil
                            } cancel: { linkFor = nil }
                        }
                    }
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        let at = index + (linking ? 1 : 0)
                        branched(last: at == entries - 1, x: 12, top: at == 0 ? 0 : 3) {
                            if editingItem == item.id {
                                nameField(text: $itemText, prompt: ru ? "Название" : "Name") {
                                    let text = itemText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !text.isEmpty { store.amendItem(shelf.id, item.id) { $0.title = text } }
                                    editingItem = nil
                                } cancel: { editingItem = nil }
                            } else {
                                itemRow(shelf, item)
                            }
                        }
                    }
                    if items.isEmpty, !linking {
                      branched(last: true, x: 12, top: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.doc").font(.system(size: 11))
                            Text(ru ? "Перетащите сюда ссылку, папку или файл" : "Drop a link, folder or file here")
                                .font(.system(size: 11))
                        }
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                      }
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            for url in urls { store.add(shelf.id, folder.id, url: url) }
            return !urls.isEmpty
        }
    }

    private func itemRow(_ shelf: ProjectShelf, _ item: ProjectShelfItem) -> some View {
        ProjectShelfItemRow(item: item, collection: shelf.kind == .collection, ru: ru,
                            open: { store.open(shelf.id, item) },
                            rate: { store.setRating(shelf.id, item.id, $0) },
                            edit: { reset(); openNote = item.id },
                            menu: { itemMenu(shelf, item) })
    }

    // MARK: Parts

    private func sectionHeader<Trailing: View>(open: Bool, icon: String, tint: Color, name: String, count: Int,
                                               toggle: @escaping () -> Void,
                                               @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 8) {
            Button(action: { withAnimation(.easeInOut(duration: 0.2)) { toggle() } }) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                        .rotationEffect(.degrees(open ? 0 : -90))
                        .frame(width: 12)
                    Image(systemName: icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tint)
                    Text(name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text("\(count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42))
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing()
        }
        .padding(.leading, 6).padding(.trailing, 4)
        .frame(height: 30)
    }

    /// The line on the left that ties a section's rows to it.
    /// One child on a branch: the line from its parent's ring or chevron at
    /// `x` turns into it with a soft corner (at `elbow` from its top, else its
    /// middle); the last one ends the line there.
    private func branched<Content: View>(last: Bool, x: CGFloat, elbow: CGFloat? = nil, top: CGFloat,
                                         @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 0) {
            ProjectShelfBranch(last: last, x: x, elbow: elbow.map { $0 + top })
                .stroke(TaskBranch.color, style: TaskBranch.style)
                .frame(width: x + 12)
            content()
                .padding(.top, top)
                .padding(.bottom, 3)
        }
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.55))
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
    }

    private func nameField(text: Binding<String>, prompt: String, save: @escaping () -> Void,
                           cancel: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            TextField(prompt, text: text)
                .textFieldStyle(.plain).font(.system(size: 12.5, weight: .medium))
                .focused($focused)
                .onSubmit(save)
                .onExitCommand(perform: cancel)
            Button(action: save) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.orange)
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: cancel) {
                Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10).padding(.trailing, 4)
        .frame(height: 34)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.2), lineWidth: 1))
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    // MARK: Actions

    private func reset() {
        // An open note closes first, and goes if nothing was written in it.
        if openNote != nil, let shelf = store.current { closeNote(shelf.id) }
        openNote = nil
        renaming = false
        folderDraftFor = nil
        renamingFolder = nil
        linkFor = nil
        editingItem = nil
        stepIn = nil
        editingStep = nil
        blockDraft = false
        renamingBlock = nil
    }

    private func startCreating(_ kind: ProjectShelfKind) {
        reset()
        draftName = ""
        draftColor = kind == .project ? 0 : 3
        creating = kind
    }

    private func finishCreating() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let kind = creating, !name.isEmpty else { return }
        store.create(name: name, kind: kind, color: draftColor)
        creating = nil
    }

    private func startStep(_ shelf: ProjectShelf, _ page: ProjectShelfBlockPage) {
        reset()
        stepTitle = ""
        stepMinutes = nil
        stepWeight = 5
        store.setOpen(shelf.id, page, true)
        stepIn = page
    }

    private func saveStep(_ shelf: ProjectShelf, _ task: DayTask?) {
        let title = stepTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let weight = stepWeight == 5 ? nil : stepWeight
        if let task {
            tasks.update(task.id, title: title, minutes: stepMinutes, daily: task.daily, breath: task.breath)
            tasks.amend(task.id) { $0.weight = weight }
            editingStep = nil
        } else {
            let id = tasks.addStep(shelf.id, block: stepIn.flatMap(blockID), title: title, minutes: stepMinutes)
            tasks.amend(id) { $0.weight = weight }
            stepTitle = ""
            // Added: the editor closes; + opens it again for the next one.
            stepIn = nil
        }
    }

    /// Back from a note: one left without a title or words goes.
    private func closeNote(_ shelf: UUID) {
        if let id = openNote, let note = store.item(shelf, id),
           note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           (note.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.removeItem(shelf, id)
        }
        withAnimation(.easeInOut(duration: 0.2)) { openNote = nil }
    }

    /// A link leaves at once; a note with words is asked about first.
    private func removeItem(_ shelf: ProjectShelf, _ item: ProjectShelfItem) {
        let words = (item.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if item.isNote, !words.isEmpty || !item.title.isEmpty {
            let alert = NSAlert()
            alert.alertStyle = .warning
            let name = item.title.isEmpty ? (ru ? "Без названия" : "Untitled") : item.title
            let point = shelf.pointList.contains { $0.id == item.id }
            alert.messageText = ru ? "Удалить \(point ? "пункт" : "заметку") «\(name)»?" : "Delete the \(point ? "point" : "note") «\(name)»?"
            alert.informativeText = ru ? "Её текст будет удалён." : "Its words will be gone."
            alert.addButton(withTitle: ru ? "Удалить" : "Delete")
            alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        if openNote == item.id { openNote = nil }
        store.removeItem(shelf.id, item.id)
    }

    /// A block with steps asks what becomes of them.
    private func confirmDelete(_ shelf: ProjectShelf, block: ProjectShelfBlock) {
        let list = tasks.steps(of: shelf, block: block.id)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = ru ? "Удалить блок «\(block.name)»?" : "Delete the block «\(block.name)»?"
        if list.isEmpty {
            alert.addButton(withTitle: ru ? "Удалить" : "Delete")
            alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        } else {
            alert.informativeText = ru
                ? "В нём \(list.count) \(Self.plural(list.count, "шаг", "шага", "шагов")). Их можно удалить вместе с блоком или оставить в проекте без блока."
                : "It has \(list.count) steps. Delete them with it, or keep them in the project without a block."
            alert.addButton(withTitle: ru ? "Удалить с шагами" : "Delete with steps")
            alert.addButton(withTitle: ru ? "Оставить шаги" : "Keep the steps")
            alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        }
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        if list.isEmpty {
            guard answer == .alertFirstButtonReturn else { return }
        } else if answer == .alertFirstButtonReturn {
            for task in list { tasks.delete(task.id) }
        } else if answer == .alertSecondButtonReturn {
            for task in list { tasks.amend(task.id) { $0.blockID = nil } }
        } else {
            return
        }
        store.deleteBlock(shelf.id, block.id)
        reset()
    }

    private func confirmDelete(_ shelf: ProjectShelf, _ folder: ProjectShelfFolder? = nil) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        if let folder {
            alert.messageText = ru ? "Удалить папку «\(folder.name)»?" : "Delete the «\(folder.name)» folder?"
            alert.informativeText = ru ? "Ссылки и заметки в ней уйдут с полки. Сами файлы и папки на Mac не тронутся."
                                       : "Its links and notes leave the shelf. Files and folders on the Mac stay as they are."
        } else {
            alert.messageText = ru ? "Удалить полку «\(shelf.name)»?" : "Delete the «\(shelf.name)» shelf?"
            alert.informativeText = ru ? "Ссылки и заметки полки уйдут. Шаги останутся в «Фокусе», файлы на Mac не тронутся."
                                       : "Its links and notes go. Its steps stay in Focus; files on the Mac stay as they are."
        }
        alert.addButton(withTitle: ru ? "Удалить" : "Delete")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let folder { store.deleteFolder(shelf.id, folder.id) } else { store.delete(shelf.id) }
    }

    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let mod10 = n % 10, mod100 = n % 100
        if mod10 == 1, mod100 != 11 { return one }
        if (2...4).contains(mod10), !(12...14).contains(mod100) { return few }
        return many
    }
}

/// One thing on a shelf: a click opens it; a collection's has its value.
struct ProjectShelfItemRow: View {
    let item: ProjectShelfItem
    let collection: Bool
    let ru: Bool
    let open: () -> Void
    let rate: (Int?) -> Void
    let edit: () -> Void
    let menu: () -> [NotchMenuItem]
    @State private var hover = false

    var body: some View {
        HStack(spacing: 9) {
            HStack(spacing: 9) {
                ProjectShelfItemIcon(item: item, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.isNote ? (item.title.isEmpty ? (ru ? "Без названия" : "Untitled") : item.title)
                                     : (item.title.isEmpty ? item.place : item.title))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(item.isNote && item.title.isEmpty ? 0.55 : 1))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(item.title)
                    if item.isNote {
                        let first = (item.body ?? "").split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
                        Text(first.isEmpty ? (ru ? "Пусто" : "Empty") : first)
                            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.46))
                            .lineLimit(1).truncationMode(.tail)
                    } else {
                        let opens = item.opens ?? 0
                        let seen = collection && opens > 0
                            ? (ru ? " · \(opens) \(EdgeDockProjectsView.plural(opens, "раз", "раза", "раз"))" : " · \(opens)×") : ""
                        Text(item.place + seen)
                            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.46))
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .onTapGesture { if item.isNote { edit() } else { open() } }
            if collection, !item.isNote {
                ProjectShelfRating(value: item.rating, set: rate)
            } else {
                // Where a click leads: out to the page or file, or into the note.
                Image(systemName: item.isNote ? "chevron.right" : "arrow.up.right").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(hover ? 0.6 : 0.3))
            }
            NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12, fresh: menu) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(hover ? 0.6 : 0.35))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .padding(.horizontal, -5)
        }
        .padding(.leading, 8).padding(.trailing, 6)
        .frame(minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.045)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.065), lineWidth: 0.5))
        .onHover { hover = $0 }
        .help(item.isNote ? (ru ? "Открыть заметку" : "Open the note") : (ru ? "Открыть" : "Open"))
    }
}


/// A project's point: its number and short title, its words below when open.
struct ProjectShelfPointRow: View {
    let number: Int
    let point: ProjectShelfItem
    let tint: Color
    let open: Bool
    let ru: Bool
    let toggle: () -> Void
    let edit: () -> Void
    let menu: () -> [NotchMenuItem]
    @State private var hover = false

    var body: some View {
        let words = (point.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                HStack(spacing: 9) {
                    Text("\(number)")
                        .font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(tint)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(tint.opacity(0.14)))
                    Text(point.title.isEmpty ? (ru ? "Без названия" : "Untitled") : point.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(point.title.isEmpty ? 0.55 : 1))
                        .lineLimit(open ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(point.title)
                    Spacer(minLength: 4)
                    if !words.isEmpty {
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(hover ? 0.7 : 0.45))
                            .rotationEffect(.degrees(open ? 0 : -90))
                    }
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                .onTapGesture { if words.isEmpty { edit() } else { toggle() } }
                NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12, fresh: menu) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(hover ? 0.6 : 0.35))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .padding(.horizontal, -5)
            }
            .frame(minHeight: 40)
            if open, !words.isEmpty {
                Text(words)
                    .font(.system(size: 11.5)).lineSpacing(2)
                    .foregroundStyle(.white.opacity(0.72))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 31).padding(.trailing, 8).padding(.bottom, 11)
            }
        }
        .padding(.leading, 8).padding(.trailing, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.045)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.065), lineWidth: 0.5))
        .onHover { hover = $0 }
    }
}

/// «Проекты | Библиотеки», as «Фокус | Идеи» on the tasks page.
struct ProjectShelfTabSwitch: View {
    @Binding var tab: ProjectShelfKind
    let ru: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment(ru ? "Проекты" : "Projects", .project)
            segment(ru ? "Библиотеки" : "Libraries", .collection)
        }
        .padding(2)
        .background(Capsule().fill(.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }

    private func segment(_ title: String, _ kind: ProjectShelfKind) -> some View {
        let on = tab == kind
        return Button { withAnimation(.easeInOut(duration: 0.2)) { tab = kind } } label: {
            Text(title)
                .font(.system(size: 11, weight: on ? .semibold : .medium))
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.5))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(on ? Color.white.opacity(0.16) : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A note open on the shelf page: its title and its words, saved as they
/// are typed; «Назад» returns to the list.
struct ProjectShelfNoteView: View {
    let shelfID: UUID
    let note: ProjectShelfItem
    /// A project's point: its words are called a description.
    var point = false
    let ru: Bool
    let back: () -> Void
    @State private var title = ""
    @State private var words = ""
    @State private var loaded = false
    @FocusState private var focus: Field?
    private enum Field { case title, words }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button(action: back) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 10.5, weight: .semibold))
                        Text(ru ? "Назад" : "Back").font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                Spacer()
                // Nothing to press: every letter is kept as it is typed.
                HStack(spacing: 4) {
                    Image(systemName: "checkmark").font(.system(size: 8.5, weight: .bold))
                    Text(ru ? "Сохранено" : "Saved").font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
                .help(ru ? "Сохраняется само, пока вы пишете" : "Kept as you type")
            }
            .frame(height: 22)
            TextField(ru ? "Название" : "Title", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .semibold))
                .focused($focus, equals: .title)
                .onSubmit { focus = .words }
            ZStack(alignment: .topLeading) {
                if words.isEmpty {
                    Text(point ? (ru ? "Описание" : "Description") : (ru ? "Текст заметки" : "The note"))
                        .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.35))
                        .padding(.top, 1).padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $words)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .focused($focus, equals: .words)
            }
            .frame(maxHeight: .infinity)
            .padding(8)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.065), lineWidth: 0.5))
        }
        // Its sides line up with «Полка»; the bottom keeps the same inset.
        .padding(.bottom, 4)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            title = note.title
            words = note.body ?? ""
            DispatchQueue.main.async { focus = note.title.isEmpty ? .title : .words }
        }
        .onChange(of: title) { _, value in
            guard loaded, value.trimmingCharacters(in: .whitespacesAndNewlines) != note.title else { return }
            ProjectShelfStore.shared.amendItem(shelfID, note.id) { $0.title = value.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        .onChange(of: words) { _, value in
            guard loaded, value != (note.body ?? "") else { return }
            ProjectShelfStore.shared.amendItem(shelfID, note.id) { $0.body = value }
        }
    }
}

/// A ring: how much of something is done.
/// The branch line of «Полка», drawn as «Фокус» draws its own: down from the
/// parent, a soft corner into the child; the corner can sit at a set height,
/// so a child with its own branch below is met at its row, not its middle.
struct ProjectShelfBranch: Shape {
    let last: Bool
    var x: CGFloat = 9
    var elbow: CGFloat?

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = elbow.map { rect.minY + $0 } ?? rect.midY
        let radius: CGFloat = 7
        path.move(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: mid - radius))
        path.addQuadCurve(to: CGPoint(x: x + radius, y: mid), control: CGPoint(x: x, y: mid))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: mid))
        if !last {
            path.move(to: CGPoint(x: x, y: mid - radius))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        return path
    }
}

struct ProjectShelfRing: View {
    let share: Double
    var size: CGFloat = 16
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 2.5)
            Circle().trim(from: 0, to: max(0, min(1, share)))
                .stroke(Color.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

