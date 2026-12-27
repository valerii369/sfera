// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// What Jarvis said, kept for the island's «Джарвис» page.
struct JarvisMessage: Identifiable, Equatable {
    let id = UUID()
    let title: String?
    let text: String
    let date = Date()
}

/// What Jarvis asked for: a link, a picture or any text.
struct JarvisQuestion: Equatable {
    let id: String
    let prompt: String
    let kind: String
    let date = Date()
}

/// Jarvis in the island: its answers (a banner, and the page keeps the last
/// ones in full) and the way back to it, a link, a text or a picture given on
/// the page. What is given waits as a file in `bridge/inbox` (owner only)
/// until Jarvis takes it with `island/inbox`. Answers live in memory only.
final class JarvisIsland: ObservableObject {
    static let shared = JarvisIsland()

    @Published private(set) var messages: [JarvisMessage] = []
    @Published private(set) var question: JarvisQuestion?
    /// The last thing given, for the page's own «sent» mark.
    @Published private(set) var lastSent: Date?
    /// What is typed in the page's field: kept while the island closes.
    @Published var draft = ""
    /// The island was pinned open by a question, to let go once answered.
    private var pinnedByAsk = false

    static let keep = 30

    /// Answers as banners in the island.
    static var answersOn: Bool { UserDefaults.standard.object(forKey: DefaultsKey.jarvisIslandAnswers) as? Bool ?? true }
    /// The page that takes links and pictures.
    static func inputOn(in defaults: UserDefaults = .standard) -> Bool {
        (defaults.object(forKey: DefaultsKey.jarvisBridgeEnabled) as? Bool ?? true)
            && (defaults.object(forKey: DefaultsKey.jarvisIslandInput) as? Bool ?? true)
    }

    static var ru: Bool { L10n.shared.language == .ru }
    static var name: String { ru ? "Джарвис" : "Jarvis" }

    private static var inbox: URL? { JarvisBridge.folder?.appendingPathComponent("inbox", isDirectory: true) }

    // MARK: Answers

    /// Keeps the answer for the page and, with answers on, shows it as a
    /// banner. Whether the banner showed.
    @discardableResult
    func say(_ text: String, title: String?) -> Bool {
        messages.insert(JarvisMessage(title: title, text: text), at: 0)
        if messages.count > Self.keep { messages.removeLast(messages.count - Self.keep) }
        guard Self.answersOn else { return false }
        let heading = title ?? Self.name
        let content = NotchNotificationContent(app: Self.name, title: heading, subtitle: "", body: text)
        return NotchService.shared.show(NotchNotice(event: .jarvis, title: heading, detail: text,
                                                    symbol: "waveform", notification: content))
    }

    // MARK: Asking

    /// Puts the question on the page and opens the island on it, pinned,
    /// with the field ready to paste into. The question's id.
    @discardableResult
    func ask(_ prompt: String, kind: String) -> String {
        let id = "q" + UUID().uuidString.prefix(8).lowercased()
        question = JarvisQuestion(id: id, prompt: prompt, kind: kind)
        if Self.pageShown {
            let notch = NotchService.shared
            // A second question while the first one holds the island keeps its hold.
            pinnedByAsk = pinnedByAsk || !notch.pinned
            notch.open(.jarvis, pinned: true, takeFocus: true)
        }
        return id
    }

    /// The page is on and among the island's chosen pages.
    static var pageShown: Bool { inputOn() && NotchSupport.modules().contains(.jarvis) }

    func dismissQuestion() {
        question = nil
        letGo()
    }

    /// The island a question pinned goes back to its usual self.
    private func letGo() {
        guard pinnedByAsk else { return }
        pinnedByAsk = false
        let notch = NotchService.shared
        guard notch.pinned else { return }
        notch.pinned = false
        if notch.expanded, notch.selected == .jarvis { notch.collapse() }
    }

    // MARK: Giving

    /// A link or a text from the page's field.
    @discardableResult
    func send(text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return deliver(["text": String(trimmed.prefix(20_000)), "kind": Self.looksLikeLink(trimmed) ? "link" : "text"])
    }

    /// The picture on the clipboard (a screenshot, an image or a copied
    /// image file). Whether there was one and it was handed over.
    @discardableResult
    func sendClipboardImage() -> Bool {
        guard let image = Self.clipboardImage(), let png = Self.png(image) else { return false }
        return deliver(["kind": "image"], image: png)
    }

