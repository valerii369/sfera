// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

// Claude, ChatGPT, Codex and the like start this program and speak MCP with
// it, one JSON message a line. It keeps nothing and decides nothing: every
// call becomes a command of the app, which checks it by itself.
setvbuf(stdout, nil, _IOLBF, 0)
let bridge = AppBridge()
let server = MCPServer(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0",
                       tools: SferaTools.all) { bridge.ask($0, $1) }
while let line = readLine(strippingNewline: true) {
    if let answer = server.answer(to: line) { print(answer) }
}
