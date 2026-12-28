// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// Hands a command to the app as a `sfera://jarvis/…` link, starting the app
/// where it is not running, and waits for the answer in the bridge's folder.
/// The secret in `ai.txt` is there only while the person lets neural networks
/// in; the app gives that secret nothing but the open sections.
final class AppBridge {
    private let patience: TimeInterval = 20
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("Sfera/bridge", isDirectory: true)
    /// The app this program lies in, so a copy speaks to its own app.
    private let app: URL? = {
        let own = Bundle.main.bundleURL
        return own.pathExtension == "app" ? own : NSWorkspace.shared.urlForApplication(withBundleIdentifier: "local.valerii.sfera")
    }()

    func ask(_ command: String, _ arguments: [String: String]) -> Result<Any, ToolError> {
        guard let folder, let app else { return .failure(ToolError("Sfera Guro is not found on this Mac")) }
        guard let secret = (try? String(contentsOf: folder.appendingPathComponent("ai.txt"), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty else {
            return .failure(ToolError("Neural networks are not let into Sfera Guro. The person turns this on in Sfera Guro → Settings → Neural networks (Настройки → Нейросети)."))
        }
        let id = "ai-" + UUID().uuidString
        var link = URLComponents()
        link.scheme = "sfera"
        link.host = "jarvis"
        link.path = "/" + command
        link.percentEncodedQuery = arguments.merging(["secret": secret, "reply": id]) { $1 }
            .map { "\(Self.encoded($0.key))=\(Self.encoded($0.value))" }.sorted().joined(separator: "&")
        guard let url = link.url else { return .failure(ToolError("the command could not be written")) }

        let how = NSWorkspace.OpenConfiguration()
        how.activates = false
        how.addsToRecentItems = false
        var problem: Error?
        let sent = DispatchSemaphore(value: 0)
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: how) { _, error in
            problem = error
            sent.signal()
        }
        let deadline = Date().addingTimeInterval(patience)
        guard sent.wait(timeout: .now() + patience) == .success, problem == nil else {
            return .failure(ToolError("Sfera Guro could not be reached. Ask the person to open it."))
        }
        let file = folder.appendingPathComponent("replies/\(id).json")
        while Date() < deadline {
            if let data = try? Data(contentsOf: file) {
                try? FileManager.default.removeItem(at: file)
                guard let reply = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { break }
                if reply["ok"] as? Bool == true { return .success(reply["result"] ?? JSON()) }
                return .failure(ToolError(reply["error"] as? String ?? "Sfera Guro refused"))
            }
            Thread.sleep(forTimeInterval: 0.03)
        }
        return .failure(ToolError("Sfera Guro did not answer in time. The change may have been made: read the list before trying again."))
    }

    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")
    private static func encoded(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }
}
