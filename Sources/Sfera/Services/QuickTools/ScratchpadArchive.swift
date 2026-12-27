import AppKit
import Foundation

/// Keeps pads instead of losing them: a closed pad, or one the retention
/// period clears, is appended to one chosen document, one entry after another
/// under its name and the time it was filed.
enum ScratchpadArchive {
    static var path: String {
        (UserDefaults.standard.string(forKey: DefaultsKey.scratchpadArchivePath) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static var url: URL? { path.isEmpty ? nil : URL(fileURLWithPath: path) }
    /// Closing and expiry file the pad only with a document chosen and the switch on.
    static var filesOnClose: Bool {
        url != nil && UserDefaults.standard.bool(forKey: DefaultsKey.scratchpadArchiveOnClose)
    }

    /// The pad menus' pair of checked choices. Filing asks for a document
    /// first when none is chosen yet; cancelling that leaves it off.
    static func setFilesOnClose(_ on: Bool) {
        guard on else { UserDefaults.standard.set(false, forKey: DefaultsKey.scratchpadArchiveOnClose); return }
        if url != nil { UserDefaults.standard.set(true, forKey: DefaultsKey.scratchpadArchiveOnClose); return }
        choose { chosen in
            if chosen { UserDefaults.standard.set(true, forKey: DefaultsKey.scratchpadArchiveOnClose) }
        }
    }

    static func entry(name: String, text: String, date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.shared.language == .ru ? "ru_RU" : "en_US")
        formatter.dateFormat = "d MMM yyyy, HH:mm"
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return "## \(name) — \(formatter.string(from: date))\n\n\(body)\n\n---\n\n"
    }

    /// Appends one pad; an empty pad files nothing and counts as done.
    @discardableResult
    static func append(name: String, text: String, date: Date = Date()) -> Bool {
        guard let url else { return false }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }
        guard let data = entry(name: name, text: text, date: date).data(using: .utf8) else { return false }
        do {
            let manager = FileManager.default
            if !manager.fileExists(atPath: url.path) {
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                return true
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
            return true
        } catch {
            return false
        }
    }

    /// Picks the document: an existing file or a new one.
    static func choose(completion: @escaping (Bool) -> Void) {
        let panel = NSSavePanel()
        panel.title = strings.chooseTitle
        panel.prompt = strings.choosePrompt
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText, .plainText]
        panel.allowsOtherFileTypes = true
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = url?.lastPathComponent ?? strings.defaultFileName
        if let folder = url?.deletingLastPathComponent() { panel.directoryURL = folder }
        NSApp.activate(ignoringOtherApps: true)
        let response = panel.runModal()
        guard response == .OK, let picked = panel.url else { completion(false); return }
        UserDefaults.standard.set(picked.path, forKey: DefaultsKey.scratchpadArchivePath)
        completion(true)
    }

    static func reveal() {
        guard let url else { return }
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    struct Strings {
        let section: String
        let document: String
        let noDocument: String
        let choose: String
        let chooseTitle: String
        let choosePrompt: String
        let defaultFileName: String
        let show: String
        let onClose: String
        let caption: String
        let appendAction: String
        let appended: String
        let appendFailed: String
        let closeKeepsMessage: String
        let closeSaves: String
        let closeDiscards: String
    }

    static var strings: Strings {
        L10n.shared.language == .ru ? ru : en
    }

    static let ru = Strings(
        section: "Документ для черновиков",
        document: "Документ",
        noDocument: "Не выбран",
        choose: "Выбрать…",
        chooseTitle: "Документ для черновиков",
        choosePrompt: "Выбрать",
        defaultFileName: "Черновики.md",
        show: "Показать в Finder",
        onClose: "При закрытии",
        caption: "Закрытый черновик, а также очищенный автоматически, дописывается в конец документа: название, дата и текст, один за другим.",
        appendAction: "Дописать в документ",
        appended: "Дописано в документ",
        appendFailed: "Не удалось дописать в документ",
        closeKeepsMessage: "«%@» будет дописан в документ и закрыт.",
        closeSaves: "При закрытии — дописывать в документ",
        closeDiscards: "При закрытии — не сохранять"
    )

    static let en = Strings(
        section: "Pad archive",
        document: "Document",
        noDocument: "None",
        choose: "Choose…",
        chooseTitle: "Document for pads",
        choosePrompt: "Choose",
        defaultFileName: "Scratchpad.md",
        show: "Show in Finder",
        onClose: "On close",
        caption: "A closed pad, or one cleared automatically, is appended to the end of the document: name, date and text, one after another.",
        appendAction: "Append to document",
        appended: "Appended to document",
        appendFailed: "Couldn't append to the document",
        closeKeepsMessage: "“%@” will be appended to the document and closed.",
        closeSaves: "On close — append to document",
        closeDiscards: "On close — don't keep"
    )
}
