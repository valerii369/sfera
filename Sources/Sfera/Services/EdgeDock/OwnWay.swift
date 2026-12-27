// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import Foundation

/// The way from who one is today to the whole of it: a start, points in time
/// between, and the final one, where everything is. Lettered A, B, C… in the
/// order of their days, so a point added between moves the letters after it.
struct OwnWay: Codable, Equatable {
    struct Stop: Codable, Equatable, Identifiable {
        var id = UUID()
        /// "yyyy-MM-dd" in local time.
        var day: String
        enum CodingKeys: String, CodingKey { case id, day = "дата" }
    }

    private(set) var start: String
    /// Those between the start and the final one, by their days.
    private(set) var stops: [Stop]
    private(set) var end: String
    enum CodingKeys: String, CodingKey { case start = "начало", stops = "точки", end = "финал" }

    static let letters = ["A", "B", "C", "D", "E", "F"]
    static let most = letters.count - 2
    /// The days that take a point from nothing to all of it: a day done is
    /// one in a hundred, as on its scale in the green column.
    static let whole = 100

    /// To the end of the next year, with points in three months and in six.
    init(from today: Date) {
        let calendar = Calendar.current
        start = Self.key(today)
        stops = [3, 6].compactMap { calendar.date(byAdding: .month, value: $0, to: today) }.map { Stop(day: Self.key($0)) }
        end = "\(calendar.component(.year, from: today) + 1)-12-31"
    }

    static func key(_ day: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let n = key.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3 else { return nil }
        let day = Calendar.current.date(from: DateComponents(year: n[0], month: n[1], day: n[2]))
        return day.flatMap { Self.key($0) == key ? $0 : nil }
    }

    static func days(_ from: Date, _ to: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    /// Every day can be read, and each comes after the one before.
    var sound: Bool {
        let keys = [start] + stops.map(\.day) + [end]
        return stops.count <= Self.most && keys.allSatisfy { Self.date($0) != nil } && zip(keys, keys.dropFirst()).allSatisfy(<)
    }

    var count: Int { stops.count + 2 }
    var last: Int { count - 1 }
    func letter(_ index: Int) -> String { Self.letters[min(max(0, index), Self.letters.count - 1)] }

    func date(_ index: Int) -> Date {
        Self.date(index <= 0 ? start : index >= last ? end : stops[index - 1].day) ?? Date()
    }

    /// The final one for nothing, or for a point no longer there.
    func index(of stop: UUID?) -> Int { stops.firstIndex { $0.id == stop }.map { $0 + 1 } ?? last }
    func stop(at index: Int) -> UUID? { index > 0 && index < last ? stops[index - 1].id : nil }

    var total: Int { max(1, Self.days(date(0), date(last))) }
    func passed(_ today: Date) -> Int { min(total, max(0, Self.days(date(0), today))) }
    func left(_ today: Date) -> Int { total - passed(today) }

    /// The nearest point ahead, or the final one.
    func near(_ today: Date) -> Int { (1...last).first { Self.days(today, date($0)) > 0 } ?? last }

    /// Whole months from the start, when it is just so many.
    func months(_ index: Int) -> Int? {
        let key = Self.key(date(index))
        return (1...60).first { month($0) == key }
    }

    func month(_ n: Int) -> String { Calendar.current.date(byAdding: .month, value: n, to: date(0)).map(Self.key) ?? "" }

    /// A day a point can be moved to: after the start, before the final one,
    /// and no other's.
    func allows(_ day: String, for stop: UUID?) -> Bool {
        Self.date(day) != nil && day > start && day < end && !stops.contains { $0.day == day && $0.id != stop }
    }

    mutating func move(_ stop: UUID, to day: String) {
        guard allows(day, for: stop), let index = stops.firstIndex(where: { $0.id == stop }) else { return }
        stops[index].day = day
        stops.sort { $0.day < $1.day }
    }

    /// The final day, never before the points on the way to it.
    mutating func finish(_ day: String) {
        guard Self.date(day) != nil, day > (stops.last?.day ?? start) else { return }
        end = day
    }

    /// A day between this point and the next: a whole month from the start
    /// near the middle, or the middle itself.
    func between(_ index: Int) -> String? {
        guard index >= 0, index < last, stops.count < Self.most else { return nil }
        let a = date(index), b = date(index + 1), n = Self.days(a, b)
        guard n > 1, let middle = Calendar.current.date(byAdding: .day, value: n / 2, to: a) else { return nil }
        let whole = (1...60).map(month).filter { $0 > Self.key(a) && $0 < Self.key(b) }.compactMap(Self.date)
            .min { abs($0.timeIntervalSince(middle)) < abs($1.timeIntervalSince(middle)) }
        return Self.key(whole ?? middle)
    }

    mutating func add(after index: Int) -> UUID? {
        guard let day = between(index) else { return nil }
        let stop = Stop(day: day)
        stops.append(stop)
        stops.sort { $0.day < $1.day }
        return stop.id
    }

    mutating func remove(_ stop: UUID) { stops.removeAll { $0.id == stop } }
}

// MARK: - On its way

extension OwnMandala {
    /// Where a point stands on the way: 0, it is there already.
    func place(of point: Point) -> Int {
        guard let way else { return 0 }
        return point.have == true ? 0 : way.index(of: point.stop)
    }

