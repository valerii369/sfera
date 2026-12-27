// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// One mark of one's state: when, and how high, 0…10.
struct StateEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var level: Int
}

/// The scale: 0–3 below the heart, 4 the heart itself, 5–10 above it.
enum StateScale {
    static let levels = 0...10
    static let heart = 4

    enum Side: CaseIterable { case below, heart, above }

    static func side(_ level: Int) -> Side {
        level < heart ? .below : level == heart ? .heart : .above
    }

    /// Where a drag has brought the sun: kept on the scale, and held a little
    /// by the heart as it goes past.
    static func dragged(from start: Double, by levels: Double) -> Double {
        let value = min(Double(self.levels.upperBound), max(Double(self.levels.lowerBound), start + levels))
        return abs(value - Double(heart)) < 0.35 ? Double(heart) : value
    }

    static func clamped(_ level: Int) -> Int { min(levels.upperBound, max(levels.lowerBound, level)) }

    static func name(_ level: Int, _ ru: Bool) -> String {
        let ruNames = ["На самом дне", "Очень тяжело", "Тяжело", "Чуть ниже сердца", "Баланс и покой", "Светло",
                       "Хорошо", "Очень хорошо", "На подъёме", "Много силы", "Вау, полный заряд"]
        let enNames = ["At the very bottom", "Very hard", "Hard", "Just below the heart", "Balance and calm", "Light",
                       "Good", "Very good", "On the rise", "Full of strength", "Wow, fully charged"]
        return (ru ? ruNames : enNames)[clamped(level)]
    }

    static func sideName(_ side: Side, _ ru: Bool) -> String {
        switch side {
        case .below: return ru ? "ниже сердца" : "below the heart"
        case .heart: return ru ? "сердце" : "the heart"
        case .above: return ru ? "выше сердца" : "above the heart"
        }
    }
}

/// The marks, oldest first; none is ever dropped by itself.
struct StateLog: Equatable {
    /// A second tap this soon corrects the mark just made instead of adding
    /// another one: a slip of the hand, for one may mark every minute.
    static let correction: TimeInterval = 30
    /// A mark this old no longer says how one is now.
    static let fresh: TimeInterval = 12 * 3600

    private(set) var entries: [StateEntry]

    init(_ entries: [StateEntry] = []) {
        self.entries = entries
            .map { StateEntry(id: $0.id, date: $0.date, level: StateScale.clamped($0.level)) }
            .sorted { $0.date < $1.date }
    }

    /// The last mark not in the future (the clock may have been set back).
    func last(_ now: Date) -> StateEntry? { entries.last { $0.date <= now } }

    func current(_ now: Date) -> StateEntry? {
        last(now).flatMap { now.timeIntervalSince($0.date) < Self.fresh ? $0 : nil }
    }

    /// `asked`, when a question is open: a mark from before it was shown is
    /// an answer of its own, never the one to correct.
    mutating func set(_ level: Int, at now: Date, asked: Date? = nil) {
        let level = StateScale.clamped(level)
        if let last = last(now), now.timeIntervalSince(last.date) < Self.correction,
           asked.map({ last.date >= $0 || $0 > now }) ?? true,
           let index = entries.firstIndex(where: { $0.id == last.id }) {
            entries[index].level = level
        } else {
            entries.append(StateEntry(date: now, level: level))
            entries.sort { $0.date < $1.date }
        }
    }

    mutating func remove(_ id: UUID) { entries.removeAll { $0.id == id } }

    func on(_ day: Date, calendar: Calendar = .current) -> [StateEntry] {
        // Read from the end: the days looked at are the latest, however many
        // years of marks lie before them.
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return entries.reversed().prefix { $0.date >= start }.filter { $0.date < end }.reversed()
    }

    /// Every day of the month a date is in, those to come empty.
    func month(_ date: Date, calendar: Calendar = .current) -> [StateDay] {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        let marks = Dictionary(grouping: entries.reversed().prefix { $0.date >= month.start }.filter { $0.date < month.end }.reversed()) {
            calendar.startOfDay(for: $0.date)
        }
        var days: [StateDay] = [], day = month.start
        while day < month.end {
            days.append(StateDay(day: day, levels: (marks[day] ?? []).map(\.level)))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = calendar.startOfDay(for: next)
        }
        return days
    }

    /// The seven days up to today, oldest first.
    func week(_ now: Date, calendar: Calendar = .current) -> [StateDay] {
        (0..<7).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: now))
                .map { StateDay(day: $0, levels: on($0, calendar: calendar).map(\.level)) }
        }
    }
}

/// One day of the week's overview.
struct StateDay: Identifiable, Equatable {
    let day: Date
    let levels: [Int]
    var id: Date { day }
    var average: Double? { StateShares.average(levels) }
}

/// How many marks were below the heart, at it and above it.
struct StateShares: Equatable {
    var below = 0, heart = 0, above = 0
    var total: Int { below + heart + above }

    init(_ levels: [Int]) {
        for level in levels {
            switch StateScale.side(level) {
            case .below: below += 1
            case .heart: heart += 1
            case .above: above += 1
            }
        }
    }

    func count(_ side: StateScale.Side) -> Int {
        switch side {
        case .below: return below
        case .heart: return heart
        case .above: return above
        }
    }

