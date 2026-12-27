// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// One's state: the scale around the heart, the marks and the questions.
enum StateTests {
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    private static func at(_ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0, month: Int = 6) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    static func run(_ suite: TestSuite) {
        scale(suite)
        marks(suite)
        week(suite)
        schedule(suite)
        asking(suite)
        clock(suite)
    }

    private static func scale(_ suite: TestSuite) {
        let sides = (0...10).map(StateScale.side)
        suite.expect(sides == Array(repeating: .below, count: 4) + [.heart] + Array(repeating: .above, count: 6),
                     "0-3 below the heart, 4 the heart, 5-10 above")
        suite.expect(StateScale.clamped(-1) == 0 && StateScale.clamped(11) == 10, "a level stays on the scale")
        suite.expect(StateScale.dragged(from: 8, by: 5) == 10 && StateScale.dragged(from: 1, by: -3) == 0, "a drag stays on the scale")
        suite.expect(StateScale.dragged(from: 6, by: -1.8) == 4 && StateScale.dragged(from: 6, by: -1.5) == 4.5
                     && StateScale.dragged(from: 6, by: -2.4) == 3.6, "the heart holds it a little, and lets it go")
        suite.expect(Set((0...10).map { StateScale.name($0, true) }).count == 11
                     && Set((0...10).map { StateScale.name($0, false) }).count == 11, "every level has its own name")
    }

    private static func marks(_ suite: TestSuite) {
        var log = StateLog()
        log.set(7, at: at(10, 12))
        log.set(3, at: at(10, 12, 0, 20))
        suite.expect(log.entries.map(\.level) == [3] && log.entries[0].date == at(10, 12), "a second tap at once corrects the mark")
        log.set(8, at: at(10, 12, 1))
        suite.expect(log.entries.map(\.level) == [3, 8], "a minute later it is a new mark")
        log.remove(log.entries[1].id)
        suite.expect(log.current(at(10, 13))?.level == 3, "with the last taken away the one before is current")
        suite.expect(log.current(at(11, 1)) == nil, "half a day later nothing is current")
        log.set(0, at: at(10, 23, 58))
        suite.expect(log.on(at(10, 5), calendar: calendar).count == 2 && log.on(at(11, 5), calendar: calendar).isEmpty,
                     "a day ends at midnight")
        suite.expect(log.current(at(11, 0, 30))?.level == 0, "just past midnight the state is still known")

        let future = StateLog([StateEntry(date: at(20, 9), level: 9), StateEntry(date: at(10, 9), level: 14)])
        suite.expect(future.last(at(10, 10))?.level == 10, "marks are sorted and kept on the scale; one ahead is not current")
        var often = StateLog()
        for minute in 0..<60 { often.set(minute % 11, at: at(10, 15, minute)) }
        suite.expect(often.entries.count == 60 && often.on(at(10, 0), calendar: calendar).count == 60, "marked every minute, every mark is kept")
        var old = StateLog([StateEntry(date: at(1, 9).addingTimeInterval(-500 * 86400), level: 5)])
        old.set(6, at: at(1, 9))
        suite.expect(old.entries.map(\.level) == [5, 6], "old marks stay")
        var quick = StateLog()
        quick.set(6, at: at(10, 14, 0, 10), asked: at(10, 14, 0, 3))
        quick.set(2, at: at(10, 14, 0, 35), asked: at(10, 14, 0, 31))
        suite.expect(quick.entries.map(\.level) == [6, 2], "each question's answer is its own, however soon")
        quick.set(3, at: at(10, 14, 0, 36), asked: at(10, 14, 0, 31))
        suite.expect(quick.entries.map(\.level) == [6, 3], "and is corrected on its own card")
        let back = (try? JSONEncoder().encode(log.entries)).flatMap { try? JSONDecoder().decode([StateEntry].self, from: $0) }
        suite.expect(back.map(StateLog.init) == log, "what is saved reads back the same")
    }

