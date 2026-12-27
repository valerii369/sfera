// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// MARK: - Model

/// A sticker's tint over the glass, faint so the glass stays the look.
enum StickerColor: String, CaseIterable, Codable, Identifiable {
    case red, yellow, green, mint, blue, navy, violet, pink
    var id: String { rawValue }

    var color: Color {
        switch self {
        case .red: return Color(red: 1, green: 0.32, blue: 0.3)
        case .yellow: return Color(red: 1, green: 0.84, blue: 0.25)
        case .green: return Color(red: 0.35, green: 0.85, blue: 0.3)
        case .mint: return Color(red: 0.3, green: 0.9, blue: 0.65)
        case .blue: return Color(red: 0.4, green: 0.75, blue: 1)
        case .navy: return Color(red: 0.25, green: 0.42, blue: 1)
        case .violet: return Color(red: 0.68, green: 0.42, blue: 1)
        case .pink: return Color(red: 1, green: 0.45, blue: 0.65)
        }
    }

    func title(_ ru: Bool) -> String {
        switch self {
        case .red: return ru ? "Красный" : "Red"
        case .yellow: return ru ? "Жёлтый" : "Yellow"
        case .green: return ru ? "Зелёный" : "Green"
        case .mint: return ru ? "Мятный" : "Mint"
        case .blue: return ru ? "Голубой" : "Light blue"
        case .navy: return ru ? "Синий" : "Blue"
        case .violet: return ru ? "Фиолетовый" : "Violet"
        case .pink: return ru ? "Розовый" : "Pink"
        }
    }
}

/// Where a sticker is: only in the list, on the desktop where it was left,
/// or in the stack at the top right.
enum StickerPlace: String, Codable {
    case list, desk, right
}

struct Sticker: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var body: String
    var color: StickerColor = .yellow
    var place: StickerPlace = .list
    /// The desktop window's top-left corner, in screen points.
    var x: Double?
    var y: Double?
    /// Kept where it is: the desktop sticker cannot be dragged.
    var locked = false
    var created = Date()
    /// When it last went on the desktop or to the right; the stack is newest last.
    var shownAt = Date()
}

// MARK: - Store

/// Every sticker, kept in Application Support as JSON, and the windows of
/// those on the desktop or in the stack at the right.
final class StickerStore: ObservableObject {
    static let shared = StickerStore()

    @Published private(set) var stickers: [Sticker] = []
    /// The sticker open in the page's editor, which the bridge leaves alone.
    var editingID: UUID?
    private var deskPanels: [UUID: StickerPanel] = [:]
    private var rightPanels: [UUID: StickerPanel] = [:]
    private var started = false

