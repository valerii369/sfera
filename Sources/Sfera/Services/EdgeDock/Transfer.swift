// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// A value from a JSON file, kept whole: fields the app has no name for stay.
enum RecordValue: Hashable {
    case null, bool(Bool), number(Double), text(String), list([RecordValue]), record([String: RecordValue])

    init?(_ any: Any) {
        switch any {
        case is NSNull: self = .null
        case let n as NSNumber: self = CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool(n.boolValue) : .number(n.doubleValue)
        case let s as String: self = .text(s)
        case let a as [Any]: self = .list(a.compactMap(RecordValue.init))
        case let d as [String: Any]: self = .record(d.compactMapValues(RecordValue.init))
        default: return nil
        }
    }
    init?(data: Data) {
        guard let any = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { return nil }
        self.init(any)
    }
    var any: Any {
        switch self {
        case .null: NSNull()
        case .bool(let b): b
        case .number(let n): n == n.rounded() && abs(n) < 9e15 ? Int(n) as Any : n
        case .text(let s): s
        case .list(let a): a.map(\.any)
        case .record(let d): d.mapValues(\.any)
        }
    }
    var data: Data? { try? JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed, .sortedKeys]) }

    var string: String? { if case .text(let s) = self { s } else { nil } }
    var double: Double? { if case .number(let n) = self { n } else { nil } }
    var isTrue: Bool { self == .bool(true) }
    var items: [RecordValue] { if case .list(let a) = self { a } else { [] } }
    var fields: [String: RecordValue] { if case .record(let d) = self { d } else { [:] } }
    subscript(key: String) -> RecordValue? {
        get { let v = fields[key]; return v == .null ? nil : v }
        set { var d = fields; d[key] = newValue; self = .record(d) }
    }
    func with(_ key: String, _ value: RecordValue?) -> RecordValue { var copy = self; copy[key] = value; return copy }
    /// A record's number, however its letters are written.
    var id: String { self["id"]?.string?.uppercased() ?? "" }
    func ref(_ key: String) -> String? { self[key]?.string?.uppercased() }
}

/// What a value must be, read from `format/records.json`: the one description
/// the app and the site share.
indirect enum RecordShape {
    case text, bool, int, double, uuid, date
    /// Local days and times of the calendar: “2026-12-28”, “2026-12-28T09:30”.
    case day, moment
    case choice([String]), list(RecordShape), map(RecordShape)
    case record(String, [String: (shape: RecordShape, optional: Bool)])

    var isNumbered: Bool { if case .record(_, let fields) = self { fields["id"] != nil } else { false } }
    var isRecord: Bool { if case .record = self { true } else { false } }
}

struct RecordFormat {
    private struct Source: Decodable {
        var files: [String: String], lists: [String: [String]], records: [String: [String: String]]
    }
    /// Kept by the site in files; by the app apart, or in Apple's Calendar.
    private static let apart = Source(
        files: ["scratchpad.json": "ScratchpadDocument", "events.json": "[CalendarEvent]", "spheres.json": "[CalendarSphere]"],
        lists: ["CalendarRepeat": ["daily", "weekly", "monthly", "yearly"]],
        records: [
            "ScratchpadPad": ["id": "UUID", "name": "String", "text": "String", "modifiedAt": "Date?"],
            "ScratchpadDocument": ["pads": "[ScratchpadPad]", "selectedID": "UUID?"],
            "CalendarSphere": ["id": "UUID", "title": "String", "color": "String"],
            "CalendarEvent": ["id": "UUID", "title": "String", "start": "Moment", "end": "Moment", "zone": "String?", "sphereID": "UUID?",
                              "repeats": "CalendarRepeat?", "days": "[Int]?", "until": "Day?", "skipped": "[Day]?", "rowID": "UUID?",
                              "alerts": "[Int]?", "note": "String?", "location": "String?"],
        ])
    static let apartNames = Set(apart.files.keys)

    let files: [String: RecordShape]