    /// What shows a point in deeds: the choices written for it, and one made
    /// of its very words.
    func choices(of point: Point, in programs: [SelfProgram]) -> [SelfProgram] {
        programs.filter { $0.inPlus && ($0.point == point.id || $0.point == nil && ($0.words == point.text || $0.positive == point.text)) }
    }

    /// Those among the beliefs: taken there, or shown in deeds already.
    func beliefs(in programs: [SelfProgram]) -> [Point] {
        centre.points.filter { $0.held == true || !choices(of: $0, in: programs).isEmpty }
    }

    /// The sphere of the point a choice shows; none, it is no point's.
    func sphere(of program: SelfProgram) -> UUID? {
        centre.points.first { !choices(of: $0, in: [program]).isEmpty }?.sphere
    }

    /// The spheres looked at once one is pressed in the list of them: of all,
    /// only that one; then more beside it, or without it again. None left or
    /// every one of them is all, and that is nil.
    static func narrowed(_ only: Set<UUID>?, by sphere: UUID, of all: [UUID]) -> Set<UUID>? {
        let next = (only ?? []).symmetricDifference([sphere]).intersection(all)
        return next.isEmpty || next.count == all.count ? nil : next
    }

    /// 0…1: how much of a point is one's own: the mean of its choices' scales,
    /// −100…+100 told from nothing to all. A day done adds one in a hundred,
    /// a day missed takes it back.
    func share(of point: Point, in programs: [SelfProgram], today: Date = Date()) -> Double {
        if point.have == true { return 1 }
        let scales = choices(of: point, in: programs).compactMap { $0.score(today: today) }
        guard !scales.isEmpty else { return 0 }
        return Double(scales.reduce(0) { $0 + $1 - SelfProgram.low }) / Double((SelfProgram.high - SelfProgram.low) * scales.count)
    }

    func share(of sphere: UUID, in programs: [SelfProgram], today: Date = Date()) -> Double {
        let points = points(in: sphere)
        return points.isEmpty ? 0 : points.reduce(0) { $0 + share(of: $1, in: programs, today: today) } / Double(points.count)
    }

    /// The mean of the spheres, as the wheel shows them.
    func share(in programs: [SelfProgram], today: Date = Date()) -> Double {
        spheres.isEmpty ? 0 : spheres.reduce(0) { $0 + share(of: $1.id, in: programs, today: today) } / Double(spheres.count)
    }

    /// How much of what is to be there by a point of the way is there; nothing,
    /// while no point is taken to it. By the final one it is the whole.
    func reached(by index: Int, in programs: [SelfProgram], today: Date = Date()) -> Double? {
        guard let way else { return nil }
        if index >= way.last { return share(in: programs, today: today) }
        let mine = centre.points.filter { way.index(of: $0.stop) <= index }
        return mine.isEmpty ? nil : mine.reduce(0) { $0 + share(of: $1, in: programs, today: today) } / Double(mine.count)
    }

    /// How far a point comes by the day of a point of the way, with no day
    /// missed; one that is for later stays out of it.
    func plan(of point: Point, by index: Int, in programs: [SelfProgram], today: Date = Date()) -> Double {
        if point.have == true { return 1 }
        guard let way, index > 0, place(of: point) <= index else { return 0 }
        return min(1, share(of: point, in: programs, today: today) + Double(max(0, OwnWay.days(today, way.date(index)))) / Double(OwnWay.whole))
    }

    func plan(of sphere: UUID, by index: Int, in programs: [SelfProgram], today: Date = Date()) -> Double {
        let points = points(in: sphere)
        return points.isEmpty ? 0 : points.reduce(0) { $0 + plan(of: $1, by: index, in: programs, today: today) } / Double(points.count)
    }

    /// The spheres to be pulled up first: one or two well apart from being
    /// all alike; more than that, and none stands out.
    func weakest(in programs: [SelfProgram], today: Date = Date()) -> [UUID] {
        let all = spheres.map { ($0.id, Int((share(of: $0.id, in: programs, today: today) * 100).rounded())) }
        guard let least = all.map(\.1).min(), let most = all.map(\.1).max(), least < most else { return [] }
        let weak = all.filter { $0.1 == least }
        return weak.count <= 2 ? weak.map(\.0) : []
    }

    /// To another place on the way. Taken back from what is there already with
    /// its scale full, it stays where it is put until the scale fills anew.
    mutating func put(_ id: UUID, at index: Int, _ programs: [SelfProgram]) {
        guard let way, let at = centre.points.firstIndex(where: { $0.id == id }) else { return }
        if index <= 0 { centre.points[at].have = true; centre.points[at].earned = nil; return }
        centre.points[at].stop = way.stop(at: index)
        guard centre.points[at].have == true else { return }
        centre.points[at].have = nil
        centre.points[at].earned = nil
        if share(of: centre.points[at], in: programs) >= 1 { centre.points[at].stays = true }
    }