    private static func week(_ suite: TestSuite) {
        var log = StateLog()
        for (day, level) in [(3, 9), (4, 2), (10, 4), (10, 6)] {
            log.set(level, at: at(day, level + 5))
        }
        let week = log.week(at(10, 20), calendar: calendar)
        suite.expect(week.count == 7 && week.first?.day == at(4, 0) && week.last?.day == at(10, 0), "seven days, today last")
        suite.expect(week.first?.average == 2 && week.last?.average == 5 && week[1].average == nil, "each day's own average")
        suite.expect(StateShares.average(of: week) == 3.5 && StateShares.average(of: []) == nil, "each day counts once in a week, however often it was marked")
        let shares = StateShares(week.flatMap(\.levels))
        suite.expect(shares.below == 1 && shares.heart == 1 && shares.above == 1 && shares.total == 3, "marks counted around the heart")
        log.set(8, at: at(30, 23, 50))
        log.set(1, at: at(1, 0, 0, 0, month: 7))
        let month = log.month(at(15, 12), calendar: calendar)
        suite.expect(month.count == 30 && month.first?.day == at(1, 0) && month.last?.levels == [8], "a month from its first day to its last evening, not a minute more")
        suite.expect(month[9].levels == [4, 6] && month[2].average == 9 && month[0].average == nil, "each mark on its own day")
        suite.expect(StateLog().month(at(5, 1, month: 3), calendar: calendar).count == 31
                     && Set(StateLog().month(at(5, 1, month: 10), calendar: calendar).map(\.day)).count == 31, "months across the clock changes")
        let spring = StateLog().week(at(30, 12, month: 3), calendar: calendar)
        suite.expect(Set(spring.map(\.day)).count == 7 && spring.last?.day == at(30, 0, month: 3), "a week across the clock change")
    }

    private static func schedule(_ suite: TestSuite) {
        let day = StateSchedule(every: 60, from: 540, to: 1260)
        suite.expect(day.latest(at(10, 8, 59), calendar: calendar) == nil, "nothing before the first hour")
        suite.expect(day.latest(at(10, 9), calendar: calendar) == at(10, 9), "the first question is at the start")
        suite.expect(day.latest(at(10, 14, 37), calendar: calendar) == at(10, 14), "the latest one counts")
        suite.expect(day.latest(at(10, 21, 1), calendar: calendar) == at(10, 21), "the end itself is asked")
        suite.expect(day.latest(at(10, 21, 30), calendar: calendar) == nil, "a Mac opened after the end is not asked")
        suite.expect(day.next(at(10, 21), calendar: calendar) == at(11, 9), "then tomorrow")

        let night = StateSchedule(every: 60, from: 20 * 60, to: 120)
        suite.expect(night.latest(at(11, 0, 10), calendar: calendar) == at(11, 0), "a window runs past midnight")
        suite.expect(night.latest(at(11, 2), calendar: calendar) == at(11, 2), "to its end the next day")
        suite.expect(night.latest(at(11, 3), calendar: calendar) == nil && night.next(at(11, 3), calendar: calendar) == at(11, 20), "and rests till evening")

        let always = StateSchedule(every: 90, from: 0, to: 0)
        suite.expect(always.allDay && always.latest(at(11, 0), calendar: calendar) == at(11, 0), "the same time twice is all day")
        suite.expect(always.latest(at(10, 23, 59), calendar: calendar) == at(10, 22, 30), "late in the evening too")
        let odd = StateSchedule(every: 50, from: 600, to: 720)
        suite.expect(odd.latest(at(10, 11, 55), calendar: calendar) == at(10, 11, 40)
                     && odd.next(at(10, 11, 40), calendar: calendar) == at(11, 10), "steps that miss the end stop before it")
        suite.expect(StateSchedule(every: 0, from: -5, to: 5000) == StateSchedule(every: 5, from: 0, to: 1439), "odd settings are brought in range")
        let spring = StateSchedule(every: 60, from: 0, to: 0)
        suite.expect(spring.latest(at(29, 12, month: 3), calendar: calendar) == at(29, 12, month: 3), "the hour skipped in spring breaks nothing")
    }

