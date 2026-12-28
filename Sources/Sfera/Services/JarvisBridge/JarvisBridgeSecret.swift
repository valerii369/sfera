// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation
import Security

/// What tells Jarvis from a web page: any page can open a `sfera://` link,
/// but only a program of this person can read a file of theirs. The app makes
/// the secret itself and every command has to bring it as `secret=`.
enum JarvisBridgeSecret {
    static let fileName = "secret.txt"
    static let parameter = "secret"
    static let refusal = "secret required"

    /// The secret in the bridge's folder, made when there is none. Nil when it
    /// can be neither read nor written: then no command is let in.
    static func current(in folder: URL, name: String = fileName) -> String? {
        let file = folder.appendingPathComponent(name)
        if let data = try? Data(contentsOf: file), let saved = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines), isWellFormed(saved) { return saved }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess,
              PrivateFileStore.createDirectory(at: folder, container: folder) else { return nil }
        let made = bytes.map { String(format: "%02x", $0) }.joined()
        PrivateFileStore.write(Data(made.utf8), to: file)
        return (try? Data(contentsOf: file)) == Data(made.utf8) ? made : nil
    }

    static func accepts(_ given: String?, in folder: URL?, name: String = fileName) -> Bool {
        guard let folder, let wanted = current(in: folder, name: name), let given else { return false }
        let a = Array(given.utf8), b = Array(wanted.utf8)
        // Every character is looked at, so the time taken tells nothing.
        return a.count == b.count && zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private static func isWellFormed(_ text: String) -> Bool {
        text.count == 64 && text.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}