    init?(_ data: Data) {
        guard let main = try? JSONDecoder().decode(Source.self, from: data) else { return nil }
        let lists = main.lists.merging(Self.apart.lists) { a, _ in a }, records = main.records.merging(Self.apart.records) { a, _ in a }
        func shape(_ type: String) -> RecordShape? {
            switch type {
            case "String": return .text
            case "Bool": return .bool
            case "Int": return .int
            case "Double": return .double
            case "UUID": return .uuid
            case "Date": return .date
            case "Day": return .day
            case "Moment": return .moment
            default: break
            }
            if type.hasPrefix("[String: ") { return shape(String(type.dropFirst(9).dropLast())).map { .map($0) } }
            if type.hasPrefix("[") { return shape(String(type.dropFirst().dropLast())).map { .list($0) } }
            if let values = lists[type] { return .choice(values) }
            guard let fields = records[type] else { return nil }
            var made: [String: (RecordShape, Bool)] = [:]
            for (key, type) in fields {
                let optional = type.hasSuffix("?")
                guard let inner = shape(optional ? String(type.dropLast()) : type) else { return nil }
                made[key] = (inner, optional)
            }
            return .record(type, made)
        }
        var files: [String: RecordShape] = [:]
        for (name, type) in main.files.merging(Self.apart.files, uniquingKeysWith: { a, _ in a }) {
            guard let made = shape(type) else { return nil }
            files[name] = made
        }
        self.files = files
    }

    /// Where a value is not what it must be; nil when it can be read.
    static func problem(_ value: RecordValue, _ shape: RecordShape, _ at: String = "") -> String? {
        func when(_ good: Bool) -> String? { good ? nil : (at.isEmpty ? "/" : at) }
        func like(_ pattern: String) -> String? { when(value.string?.range(of: pattern, options: .regularExpression) != nil) }
        let day = "\\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\\d|3[01])"
        switch shape {
        case .text: return when(value.string != nil)
        case .bool: if case .bool = value { return nil }; return when(false)
        case .int: return when(value.double.map { $0 == $0.rounded() && abs($0) < 9_007_199_254_740_992 } ?? false)
        case .double, .date: return when(value.double?.isFinite ?? false)
        case .uuid: return when(value.string.flatMap(UUID.init(uuidString:)) != nil)
        case .day: return like("^\(day)$")
        case .moment: return like("^\(day)(T([01]\\d|2[0-3]):[0-5]\\d)?$")
        case .choice(let values): return when(value.string.map(values.contains) ?? false)
        case .list(let of):
            guard case .list(let items) = value else { return when(false) }
            for (i, item) in items.enumerated() { if let found = problem(item, of, "\(at)[\(i)]") { return found } }
        case .map(let of):
            guard case .record(let map) = value else { return when(false) }
            for (key, item) in map { if let found = problem(item, of, "\(at).\(key)") { return found } }
        case .record(_, let fields):
            guard case .record(let record) = value else { return when(false) }
            for (key, field) in fields {
                guard let own = record[key], own != .null else { if field.optional { continue }; return "\(at).\(key)" }
                if let found = problem(own, field.shape, "\(at).\(key)") { return found }
            }
        }
        return nil
    }
}

/// All of a person's records in one file, brought from the site. Reading it
/// and joining it with what is here; nothing is written or shown by this.
///
/// The site joins by the same rules (`web/public/core/transfer.js`): a change
/// here goes there too.
struct Transfer {
    enum Side { case here, file }
    enum Failure: Error, Equatable {
        case damaged, foreign, newer
        case unreadable(String)
    }
    struct Count: Equatable {
        /// Records not here before; more inside ones that are; the ones that
        /// differ; and how many the file holds.
        var came = 0, grown = 0, differ = 0, all = 0
        /// Two mandalas made apart: only one can stay.
        var apart = false
    }

    static let version = 1.0
    static let site = Set(["waterGoal", "waterSizes", "paymentAlertCurrency", "incomeRates", "stateAsk", "stateAskEvery", "stateAskFrom", "stateAskTo"])

    let made: Date?
    private(set) var files: [String: RecordValue]
    let settings: [String: RecordValue]
    /// What the file has and this version has no place for.
    let strange: [String]

    // MARK: Reading