    static let rightChoices = [1, 2, 3]
    static var rightLimit: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.stickersRightLimit) as? Int ?? 3
        return rightChoices.contains(value) ? value : 3
    }

    private var file: URL? { DataFiles.folder?.appendingPathComponent("stickers.json") }

    func start() {
        guard !started else { return }
        started = true
        load()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.layoutRight() }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            let limit = Self.rightLimit
            let right = self.stickers.filter { $0.place == .right }.sorted { $0.shownAt < $1.shownAt }
            if right.count > limit {
                for sticker in right.prefix(right.count - limit) { self.mutate(sticker.id) { $0.place = .list } }
            }
        }
        syncWindows()
    }

    private func load() {
        guard let file else { return }
        switch SafeData.load([Sticker].self, from: file) {
        case .loaded(let saved): stickers = saved; return
        // Unreadable: set aside. Missing: no stickers yet.
        case .broken, .missing: return
        }
    }

    private func save() {
        // Before the file is read, the list here is empty, not the person's.
        guard started, let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(stickers) { SafeData.save(data, to: file) }
    }

    // MARK: Editing

    @discardableResult
    func add(title: String, body: String, color: StickerColor) -> Sticker {
        let sticker = Sticker(title: title, body: body, color: color)
        stickers.insert(sticker, at: 0)
        save()
        return sticker
    }

    func update(_ id: UUID, title: String, body: String, color: StickerColor) {
        mutate(id) { $0.title = title; $0.body = body; $0.color = color }
    }

    func delete(_ id: UUID) {
        stickers.removeAll { $0.id == id }
        save()
        syncWindows()
    }

    /// On the desktop, to the right, or back to the list. The stack keeps at
    /// most the chosen number; the oldest goes back to the list.
    func setPlace(_ id: UUID, _ place: StickerPlace) {
        if place == .right {
            let right = stickers.filter { $0.place == .right && $0.id != id }.sorted { $0.shownAt < $1.shownAt }
            let over = right.count + 1 - Self.rightLimit
            if over > 0 { for sticker in right.prefix(over) { mutate(sticker.id, sync: false) { $0.place = .list } } }
        }
        mutate(id) {
            $0.place = place
            if place != .list { $0.shownAt = Date() }
        }
    }

    func toggleLock(_ id: UUID) {
        mutate(id) { $0.locked.toggle() }
    }

    func moved(_ id: UUID, origin: CGPoint) {
        guard let index = stickers.firstIndex(where: { $0.id == id }) else { return }
        stickers[index].x = origin.x
        stickers[index].y = origin.y
        save()
    }

    private func mutate(_ id: UUID, sync: Bool = true, _ change: (inout Sticker) -> Void) {
        guard let index = stickers.firstIndex(where: { $0.id == id }) else { return }
        change(&stickers[index])
        save()
        if sync { syncWindows() }
    }

    // MARK: Windows

    /// Opens, refreshes and closes the desktop and stack windows to match.
    func syncWindows() {
        let desk = stickers.filter { $0.place == .desk }
        for (id, panel) in deskPanels where !desk.contains(where: { $0.id == id }) {
            panel.dismiss(); deskPanels[id] = nil
        }
        for (index, sticker) in desk.enumerated() {
            if let panel = deskPanels[sticker.id] {
                panel.update(sticker)
            } else {
                let panel = StickerPanel(sticker: sticker, compact: false)
                panel.setFrameTopLeftPoint(deskOrigin(sticker, index: index))
                deskPanels[sticker.id] = panel
                panel.present()
            }
        }

        let right = stickers.filter { $0.place == .right }.sorted { $0.shownAt < $1.shownAt }
        for (id, panel) in rightPanels where !right.contains(where: { $0.id == id }) {
            panel.dismiss(); rightPanels[id] = nil
        }
        for sticker in right {
            if let panel = rightPanels[sticker.id] {
                panel.update(sticker)
            } else {
                let panel = StickerPanel(sticker: sticker, compact: true)
                rightPanels[sticker.id] = panel
                layoutRight()
                panel.present(slide: true)
            }
        }
        layoutRight()
    }

    /// Where it was left; a new one near the top left, each a little lower.
    private func deskOrigin(_ sticker: Sticker, index: Int) -> CGPoint {
        if let x = sticker.x, let y = sticker.y { return CGPoint(x: x, y: y) }
        guard let screen = NSScreen.main else { return CGPoint(x: 80, y: 700) }
        let step = CGFloat(index % 6) * 28
        return CGPoint(x: screen.visibleFrame.minX + 60 + step, y: screen.visibleFrame.maxY - 40 - step)
    }

    /// The stack at the top right, below the menu bar, newest last.
    private func layoutRight() {
        guard let screen = NSScreen.main else { return }
        let order = stickers.filter { $0.place == .right }.sorted { $0.shownAt < $1.shownAt }
        var top = screen.visibleFrame.maxY - 10
        for sticker in order {
            guard let panel = rightPanels[sticker.id] else { continue }
            let size = panel.frame.size
            panel.setFrame(CGRect(x: screen.visibleFrame.maxX - size.width - 10, y: top - size.height,
                                  width: size.width, height: size.height), display: true, animate: panel.isVisible)
            top -= size.height + 8
        }
    }
}

// MARK: - Window

/// A sticker's own window: on the desktop it floats over other windows and
/// drags by its glass; in the stack it stays put.
final class StickerPanel: NSPanel {
    let compact: Bool
    private(set) var stickerID: UUID
    private var hosting: NSHostingView<StickerCard>?
    private var moveObserver: Any?

