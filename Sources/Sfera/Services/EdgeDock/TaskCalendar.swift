// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import EventKit
import SwiftUI

// MARK: - Schedule

/// How often a task with a time comes round.
enum TaskRepeat: String, Codable, CaseIterable, Identifiable {
    case once, daily, weekdays, days
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .once: return ru ? "Один раз" : "Once"
        case .daily: return ru ? "Каждый день" : "Every day"
        case .weekdays: return ru ? "Будни" : "Weekdays"
        case .days: return ru ? "Дни" : "Days"
        }
    }
}

/// A task's time in the day: when, how often, the reminder. The «Я»
/// calendar keeps it as an event, so it is on the iPhone too.
struct TaskSchedule: Codable, Equatable {
    /// Minutes from midnight.
    var time = 7 * 60
    var repeats = TaskRepeat.daily
    /// The days it comes on, `Calendar` weekdays (1 Sunday … 7 Saturday).
    var days: [Int] = [2, 3, 4, 5, 6]
    /// The day of a one-time task.
    var date = Date()
    /// Minutes before the start the reminder rings; nil, none.
    var alert: Int? = 0

    static let alertChoices: [Int?] = [nil, 0, 5, 15]

    var clock: String { String(format: "%02d:%02d", time / 60, time % 60) }

    /// The weekdays it comes on; once, its own day's.
    var weekdays: Set<Int> {
        switch repeats {
        case .once: return [Calendar.current.component(.weekday, from: date)]
        case .daily: return Set(1...7)
        case .weekdays: return [2, 3, 4, 5, 6]
        case .days: return Set(days)
        }
    }

    /// Whether it comes on that day.
    func comes(on day: Date) -> Bool {
        let calendar = Calendar.current
        if repeats == .once { return calendar.isDate(date, inSameDayAs: day) }
        return weekdays.contains(calendar.component(.weekday, from: day))
    }

    /// Its start on that day.
    func start(on day: Date) -> Date {
        Calendar.current.startOfDay(for: day).addingTimeInterval(TimeInterval(time * 60))
    }

    /// A new schedule: the next full hour, every day for a daily task, today otherwise.
    static func fresh(daily: Bool) -> TaskSchedule {
        var schedule = TaskSchedule()
        let now = Calendar.current.dateComponents([.hour], from: Date())
        schedule.time = min(23, (now.hour ?? 6) + 1) * 60
        schedule.repeats = daily ? .daily : .once
        schedule.date = Date()
        return schedule
    }
}

extension DayTask {
    /// How long its block in the calendar is: its minutes, a Pomodoro's
    /// focuses and breaks, or a quarter of an hour.
    var blockMinutes: Int {
        if let breath, breath.kind == .pomodoro {
            let base = NotchPomodoroConfiguration.load()
            var total = breath.focus * breath.rounds
            if breath.rounds > 1 {
                for round in 1..<breath.rounds {
                    total += round % max(1, base.longBreakInterval) == 0 ? base.longBreakMinutes : breath.pause
                }
            }
            return total
        }
        return minutes ?? 15
    }
}

// MARK: - The «Я» calendar

/// Tasks with a time live as events in their own calendar, «Я», in iCloud
/// when there is one: on the Mac, the iPhone and everywhere else. Only this
/// calendar is ever written; deleting it in Calendar undoes everything.
///
/// One way for now: the task is the source. Each event carries the task's
/// link, so a lost record never makes a second one. A task ticked off shows
/// «✓» in that day's event.
final class TaskCalendar {
    static let shared = TaskCalendar()
    static let title = "Я"

    private let store = EKEventStore()
    private var pending: DispatchWorkItem?
    private var started = false
    private var timer: Timer?
    private var lastCheck = Date()
    private var announced: Set<String> = []