    init(_ data: Data, format: RecordFormat) throws {
        guard let all = RecordValue(data: data) else { throw Failure.damaged }
        guard case .record = all, let version = all.fields["sfera"] else { throw Failure.foreign }
        guard version.double == Self.version else { throw (version.double ?? 0) > Self.version ? Failure.newer : Failure.damaged }
        guard case .record(let given)? = all["files"] else { throw Failure.damaged }
        var files: [String: RecordValue] = [:], settings: [String: RecordValue] = [:], strange: [String] = []
        for (name, value) in given.sorted(by: { $0.key < $1.key }) where value != .null {
            guard let shape = format.files[name] else { strange.append(name); continue }
            if let at = RecordFormat.problem(value, shape) { throw Failure.unreadable(name + at) }
            files[name] = value
        }
        if let own = all["settings"] {
            guard case .record(let given) = own else { throw Failure.damaged }
            for (key, value) in given.sorted(by: { $0.key < $1.key }) {
                guard Self.site.contains(key) else { strange.append(key); continue }
                // Dictionaries are kept as text, as the app's settings keep them.
                let read = key == "incomeRates" ? value.string.flatMap { RecordValue(data: Data($0.utf8)) } ?? value : value
                guard Self.isGood(key, read) else { throw Failure.unreadable(key) }
                settings[key] = read
            }
        }
        made = all["made"]?.double.map(Date.init(timeIntervalSinceReferenceDate:))
        (self.files, self.settings, self.strange) = (files, settings, strange)
    }

    /// The same file without some of its parts.
    func leaving(_ names: Set<String>) -> Transfer {
        var other = self
        other.files = files.filter { !names.contains($0.key) }
        return other
    }

    private static func isGood(_ key: String, _ value: RecordValue) -> Bool {
        func within(_ range: ClosedRange<Double>) -> Bool { value.double.map { $0 == $0.rounded() && range.contains($0) } ?? false }
        func like(_ pattern: String) -> Bool { value.string?.range(of: pattern, options: .regularExpression) != nil }
        switch key {
        case "waterGoal": return within(1...100_000)
        case "waterSizes": return like("^(\\d{1,5}(,\\d{1,5}){3})?$")
        case "paymentAlertCurrency": return like("^[A-Z]{3,5}$")
        case "incomeRates":
            guard case .record(let rates) = value else { return false }
            return rates.values.allSatisfy { ($0.double ?? 0) > 0 && $0.double!.isFinite }
        case "stateAsk": if case .bool = value { return true }; return false
        case "stateAskEvery": return within(1...1440)
        default: return within(0...1439)
        }
    }

    // MARK: Joining

    /// Folded or open, and how often opened: never a difference.
    private static let quiet = Set(["collapsed", "open", "folded", "looseOpen", "pointsFolded", "opens", "reminded"])
    /// Lists of days are added up; other plain lists are one value.
    private static let days = Set(["doneDays", "partialDays", "skipped"])
    /// Records lie inside records there: each is counted.
    private static let deep = Set(["shelves.json", "finance.json", "mymandala.json", "scratchpad.json"])

    private final class Note {
        var came = 0, grown = 0, differ = 0, depth = 0
        let deep: Bool, prefer: Side
        init(deep: Bool, prefer: Side) { (self.deep, self.prefer) = (deep, prefer) }
    }

    /// The order from here; what is new stands after its neighbour.
    private static func lined(_ mine: [RecordValue], _ theirs: [RecordValue], key: (RecordValue) -> RecordValue, both: (RecordValue, RecordValue) -> RecordValue, fresh: (RecordValue) -> RecordValue) -> [RecordValue] {
        let known = Set(mine.map(key))
        var other: [RecordValue: RecordValue] = [:], after: [RecordValue?: [RecordValue]] = [:], near: RecordValue?
        for v in theirs {
            let k = key(v)
            if known.contains(k) { other[k] = v; near = k } else if other[k] == nil { other[k] = v; after[near, default: []].append(fresh(v)) }
        }
        return (after[nil] ?? []) + mine.flatMap { v in let k = key(v); return [other[k].map { both(v, $0) } ?? v] + (after[k] ?? []) }
    }

