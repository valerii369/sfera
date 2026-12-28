// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// `format/records.json` says what lies in the person's files, for the Mac app
/// and the site alike. Here the app's own code is held to it, field by field.
enum RecordFormatTests {
    private struct Format: Decodable {
        var files: [String: String]
        var lists: [String: [String]]
        var records: [String: [String: String]]
    }

    private static let folder = "Sources/Sfera/Services/EdgeDock/"
    private static let plain: Set = ["String", "Bool", "Int", "Double", "UUID", "Date"]

    static func run(_ suite: TestSuite) {
        guard let data = FileManager.default.contents(atPath: "format/records.json"),
              let format = try? JSONDecoder().decode(Format.self, from: data) else {
            return suite.expect(false, "format/records.json is not read")
        }
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".swift") }
        let source = names.sorted().compactMap { try? String(contentsOfFile: folder + $0, encoding: .utf8) }.joined(separator: "\n")
        let found = differences(format, source)
        suite.expect(found.isEmpty, "the code and format/records.json differ; change both, and the site after them:\n    "
                     + found.joined(separator: "\n    "))
        catches(suite, format, source)
        samples(suite, format)
    }

    // MARK: The app's code

    private struct Code {
        var lists: [String: [String]] = [:]
        var records: [String: [String: String]] = [:]
    }

    private static func groups(_ pattern: String, _ text: String) -> [[String?]] {
        let regex = try! NSRegularExpression(pattern: pattern, options: .anchorsMatchLines)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        }
    }

    /// The lines of a body itself, and the blocks in it with their headings.
    private static func parts(_ body: String) -> (lines: [String], blocks: [(head: String, body: String)]) {
        var lines: [String] = [], blocks: [(String, String)] = []
        var line = "", head = "", inside = "", depth = 0
        for c in body {
            if c == "{" {
                if depth == 0 { head = line; line = ""; inside = "" } else { inside.append(c) }
                depth += 1
            } else if c == "}", depth > 0 {
                depth -= 1
                if depth == 0 { blocks.append((head.trimmingCharacters(in: .whitespaces), inside)) } else { inside.append(c) }
            } else if depth > 0 { inside.append(c) } else if c == "\n" {
                lines.append(line.trimmingCharacters(in: .whitespaces)); line = ""
            } else { line.append(c) }
        }
        return (lines + [line.trimmingCharacters(in: .whitespaces)], blocks)
    }

    /// What is between the brace a text begins with and its pair.
    private static func body(_ text: Substring) -> Substring? {
        var depth = 0
        for index in text.indices {
            if text[index] == "{" { depth += 1 } else if text[index] == "}" {
                depth -= 1
                if depth == 0 { return text[text.index(after: text.startIndex)..<index] }
            }
        }
        return nil
    }

    private static func read(_ head: String, _ body: String, in owner: String, _ code: inout Code) {
        guard let match = groups("(struct|enum) (\\w+)[^{]*Codable", head).first, let kind = match[1], let own = match[2] else { return }
        let name = owner + own, (lines, blocks) = parts(body)
        if kind == "enum" {
            code.lists[name] = lines.filter { $0.hasPrefix("case ") }.flatMap { $0.dropFirst(5).split(separator: ",") }
                .map { value in
                    // Its word in the file, where that is another.
                    let sides = value.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces.union(["\""])) }
                    return sides.last ?? ""
                }
            return
        }
        for block in blocks { read(block.head, block.body, in: name + ".", &code) }
        var keys: [String: String]?
        if let coding = blocks.first(where: { $0.head.contains("enum CodingKeys") }) {
            keys = [:]
            for part in coding.body.replacingOccurrences(of: "case ", with: ",").split(whereSeparator: { ",\n".contains($0) }) {
                let sides = part.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces.union(["\""])) }
                if let first = sides.first, !first.isEmpty { keys![first] = sides.last }
            }
        }
        let decoder = blocks.first { $0.head.contains("init(from decoder") }?.body ?? ""
        var fields: [String: String] = [:]
        for line in lines {
            guard let match = groups("^(?:private\\(set\\) |private )?var (.+)$", line).first, let written = match[1] else { continue }
            // “var from: UUID, to: UUID?” is two fields.
            let marked = written.replacingOccurrences(of: ",\\s*(?=\\w+\\s*:)", with: "\n", options: .regularExpression)
            for part in marked.split(separator: "\n") {
                guard let field = groups("^(\\w+)\\s*(?::\\s*([^=]+?))?\\s*(?:=\\s*(.+))?$", String(part)).first, let own = field[1] else {
                    fields["? \(part)"] = "not understood"; continue
                }
                guard let key = keys == nil ? own : keys?[own] else { continue }
                var type = (field[2] ?? guessed(field[3] ?? "")).replacingOccurrences(of: "\\s*:\\s*", with: ": ", options: .regularExpression)
                // A reading of its own forgives what is not there.
                if !type.hasSuffix("?"), !groups("decodeIfPresent\\([^)]*forKey: \\.\(own)\\)", decoder).isEmpty { type += "?" }
                fields[key] = type
            }
        }
        code.records[name] = fields
    }

    private static func guessed(_ value: String) -> String {
        if value.hasPrefix("\"") { return "String" }
        if value == "true" || value == "false" { return "Bool" }
        if value.allSatisfy({ "0123456789* ".contains($0) }) { return "Int" }
        return groups("^(\\w+)[.(]", value).first?[1] ?? "not understood"
    }

    /// A type's words in full: a record's own ones carry its name.
    private static func full(_ type: String, in owner: String, _ code: Code) -> String {
        let words = groups("[\\w.]+", type).compactMap(\.first).compactMap { $0 }
        return words.reduce(type) { text, word in
            guard !plain.contains(word) else { return text }
            let outer = owner.split(separator: ".").first.map(String.init) ?? owner
            let name = ["\(owner).\(word)", "\(outer).\(word)", word].first { code.records[$0] != nil || code.lists[$0] != nil } ?? word
            return text.replacingOccurrences(of: "(?<![\\w.])\(word)(?![\\w.])", with: name, options: .regularExpression)
        }
    }

    private static func differences(_ format: Format, _ source: String) -> [String] {
        // Without the notes, and without braces in quotes.
        let text = source.replacingOccurrences(of: "//.*", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\"[^\"\\n]*[{}][^\"\\n]*\"", with: "\"\"", options: .regularExpression)
        var code = Code()
        // Each from its own heading, so an odd brace elsewhere spoils nothing.
        let heading = try! NSRegularExpression(pattern: "^(struct|enum) \\w+[^\\n{]*Codable[^\\n{]*(?=\\{)", options: .anchorsMatchLines)
        for match in heading.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let head = Range(match.range, in: text), let body = body(text[head.upperBound...]) else { continue }
            read(String(text[head]), String(body), in: "", &code)
        }
        var found: [String] = []
        for (name, fields) in format.records.sorted(by: { $0.key < $1.key }) {
            guard let own = code.records[name] else { found.append("\(name): not in the code"); continue }
            for key in Set(fields.keys).union(own.keys).sorted() {
                let here = own[key].map { full($0, in: name, code) }
                if here != fields[key] { found.append("\(name).\(key): \(here ?? "none") in the code, \(fields[key] ?? "none") in the format") }
            }
        }
        for (name, values) in format.lists.sorted(by: { $0.key < $1.key }) where code.lists[name] != values {
            found.append("\(name): \(code.lists[name] ?? []) in the code, \(values) in the format")
        }
        let list = text.components(separatedBy: "static let names = [").dropFirst().first?.components(separatedBy: "]").first ?? ""
        let names = groups("\"([^\"]+)\"", list).compactMap { $0[1] }
        if names.sorted() != format.files.keys.sorted() { found.append("the files: \(names.sorted()) in the code, \(format.files.keys.sorted()) in the format") }
        // What each owner says it keeps.
        for match in groups("RecordFile<([^(]+)>\\(\"([a-z]+\\.json)\"", text) where format.files[match[2]!] != match[1]! {
            found.append("\(match[2]!): \(match[1]!) in the code, \(format.files[match[2]!] ?? "none") in the format")
        }
        return found
    }

    /// The check itself is checked: each of these would lose or stop records.
    private static func catches(_ suite: TestSuite, _ format: Format, _ source: String) {
        let changes: [(String, String, String)] = [
            ("var ml: Int", "var ml: Double", "WaterEntry.ml"),
            ("struct WaterEntry: Codable, Identifiable, Equatable {", "struct WaterEntry: Codable, Identifiable, Equatable {\n    var cup: String", "WaterEntry.cup"),
            ("var paymentID: UUID?", "var paymentID: UUID", "FinanceOperation.paymentID"),
            ("var shelfID: UUID?", "var shelf: UUID?", "DayTask.shelfID"),
            ("held = \"в установках\"", "held = \"установка\"", "OwnMandala.Point.в установках"),
            ("case red, yellow,", "case scarlet, yellow,", "StickerColor"),
            ("\"flow.json\", ", "", "the files"),
            ("RecordFile<[Idea]>(", "RecordFile<[DayTask]>(", "ideas.json"),
        ]
        for (old, new, where_) in changes {
            guard source.contains(old) else { suite.expect(false, "the check has lost its place: \(old)"); continue }
            let found = differences(format, source.replacingOccurrences(of: old, with: new))
            suite.expect(found.contains { $0.hasPrefix(where_) }, "a change is noticed: \(where_), found \(found)")
        }
    }

    // MARK: Made-up records

    /// What the Mac would not read in a value, by the format alone.
    private static func problems(_ value: Any?, _ type: String, _ format: Format, _ at: String, _ used: inout Set<String>) -> [String] {
        var type = type
        let absent = value == nil || value is NSNull
        if type.hasSuffix("?") { type.removeLast(); if absent { return [] } }
        guard let value, !absent else { return ["\(at): missing"] }
        if type.hasPrefix("[String: ") {
            guard let map = value as? [String: Any] else { return ["\(at): not a map"] }
            return map.flatMap { problems($0.value, String(type.dropFirst(9).dropLast()), format, "\(at).\($0.key)", &used) }
        }
        if type.hasPrefix("[") {
            guard let list = value as? [Any] else { return ["\(at): not a list"] }
            return list.enumerated().flatMap { problems($0.element, String(type.dropFirst().dropLast()), format, "\(at)[\($0.offset)]", &used) }
        }
        if let values = format.lists[type] { return (value as? String).map(values.contains) == true ? [] : ["\(at): not in the list"] }
        if let fields = format.records[type] {
            guard let record = value as? [String: Any] else { return ["\(at): not a record"] }
            used.formUnion(record.keys.map { "\(type).\($0)" })
            return fields.flatMap { problems(record[$0.key], $0.value, format, "\(at).\($0.key)", &used) }
        }
        let number = value as? NSNumber, isBool = number.map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
        let good: Bool
        switch type {
        case "String": good = value is String
        case "UUID": good = (value as? String).flatMap(UUID.init(uuidString:)) != nil
        case "Bool": good = isBool
        case "Int": good = number.map { !isBool && $0.doubleValue == $0.doubleValue.rounded() } ?? false
        case "Double", "Date": good = number != nil && !isBool
        default: return ["\(at): no such type \(type)"]
        }
        return good ? [] : ["\(at): not \(type)"]
    }

    private static func samples(_ suite: TestSuite, _ format: Format) {
        guard let data = FileManager.default.contents(atPath: "format/samples.json"),
              let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return suite.expect(false, "format/samples.json is not read")
        }
        suite.expect(all.keys.sorted() == format.files.keys.sorted(), "a sample for every file")
        var used: Set<String> = []
        for (name, type) in format.files {
            let found = problems(all[name], type, format, name, &used)
            suite.expect(found.isEmpty, "the sample is readable: \(found)")
        }
        let fields = Set(format.records.flatMap { record in record.value.keys.map { "\(record.key).\($0)" } })
        suite.expect(used == fields, "the samples fill in every field: \(used.symmetricDifference(fields).sorted())")
        var none: Set<String> = []
        let task: [String: Any] = ["id": UUID().uuidString, "title": "а", "daily": false, "created": 1]
        suite.expect(problems(task, "DayTask", format, "", &none).isEmpty, "only what is needed is enough")
        for (key, bad) in [("daily", 1), ("title", 5), ("id", "x"), ("minutes", 1.5), ("area", "garden"), ("links", [:] as [String: Any])] as [(String, Any)] {
            suite.expect(!problems(task.merging([key: bad]) { $1 }, "DayTask", format, "", &none).isEmpty, "a wrong \(key) is not taken")
        }
    }
}