    private static func clipboardImage() -> NSImage? {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let file = urls.first, let image = NSImage(contentsOf: file), image.isValid { return image }
        guard board.canReadObject(forClasses: [NSImage.self], options: nil) else { return nil }
        return (board.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage])?.first
    }

    private static func png(_ image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    private static func looksLikeLink(_ text: String) -> Bool {
        guard !text.contains(" "), let url = URL(string: text), let scheme = url.scheme?.lowercased() else { return false }
        return ["http", "https"].contains(scheme) && url.host != nil
    }

    /// One item in the inbox: its JSON, and the picture beside it.
    private func deliver(_ fields: [String: Any], image: Data? = nil) -> Bool {
        guard let base = JarvisBridge.folder, let inbox = Self.inbox,
              PrivateFileStore.createDirectory(at: base, container: base),
              PrivateFileStore.createDirectory(at: inbox, container: base) else { return false }
        let id = "i" + String(Int(Date().timeIntervalSince1970 * 1000)) + "-" + UUID().uuidString.prefix(4).lowercased()
        var item = fields
        item["id"] = id
        item["at"] = JarvisBridge.timeFormat.string(from: Date())
        if let question {
            item["question"] = question.id
            item["prompt"] = question.prompt
        }
        if let image {
            let file = inbox.appendingPathComponent("\(id).png")
            guard PrivateFileStore.write(image, to: file) else { return false }
            item["image"] = file.path
        }
        guard let data = try? JSONSerialization.data(withJSONObject: item, options: [.sortedKeys]),
              PrivateFileStore.write(data, to: inbox.appendingPathComponent("\(id).json")) else { return false }
        question = nil
        lastSent = Date()
        letGo()
        return true
    }

    /// Everything given and not yet taken, oldest first; taken, the items
    /// leave the inbox. Pictures stay a day for Jarvis to read, then go.
    func take() -> [[String: Any]] {
        guard let inbox = Self.inbox else { return [] }
        let manager = FileManager.default
        let files = ((try? manager.contentsOfDirectory(at: inbox, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
        var items: [[String: Any]] = []
        for file in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if let data = try? Data(contentsOf: file),
               let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { items.append(item) }
            try? manager.removeItem(at: file)
        }
        // A picture handed back now stays its day from now, however long it waited.
        let taken = Set(items.compactMap { $0["id"] as? String })
        for id in taken {
            let picture = inbox.appendingPathComponent("\(id).png")
            if manager.fileExists(atPath: picture.path) {
                try? manager.setAttributes([.modificationDate: Date()], ofItemAtPath: picture.path)
            }
        }
        let limit = Date().addingTimeInterval(-86_400)
        for file in files where file.pathExtension == "png" && !taken.contains(file.deletingPathExtension().lastPathComponent) {
            if let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               date < limit { try? manager.removeItem(at: file) }
        }
        return items
    }
}

/// The bridge's island commands.
extension JarvisBridge {
    /// An answer: a banner (with answers on) and a line on the page.
    static func islandSay(_ query: [String: String]) -> Outcome {
        guard let words = text(query, "text", limit: 4000) else { return .failure("text= is required") }
        let shown = JarvisIsland.shared.say(words, title: text(query, "title", limit: 80))
        return .success(["kept": true, "shown": shown,
                         "answersOn": JarvisIsland.answersOn])
    }

    /// A question: the page opens on it, ready to paste into. What is given
    /// comes back through island/inbox, marked with this question's id.
    static func islandAsk(_ query: [String: String]) -> Outcome {
        guard JarvisIsland.inputOn() else { return .failure("taking links and pictures in the island is off in Sfera Guro settings") }
        guard let prompt = text(query, "prompt", limit: 300) ?? text(query, "text", limit: 300) else {
            return .failure("prompt= is required")
        }
        let kind = (query["kind"] ?? "any").lowercased()
        guard ["link", "image", "text", "any"].contains(kind) else { return .failure("kind= must be link, image, text or any") }
        let id = JarvisIsland.shared.ask(prompt, kind: kind)
        var reply: [String: Any] = ["question": id,
                                    "opened": NotchService.shared.expanded && NotchService.shared.selected == .jarvis]
        if !JarvisIsland.pageShown { reply["note"] = "the Jarvis page is hidden in the island's settings: the question waits there" }
        return .success(reply)
    }

    static func islandOpen() -> Outcome {
        guard JarvisIsland.inputOn() else { return .failure("the island's Jarvis page is off in Sfera Guro settings") }
        guard JarvisIsland.pageShown else { return .failure("the Jarvis page is hidden in the island's settings") }
        NotchService.shared.open(.jarvis, pinned: false, takeFocus: true)
        return .success(["opened": NotchService.shared.expanded && NotchService.shared.selected == .jarvis])
    }
}