    private static func adds(_ shape: RecordShape?, _ key: String) -> Bool {
        if case .list(let of)? = shape { of.isRecord || days.contains(key) } else { false }
    }

    private static func join(_ given: RecordValue?, _ theirs: RecordValue?, _ shape: RecordShape?, _ key: String, _ note: Note, _ clash: () -> Void) -> RecordValue? {
        guard let theirs, theirs != .null, given != theirs else { return given }
        let mine = given == .null ? nil : given
        func pick() -> RecordValue? { if quiet.contains(key) { return mine }; clash(); return note.prefer == .here ? mine : theirs }
        switch shape {
        case .uuid?: return mine?.string?.uppercased() == theirs.string?.uppercased() ? mine : pick()
        case .list(let of)?:
            let here = mine?.items ?? []
            if of.isNumbered {
                let made = lined(here, theirs.items, key: { .text($0.id) }, both: { a, b in
                    if !note.deep && note.depth > 0 { return join(a, b, of, "", note, clash) ?? a }
                    var split = false
                    note.depth += 1
                    let made = join(a, b, of, "", note) { split = true } ?? a
                    note.depth -= 1
                    if split { note.differ += 1 }
                    return made
                }, fresh: { v in
                    if note.deep || note.depth == 0 { note.came += note.deep ? count(v, of) : 1 } else { note.grown += 1 }
                    return v
                })
                return .list(made)
            }
            if of.isRecord || days.contains(key) {
                let made = lined(here, theirs.items, key: { $0 }, both: { a, _ in a }, fresh: { note.grown += 1; return $0 })
                return .list(days.contains(key) ? made.sorted { ($0.string ?? "") < ($1.string ?? "") } : made)
            }
            return pick()
        case .map?:
            var made = mine?.fields ?? [:]
            for (k, v) in theirs.fields {
                if let own = made[k] {
                    guard own != v else { continue }
                    if note.depth > 0 || !key.isEmpty { clash() } else { note.differ += 1 }
                    if note.prefer == .file { made[k] = v }
                } else { made[k] = v; if note.depth > 0 { note.grown += 1 } else { note.came += 1 } }
            }
            return .record(made)
        case .record(let name, let fields)?:
            guard let mine else {
                // The way of a mandala is there as a whole, only in the file.
                if name == "OwnWay" { note.grown += 1; return theirs }
                return pick()
            }
            var made = mine.fields
            for k in Set(mine.fields.keys).union(theirs.fields.keys) {
                let field = fields[k]?.shape, own = mine.fields[k]
                if let other = theirs.fields[k] { made[k] = join(own, other, field, k, note, clash) }
                else if adds(field, k) || name == "OwnMandala" || quiet.contains(k) { continue }
                else { clash(); if note.prefer == .file { made[k] = nil } }
            }
            return .record(made)
        default: return pick()
        }
    }

    /// How many records a value holds, the ones inside too.
    private static func count(_ value: RecordValue?, _ shape: RecordShape) -> Int {
        guard let value, value != .null else { return 0 }
        switch shape {
        case .list(let of): return of.isNumbered ? value.items.reduce(0) { $0 + count($1, of) } : 0
        case .record(_, let fields): return (fields["id"] != nil ? 1 : 0) + fields.reduce(0) { $0 + count(value.fields[$1.key], $1.value.shape) }
        default: return 0
        }
    }

    private static func countOf(_ name: String, _ value: RecordValue, _ shape: RecordShape) -> Int {
        if case .map = shape { return value.fields.count }
        return deep.contains(name) ? count(value, shape) : value.items.count
    }

    // MARK: Finances

