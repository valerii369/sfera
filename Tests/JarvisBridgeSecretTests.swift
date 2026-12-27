// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// Only a program that can read the secret's file gets a command through.
enum JarvisBridgeSecretTests {
    static func run(_ suite: TestSuite) {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("JarvisBridgeSecretTests-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
            try? files.removeItem(at: root)
        }
        let folder = root.appendingPathComponent("bridge", isDirectory: true)
        let file = folder.appendingPathComponent(JarvisBridgeSecret.fileName)
        func mode(_ url: URL) -> Int { ((try? files.attributesOfItem(atPath: url.path))?[.posixPermissions] as? NSNumber)?.intValue ?? 0 }

        suite.expect(!JarvisBridgeSecret.accepts(nil, in: folder) && files.fileExists(atPath: file.path),
                     "a command without the secret is refused, and the secret is made for the next one")
        let secret = JarvisBridgeSecret.current(in: folder) ?? ""
        suite.expect(secret.count == 64 && JarvisBridgeSecret.current(in: folder) == secret, "the secret is long and stays the same")
        suite.expect(mode(file) == 0o600 && mode(folder) == 0o700, "only its owner can read the secret")
        suite.expect(JarvisBridgeSecret.accepts(secret, in: folder), "the secret lets a command in")
        suite.expect(["", "0", String(secret.dropLast()), secret + "0", String(repeating: "0", count: 64), secret.uppercased() + " "]
            .allSatisfy { !JarvisBridgeSecret.accepts($0, in: folder) }, "nothing but the whole secret does")
        try? Data().write(to: file)
        suite.expect(!JarvisBridgeSecret.accepts("", in: folder) && JarvisBridgeSecret.current(in: folder)?.count == 64,
                     "an emptied file opens nothing and is made anew")
        suite.expect(JarvisBridgeSecret.current(in: folder) != secret, "a new secret is a different one")
        try? files.removeItem(at: folder)
        try? files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)
        suite.expect(JarvisBridgeSecret.current(in: folder) == nil && !JarvisBridgeSecret.accepts("", in: folder)
                     && !JarvisBridgeSecret.accepts(secret, in: nil), "with nowhere to keep a secret nothing is let in")

        // The receiver asks for it before anything runs and never writes it down.
        let source = (try? String(contentsOfFile: "Sources/Sfera/Services/JarvisBridge/JarvisBridge.swift", encoding: .utf8)) ?? ""
        let gate = source.range(of: "command == .ping || JarvisBridgeSecret.accepts(")
        let start = source.range(of: "        run(command, query) { result in")
        suite.expect(gate != nil && start != nil && gate!.lowerBound < start!.lowerBound
                     && source.components(separatedBy: "run(command, query)").count == 2,
                     "every command but ping passes the check first")
        suite.expect(source.contains("$0.key != \"reply\" && $0.key != JarvisBridgeSecret.parameter"), "the secret stays out of the log")
    }
}