    init(sticker: Sticker, compact: Bool) {
        self.compact = compact
        stickerID = sticker.id
        super.init(contentRect: CGRect(x: 0, y: 0, width: StickerCard.width, height: 80),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        alphaValue = 0
        update(sticker)
    }

    deinit { if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) } }

    /// After a drag by the glass, where it was left.
    func dragEnded() {
        StickerStore.shared.moved(stickerID, origin: CGPoint(x: frame.minX, y: frame.maxY))
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }

    func update(_ sticker: Sticker) {
        stickerID = sticker.id
        isMovable = !compact && !sticker.locked
        let card = StickerCard(sticker: sticker, compact: compact,
                               dragEnded: { [weak self] in self?.dragEnded() })
        let width = StickerCard.width
        let measured = NSHostingController(rootView: card).sizeThatFits(in: CGSize(width: width, height: 900))
        if let hosting {
            hosting.rootView = card
        } else {
            let view = NSHostingView(rootView: card)
            view.sizingOptions = []
            contentView = view
            hosting = view
        }
        let top = frame.maxY
        let size = CGSize(width: width, height: ceil(max(compact ? 50 : 70, measured.height)))
        setFrame(CGRect(x: frame.minX, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    func present(slide: Bool = false) {
        let end = frame
        if slide { setFrame(end.offsetBy(dx: 24, dy: 0), display: false) }
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            if slide { animator().setFrame(end, display: true) }
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in self?.orderOut(nil) })
    }
}

// MARK: - Card

/// The sticker itself, the reminder card's twin: the same width, glass,
/// rim, type and close button in the corner, with the sticker's colour as
/// the bar beside the text. On the desktop the whole text, faintly tinted,
/// with pin and to-the-right beside the close button; in the stack the
/// reminder's three lines, and a click brings it back to the desktop.
struct StickerCard: View {
    static let width: CGFloat = 320

    let sticker: Sticker
    let compact: Bool
    var dragEnded: () -> Void = {}
    @AppStorage(DefaultsKey.eventAlertRim) private var rim = 100.0
    private var ru: Bool { L10n.shared.language == .ru }
    private var store: StickerStore { .shared }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Group {
            if compact { mini } else { full }
        }
        .foregroundStyle(.white)
        .background {
            ZStack {
                AlertCardBackground(shape: shape)
                if !compact {
                    shape.fill(LinearGradient(colors: [sticker.color.color.opacity(0.16), sticker.color.color.opacity(0.04)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
        }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1))
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
    }

    private var label: some View {
        Text(ru ? "Стикер" : "Sticker")
            .font(.system(size: 10.5, weight: .regular))
            .foregroundStyle(sticker.color.color)
    }

    /// The colour beside the text, as tall as it, as on the reminder.
    private func withBar<Content: View>(_ content: Content) -> some View {
        content
            .padding(.leading, 13)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5).fill(sticker.color.color).frame(width: 3)
            }
    }