    private static func bare(_ pockets: [RecordValue]) -> RecordValue { .list(pockets.map { $0.with("id", nil) }) }
    private static func bare(_ book: RecordValue) -> RecordValue { book.with("main", nil).with("pockets", bare(book["pockets"]?.items ?? [])) }
    private static func isUntouched(_ book: RecordValue, _ fresh: [RecordValue]) -> Bool { fresh.contains { bare($0) == bare(book) } }
    /// A pocket that came by itself and was never needed.
    private static func isIdle(_ book: RecordValue, _ fresh: [RecordValue]) -> Bool {
        let pockets = book["pockets"]?.items ?? []
        return pockets.count == 1 && fresh.contains { bare($0["pockets"]?.items ?? []) == bare(pockets) }
            && book["operations"]?.items.isEmpty != false && book["repeats"]?.items.isEmpty != false
    }
    private static func money(_ pocket: RecordValue) -> [String: Double] { (pocket["start"]?.fields ?? [:]).compactMapValues { $0.double == 0 ? nil : $0.double } }

    /// Pockets one side has put away: their money is in its main one already
    /// and would be counted twice if they came back.
    private static func dissolved(_ side: RecordValue, _ other: RecordValue) -> [RecordValue] {
        let own = side["pockets"]?.items ?? [], all = other["pockets"]?.items ?? []
        guard let main = side.ref("main"), let home = own.first(where: { $0.id == main }), let was = all.first(where: { $0.id == main }) else { return [] }
        let gone = all.filter { p in !money(p).isEmpty && !own.contains { $0.id == p.id } }
        let now = (home["start"]?.fields ?? [:]).compactMapValues(\.double)
        func holds(_ list: [RecordValue]) -> Bool {
            var sum = (was["start"]?.fields ?? [:]).compactMapValues(\.double)
            for p in list { for (code, value) in money(p) { sum[code, default: 0] += value } }
            return Set(sum.keys).union(now.keys).allSatisfy { abs((sum[$0] ?? 0) - (now[$0] ?? 0)) < 0.005 }
        }
        return !gone.isEmpty && holds(gone) ? gone : gone.filter { holds([$0]) }
    }

    private static func without(_ book: RecordValue, _ gone: [RecordValue]) -> RecordValue {
        guard !gone.isEmpty else { return book }
        let ids = Set(gone.map(\.id))
        func moved(_ one: RecordValue, _ key: String) -> RecordValue { one.ref(key).map(ids.contains) == true ? one.with(key, book["main"]) : one }
        return book
            .with("pockets", .list((book["pockets"]?.items ?? []).filter { !ids.contains($0.id) }))
            .with("operations", .list((book["operations"]?.items ?? []).map { moved(moved($0, "from"), "to") }.filter { $0.ref("to") == nil || $0.ref("from") != $0.ref("to") }))
            .with("repeats", .list((book["repeats"]?.items ?? []).map { moved($0, "from") }))
    }

