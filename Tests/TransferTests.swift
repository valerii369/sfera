// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// Loading a file from the site: every record comes once, none is lost.
enum TransferTests {
    /// A day no sample is ticked on: today's practice ticks its step too.
    private static let now = Date(timeIntervalSinceReferenceDate: 820_152_000)
    private static func id(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }
    private static func step(_ n: Int, _ more: [String: Any] = [:]) -> [String: Any] {
        ["id": id(n), "title": "Шаг \(n)", "daily": false, "created": 819_000_000].merging(more) { $1 }
    }
    private static func json(_ any: Any) -> RecordValue { RecordValue(any)! }

    static func run(_ suite: TestSuite) {
        guard let format = FileManager.default.contents(atPath: "format/records.json").flatMap(RecordFormat.init),
              let samples = FileManager.default.contents(atPath: "format/samples.json").flatMap({ RecordValue(data: $0) }) else {
            return suite.expect(false, "the format is not read")
        }
        let pocket: [String: Any] = ["id": id(90), "kind": "wallet", "name": "Общий", "symbol": "wallet.bifold", "start": [String: Any]()]
        let empty: [String: Any] = ["pockets": [pocket], "main": id(90), "categories": [Any](), "operations": [Any](), "repeats": [Any](), "spreads": false]
        let book = json(empty)
        func file(_ files: [String: Any], _ more: [String: Any] = [:]) -> Data {
            json(["sfera": 1, "made": 820_000_000, "files": files].merging(more) { $1 }).data!
        }
        func load(_ here: [String: RecordValue], _ files: [String: Any], _ prefer: Transfer.Side = .here) -> (made: [String: RecordValue], next: [String: RecordValue], counts: [String: Transfer.Count]) {
            let (next, counts) = try! Transfer(file(files), format: format).combine(with: here, prefer: prefer, format: format, fresh: [book], now: now)
            return (here.merging(next) { $1 }, next, counts)
        }
        func failure(_ data: Data) -> Transfer.Failure? {
            do { _ = try Transfer(data, format: format); return nil } catch { return error as? Transfer.Failure }
        }

        let part = try! Transfer(file(["tasks.json": [step(1)], "events.json": [Any]()]), format: format).leaving(["events.json"])
        suite.expect(Set(part.files.keys) == ["tasks.json"], "a part can be left in the file")

        // More pads than can be made by hand: all are kept, no new one is made.
        let pads = (1...15).map { ScratchpadPad(id: UUID(uuidString: id($0))!, name: $0 == 15 ? "" : "Лист \($0)", text: "Текст \($0)", modifiedAt: nil) }
        let clean = ScratchpadDocument(pads: pads, selectedID: pads[14].id).sanitized(defaultName: "Лист")
        suite.expect(clean.pads.map(\.text) == pads.map(\.text) && clean.selectedID == pads[14].id, "every pad from the site is kept")
        suite.expect(clean.pads[14].name == "Лист 15", "a nameless one gets a name of its own")
        suite.expect(clean.addingPad(defaultName: "Лист") == nil, "and no more are made by hand")

        // Every file and field into an empty app, then once more.
        let all = samples.fields.mapValues(\.any), first = load([:], all)
        suite.expect(first.made == samples.fields, "an empty app gets all of it, field by field")
        suite.expect(first.counts.values.allSatisfy { $0.came == $0.all && $0.differ == 0 }, "all of it counts as new")
        for side in [Transfer.Side.here, .file] {
            let again = load(first.made, all, side)
            suite.expect(again.next.isEmpty && again.counts.values.allSatisfy { $0.came == 0 && $0.differ == 0 && $0.grown == 0 }, "loaded twice, nothing doubles")
        }

        let here = ["tasks.json": json([step(1), step(2)])]
        let more = load(here, ["tasks.json": [step(1), step(5), step(6, ["parentID": id(5)])]])
        suite.expect(more.made["tasks.json"]!.items.map(\.id) == [1, 5, 6, 2].map(id), "new ones stand after their neighbour, own ones stay")
        suite.expect(more.counts["tasks.json"] == Transfer.Count(came: 2, all: 3), "only new ones are counted")

        let own = ["tasks.json": json([step(1, ["note": "моя"])])], other = ["tasks.json": [step(1, ["title": "В файле"])]]
        suite.expect(load(own, other).next.isEmpty, "a record that differs stays as here")
        suite.expect(load(own, other, .file).made["tasks.json"] == json(other["tasks.json"]!), "or is taken from the file, whole")
        suite.expect(load(own, other).counts["tasks.json"]?.differ == 1, "and is asked about")
        suite.expect(load(["tasks.json": json([step(1, ["collapsed": true])])], ["tasks.json": [step(1)]]).counts["tasks.json"]?.differ == 0, "folded is no difference")

        let practice: (String, [String]) -> [String: Any] = { ["id": id(1), "negative": "", "positive": $0, "created": 1, "taskID": id(2), "doneDays": $1] }
        let days = load(["selfwork.json": json([practice("Дышу", ["2026-12-01"])]), "tasks.json": json([step(2, ["daily": true, "programID": id(1)])])],
                        ["selfwork.json": [practice("Дышу", ["2026-12-02"])], "tasks.json": [step(3, ["daily": true, "programID": id(1)])]])
        suite.expect(days.made["selfwork.json"]!.items[0]["doneDays"] == json(["2026-12-01", "2026-12-02"]), "practice days add up")
        suite.expect(days.made["tasks.json"]!.items.map(\.id) == [id(2)], "a practice keeps one step")

        // An untouched book gives way; a payment two sides wrote down is one.
        var paid = book.with("main", .text(id(1))).with("pockets", json([["id": id(1), "kind": "wallet", "name": "Мой", "symbol": "x", "start": ["USD": 5]] as [String: Any]]))
        func spend(_ n: Int) -> [String: Any] { ["id": id(n), "amount": 10, "currency": "USD", "from": id(1), "note": "", "date": 819_000_000, "repeatID": id(8)] }
        paid["operations"] = json([spend(5)])
        suite.expect(load(["finance.json": book], ["finance.json": paid.any]).made["finance.json"] == paid, "an untouched book gives way")
        suite.expect(load(["finance.json": paid], ["finance.json": paid.with("operations", json([spend(6)])).any]).next.isEmpty, "a repeating payment is written once")

        let goals = try! Transfer(file([:], ["settings": ["waterGoal": 2500, "incomeRates": "{\"USD>RUB\":95}", "incomeGoals": "{}"]]), format: format)
        suite.expect(goals.strange == ["incomeGoals"], "what is not known is named")
        let start: [String: RecordValue] = ["waterGoal": .number(2000), "incomeRates": .record([:])]
        suite.expect(goals.settings(over: start, first: start, prefer: .here).next == ["waterGoal": .number(2500), "incomeRates": .record(["USD>RUB": .number(95)])], "untouched goals give way")
        let mine = goals.settings(over: ["waterGoal": .number(3000), "incomeRates": .record(["USD>RUB": .number(90)])], first: start, prefer: .here)
        suite.expect(mine.next.isEmpty && mine.differ == 2, "own goals stay")

        suite.expect(failure(Data("{\"sfera\":1,".utf8)) == .damaged, "half a file")
        suite.expect(failure(Data("[]".utf8)) == .foreign && failure(json(["tasks": 1]).data!) == .foreign, "another file")
        suite.expect(failure(json(["sfera": 2, "files": [:] as [String: Any]]).data!) == .newer, "a file of a newer version")
        suite.expect(failure(file(["water.json": [["id": id(1), "date": 1, "ml": "много"]]])) == .unreadable("water.json[0].ml"), "one wrong field stops all of it")
        suite.expect(failure(file(["events.json": [["id": id(1), "title": "", "start": "2026-13-01", "end": "2026-12-01"]]])) == .unreadable("events.json[0].start"), "a day that is no day")
    }
}