    private static func asking(_ suite: TestSuite) {
        let day = StateSchedule(every: 60, from: 540, to: 1260)
        func verdict(_ now: Date, _ ask: StateAsk, mark: Date? = nil) -> StateAsk.Verdict {
            ask.verdict(now, schedule: day, lastMark: mark, calendar: calendar)
        }
        suite.expect(verdict(at(10, 14, 0, 3), StateAsk(since: at(9, 9), lastAsked: at(10, 13, 0, 2))) == .ask, "each hour asks")
        suite.expect(verdict(at(10, 14, 0, 8), StateAsk(lastAsked: at(10, 14, 0, 3))) == .wait, "once")
        suite.expect(verdict(at(10, 14, 59), StateAsk(lastAsked: at(10, 14, 0, 3))) == .wait, "closed unanswered, it is quiet till the next")
        suite.expect(verdict(at(10, 14, 37), StateAsk(since: at(10, 14, 36))) == .wait, "turned on, it waits for the next hour")
        suite.expect(verdict(at(10, 15), StateAsk(since: at(10, 14, 36))) == .ask, "and asks then")
        suite.expect(verdict(at(10, 14), StateAsk(), mark: at(10, 13, 45)) == .skip(at(10, 14)), "just marked by oneself: not asked")
        suite.expect(verdict(at(10, 14, 30), StateAsk(lastAsked: at(10, 14))) == .wait
                     && verdict(at(10, 15), StateAsk(lastAsked: at(10, 14))) == .ask, "that mark taken away, the skipped one stays skipped")
        suite.expect(verdict(at(10, 14), StateAsk(), mark: at(10, 13, 20)) == .ask, "marked long before: asked")

        // Asleep from ten to a quarter to three: one question, not five.
        var ask = StateAsk(lastAsked: at(10, 10))
        suite.expect(verdict(at(10, 14, 45), ask) == .ask, "after a sleep the latest question comes")
        ask.lastAsked = at(10, 14, 45)
        suite.expect(verdict(at(10, 14, 46), ask) == .wait && verdict(at(10, 15), ask) == .wait, "one, and not again at once")
        suite.expect(verdict(at(10, 16), ask) == .ask, "then every hour")
        suite.expect(verdict(at(11, 0, 30), StateAsk(lastAsked: at(10, 10))) == .wait, "opened at night, silent")

        let later = StateAsk(lastAsked: at(10, 14), snoozed: at(10, 14, 12))
        suite.expect(verdict(at(10, 14, 11), later) == .wait && verdict(at(10, 14, 12), later) == .ask, "put off for ten minutes")
        suite.expect(verdict(at(10, 14, 12), later, mark: at(10, 14, 5)) == .dropSnooze, "marked meanwhile, it does not come back")
        suite.expect(verdict(at(11, 8), later) == .dropSnooze, "slept through, it is dropped")
        suite.expect(verdict(at(10, 21, 11), StateAsk(lastAsked: at(10, 21), snoozed: at(10, 21, 10))) == .ask, "the last one can be put off past the end")

        func next(_ now: Date, _ ask: StateAsk, mark: Date? = nil) -> Date? {
            ask.next(now, schedule: day, lastMark: mark, calendar: calendar)
        }
        suite.expect(next(at(10, 14, 10), StateAsk(lastAsked: at(10, 14))) == at(10, 15), "the next hour is told")
        suite.expect(next(at(10, 14, 40), StateAsk(), mark: at(10, 14, 40)) == at(10, 16), "one to be skipped is not told")
        suite.expect(next(at(10, 14, 5), later) == at(10, 14, 12), "nor when one is put off")
    }

    /// A whole day looked at every five seconds, as the app does.
    private static func clock(_ suite: TestSuite) {
        func count(_ schedule: StateSchedule, asleep: Range<Int> = 0..<0) -> Int {
            var ask = StateAsk(), asked = 0
            for second in stride(from: 0, to: 86400, by: 5) where !asleep.contains(second) {
                let now = at(10, 12).addingTimeInterval(TimeInterval(second))
                if ask.verdict(now, schedule: schedule, lastMark: nil, calendar: calendar) == .ask {
                    ask.lastAsked = now
                    asked += 1
                }
            }
            return asked
        }
        let day = StateSchedule(every: 60, from: 540, to: 1260)
        suite.expect(count(day) == 13, "nine to nine by the hour is thirteen questions")
        suite.expect(count(StateSchedule(every: 60, from: 1200, to: 120)) == 7, "eight to two is seven")
        suite.expect(count(StateSchedule(every: 240, from: 0, to: 0)) == 6, "all day every four hours is six")
        suite.expect(count(day, asleep: 3700..<(5 * 3600 + 60)) == 10, "a sleep takes its questions with it but one")
    }
}
