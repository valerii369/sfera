// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// The person's records: read once, written whole, changed together, and let
/// in from outside all at once or not at all.
enum RecordFileTests {
    private struct Note: Codable, Equatable { var id: Int; var text: String; var share: Double? }

    /// A disk in memory that remembers every write in order.
    private final class Disk: RecordDisk {
        var files: [String: Data] = [:]
        var writes: [String] = []
        var failures: [String] = []
        func load<T: Decodable>(_ type: T.Type, _ name: String) -> SafeLoad<T> {
            guard let data = files[name] else { return .missing }
            return (try? JSONDecoder().decode(type, from: data)).map(SafeLoad.loaded) ?? .broken
        }
        func save(_ data: Data, _ name: String) { files[name] = data; writes.append(name) }
        func failed(_ name: String, _ error: Error) { failures.append(name) }
        func notes(_ name: String) -> [Note]? { files[name].flatMap { try? JSONDecoder().decode([Note].self, from: $0) } }
    }

    private final class Owner {
        var notes: [Note] = []
        var typing = false
        var replaced: () -> Void = {}
        let file: RecordFile<[Note]>
        init(_ name: String, _ records: Records, follows: Bool = false) { file = RecordFile(name, in: records, follows: follows) }
        func open() {
            if let saved = file.open(now: { [unowned self] in notes }, busy: { [unowned self] in typing },
                                     replace: { [unowned self] in notes = $0; replaced() }) { notes = saved }
        }
        func add(_ note: Note) { notes.append(note); file.save() }
    }

    private static func data(_ notes: [Note]) -> Data { try! JSONEncoder().encode(notes) }

    static func run(_ suite: TestSuite) {
        reading(suite)
        together(suite)
        outside(suite)
        owners(suite)
    }

    private static func reading(_ suite: TestSuite) {
        let disk = Disk(), records = Records(disk: disk), kept = [Note(id: 1, text: "раз")]
        disk.files["a"] = data(kept)
        disk.files["c"] = Data("[{".utf8)
        let a = Owner("a", records), b = Owner("b", records), c = Owner("c", records)
        a.file.save()
        suite.expect(disk.writes.isEmpty && disk.notes("a") == kept, "nothing is written before the file is read")
        suite.expect(records.current("a") == nil, "a file not read yet is not offered")
        [a, b, c].forEach { $0.open() }
        suite.expect(a.notes == kept && a.file.state == .loaded, "what was kept is read")
        suite.expect(b.file.state == .missing && records.current("b") == nil, "no file yet: nothing to compare")
        suite.expect(c.file.state == .broken && c.notes.isEmpty, "an unreadable file is told apart from an empty one")
        a.notes = [Note(id: 9, text: "")]
        a.open()
        suite.expect(a.notes.first?.id == 9, "a second opening does not read over what is there")
        b.add(Note(id: 2, text: "два"))
        suite.expect(b.file.state == .loaded && disk.notes("b") == b.notes && records.current("b") != nil, "once written it is a file like the others")
        c.add(Note(id: 3, text: "три"))
        suite.expect(disk.notes("c") == c.notes && records.current("c") == nil, "new entries after an unreadable file are kept, but not taken for all there was")
        a.add(Note(id: 4, text: "", share: .nan))
        suite.expect(disk.failures == ["a"] && disk.notes("a") == kept, "what cannot be written is reported, and the file stays as it was")
    }

    private static func together(_ suite: TestSuite) {
        let disk = Disk(), records = Records(disk: disk)
        let a = Owner("a", records), b = Owner("b", records)
        a.open(); b.open()
        let answer = records.together { () -> Int in
            b.add(Note(id: 1, text: "б"))
            records.together { a.add(Note(id: 1, text: "а")); a.add(Note(id: 2, text: "а")) }
            suite.expect(disk.writes.isEmpty, "inside one act nothing is written yet")
            b.add(Note(id: 2, text: "б"))
            return 7
        }
        suite.expect(answer == 7 && disk.writes == ["b", "a"], "each file is written once at the end, in the order they were changed")
        suite.expect(disk.notes("a") == a.notes && disk.notes("b") == b.notes && b.notes.count == 2, "with all the changes")
        struct Stop: Error {}
        try? records.together { a.add(Note(id: 3, text: "а")); throw Stop() }
        suite.expect(disk.notes("a")?.count == 3, "an act cut short still leaves on disk what is on screen")
        a.add(Note(id: 4, text: "а"))
        suite.expect(disk.notes("a")?.count == 4, "after it saving is at once again")
    }

