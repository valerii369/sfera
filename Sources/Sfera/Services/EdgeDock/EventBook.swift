// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import EventKit

// MARK: - What can be changed

/// How often an event comes round, in the words the event page offers.
enum EventRepeat: Equatable {
    case none, daily
    /// `Calendar` weekdays (1 Sunday … 7 Saturday).
    case weekly(Set<Int>)
    case monthly, yearly
    /// A rule made elsewhere that the page only names, never rewrites.
    case other(String)

    static let workdays: Set<Int> = [2, 3, 4, 5, 6]

    /// A rule counts its days in the event's own time zone; here they are the
    /// days it comes on by this Mac's clock.
    init(_ rules: [EKRecurrenceRule], start: Date, zone: TimeZone? = nil, ru: Bool, calendar: Calendar = .current) {
        guard let rule = rules.first else { self = .none; return }
        var away = calendar
        if let zone { away.timeZone = zone }
        let ahead = calendar.component(.weekday, from: start) - away.component(.weekday, from: start)
        let days = Set((rule.daysOfTheWeek ?? []).map { ($0.dayOfTheWeek.rawValue - 1 + ahead + 7) % 7 + 1 })
        let plain = rules.count == 1 && rule.interval == 1 && (rule.setPositions ?? []).isEmpty
            && (rule.weeksOfTheYear ?? []).isEmpty && (rule.daysOfTheYear ?? []).isEmpty
            && !(rule.daysOfTheWeek ?? []).contains { $0.weekNumber != 0 }
        let monthDays = (rule.daysOfTheMonth ?? []).map(\.intValue)
        let months = (rule.monthsOfTheYear ?? []).map(\.intValue)
        let ownDay = monthDays.isEmpty || monthDays == [away.component(.day, from: start)]
        let ownMonth = months.isEmpty || months == [away.component(.month, from: start)]
        switch rule.frequency {
        case .daily where plain && days.isEmpty && monthDays.isEmpty && months.isEmpty: self = .daily
        case .weekly where plain && monthDays.isEmpty && months.isEmpty:
            self = days.count == 7 ? .daily : .weekly(days.isEmpty ? [calendar.component(.weekday, from: start)] : days)
        case .monthly where plain && days.isEmpty && ownDay && months.isEmpty: self = .monthly
        case .yearly where plain && days.isEmpty && ownDay && ownMonth: self = .yearly
        default: self = .other(Self.words(rule, ru: ru))
        }
    }

    private static func words(_ rule: EKRecurrenceRule, ru: Bool) -> String {
        let number = rule.interval
        guard number > 1 else { return ru ? "Особый" : "Custom" }
        switch rule.frequency {
        case .daily: return ru ? "Раз в \(number) дн." : "Every \(number) days"
        case .weekly: return ru ? "Раз в \(number) нед." : "Every \(number) weeks"
        case .monthly: return ru ? "Раз в \(number) мес." : "Every \(number) months"
        case .yearly: return ru ? "Раз в \(number) г." : "Every \(number) years"
        @unknown default: return ru ? "Особый" : "Custom"
        }
    }

    /// The rule to write, ending where the one before it did; nil, none.
    func rule(end: EKRecurrenceEnd?) -> EKRecurrenceRule? {
        switch self {
        case .none, .other: return nil
        case .daily: return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: end)
        case .monthly: return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: end)
        case .yearly: return EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: end)
        case .weekly(let days):
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1,
                                    daysOfTheWeek: days.sorted().compactMap { EKWeekday(rawValue: $0) }.map { EKRecurrenceDayOfWeek($0) },
                                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                                    daysOfTheYear: nil, setPositions: nil, end: end)
        }
    }

    static let weekOrder = [2, 3, 4, 5, 6, 7, 1]
    static func dayName(_ day: Int, ru: Bool) -> String {
        let names = ru ? ["Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"] : ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
        return names[max(0, min(6, day - 1))]
    }

    func title(_ ru: Bool) -> String {
        switch self {
        case .none: return ru ? "Нет" : "Never"
        case .daily: return ru ? "Каждый день" : "Every day"
        case .weekly(let days) where days == Self.workdays: return ru ? "По будням" : "Weekdays"
        case .weekly(let days) where days.count <= 1: return ru ? "Каждую неделю" : "Every week"
        case .weekly(let days): return Self.weekOrder.filter(days.contains).map { Self.dayName($0, ru: ru) }.joined(separator: ", ")
        case .monthly: return ru ? "Каждый месяц" : "Every month"
        case .yearly: return ru ? "Каждый год" : "Every year"
        case .other(let words): return words
        }
    }
}