    private var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func start() {
        guard !started else { return }
        started = true
        lastCheck = Date()
        sync(after: 3)
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.sync(after: 2)
        }
    }

    /// Tasks changed: the calendar follows a moment later, once.
    func sync(after delay: TimeInterval = 1.2) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.syncNow() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: Writing

    /// The event, what its series was written with, and the day's tick it shows.
    private struct Link: Codable { var event: String; var print: String; var mark: String? }

    private var links: [String: Link] {
        get {
            guard let data = UserDefaults.standard.data(forKey: DefaultsKey.taskCalendarLinks),
                  let links = try? JSONDecoder().decode([String: Link].self, from: data) else { return [:] }
            return links
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: DefaultsKey.taskCalendarLinks)
            }
        }
    }

    /// The «Я» calendar, made once: in iCloud when there is one, where new
    /// events go otherwise, on this Mac at the last.
    private func calendar(create: Bool) -> EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: DefaultsKey.taskCalendarID),
           let calendar = store.calendar(withIdentifier: id) { return calendar }
        if let found = store.calendars(for: .event).first(where: { $0.title == Self.title && $0.allowsContentModifications }) {
            UserDefaults.standard.set(found.calendarIdentifier, forKey: DefaultsKey.taskCalendarID)
            return found
        }
        guard create else { return nil }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = Self.title
        calendar.cgColor = NSColor.systemOrange.cgColor
        let sources = store.sources
        calendar.source = sources.first { $0.sourceType == .calDAV && $0.title.lowercased().contains("icloud") }
            ?? store.defaultCalendarForNewEvents?.source
            ?? sources.first { $0.sourceType == .local }
        guard calendar.source != nil else { return nil }
        do {
            try store.saveCalendar(calendar, commit: true)
            UserDefaults.standard.set(calendar.calendarIdentifier, forKey: DefaultsKey.taskCalendarID)
            return calendar
        } catch {
            NSLog("Sfera Guro: «Я» calendar not made: \(error.localizedDescription)")
            return nil
        }
    }

    private static func url(_ id: UUID) -> URL { URL(string: "sfera://task/\(id.uuidString)")! }

    /// What the event shows, so an unchanged task is never written again.
    /// The series: rewritten only when one of these changes, so the days
    /// already ticked in it keep their «✓».
    private func print(_ task: DayTask, _ schedule: TaskSchedule) -> String {
        var parts = [task.title, "\(schedule.time)", schedule.repeats.rawValue, schedule.days.map(String.init).joined(separator: ","),
                     "\(Calendar.current.startOfDay(for: schedule.date).timeIntervalSince1970)", "\(schedule.alert ?? -1)",
                     "\(task.blockMinutes)"]
        // A one-time event carries its tick in its own title.
        if schedule.repeats == .once { parts.append(task.isDone() ? "done" : "open") }
        return parts.joined(separator: "|")
    }

    /// Today's tick in a repeating event.
    private func mark(_ task: DayTask) -> String {
        "\(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970)|\(task.isDone())"
    }

    private var letGoOfUnread = false

    private func syncNow() {
        guard allowed else { return }
        // Tasks that could not be read are not tasks that were deleted: their
        // events stay. Once the tasks are back, each finds its event by its link.
        if !letGoOfUnread, SafeData.broken.contains("tasks.json") {
            letGoOfUnread = true
            links = [:]
        }
        let tasks = TaskStore.shared.tasks
        let timed = tasks.filter { $0.schedule != nil && $0.parentID == nil }
        var links = self.links
        // Gone, or no longer timed: its event goes.
        for (key, link) in links where !timed.contains(where: { $0.id.uuidString == key }) {
            if let event = store.calendarItem(withIdentifier: link.event) as? EKEvent {
                try? store.remove(event, span: .futureEvents, commit: false)
            }
            links[key] = nil
        }
        if !timed.isEmpty, let calendar = calendar(create: true) {
            for task in timed {
                guard let schedule = task.schedule else { continue }
                let key = task.id.uuidString
                let print = print(task, schedule), mark = mark(task)
                let linked = links[key]
                var event = linked.flatMap { store.calendarItem(withIdentifier: $0.event) as? EKEvent }
                    ?? find(task.id, in: calendar)
                if event != nil, linked?.print == print, linked?.mark == mark { continue }
                if event == nil || linked?.print != print {
                    let made = event == nil
                    if event == nil { event = EKEvent(eventStore: store) }
                    guard let event else { continue }
                    write(event, task: task, schedule: schedule, calendar: calendar, keepDay: !made)
                    do { try store.save(event, span: .futureEvents, commit: false) } catch {
                        NSLog("Sfera Guro: task event not saved: \(error.localizedDescription)")
                        continue
                    }
                }
                guard let event else { continue }
                markToday(task, schedule: schedule, done: task.isDone(), calendar: calendar)
                links[key] = Link(event: event.calendarItemIdentifier, print: print, mark: mark)
            }
        }
        try? store.commit()
        self.links = links
    }

    private func find(_ id: UUID, in calendar: EKCalendar) -> EKEvent? {
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-60 * 86400),
                                                 end: now.addingTimeInterval(370 * 86400), calendars: [calendar])
        let url = Self.url(id)
        return store.events(matching: predicate).first { $0.url == url }
    }

    private func write(_ event: EKEvent, task: DayTask, schedule: TaskSchedule, calendar: EKCalendar, keepDay: Bool) {
        let ru = L10n.shared.language == .ru
        event.calendar = calendar
        event.title = schedule.repeats == .once && task.isDone() ? "✓ " + task.title : task.title
        event.url = Self.url(task.id)
        event.notes = ru ? "Шаг из «Фокуса» Sfera Guro. Меняйте его в Sfera Guro: там его время, повтор и отметка."
                         : "A step from Sfera Guro's Focus. Change it in Sfera Guro: its time, repeat and tick live there."
        // A repeating event keeps the day its series began; only the time moves.
        let day: Date
        if schedule.repeats == .once { day = schedule.date }
        else if keepDay, let old = event.startDate, event.hasRecurrenceRules { day = old }
        else { day = Date() }
        let start = schedule.start(on: day)
        event.startDate = start
        event.endDate = start.addingTimeInterval(TimeInterval(task.blockMinutes * 60))
        event.isAllDay = false
        event.recurrenceRules = rule(schedule).map { [$0] }
        event.alarms = schedule.alert.map { [EKAlarm(relativeOffset: TimeInterval(-$0 * 60))] }
    }

    private func rule(_ schedule: TaskSchedule) -> EKRecurrenceRule? {
        switch schedule.repeats {
        case .once: return nil
        case .daily: return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .weekdays, .days:
            let days = schedule.weekdays.sorted().compactMap { EKWeekday(rawValue: $0) }.map { EKRecurrenceDayOfWeek($0) }
            guard !days.isEmpty else { return nil }
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days, daysOfTheMonth: nil,
                                    monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        }
    }

    /// A repeating task ticked off today: «✓» in today's event only.
    private func markToday(_ task: DayTask, schedule: TaskSchedule, done: Bool, calendar: EKCalendar) {
        guard schedule.repeats != .once, schedule.comes(on: Date()) else { return }
        let day = Calendar.current.startOfDay(for: Date())
        let predicate = store.predicateForEvents(withStart: day, end: day.addingTimeInterval(86400), calendars: [calendar])
        let url = Self.url(task.id)
        guard let today = store.events(matching: predicate).first(where: { $0.url == url }) else { return }
        let title = done ? "✓ " + task.title : task.title
        guard today.title != title else { return }
        today.title = title
        try? store.save(today, span: .thisEvent, commit: false)
    }

    // MARK: The card at the start

    /// Every ten seconds: a task whose time just came, not yet done, shows a
    /// card with ▶. Only the moment just passed counts, so after a sleep
    /// nothing stale comes up.
    private func tick() {
        let now = Date()
        defer { lastCheck = now }
        guard UserDefaults.standard.object(forKey: DefaultsKey.taskStartCard) as? Bool ?? true else { return }
        for task in TaskStore.shared.tasks where task.parentID == nil && !task.isDone() {
            guard let schedule = task.schedule, schedule.comes(on: now) else { continue }
            let at = schedule.start(on: now)
            let key = "\(task.id)|\(at.timeIntervalSince1970)"
            guard at > lastCheck, at <= now, now.timeIntervalSince(at) < 120, !announced.contains(key) else { continue }
            announced.insert(key)
            showCard(task.id)
        }
    }

    func showCard(_ id: UUID) {
        if UserDefaults.standard.bool(forKey: DefaultsKey.eventAlertSound) { EventAlertSounds.play(EventAlertSounds.current) }
        EventAlertService.shared.present(stay: 0) { [weak self] close in
            TaskStartCard(id: id, close: close) { [weak self] in
                DispatchQueue.main.asyncAfter(deadline: .now() + 10 * 60) { self?.showCard(id) }
            }
        }
    }
}