    private var full: some View {
        withBar(
            VStack(alignment: .leading, spacing: 0) {
                // As tall as the buttons beside it, so the text starts below them.
                label
                    .frame(height: 22, alignment: .center)
                    .padding(.bottom, 3)
                Group {
                    if !sticker.title.isEmpty {
                        Text(sticker.title)
                            .font(.system(size: 14, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, sticker.body.isEmpty ? 0 : 5)
                    }
                    if !sticker.body.isEmpty {
                        Text(sticker.body)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                // Clicks on the text reach the glass below, which drags.
                .allowsHitTesting(false)
            }
        )
        .padding(.trailing, 14)
        .padding(.leading, 14).padding(.top, 10).padding(.bottom, 14)
        .frame(width: Self.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // Anywhere on the glass but the buttons drags the sticker, the
        // window's own drag, as the Dock previews do.
        .background(StickerDragHandle(enabled: !sticker.locked, ended: dragEnded))
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 6) {
                StickerIcon(symbol: sticker.locked ? "pin.fill" : "pin",
                            help: sticker.locked ? (ru ? "Открепить" : "Unpin") : (ru ? "Закрепить на месте" : "Pin in place"),
                            active: sticker.locked) { store.toggleLock(sticker.id) }
                StickerIcon(symbol: "arrow.right.to.line", help: ru ? "Убрать вправо" : "Move to the right") {
                    store.setPlace(sticker.id, .right)
                }
                StickerIcon(symbol: "xmark", help: ru ? "Убрать со стола" : "Take off the desktop") {
                    store.setPlace(sticker.id, .list)
                }
            }
            .padding(10)
        }
    }

    private var mini: some View {
        withBar(
            VStack(alignment: .leading, spacing: 0) {
                label
                    .padding(.bottom, 2)
                Text(sticker.title.isEmpty ? sticker.body : sticker.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, sticker.title.isEmpty || sticker.body.isEmpty ? 0 : 3.5)
                if !sticker.title.isEmpty, !sticker.body.isEmpty {
                    Text(sticker.body)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
        )
        // Room on the right for the close button in the corner.
        .padding(.trailing, 32)
        .padding(.leading, 14).padding(.vertical, 14)
        .frame(width: Self.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .onTapGesture { store.setPlace(sticker.id, .desk) }
        .help(ru ? "Открыть на рабочем столе" : "Open on the desktop")
        .overlay(alignment: .topTrailing) {
            StickerIcon(symbol: "xmark", help: ru ? "Убрать" : "Remove") {
                store.setPlace(sticker.id, .list)
            }
            .padding(10)
        }
    }
}

/// A small round icon button, as on the island's cards.
struct StickerIcon: View {
    let symbol: String
    let help: String
    var size: CGFloat = 22
    var active = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.43, weight: .semibold))
                .foregroundStyle(.white.opacity(active || hovering ? 1 : 0.8))
                .frame(width: size, height: size)
                .background(Circle().fill(.white.opacity(hovering || active ? 0.16 : 0.08)))
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

// MARK: - Side panel page

/// Every sticker in the side panel: where each one is, buttons to put it on
/// the desktop or to the right, and a new one or an edit in place.
struct EdgeDockStickersView: View {
    var preview = false
    @ObservedObject private var store = StickerStore.shared
    @State private var editing: UUID?
    @State private var adding = false
    @State private var draftTitle = ""
    @State private var draftBody = ""
    @State private var draftColor = StickerColor.yellow
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ru ? "Стикеры" : "Stickers").font(.system(size: 14, weight: .semibold))
                Spacer()
                StickerIcon(symbol: "plus", help: ru ? "Новый стикер" : "New sticker", size: 28) {
                    startDraft(nil)
                }
            }
            .frame(height: 28)
            ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 6) {
                    if adding { editor }
                    ForEach(store.stickers) { sticker in
                        if editing == sticker.id { editor } else { row(sticker) }
                    }
                    if store.stickers.isEmpty, !adding {
                        Text(ru ? "Стикеров пока нет. Нажмите +" : "No stickers yet. Press +")
                            .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                            .frame(maxWidth: .infinity).padding(.top, 30)
                    }
                }
            }
            .scrollIndicators(.hidden)
            // An editor opened low in the list scrolls into view whole.
            .onChange(of: "\(adding)|\(editing?.uuidString ?? "")") { _, _ in
                store.editingID = editing
                guard adding || editing != nil else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation(.easeInOut(duration: 0.25)) { scroller.scrollTo("sticker-editor", anchor: .bottom) }
                }
            }
            // A page closed mid-edit leaves no sticker held from the bridge.
            .onDisappear { store.editingID = nil }
            }
        }
        .padding(.horizontal, 4)
    }

    private func placeText(_ place: StickerPlace) -> String {
        switch place {
        case .desk: return ru ? "на столе" : "on the desktop"
        case .right: return ru ? "справа" : "on the right"
        case .list: return ru ? "в списке" : "in the list"
        }
    }

    private func row(_ sticker: Sticker) -> some View {
        HStack(spacing: 10) {
            Circle().fill(sticker.color.color).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(sticker.title.isEmpty ? sticker.body : sticker.title)
                    .font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(placeText(sticker.place))
                    .font(.system(size: 10.5))
                    .foregroundStyle(sticker.place == .list ? .white.opacity(0.45) : sticker.color.color.opacity(0.9))
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                StickerIcon(symbol: sticker.place == .desk ? "rectangle.on.rectangle.slash" : "rectangle.on.rectangle",
                            help: sticker.place == .desk ? (ru ? "Убрать со стола" : "Take off the desktop")
                                                         : (ru ? "На рабочий стол" : "Put on the desktop"),
                            size: 24, active: sticker.place == .desk) {
                    store.setPlace(sticker.id, sticker.place == .desk ? .list : .desk)
                }
                StickerIcon(symbol: sticker.place == .right ? "arrow.left.to.line" : "arrow.right.to.line",
                            help: sticker.place == .right ? (ru ? "Убрать справа" : "Take off the right")
                                                          : (ru ? "Вправо, к напоминаниям" : "To the right"),
                            size: 24, active: sticker.place == .right) {
                    store.setPlace(sticker.id, sticker.place == .right ? .list : .right)
                }
                NotchMenuButton(title: ru ? "Ещё" : "More", items: menu(sticker), cornerRadius: 12) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.white.opacity(0.08)))
                        .contentShape(Circle())
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.065), lineWidth: 0.5))
    }

    private func menu(_ sticker: Sticker) -> [NotchMenuItem] {
        var items = [NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { startDraft(sticker) }, .separator]
        items += StickerColor.allCases.map { color in
            NotchMenuItem(title: color.title(ru), checked: sticker.color == color) {
                store.update(sticker.id, title: sticker.title, body: sticker.body, color: color)
            }
        }
        items += [.separator, NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") { confirmDelete(sticker) }]
        return items
    }

    private func confirmDelete(_ sticker: Sticker) {
        let alert = NSAlert()
        alert.messageText = ru ? "Удалить стикер?" : "Delete this sticker?"
        alert.informativeText = sticker.title.isEmpty ? sticker.body : sticker.title
        alert.addButton(withTitle: ru ? "Удалить" : "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { store.delete(sticker.id) }
    }

    private func startDraft(_ sticker: Sticker?) {
        draftTitle = sticker?.title ?? ""
        draftBody = sticker?.body ?? ""
        draftColor = sticker?.color ?? .yellow
        editing = sticker?.id
        adding = sticker == nil
    }

    private func finishDraft(save: Bool) {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if save, !(title.isEmpty && body.isEmpty) {
            if let editing {
                store.update(editing, title: title, body: body, color: draftColor)
            } else {
                let sticker = store.add(title: title, body: body, color: draftColor)
                store.setPlace(sticker.id, .desk)
            }
        }
        editing = nil
        adding = false
    }

    private var editor: some View {
        editorBody.id("sticker-editor")
    }

    private var editorBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(ru ? "Заголовок" : "Title", text: $draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .semibold))
            TextEditor(text: $draftBody)
                .font(.system(size: 12.5))
                .scrollContentBackground(.hidden)
                .frame(height: 90)
                .overlay(alignment: .topLeading) {
                    if draftBody.isEmpty {
                        Text(ru ? "Текст стикера" : "Sticker text")
                            .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.35))
                            .padding(.leading, 5).allowsHitTesting(false)
                    }
                }
            HStack(spacing: 6) {
                ForEach(StickerColor.allCases) { color in
                    Button { draftColor = color } label: {
                        Circle().fill(color.color).frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(.white.opacity(draftColor == color ? 0.9 : 0), lineWidth: 1.5)
                                .padding(-3))
                    }
                    .buttonStyle(.plain)
                    .help(color.title(ru))
                }
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { finishDraft(save: false) }
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                Button(ru ? "Сохранить" : "Save") { finishDraft(save: true) }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.14)))
            }
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(draftColor.color.opacity(0.5), lineWidth: 1))
    }
}

/// The glass under a desktop sticker's content: a mouse-down there moves the
/// window, unless the sticker is pinned in place.
private struct StickerDragHandle: NSViewRepresentable {
    let enabled: Bool
    let ended: () -> Void

    func makeNSView(context: Context) -> HandleView { HandleView() }

    func updateNSView(_ view: HandleView, context: Context) {
        view.enabled = enabled
        view.ended = ended
    }

    final class HandleView: NSView {
        var enabled = true
        var ended: () -> Void = {}

        override var mouseDownCanMoveWindow: Bool { enabled }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard enabled, let window else { return }
            window.performDrag(with: event)
            ended()
        }
    }
}