/// An event as the page edits it: plain values, away from EventKit until saved.
struct EventDraft: Equatable {
    var title = ""
    var start = Date()
    var end = Date()
    var allDay = false
    var calendarID = ""
    var repeats = EventRepeat.none
    /// Minutes before the start (after it, when negative), nearest last.
    var alerts: [Int] = []
    var note = ""
    var location = ""

    var minutes: Int { max(0, Int((end.timeIntervalSince(start) / 60).rounded())) }

    /// How many days an all-day event takes: its end is the last of them.
    func days(_ calendar: Calendar = .current) -> Int {
        let last = max(start, end.addingTimeInterval(-1))
        return 1 + max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: last)).day ?? 0)
    }

    /// The same event starting then: its length goes with it, by the clock.
    mutating func move(to date: Date, calendar: Calendar = .current) {
        let before = start
        if allDay {
            let days = days(calendar)
            start = calendar.startOfDay(for: date)
            end = Self.lastMoment(from: start, days: days, calendar: calendar)
        } else {
            let length = end.timeIntervalSince(start)
            start = date
            end = date.addingTimeInterval(length)
        }
        follow(before, calendar: calendar)
    }

    /// A repeat on one day of the week goes with the event to its new day.
    private mutating func follow(_ before: Date, calendar: Calendar) {
        guard case .weekly(let days) = repeats, days == [calendar.component(.weekday, from: before)] else { return }
        repeats = .weekly([calendar.component(.weekday, from: start)])
    }

    mutating func move(toDay day: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.hour, .minute], from: start)
        move(to: calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day) ?? day, calendar: calendar)
    }

    /// The end by the clock, on the start's day or, earlier than the start,
    /// on the next: a night's sleep ends in the morning. One that lasts for
    /// days keeps its last day, also while a turning drum passes the start's
    /// own hour (`long`).
    mutating func setEnd(minuteOfDay: Int, long: Bool = false, calendar: Calendar = .current) {
        let day = long || end.timeIntervalSince(start) > 86400 ? end : start
        guard var date = calendar.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: day) else { return }
        if date <= start { date = calendar.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86400) }
        end = date
    }

    mutating func setStart(minuteOfDay: Int, calendar: Calendar = .current) {
        guard let date = calendar.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: start) else { return }
        move(to: date, calendar: calendar)
    }

    mutating func setAllDay(_ on: Bool, calendar: Calendar = .current) {
        guard on != allDay else { return }
        allDay = on
        if on {
            let days = days(calendar)
            start = calendar.startOfDay(for: start)
            end = Self.lastMoment(from: start, days: days, calendar: calendar)
            alerts = []
        } else {
            let hour = min(22, calendar.component(.hour, from: Date()) + 1)
            start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: start) ?? start
            end = start.addingTimeInterval(3600)
            alerts = []
        }
    }

    mutating func setDays(_ count: Int, calendar: Calendar = .current) {
        end = Self.lastMoment(from: calendar.startOfDay(for: start), days: count, calendar: calendar)
    }

    /// EventKit reads an all-day event's end as a moment of its last day.
    static func lastMoment(from start: Date, days: Int, calendar: Calendar = .current) -> Date {
        let next = calendar.date(byAdding: .day, value: max(1, days), to: calendar.startOfDay(for: start)) ?? start.addingTimeInterval(86400)
        return next.addingTimeInterval(-1)
    }

    static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }
}

/// Which days of a repeating event a change is for.
enum EventScope { case thisDay, onward }

// MARK: - Reading and writing

/// Reads one event to edit and writes it back through EventKit, from where it
/// goes to Calendar, iCloud and the iPhone. Only what was changed on the page
/// is written, over the event as it is at that moment.
final class EventBook {
    static let shared = EventBook()
    let store: EKEventStore
    init(store: EKEventStore = EKEventStore()) { self.store = store }

    struct Problem: Error { let text: String }

    /// Why an event only shows here.
    enum Closed: Equatable {
        /// Kept by «Фокус»: a change made here would be written over by the step.
        case focusStep(UUID)
        case readOnly, invitation
    }

    struct Sphere: Equatable, Identifiable {
        let id: String
        let title: String
        let color: NotchCalendarColor
    }