    private static func readyMoney(_ a: RecordValue, _ b: RecordValue, _ prefer: Side, _ fresh: [RecordValue]) -> (RecordValue?, RecordValue) {
        var mine = a, theirs = b
        if isUntouched(theirs, fresh) { return (mine, mine) }
        if isUntouched(mine, fresh) { return (nil, theirs) }
        func has(_ book: RecordValue, _ id: String?) -> Bool { (book["pockets"]?.items ?? []).contains { $0.id == id } }
        if isIdle(theirs, fresh), !has(mine, theirs.ref("main")) { theirs = theirs.with("pockets", .list([])).with("main", mine["main"]) }
        else if isIdle(mine, fresh), !has(theirs, mine.ref("main")) { mine = mine.with("pockets", .list([])).with("main", theirs["main"]) }
        if prefer == .here { theirs = without(theirs, dissolved(mine, theirs)) } else { mine = without(mine, dissolved(theirs, mine)) }
        // One repeating payment written down by both, each under a number of
        // its own: that is one entry.
        func slot(_ o: RecordValue) -> String? { o.ref("repeatID").map { "\($0) \(day(o["date"]?.double ?? 0))" } }
        let here = mine["operations"]?.items ?? [], own = Set(here.map(\.id))
        let paid = Dictionary(here.compactMap { o in slot(o).map { ($0, o["id"]!) } }, uniquingKeysWith: { $1 })
        let operations = (theirs["operations"]?.items ?? []).map { o in
            if !own.contains(o.id), let slot = slot(o), let id = paid[slot] { return o.with("id", id) }
            return o
        }
        // How many are written down is shared while it is the same payment.
        func level(_ list: RecordValue?, _ others: RecordValue?) -> RecordValue {
            let known = Dictionary((others?.items ?? []).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            return .list((list?.items ?? []).map { r in
                guard let o = known[r.id], o["start"] == r["start"], o["every"] == r["every"], (o["done"]?.double ?? 0) > (r["done"]?.double ?? 0) else { return r }
                return r.with("done", o["done"])
            })
        }
        return (mine.with("repeats", level(mine["repeats"], theirs["repeats"])),
                theirs.with("operations", .list(operations)).with("repeats", level(theirs["repeats"], mine["repeats"])))
    }

    // MARK: The other sections

    private static func isSameMandala(_ a: RecordValue, _ b: RecordValue) -> Bool {
        func all(_ m: RecordValue) -> [String] { ((m["сферы"]?.items ?? []) + (m["центр"]?["пункты"]?.items ?? [])).map(\.id) }
        let ids = Set(all(a))
        return ids.isEmpty || all(b).contains(where: ids.contains)
    }

    /// A row was split or ended on one side: the earlier end is the true one,
    /// or its days would come twice.
    private static func ended(_ list: RecordValue, _ others: RecordValue) -> RecordValue {
        let known = Dictionary(others.items.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        return .list(list.items.map { e in
            guard e["repeats"] != nil, let o = known[e.id], o["repeats"] != nil, let until = o["until"]?.string else { return e }
            if let own = e["until"]?.string, own <= until { return e }
            return e.with("until", .text(until))
        })
    }

    /// A point or a block was moved: it has one place, on the side taken.
    private static func placed(_ mine: RecordValue, _ theirs: RecordValue, _ prefer: Side) -> (RecordValue, RecordValue, moved: Int) {
        var at: [String: String] = [:], moved = Set<String>()
        for s in (prefer == .here ? mine : theirs).items {
            for f in s["folders"]?.items ?? [] { for i in f["items"]?.items ?? [] { at[i.id] = f.id } }
            for i in s["points"]?.items ?? [] { at[i.id] = s.id + " points" }
            for b in s["blocks"]?.items ?? [] { at[b.id] = s.id + " blocks" }
        }
        func keep(_ list: RecordValue?, _ place: String) -> RecordValue? {
            list.map { .list($0.items.filter { one in
                guard let own = at[one.id], own != place else { return true }
                moved.insert(one.id)
                return false
            }) }
        }
        func clear(_ list: RecordValue) -> RecordValue {
            .list(list.items.map { s in
                s.with("folders", .list((s["folders"]?.items ?? []).map { $0.with("items", keep($0["items"], $0.id)) }))
                    .with("points", keep(s["points"], s.id + " points")).with("blocks", keep(s["blocks"], s.id + " blocks"))
            })
        }
        return prefer == .here ? (mine, clear(theirs), moved.count) : (clear(mine), theirs, moved.count)
    }

    private static func day(_ seconds: Double) -> String { day(Date(timeIntervalSinceReferenceDate: seconds)) }
    private static func day(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    private static func isDone(_ task: RecordValue, _ now: Date) -> Bool {
        guard let at = task["doneAt"]?.double else { return false }
        return task["daily"]?.isTrue == true ? day(at) == day(now) : true
    }

    /// An action is never without its step, repeats as it does, lies no deeper
    /// than one level; a step is closed exactly when all its actions are.
    private static func tidy(_ tasks: [RecordValue], _ mine: [RecordValue], _ theirs: [RecordValue], _ now: Date) -> [RecordValue] {
        var list = tasks
        func find(_ all: [RecordValue], _ id: String) -> RecordValue? { all.first { $0.id == id } }
        func actions(_ all: [RecordValue], _ id: String) -> [RecordValue] {
            all.filter { $0.ref("parentID") == id }.enumerated()
                .sorted { ($0.element["created"]?.double ?? 0, $0.offset) < ($1.element["created"]?.double ?? 0, $1.offset) }.map(\.element)
        }
        func amend(_ id: String, _ key: String, _ value: RecordValue?) { list = list.map { $0.id == id ? $0.with(key, value) : $0 } }
        var asked = Set<String>()
        for id in tasks.compactMap({ $0.ref("parentID") }) where find(tasks, id) == nil && asked.insert(id).inserted {
            guard let side = [mine, theirs].first(where: { find($0, id) != nil }) else { continue }
            let here = list
            list += ([find(side, id)!] + actions(side, id)).filter { find(here, $0.id) == nil }
        }
        for i in list.indices {
            guard let up = list[i].ref("parentID"), let parent = find(list, up), let top = parent.ref("parentID") else { continue }
            amend(list[i].id, "parentID", top == list[i].id ? nil : parent["parentID"])
        }
        for step in list where step.ref("parentID") == nil && step.ref("programID") == nil {
            let daily = step["daily"]?.isTrue == true
            if daily, step["later"]?.isTrue == true { amend(step.id, "later", nil) }
            let inside = actions(list, step.id)
            for action in inside where (action["daily"]?.isTrue == true) != daily { amend(action.id, "daily", .bool(daily)) }
            guard !inside.isEmpty else { continue }
            let all = actions(list, step.id).allSatisfy { isDone($0, now) }
            guard all != isDone(step, now) else { continue }
            amend(step.id, "doneAt", all ? .number(now.timeIntervalSinceReferenceDate) : nil)
        }
        return list
    }

    /// A practice has one step: a second one could be neither ticked nor
    /// taken away. Ticked today among the practices, ticked in Focus too.
    private static func practices(_ files: [String: RecordValue], _ now: Date) -> [String: RecordValue] {
        guard let programs = files["selfwork.json"]?.items, let tasks = files["tasks.json"]?.items else { return files }
        let known = Set(tasks.map(\.id)), steps = tasks.filter { $0.ref("programID") != nil }, today = RecordValue.text(day(now))
        let next = programs.map { p -> RecordValue in
            guard p["positive"]?.string?.isEmpty == false, !known.contains(p.ref("taskID") ?? ""),
                  let step = steps.first(where: { $0.ref("programID") == p.id }) else { return p }
            return p.with("taskID", step["id"])
        }
        let own = Dictionary(next.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        var spare: [String: RecordValue?] = [:]
        for t in steps { if let p = own[t.ref("programID")!], p.ref("taskID") != t.id { spare.updateValue(p["taskID"], forKey: t.id) } }
        let list = tasks.compactMap { t -> RecordValue? in
            if spare[t.id] != nil { return nil }
            // Its actions go over to the true step, or away with it.
            if let up = t.ref("parentID"), let home = spare[up] { return home.map { t.with("parentID", $0) } }
            let ticked = t.ref("programID").flatMap { own[$0] }?["doneDays"]?.items.contains(today) == true
            return ticked && !isDone(t, now) ? t.with("doneAt", .number(now.timeIntervalSinceReferenceDate)) : t
        }
        return files.merging(["selfwork.json": .list(next), "tasks.json": .list(list)]) { $1 }
    }

    // MARK: All together

    /// The files that change, whole, and what came. `here` is what the app
    /// has now; `fresh` the finance book it starts anyone with.
    func combine(with here: [String: RecordValue], prefer: Side, format: RecordFormat, fresh: [RecordValue], now: Date = Date()) -> (next: [String: RecordValue], counts: [String: Count]) {
        var made = here, counts: [String: Count] = [:]
        for (name, given) in files {
            guard let shape = format.files[name] else { continue }
            var count = Count(all: Self.countOf(name, given, shape))
            guard let own = here[name] else { made[name] = given; count.came = count.all; counts[name] = count; continue }
            let note = Note(deep: Self.deep.contains(name), prefer: prefer)
            var mine: RecordValue? = own, theirs = given
            switch name {
            case "finance.json": (mine, theirs) = Self.readyMoney(own, given, prefer, fresh)
            case "events.json": (mine, theirs) = (Self.ended(own, given), Self.ended(given, own))
            case "shelves.json":
                let ready = Self.placed(own, given, prefer)
                (mine, theirs) = (ready.0, ready.1)
                note.differ += ready.moved
                if prefer == .file { note.came -= ready.moved }
            case "scratchpad.json":
                // A sheet that came by itself; which one is open is decided here.
                let ids = Set((own["pads"]?.items ?? []).map(\.id))
                theirs = given.with("pads", .list((given["pads"]?.items ?? []).filter { $0["text"]?.string?.isEmpty == false || ids.contains($0.id) }))
                    .with("selectedID", own["selectedID"])
            default: break
            }
            if mine == nil { made[name] = theirs; note.came = count.all }
            else if name == "mymandala.json", !Self.isSameMandala(mine!, theirs) {
                note.differ = 1
                count.apart = true
                made[name] = prefer == .here ? mine : theirs
            } else {
                var split = false
                made[name] = Self.join(mine, theirs, shape, "", note) { split = true }
                if split { note.differ += 1 }
            }
            if mine != nil, let whole = made[name], whole != own {
                switch name {
                case "tasks.json": made[name] = .list(Self.tidy(whole.items, mine!.items, theirs.items, now))
                case "stickers.json":
                    // The pile on the right holds three.
                    let pile = whole.items.enumerated().filter { $0.element["place"]?.string == "right" }
                        .sorted { ($0.element["shownAt"]?.double ?? 0, $0.offset) < ($1.element["shownAt"]?.double ?? 0, $1.offset) }
                    let extra = Set(pile.dropLast(3).map(\.offset))
                    made[name] = .list(whole.items.enumerated().map { extra.contains($0.offset) ? $0.element.with("place", .text("list")) : $0.element })
                case "selfwork.json":
                    made[name] = .list(whole.items.map { p in
                        let done = Set(p["doneDays"]?.items ?? []), part = p["partialDays"]?.items ?? []
                        return part.contains(where: done.contains) ? p.with("partialDays", .list(part.filter { !done.contains($0) })) : p
                    })
                default: break
                }
            }
            (count.came, count.grown, count.differ) = (note.came, note.grown, note.differ)
            counts[name] = count
        }
        if here["tasks.json"] != nil || here["selfwork.json"] != nil { made = Self.practices(made, now) }
        if (counts["tasks.json"]?.came ?? 0) != 0 {
            let own = Set((here["tasks.json"]?.items ?? []).map(\.id))
            counts["tasks.json"]!.came = made["tasks.json"]!.items.filter { !own.contains($0.id) }.count
        }
        return (made.filter { here[$0.key] != $0.value }, counts)
    }

    /// What loading would change. Whose to keep is asked only when something
    /// depends on the answer.
    func preview(with here: [String: RecordValue], format: RecordFormat, fresh: [RecordValue], now: Date = Date()) -> (counts: [String: Count], any: Bool) {
        let mine = combine(with: here, prefer: .here, format: format, fresh: fresh, now: now)
        let theirs = combine(with: here, prefer: .file, format: format, fresh: fresh, now: now)
        var counts = mine.counts
        for name in counts.keys {
            let a = mine.next[name], b = theirs.next[name]
            counts[name]!.differ = a == b ? 0 : max(1, counts[name]!.differ)
            if a == nil { counts[name]!.came = 0; counts[name]!.grown = 0 }
        }
        return (counts, !mine.next.isEmpty || !theirs.next.isEmpty)
    }

    /// The same for goals and rates; `first` is what they are till touched.
    func settings(over here: [String: RecordValue], first: [String: RecordValue], prefer: Side) -> (next: [String: RecordValue], differ: Int) {
        var next: [String: RecordValue] = [:], differ = 0
        for (key, value) in settings where here[key] != value {
            if key == "incomeRates" {
                let own = here[key]?.fields ?? [:]
                var made = value.fields.merging(own) { $1 }
                for (pair, rate) in value.fields where own[pair] != nil && own[pair] != rate { differ += 1; if prefer == .file { made[pair] = rate } }
                if made != own { next[key] = .record(made) }
            } else if here[key] == first[key] { next[key] = value } else { differ += 1; if prefer == .file { next[key] = value } }
        }
        return (next, differ)
    }
}
