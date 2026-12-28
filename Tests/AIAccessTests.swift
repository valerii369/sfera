// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// A neural network gets only what the person left open, and the program that
/// speaks MCP with it says plainly what went wrong.
enum AIAccessTests {
    static func run(_ suite: TestSuite) {
        access(suite)
        speech(suite)
        tools(suite)
        longText(suite)
    }

    /// Jarvis's text to copy: the island as usual, then taller, then wider too.
    private static func longText(_ suite: TestSuite) {
        for layout in [NotchSize.compact, .spacious, .custom] {
            var island = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32, cameraWidth: 185, layout: layout,
                                       menuBarHeight: 32, customWidth: 520, customHeight: 260)
            let usual = island.expandedSize(module: .jarvis)
            suite.expect(island.expandedSize(module: .jarvis, jarvisHeight: 20) == usual, "a short text keeps the island as it is")
            island.widen(forText: 60)
            suite.expect(island.expandedSize(module: .jarvis) == usual, "and does not widen it")
            let taller = island.expandedSize(module: .jarvis, jarvisHeight: 9000)
            suite.expect(abs(taller.height - usual.height * 1.5) < 0.5 && taller.width == usual.width, "a longer one makes it at most half as tall again")
            island.widen(forText: 9000)
            suite.expect(abs(island.expandedSize(module: .jarvis, jarvisHeight: 9000).width - usual.width * 1.5) < 0.5, "one that still does not fit makes it half as wide again")
            suite.expect(island.expandedSize(module: .jarvis, detail: true, jarvisHeight: 9000).height <= max(usual.height, island.expandedSize(module: .jarvis, detail: true).height),
                         "a detail is no taller for it")
        }
    }

    private static func access(_ suite: TestSuite) {
        let name = "local.valerii.sfera.tests.ai.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AIAccessTests-\(UUID().uuidString)", isDirectory: true)
        let file = folder.appendingPathComponent(AIAccess.secretFile)
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: folder) }

        AIAccess.settle(in: folder, defaults)
        suite.expect(!AIAccess.isOn(defaults) && !FileManager.default.fileExists(atPath: file.path), "neural networks are not let in until the person says so")
        let jarvis = JarvisBridgeSecret.current(in: folder) ?? ""
        defaults.set(true, forKey: DefaultsKey.aiAccessOn)
        AIAccess.settle(in: folder, defaults)
        let secret = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        suite.expect(secret.count == 64 && secret != jarvis && AIAccess.accepts(secret, in: folder, defaults), "once let in they have a secret of their own")
        suite.expect(!AIAccess.accepts(jarvis, in: folder, defaults) && !JarvisBridgeSecret.accepts(secret, in: folder), "neither secret opens the other's door")
        suite.expect(((try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] as? NSNumber)?.intValue == 0o600, "only its owner reads it")
        defaults.set(false, forKey: DefaultsKey.aiAccessOn)
        suite.expect(!AIAccess.accepts(secret, in: folder, defaults), "turned off, the secret opens nothing at once")
        AIAccess.settle(in: folder, defaults)
        suite.expect(!FileManager.default.fileExists(atPath: file.path), "turned off, the secret is taken away")

        let first = AIAccess.open(defaults)
        suite.expect(first == [.tasks, .ideas, .projects, .calendar, .spheres], "money, state and the scratchpad are closed at first")
        suite.expect(AIAccess.refusal("tasks/add", open: first) == nil && AIAccess.refusal("ai/access", open: []) == nil, "an open section is let in")
        suite.expect(AIAccess.refusal("finance/list", open: first)?.contains("closed") == true && AIAccess.refusal("tasks/list", open: []) != nil, "a closed one is not")
        AIAccess.set(.money, open: true, defaults)
        AIAccess.set(.tasks, open: false, defaults)
        suite.expect(AIAccess.open(defaults) == [.ideas, .projects, .calendar, .spheres, .money], "each section is opened and closed by itself")
        let every = Set(AIAccess.Section.allCases)
        let source = (try? String(contentsOfFile: "Sources/Sfera/Services/JarvisBridge/JarvisBridge.swift", encoding: .utf8)) ?? ""
        let named = AIAccess.Section.allCases.flatMap(\.commands)
        suite.expect(Set(named).count == named.count && named.allSatisfy { source.contains("= \"\($0)\"") }, "every command let in is one the app has, in one section")
        suite.expect(!named.contains { $0.hasSuffix("/delete") || $0.hasSuffix("/undo") || $0.hasSuffix("/move") }, "nothing let in deletes or moves money")
        suite.expect(["settings/set", "tasks/delete", "calendar/delete", "recorder/start", "island/say", "ping", "nothing"].allSatisfy { AIAccess.refusal($0, open: every) != nil },
                     "with everything open, the rest of the app stays Jarvis's")
        let door = source.range(of: "if AIAccess.accepts("), rule = source.range(of: "AIAccess.refusal(name, open: AIAccess.open())"), go = source.range(of: "perform(command, query, as: line")
        suite.expect(door != nil && rule != nil && go != nil && door!.lowerBound < rule!.lowerBound && rule!.lowerBound < go!.lowerBound, "the rule comes before the command")
    }

    private static func object(_ line: String?) -> JSON {
        (line.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }) as? JSON ?? [:]
    }

    private static func speech(_ suite: TestSuite) {
        let server = MCPServer(version: "9.9", tools: SferaTools.all) { _, _ in .success(["said": "две\nстроки"]) }
        func ask(_ text: String) -> JSON { object(server.answer(to: text)) }
        let old = ask(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}"#)["result"] as? JSON
        suite.expect(old?["protocolVersion"] as? String == "2025-06-18" && (old?["capabilities"] as? JSON)?["tools"] != nil && old?["resultType"] == nil, "an older client is met in its own version")
        let strange = ask(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"1999-01-01"}}"#)["result"] as? JSON
        suite.expect(strange?["protocolVersion"] as? String == "2025-11-25", "an unknown version is offered the newest of the older ones")
        suite.expect(server.answer(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil && server.answer(to: "  ") == nil, "a notification is not answered")
        let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#
        let found = ask(#"{"jsonrpc":"2.0","id":"d","method":"server/discover","params":{\#(meta)}}"#)
        suite.expect(found["id"] as? String == "d" && (found["result"] as? JSON)?["supportedVersions"] as? [String] == ["2026-07-28"]
                     && (found["result"] as? JSON)?["resultType"] as? String == "complete", "a new client finds the new version")
        let wrong = ask(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2030-01-01"}}}"#)["error"] as? JSON
        suite.expect(wrong?["code"] as? Int == -32022 && ((wrong?["data"] as? JSON)?["supported"] as? [String]) == ["2026-07-28"], "a version not known yet is refused with the one that is")
        suite.expect((ask("{oops")["error"] as? JSON)?["code"] as? Int == -32700 && (ask(#"{"jsonrpc":"2.0","id":2,"method":"no/such"}"#)["error"] as? JSON)?["code"] as? Int == -32601
                     && (ask(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"nope"}}"#)["error"] as? JSON)?["code"] as? Int == -32602, "what is not understood is said so")
        let line = server.answer(to: #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"sfera_status","arguments":{},\#(meta)}}"#) ?? ""
        let result = object(line)["result"] as? JSON
        suite.expect(!line.contains("\n") && result?["isError"] as? Bool == false && ((result?["content"] as? [JSON])?.first?["text"] as? String)?.contains("две") == true, "an answer is one line whatever is in it")
    }

    private static func tools(_ suite: TestSuite) {
        let all = SferaTools.all, names = all.map(\.name)
        suite.expect(Set(names).count == names.count && names.allSatisfy { $0.hasPrefix("sfera_") && $0.count <= 60 }, "every tool has a name of its own")
        var calls: [(String, [String: String])] = []
        let server = MCPServer(version: "1", tools: all) { command, arguments in
            calls.append((command, arguments))
            if arguments["title"] == "нет" { return .failure(ToolError("no")) }
            return .success(["id": "ID-\(calls.count)"])
        }
        func use(_ name: String, _ arguments: JSON) -> (text: String, failed: Bool) {
            let data = (try? JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": name, "arguments": arguments]])) ?? Data()
            let result = object(server.answer(to: String(decoding: data, as: UTF8.self)))["result"] as? JSON
            return ((result?["content"] as? [JSON])?.first?["text"] as? String ?? "", result?["isError"] as? Bool ?? true)
        }
        let made = use("sfera_tasks_add", ["tasks": [["title": "Раз", "daily": true, "minutes": 15, "subtasks": [["title": "а"], ["title": "б", "minutes": 5]]], ["title": "нет"], ["title": "Два"]]])
        suite.expect(calls.map(\.0) == ["tasks/add", "tasks/subtask", "tasks/subtask", "tasks/add", "tasks/add"]
                     && calls[0].1 == ["title": "Раз", "daily": "1", "minutes": "15"] && calls[1].1 == ["title": "а", "parent": "ID-1"], "tasks go in one by one, steps under their own")
        suite.expect(!made.failed && made.text.contains("\"failed\"") && made.text.contains("\"item\":2"), "one that did not go in is named, the rest stay")
        calls = []
        suite.expect(use("sfera_tasks_add", ["tasks": [["title": "нет"]]]).failed, "nothing done is a failure")
        calls = []
        let bad: [(String, JSON, String)] = [
            ("sfera_tasks_add", [:], "tasks is required"), ("sfera_tasks_add", ["tasks": [JSON]()], "tasks must have"),
            ("sfera_tasks_add", ["tasks": [["title": "x", "minutes": 9999]]], "tasks[0].minutes must be"), ("sfera_tasks_add", ["tasks": [["title": "x", "minutes": true]]], "whole number"),
            ("sfera_tasks_add", ["tasks": [["title": "x", "path": "/"]]], "is not known"), ("sfera_task_done", ["id": "1", "done": "yes"], "true or false"),
            ("sfera_tasks_list", ["when": "never"], "one of"), ("sfera_ideas_add", ["ideas": [["text": String(repeating: "я", count: 2001)]]], "longer")]
        suite.expect(bad.allSatisfy { let got = use($0.0, $0.1); return got.failed && got.text.contains($0.2) } && calls.isEmpty, "a wrong call says what is wrong and nothing runs")
        _ = use("sfera_task_done", ["id": "7", "done": false])
        _ = use("sfera_money_spend", ["spendings": [["amount": 12.5, "note": "кофе"]]])
        _ = use("sfera_spheres_add_points", ["points": ["я спокоен\nи твёрд", "я смел"]])
        _ = use("sfera_spheres_sort", ["spheres": [["name": "Воля", "points": ["A"]]]])
        suite.expect(calls.map(\.0) == ["tasks/undone", "finance/spend", "spheres/points", "spheres/sort"] && calls[1].1["amount"] == "12.5"
                     && calls[2].1["text"] == "я спокоен и твёрд\nя смел" && calls[3].1["all"] == "0" && calls[3].1["plan"]?.contains("\"Воля\"") == true, "arguments reach the app as it takes them")
        // Every command a tool sends is one a neural network may be given.
        let source = (try? String(contentsOfFile: "Sources/SferaMCP/SferaTools.swift", encoding: .utf8)) ?? ""
        let every = AIAccess.Section.allCases.flatMap(\.commands) + [AIAccess.about]
        suite.expect(every.allSatisfy { source.contains("\"\($0)\"") }, "no command let in is without its tool")
    }
}