    struct Loaded {
        /// EventKit's identifier and the start that names the day; nil, a new event.
        let eventID: String?
        let start: Date
        let draft: EventDraft
        let recurring: Bool
        /// A day of a repeating event changed on its own before: it goes on
        /// being changed alone, apart from the rest.
        let apart: Bool
        /// When a repeating event stops coming, if it does.
        let until: Date?
        let closed: Closed?
        /// Others are invited: they are told of a change.
        let guests: Bool
        let sphere: Sphere
        /// Opens the event in Calendar.
        let calendarItem: String
    }

    var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    /// The calendars an event can go to: those shown that take changes.
    func spheres(including id: String? = nil) -> [Sphere] {
        guard allowed else { return [] }
        let excluded = NotchCalendarSupport.excludedCalendars()
        return store.calendars(for: .event)
            .filter { Self.writable($0) && (!excluded.contains($0.calendarIdentifier) || $0.calendarIdentifier == id) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            .map(Self.sphere)
    }

    private static func writable(_ calendar: EKCalendar) -> Bool {
        calendar.allowsContentModifications && !calendar.isSubscribed && !calendar.isImmutable
    }

    private static func sphere(_ calendar: EKCalendar) -> Sphere {
        let color = calendar.cgColor.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
        return Sphere(id: calendar.calendarIdentifier, title: calendar.title,
                      color: color.map { NotchCalendarColor(red: $0.redComponent, green: $0.greenComponent, blue: $0.blueComponent) } ?? .fallback)
    }

    private func fail(_ ru: String, _ en: String) -> Problem {
        Problem(text: L10n.shared.language == .ru ? ru : en)
    }

    /// The one event, or the one day of a repeating event, that starts then.
    func find(_ eventID: String, start: Date) -> EKEvent? {
        guard allowed else { return nil }
        let predicate = store.predicateForEvents(withStart: start.addingTimeInterval(-86400), end: start.addingTimeInterval(2 * 86400), calendars: nil)
        return store.events(matching: predicate).first {
            $0.eventIdentifier == eventID && abs($0.startDate.timeIntervalSince(start)) < 1
        }
    }

    func load(_ eventID: String, start: Date) -> Loaded? {
        guard let event = find(eventID, start: start), let calendar = event.calendar else { return nil }
        return Loaded(eventID: eventID, start: event.startDate, draft: draft(of: event),
                      recurring: event.hasRecurrenceRules && !event.isDetached, apart: event.isDetached,
                      until: event.recurrenceRules?.first?.recurrenceEnd?.endDate,
                      closed: closed(event), guests: event.hasAttendees, sphere: Self.sphere(calendar),
                      calendarItem: event.calendarItemIdentifier)
    }

    /// An hour on that day in the sphere used last, not yet in the calendar.
    func fresh(start: Date) -> Loaded? {
        let spheres = spheres()
        let last = UserDefaults.standard.string(forKey: DefaultsKey.eventEditorCalendar) ?? store.defaultCalendarForNewEvents?.calendarIdentifier
        guard let sphere = spheres.first(where: { $0.id == last }) ?? spheres.first else { return nil }
        let draft = EventDraft(start: start, end: start.addingTimeInterval(3600), calendarID: sphere.id)
        return Loaded(eventID: nil, start: start, draft: draft, recurring: false, apart: false, until: nil, closed: nil, guests: false,
                      sphere: sphere, calendarItem: "")
    }

    private func draft(of event: EKEvent) -> EventDraft {
        let ru = L10n.shared.language == .ru
        let zone = event.isAllDay ? nil : event.timeZone
        let repeats: EventRepeat = event.isDetached ? .other(ru ? "Отдельный день" : "A day apart")
            : EventRepeat(event.recurrenceRules ?? [], start: event.startDate, zone: zone, ru: ru)
        return EventDraft(title: event.title ?? "", start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                          calendarID: event.calendar?.calendarIdentifier ?? "",
                          repeats: repeats,
                          alerts: Self.alerts(event), note: event.notes ?? "", location: event.location ?? "")
    }

    private static func isPlain(_ alarm: EKAlarm) -> Bool {
        alarm.absoluteDate == nil && alarm.structuredLocation == nil
    }
    private static func alerts(_ event: EKEvent) -> [Int] {
        Array(Set((event.alarms ?? []).filter(isPlain).map { Int((-$0.relativeOffset / 60).rounded()) })).sorted(by: >)
    }

    private func closed(_ event: EKEvent) -> Closed? {
        if let text = TaskLinkURL.id(in: event.url), let id = UUID(uuidString: text) {
            return .focusStep(id)
        }
        guard let calendar = event.calendar, Self.writable(calendar) else { return .readOnly }
        if event.hasAttendees, event.organizer?.isCurrentUser != true { return .invitation }
        return nil
    }

    // MARK: Which days a change can be for

    /// Another repeat is a matter of the whole row of days, never of one.
    static func allowsThisDay(_ before: EventDraft, _ after: EventDraft) -> Bool {
        before.repeats == after.repeats || movedWithItsDay(before, after)
    }

    /// The one weekday of a repeat changed only because the event did.
    private static func movedWithItsDay(_ before: EventDraft, _ after: EventDraft, calendar: Calendar = .current) -> Bool {
        guard case .weekly(let old) = before.repeats, case .weekly(let new) = after.repeats else { return false }
        return old == [calendar.component(.weekday, from: before.start)] && new == [calendar.component(.weekday, from: after.start)]
            && !calendar.isDate(before.start, inSameDayAs: after.start)
    }

    /// Moved to another day, an event that comes on several days of the week
    /// can only move for this once: the rest have their own days.
    static func allowsOnward(_ before: EventDraft, _ after: EventDraft, calendar: Calendar = .current) -> Bool {
        if calendar.isDate(before.start, inSameDayAs: after.start) { return true }
        if before.repeats != after.repeats { return true }
        switch after.repeats {
        case .monthly, .yearly: return true
        default: return false
        }
    }

    // MARK: Writing

    /// Writes the page's changes and gives the event's new id and start.
    @discardableResult
    func save(_ loaded: Loaded, _ draft: EventDraft, scope: EventScope) throws -> Saved {
        guard allowed else { throw fail("Нет доступа к календарю", "No calendar access") }
        var draft = draft
        let untimed = loaded.eventID != nil && draft.start == loaded.draft.start && draft.end == loaded.draft.end
        guard draft.end > draft.start || untimed else { throw fail("Конец раньше начала", "It ends before it starts") }
        var event: EKEvent
        if let id = loaded.eventID {
            event = try current(id, loaded)
        } else {
            event = EKEvent(eventStore: store)
        }
        let before = loaded.draft, new = loaded.eventID == nil
        let toCalendar = draft.calendarID != before.calendarID, oneDay = scope == .thisDay || !loaded.recurring
        let switched = !new && draft.allDay != before.allDay
        let calendar = Calendar.current
        // A rule tied to a date of the month would call the event back to it.
        let dated = event.recurrenceRules?.contains { !($0.daysOfTheMonth ?? []).isEmpty || !($0.daysOfTheYear ?? []).isEmpty } ?? false
        let redated = !oneDay && dated && !calendar.isDate(draft.start, inSameDayAs: before.start)
        if redated, case .other = draft.repeats {
            throw fail("Такой повтор на другой день не переносится. Выберите новый повтор.", "This repeat cannot move to another day. Choose a new one.")
        }
        let repeats = new || redated || draft.repeats != before.repeats && (!loaded.recurring || !oneDay)
        if repeats, case .weekly(let days) = draft.repeats { draft = Self.onto(days, draft) }
        let span: EKSpan = oneDay ? .thisEvent : .futureEvents
        // Written anew, a row brings back the days deleted from it before.
        let row = !oneDay && draft.repeats != .none ? Row(self, event, from: loaded.start, before: before) : nil
        let shift = draft.start.timeIntervalSince(before.start)
        let sameRow = draft.repeats == before.repeats || Self.movedWithItsDay(before, draft)
        do {
            if !oneDay, toCalendar || repeats {
                // EventKit takes the days already past along to another
                // calendar, or drops them with the repeat. Any change to the
                // days from here on parts them from those before first.
                let title = event.title ?? ""
                event.title = title + "\u{200B}"
                try store.save(event, span: .futureEvents, commit: false)
                event.title = title
            } else if oneDay, toCalendar || switched, loaded.recurring || loaded.apart {
                // One day never leaves its row for another calendar: a new
                // event takes its place there. So it does when the day turns
                // whole or gets a time: left in its row, EventKit moves it by
                // the time zone, onto the day before or hours away.
                guard !loaded.guests else {
                    throw toCalendar
                        ? fail("У события есть участники: сферу одного дня поменять нельзя", "It has guests: one day cannot change its calendar")
                        : fail("У события есть участники: «весь день» у одного дня не переключить", "It has guests: one day cannot turn whole or timed alone")
                }
                let copy = copy(of: event)
                copy.calendar = event.calendar
                if switched { copy.timeZone = .current }
                try store.remove(event, span: .thisEvent, commit: false)
                event = copy
            }
            if new || draft.title != before.title { event.title = draft.title }
            if new || draft.note != before.note { event.notes = draft.note.isEmpty ? nil : draft.note }
            if new || draft.location != before.location { event.location = draft.location.isEmpty ? nil : draft.location }
            if new || draft.start != before.start || draft.end != before.end || draft.allDay != before.allDay {
                event.isAllDay = draft.allDay
                event.startDate = draft.start
                event.endDate = draft.end
            }
            if new || draft.alerts != before.alerts {
                let kept = (event.alarms ?? []).filter { !Self.isPlain($0) }
                event.alarms = kept + draft.alerts.map { EKAlarm(relativeOffset: TimeInterval(-$0 * 60)) }
            }
            if new || toCalendar {
                guard let calendar = store.calendar(withIdentifier: draft.calendarID), Self.writable(calendar) else {
                    throw fail("В эту сферу нельзя записать", "This calendar takes no events")
                }
                event.calendar = calendar
            }
            if repeats, draft.repeats != before.repeats || redated || new {
                let end = event.recurrenceRules?.first?.recurrenceEnd
                event.recurrenceRules = draft.repeats.rule(end: end).map { [$0] }
                // Its days are this Mac's from now on.
                if event.timeZone != nil, !event.isAllDay { event.timeZone = .current }
            }
            try store.save(event, span: span, commit: false)
            try store.commit()
        } catch {
            store.reset()
            if let problem = error as? Problem { throw problem }
            throw fail("Не сохранилось: \(error.localizedDescription)", "Not saved: \(error.localizedDescription)")
        }
        if new || toCalendar { UserDefaults.standard.set(draft.calendarID, forKey: DefaultsKey.eventEditorCalendar) }
        let saved = Saved(id: event.eventIdentifier ?? "", start: event.startDate,
                          daysReturned: row.map { !dropReturned($0, saved: event.eventIdentifier ?? "", start: event.startDate, shift: sameRow ? shift : nil) } ?? false)
        return saved
    }

    struct Saved {
        let id: String
        let start: Date
        /// Saved, but days deleted before could not be taken out again.
        let daysReturned: Bool
    }

    /// A repeating event's days from one on, two years ahead, before a change.
    private struct Row {
        /// The starts it has, and those of days changed on their own.
        let starts: [Date]
        let apart: [Date]
        /// The days its repeat comes on that were deleted.
        let skipped: Set<Date>

        init(_ book: EventBook, _ event: EKEvent, from start: Date, before: EventDraft) {
            let all = book.row(event, from: start), calendar = Calendar.current
            starts = all.filter { !$0.isDetached }.map(\.startDate)
            apart = all.filter(\.isDetached).map { $0.occurrenceDate ?? $0.startDate }
            let had = Set((starts + apart).map { calendar.startOfDay(for: $0) })
            var skipped: Set<Date> = []
            let comes: Set<Int>
            switch before.repeats {
            case .daily: comes = Set(1...7)
            case .weekly(let days): comes = days
            default: comes = []
            }
            if var day = had.min(), let last = had.max(), !comes.isEmpty {
                while day < last {
                    if comes.contains(calendar.component(.weekday, from: day)), !had.contains(day) { skipped.insert(day) }
                    guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    day = next
                }
            }
            self.skipped = skipped
        }
    }

    /// Takes out the days that had been deleted and came back with the
    /// change. The same row moved by `shift` is matched start by start; under
    /// another repeat, only days known to be deleted go. False when it failed.
    private func dropReturned(_ row: Row, saved id: String, start: Date, shift: TimeInterval?) -> Bool {
        for _ in 0..<2 {
            guard let event = find(id, start: start) else { return false }
            let all = self.row(event, from: start), calendar = Calendar.current
            // A clock set an hour forward or back in between is the same day.
            func near(_ date: Date, _ dates: [Date]) -> Bool { dates.contains { abs($0.timeIntervalSince(date)) <= 2 * 3600 } }
            let kept = all.filter(\.isDetached).count >= row.apart.count
            let returned = all.filter { one in
                guard !one.isDetached, one.startDate > start.addingTimeInterval(1) else { return false }
                guard let shift else { return row.skipped.contains(calendar.startOfDay(for: one.startDate)) }
                let old = one.startDate.addingTimeInterval(-shift)
                guard let last = row.starts.max(), old <= last, !near(old, row.starts) else { return false }
                return near(old, row.apart) ? kept : true
            }
            guard !returned.isEmpty else { return true }
            // Never most of a row: then the match itself is wrong.
            guard returned.count * 2 < all.count else { return false }
            do {
                for one in returned { try store.remove(one, span: .thisEvent, commit: false) }
                try store.commit()
                return true
            } catch { store.reset() }
        }
        return false
    }

    /// The event's days from then on, two years ahead, those changed on their
    /// own among them.
    private func row(_ event: EKEvent, from start: Date) -> [EKEvent] {
        guard let calendar = event.calendar, let end = Calendar.current.date(byAdding: .year, value: 2, to: start) else { return [] }
        // A day changed on its own is named «row/RID=its time».
        func name(_ event: EKEvent) -> String { (event.calendarItemExternalIdentifier ?? "").components(separatedBy: "/RID=")[0] }
        let item = name(event)
        return store.events(matching: store.predicateForEvents(withStart: Calendar.current.startOfDay(for: start), end: end, calendars: [calendar]))
            .filter { name($0) == item && $0.startDate >= start }
    }

    /// The event as it is in the calendar now, if it may be changed.
    private func current(_ id: String, _ loaded: Loaded) throws -> EKEvent {
        guard let event = find(id, start: loaded.start) else {
            throw fail("Событие изменилось или удалено в другом месте. Откройте его заново.", "The event was changed or deleted elsewhere. Open it again.")
        }
        guard closed(event) == nil else { throw fail("Это событие здесь не меняется", "This event cannot be changed here") }
        return event
    }

    /// The first day on or after the start that the repeat comes on, or the
    /// start itself would stay as one more day.
    private static func onto(_ days: Set<Int>, _ draft: EventDraft, calendar: Calendar = .current) -> EventDraft {
        guard !days.isEmpty else { return draft }
        var draft = draft
        let repeats = draft.repeats
        for step in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: step, to: draft.start) else { break }
            guard days.contains(calendar.component(.weekday, from: day)) else { continue }
            if step > 0 { draft.move(toDay: day, calendar: calendar) }
            break
        }
        draft.repeats = repeats
        return draft
    }

    /// Made anew: a place's own copy() is still the row's place. Saved with
    /// the new event, it left the row without one, or saved nothing at all.
    private func anew(_ place: EKStructuredLocation) -> EKStructuredLocation {
        let own = EKStructuredLocation(title: place.title ?? "")
        own.geoLocation = place.geoLocation
        own.radius = place.radius
        return own
    }

    private func copy(of event: EKEvent) -> EKEvent {
        let copy = EKEvent(eventStore: store)
        copy.title = event.title
        copy.notes = event.notes
        copy.location = event.location
        if let place = event.structuredLocation { copy.structuredLocation = anew(place) }
        copy.url = event.url
        copy.timeZone = event.timeZone
        copy.isAllDay = event.isAllDay
        copy.startDate = event.startDate
        copy.endDate = event.endDate
        if event.availability != .notSupported { copy.availability = event.availability }
        // Made anew: a copied alarm left the event it came from.
        copy.alarms = event.alarms?.map { alarm in
            let own = alarm.absoluteDate.map { EKAlarm(absoluteDate: $0) } ?? EKAlarm(relativeOffset: alarm.relativeOffset)
            if let place = alarm.structuredLocation {
                own.structuredLocation = anew(place)
                own.proximity = alarm.proximity
            }
            return own
        }
        return copy
    }

    func delete(_ loaded: Loaded, scope: EventScope) throws {
        guard let id = loaded.eventID else { return }
        let event = try current(id, loaded)
        do { try store.remove(event, span: scope == .onward && loaded.recurring ? .futureEvents : .thisEvent, commit: true) } catch {
            store.reset()
            throw fail("Не удалилось: \(error.localizedDescription)", "Not deleted: \(error.localizedDescription)")
        }
    }
}