    private static func outside(_ suite: TestSuite) {
        let disk = Disk(), records = Records(disk: disk), old = [Note(id: 1, text: "было")], new = [Note(id: 1, text: "стало")]
        for name in ["finance", "payments"] { disk.files[name] = data(old) }
        disk.files["broken"] = Data("?".utf8)
        // Works its own list out of the payments, as pockets do.
        let finance = Owner("finance", records, follows: true), payments = Owner("payments", records), broken = Owner("broken", records)
        suite.expect(records.take(["payments": data(new)]) == .closed(["payments"]), "not before its owner has read it")
        [finance, payments, broken].forEach { $0.open() }
        payments.replaced = { finance.add(Note(id: 99, text: "разнесено")) }
        disk.writes = []

        func untouched() -> Bool { payments.notes == old && finance.notes == old && disk.writes.isEmpty }
        suite.expect(records.take(["payments": data(new), "who": data(new)]) == .closed(["who"]) && untouched(), "a file nobody owns stops all of it")
        suite.expect(records.take(["payments": data(new), "broken": data(new)]) == .closed(["broken"]) && untouched(), "so does one set aside unread")
        suite.expect(records.take(["payments": data(new), "finance": Data("[{\"id\":1}]".utf8)]) == .unreadable(["finance"]) && untouched(),
                     "one bad file, and none is put in")
        payments.typing = true
        suite.expect(records.take(["payments": data(new), "finance": data(new)]) == .busy(["payments"]) && untouched(), "not under the person's hands")
        payments.typing = false
        suite.expect(records.take(["finance": data(new), "payments": data(new)]) == .done, "else it is taken")
        suite.expect(payments.notes == new && finance.notes == new, "what is worked out from another file is not worked out twice")
        suite.expect(disk.notes("payments") == new && disk.notes("finance") == new && disk.writes.count == 2, "and both are on disk, written once")
        suite.expect(records.current("payments").flatMap { try? JSONDecoder().decode([Note].self, from: $0) } == new, "what is given out is what is there")
        suite.expect(records.take(["payments": data(old)]) == .done && finance.notes.last?.id == 99, "alone, it is worked out as if made here")
    }

    /// One owner for each file, and no way round it.
    private static func owners(_ suite: TestSuite) {
        let folder = "Sources/Sfera/Services/EdgeDock/"
        let sources = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".swift") }
            .map { ($0, (try? String(contentsOfFile: folder + $0, encoding: .utf8)) ?? "") }
        func found(_ pattern: String, in text: String) -> [String] {
            let range = NSRange(text.startIndex..., in: text)
            return try! NSRegularExpression(pattern: pattern).matches(in: text, range: range).map { String(text[Range($0.range(at: 1), in: text)!]) }
        }
        let safety = sources.first { $0.0 == "DataSafety.swift" }?.1 ?? ""
        let list = safety.components(separatedBy: "static let names = [").last?.components(separatedBy: "]").first ?? ""
        let names = found("\"([a-z]+\\.json)\"", in: list)
        let owned = sources.flatMap { found("(?:RecordFile<[^(]*>\\(|PaymentLedger\\(file: )\"([a-z]+\\.json)\"", in: $0.1) }
        suite.expect(names.count == 12 && owned.sorted() == names.sorted(), "every file that is copied has one owner: \(owned.sorted())")
        let around = sources.filter { $0.0 != "DataSafety.swift" && ($0.1.contains("SafeData.save(") || $0.1.contains("SafeData.load(")) }.map(\.0)
        suite.expect(around.isEmpty, "records are read and written only through RecordFile: \(around)")
    }
}