    /// Those whose scale is full are one's own now, by themselves; a tick
    /// taken back the same day takes that back too. Gives the new ones.
    mutating func count(_ programs: [SelfProgram], today: Date = Date()) -> [Point] {
        guard way != nil else { return [] }
        let key = OwnWay.key(today)
        var new: [Point] = []
        for at in centre.points.indices {
            var point = centre.points[at]
            if point.have == true, point.earned != key { continue }
            point.have = nil
            let full = share(of: point, in: programs, today: today) >= 1
            if !full { centre.points[at].stays = nil }
            if full, centre.points[at].have != true, point.stays != true {
                centre.points[at].have = true
                centre.points[at].earned = key
                new.append(centre.points[at])
            } else if !full, centre.points[at].have == true {
                centre.points[at].have = nil
                centre.points[at].earned = nil
            }
        }
        return new
    }

    /// A point of the way goes; what was to be there by it, by the next one.
    mutating func drop(stop: UUID) {
        guard let way else { return }
        let next = way.stop(at: way.index(of: stop) + 1)
        for at in centre.points.indices where centre.points[at].stop == stop { centre.points[at].stop = next }
        self.way?.remove(stop)
    }
}

// MARK: - Pictures

/// A sphere's picture by its name, unless one is chosen.
enum OwnSymbol {
    static let all = ["heart", "figure.walk", "flame", "waveform", "banknote", "person.2", "house", "hammer", "book", "paintbrush",
                      "sparkles", "leaf", "sailboat", "briefcase", "clock", "star", "moon", "shield"]
    private static let words: [(String, [String])] = [
        ("heart", ["серд", "состоян", "чувств", "эмоц", "любов", "heart", "state", "love"]),
        ("figure.walk", ["тел", "чистот", "здоров", "спорт", "body", "health", "sport"]),
        ("flame", ["вол", "дисципл", "энерг", "will", "energy"]),
        ("waveform", ["голос", "реч", "проявл", "блог", "voice"]),
        ("banknote", ["ден", "финанс", "доход", "money", "finance"]),
        ("person.2", ["люд", "отнош", "круг", "друз", "общен", "сем", "people", "family", "friend"]),
        ("house", ["дом", "быт", "простран", "home", "house"]),
        ("hammer", ["мастер", "навык", "ремес", "craft", "skill"]),
        ("briefcase", ["дел", "работ", "бизнес", "проект", "work", "business"]),
        ("book", ["знан", "уч", "развит", "ум", "learn", "mind"]),
        ("paintbrush", ["творч", "искус", "art", "creat"]),
        ("sparkles", ["дух", "смысл", "вер", "spirit", "meaning"]),
        ("sailboat", ["отдых", "путеш", "свобод", "rest", "travel"]),
        ("clock", ["врем", "поряд", "систем", "time", "order"]),
    ]
    static func of(_ name: String) -> String {
        for word in name.lowercased().split(whereSeparator: { !$0.isLetter }) {
            if let found = words.first(where: { $0.1.contains { word.hasPrefix($0) } }) { return found.0 }
        }
        return "circle.hexagongrid"
    }
}

// MARK: - Where one is

/// What one has gone to: a sphere, and a point of it. Neither, and one is in oneself.
struct OwnTrail: Equatable {
    var sphere: UUID?
    var point: UUID?

    /// One step nearer to oneself.
    var fewer: OwnTrail { point != nil ? OwnTrail(sphere: sphere) : OwnTrail() }

    /// To be kept in the settings, and read from them.
    var words: String { [sphere, point].compactMap { $0?.uuidString }.joined(separator: " ") }
    /// Only as far as it is still there.
    init(_ words: String?, in own: OwnMandala) {
        let ids = (words ?? "").split(separator: " ").compactMap { UUID(uuidString: String($0)) }
        guard let first = ids.first, own.spheres.contains(where: { $0.id == first }) else { return }
        sphere = first
        if ids.count > 1, own.points(in: first).contains(where: { $0.id == ids[1] }) { point = ids[1] }
    }
    init(sphere: UUID? = nil, point: UUID? = nil) {
        self.sphere = sphere
        self.point = point
    }
}

/// What the avatar showed when it was left, to be shown so again: what is gone
/// meanwhile is left out.
struct OwnLast: Equatable {
    var linking = false, inside = false, above = false, sides = false
    /// The sphere in front; none, and the whole was looked at, if anything was.
    var tied: UUID?, whole = false
    var aim: Int?
    var walk = OwnTrail(), web = OwnTrail()

    init(_ all: [String: Any], in own: OwnMandala) {
        linking = all["linking"] as? Bool ?? false
        above = all["above"] as? Bool ?? false
        sides = all["sides"] as? Bool ?? false
        let id = all["tied"] as? String
        whole = id == ""
        tied = id.flatMap(UUID.init).flatMap { id in own.spheres.contains { $0.id == id } ? id : nil }
        inside = tied != nil && all["inside"] as? Bool ?? false
        aim = (all["aim"] as? Int).map { min(max(0, $0), own.way?.last ?? 1) }
        walk = OwnTrail(all["walk"] as? String, in: own)
        web = OwnTrail(all["web"] as? String, in: own)
    }
}