/// When a task's time comes: its name and what it is, ▶ to start it, or
/// later, or skip.
private struct TaskStartCard: View {
    let id: UUID
    let close: () -> Void
    let later: () -> Void
    @ObservedObject private var store = TaskStore.shared
    @AppStorage(DefaultsKey.eventAlertRim) private var rim = 100.0

    private var ru: Bool { L10n.shared.language == .ru }
    private var task: DayTask? { store.tasks.first { $0.id == id } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            if let task {
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: task.breath?.kind.symbol ?? "checklist")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(.orange)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.orange.opacity(0.16)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text((task.schedule?.clock ?? "") + (ru ? " · время шага" : " · step time"))
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.orange)
                        Text(task.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(detail(task)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    let playable = task.minutes != nil || task.breath?.kind == .pomodoro
                    Button {
                        if playable { store.play(task) } else { store.toggle(task.id) }
                        close()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: playable ? "play.fill" : "checkmark").font(.system(size: 9.5, weight: .bold))
                            Text(playable ? (ru ? "Начать" : "Start") : (ru ? "Готово" : "Done"))
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(Capsule().fill(Color.orange))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Button { later(); close() } label: {
                        Text(ru ? "Через 10 мин" : "In 10 min").font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 28)
                            .background(Capsule().fill(Color.white.opacity(0.1)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Button(action: close) {
                        Text(ru ? "Пропустить" : "Skip").font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(Capsule().fill(Color.white.opacity(0.06)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.white)
        .background { AlertCardBackground(shape: shape) }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1))
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
    }

    private func detail(_ task: DayTask) -> String {
        var parts: [String] = []
        if let breath = task.breath, breath.kind == .pomodoro {
            parts.append("⏳ " + breath.summary)
        } else {
            if let minutes = task.minutes { parts.append(ru ? "\(minutes) мин" : "\(minutes) min") }
            if let breath = task.breath, breath.kind != .timer { parts.append(breath.summary) }
        }
        if let schedule = task.schedule, schedule.repeats != .once { parts.append(schedule.repeats.title(ru).lowercased()) }
        return parts.joined(separator: " · ")
    }
}

/// Whether the calendar can be written.
enum EKAccess {
    static var calendarMissing: Bool { EKEventStore.authorizationStatus(for: .event) != .fullAccess }
}