    /// A week's or a month's: each day counts once, however many marks it has.
    static func average(of days: [StateDay]) -> Double? {
        let each = days.compactMap(\.average)
        return each.isEmpty ? nil : each.reduce(0, +) / Double(each.count)
    }

    static func average(_ levels: [Int]) -> Double? {
        levels.isEmpty ? nil : Double(levels.reduce(0, +)) / Double(levels.count)
    }
}

/// When to ask: every so many minutes from one time of day to another. An
/// end at or before the start is on the next day; the same time is all day.
struct StateSchedule: Equatable {
    var every: Int
    var from: Int
    var to: Int

    static let everyRange = 5...240
    static let everyStep = 5
    static let everyChoices = [15, 30, 45, 60, 90, 120, 180]
    static let standard = StateSchedule(every: 60, from: 9 * 60, to: 21 * 60)

    init(every: Int, from: Int, to: Int) {
        self.every = min(Self.everyRange.upperBound, max(Self.everyRange.lowerBound, every))
        self.from = min(1439, max(0, from))
        self.to = min(1439, max(0, to))
    }

    var allDay: Bool { from == to }

    /// The questions of the window that opens on this day.
    private func moments(opening day: Date, _ calendar: Calendar) -> [Date] {
        func at(_ minutes: Int, _ day: Date) -> Date? {
            calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
        }
        let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        guard let start = at(from, day), let end = at(to, to > from ? day : next), end > start else { return [] }
        var moments: [Date] = [], moment = start
        // All day long the end is the next window's own first question.
        while allDay ? moment < end : moment <= end {
            moments.append(moment)
            moment = moment.addingTimeInterval(TimeInterval(every * 60))
        }
        return moments
    }

    private func moments(around now: Date, _ calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return [-1, 0, 1].compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .flatMap { moments(opening: $0, calendar) }
    }

    /// The latest question due by now, while its window is still open: once
    /// the last question's own interval is over, there is none.
    func latest(_ now: Date, calendar: Calendar = .current) -> Date? {
        moments(around: now, calendar).last { $0 <= now }
            .flatMap { now.timeIntervalSince($0) < TimeInterval(every * 60) && isOpen(now, calendar, since: $0) ? $0 : nil }
    }

    /// Past the window's end only the last question's first minutes count,
    /// so a Mac opened late in the evening does not ask for the day.
    private func isOpen(_ now: Date, _ calendar: Calendar, since moment: Date) -> Bool {
        if allDay || now.timeIntervalSince(moment) < 120 { return true }
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return to > from ? minute >= from && minute < to : minute >= from || minute < to
    }

    func next(_ now: Date, calendar: Calendar = .current) -> Date? {
        moments(around: now, calendar).first { $0 > now }
    }
}

/// Whether to ask now. Only the latest question ever counts, so after a
/// sleep there is one card, never a pile; and none if one marked one's state
/// or was asked less than half an interval before it.
struct StateAsk: Equatable {
    /// Asking was turned on, or its times changed: nothing earlier counts.
    var since: Date?
    var lastAsked: Date?
    /// Put off until then.
    var snoozed: Date?

    static let snooze: TimeInterval = 10 * 60
    /// A postponed question slept through this long is dropped.
    static let snoozeStale: TimeInterval = 30 * 60

    enum Verdict: Equatable {
        case ask, wait, dropSnooze
        /// One marked one's state just before: this question is done with,
        /// even if that mark is taken away later.
        case skip(Date)
    }

    func verdict(_ now: Date, schedule: StateSchedule, lastMark: Date?, calendar: Calendar = .current) -> Verdict {
        if let snoozed {
            let late = now.timeIntervalSince(snoozed)
            // Set too far ahead only if the clock went back.
            if late >= Self.snoozeStale || late < -Self.snooze - 60 { return .dropSnooze }
            if let lastMark, lastMark <= now, lastMark > snoozed.addingTimeInterval(-Self.snooze) { return .dropSnooze }
            return late >= 0 ? .ask : .wait
        }
        guard let moment = schedule.latest(now, calendar: calendar) else { return .wait }
        if let since, since <= now, moment < since { return .wait }
        let quiet = moment.addingTimeInterval(-TimeInterval(schedule.every * 60) / 2)
        if let lastAsked, lastAsked <= now, lastAsked > quiet { return .wait }
        if let lastMark, lastMark <= now, lastMark > quiet { return .skip(moment) }
        return .ask
    }

    /// When the next question will come, those to be skipped passed over.
    func next(_ now: Date, schedule: StateSchedule, lastMark: Date?, calendar: Calendar = .current) -> Date? {
        if let snoozed, snoozed > now { return snoozed }
        var moment = schedule.next(now, calendar: calendar)
        for _ in 0..<3 {
            guard let candidate = moment else { return nil }
            let quiet = candidate.addingTimeInterval(-TimeInterval(schedule.every * 60) / 2)
            if ![lastAsked, lastMark].compactMap({ $0 }).contains(where: { $0 <= now && $0 > quiet }) { return candidate }
            moment = schedule.next(candidate, calendar: calendar)
        }
        return moment
    }
}
