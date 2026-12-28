// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// Ways to tell a neural network's program about `sfera-mcp`. Nothing of
/// theirs is changed from here: Claude asks the person itself, the others
/// are given what to paste.
enum AIConnect {
    static let claudeID = "com.anthropic.claudefordesktop"

    /// The program that speaks MCP, inside this app.
    static var program: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/sfera-mcp") }

    /// Not yet where it will stay: run from the disk image or a download, the
    /// path would lead nowhere tomorrow.
    static var isSettled: Bool {
        let path = program.path
        return !path.contains("/AppTranslocation/") && !path.hasPrefix("/Volumes/") && FileManager.default.isExecutableFile(atPath: path)
    }

    static var hasClaude: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: claudeID) != nil }

    static func codeCommand(_ path: String) -> String { "claude mcp add --scope user sfera-guro -- '\(path.replacingOccurrences(of: "'", with: "'\\''"))'" }

    /// What Claude reads from the extension: it starts the program inside the
    /// app, so an update of the app is an update of this too.
    static func manifest(program: String, version: String, ru: Bool) -> [String: Any] {
        ["manifest_version": "0.3",
         "name": "sfera-guro",
         "display_name": "Sfera Guro",
         "version": version,
         "description": ru ? "Задачи, идеи, проекты, календарь и сферы Sfera Guro на этом Mac" : "Tasks, ideas, projects, calendar and spheres of Sfera Guro on this Mac",
         "author": ["name": "Sfera Guro"],
         "icon": "icon.png",
         "server": ["type": "binary", "entry_point": "server/sfera-mcp",
                    "mcp_config": ["command": program, "args": [String](), "env": [String: String]()] as [String: Any]] as [String: Any],
         "compatibility": ["platforms": ["darwin"]]]
    }

    /// Writes the extension and opens it in Claude, which shows what it is
    /// and asks before it takes it. Says what went wrong, if anything did.
    static func connectClaude(ru: Bool, done: @escaping (String?) -> Void) {
        let failed = ru ? "Не получилось подготовить подключение" : "The connection could not be prepared"
        guard let claude = NSWorkspace.shared.urlForApplication(withBundleIdentifier: claudeID) else {
            done(ru ? "Claude не установлен на этом Mac" : "Claude is not installed on this Mac")
            return
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let icon = NSApp.applicationIconImage.flatMap { image -> Data? in
            let small = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { image.draw(in: $0); return true }
            return small.tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:])
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let file = pack(manifest(program: program.path, version: version, ru: ru), icon: icon)
            DispatchQueue.main.async {
                guard let file else { done(failed); return }
                NSWorkspace.shared.open([file], withApplicationAt: claude, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                    DispatchQueue.main.async { done(error == nil ? nil : failed) }
                }
            }
        }
    }

    /// The extension as a file in a temporary folder of its own.
    static func pack(_ manifest: [String: Any], icon: Data?) -> URL? {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("sfera-claude-\(UUID().uuidString)", isDirectory: true)
        let inside = root.appendingPathComponent("extension", isDirectory: true), server = inside.appendingPathComponent("server", isDirectory: true)
        let out = root.appendingPathComponent("Sfera Guro.mcpb")
        do {
            try files.createDirectory(at: server, withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
                .write(to: inside.appendingPathComponent("manifest.json"))
            try icon?.write(to: inside.appendingPathComponent("icon.png"))
            try files.copyItem(at: program, to: server.appendingPathComponent("sfera-mcp"))
            let zip = Process()
            zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            zip.arguments = ["-c", "-k", "--norsrc", inside.path, out.path]
            try zip.run()
            zip.waitUntilExit()
            try? files.removeItem(at: inside)
            return zip.terminationStatus == 0 ? out : nil
        } catch {
            try? files.removeItem(at: root)
            return nil
        }
    }
}
