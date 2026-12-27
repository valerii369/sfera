// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// MARK: - The event being edited

/// The one event open on the side calendar. It outlives the panel: changes
/// not saved yet are still there when the calendar is opened again.
final class EventEditor: ObservableObject {
    static let shared = EventEditor()

    enum Part: Equatable { case day, time }

    @Published private(set) var event: EventBook.Loaded?
    @Published var draft = EventDraft() { didSet { if draft != oldValue, problem != nil { problem = nil } } }
    /// The hours and the reminders an event had before «Весь день», and the
    /// days it had before the hours, for the way back.
    private var hours: EventDraft?
    private var whole: EventDraft?
    /// The row whose choices are open under it.
    @Published var picking: Part?
    @Published private(set) var problem: String?
    @Published var deleting = false
    /// Asked to leave with changes not saved: the answer closes the page.
    @Published private(set) var leaving = false
    /// The day the card stands beside in the wide calendar.
    @Published private(set) var beside = Date()
    /// The spheres an event can go to, read once as it opens.
    private(set) var spheres: [EventBook.Sphere] = []

    private let book = EventBook.shared
    private var ru: Bool { L10n.shared.language == .ru }

    var isOpen: Bool { event != nil }
    /// How the lists of the calendar name it; nil, a new one.
    var shownID: String? { event.flatMap { event in event.eventID.map { Self.name($0, event.start) } } }
    private static func name(_ id: String, _ start: Date) -> String { "\(id):\(start.timeIntervalSinceReferenceDate)" }
    var sphere: EventBook.Sphere? { spheres.first { $0.id == draft.calendarID } ?? event?.sphere }
    var isNew: Bool { event.map { $0.eventID == nil } ?? false }
    var changed: Bool { event.map { $0.draft != draft } ?? false }
    /// A new event with nothing in it yet goes without a question.
    private var worthKeeping: Bool { isNew ? !draft.title.isEmpty || !draft.note.isEmpty : changed }
    var ready: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (draft.end > draft.start || !retimed) && (isNew || changed)
    }
    private var retimed: Bool { event.map { $0.draft.start != draft.start || $0.draft.end != draft.end } ?? true }
    /// «Повтор: Нет» takes every later day away.
    var endsRow: Bool { event.map { $0.recurring && draft.repeats == .none } ?? false }
    var thisDayOnly: Bool { event.map { !EventBook.allowsOnward($0.draft, draft) } ?? false }
    var onwardOnly: Bool { event.map { !EventBook.allowsThisDay($0.draft, draft) } ?? false }

    /// Opens an event; false when the one open first wants an answer.
    @discardableResult
    func open(_ shown: NotchCalendarEvent) -> Bool {
        guard free() else { return false }
        // The list names an event «identifier:start».
        let id = String(shown.id.dropLast(String(shown.start.timeIntervalSinceReferenceDate).count + 1))
        guard let loaded = book.load(id, start: shown.start) else {
            NotchCalendarService.shared.refresh()
            return false
        }
        show(loaded)
        return true
    }

    /// A new event on that day: at the next full hour today, at noon on another.
    @discardableResult
    func add(on day: Date) -> Bool {
        guard free() else { return false }
        let calendar = Calendar.current
        let hour = calendar.isDateInToday(day) ? min(23, calendar.component(.hour, from: Date()) + 1) : 12
        guard let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day), let loaded = book.fresh(start: start) else { return false }
        show(loaded)
        return true
    }

    private func free() -> Bool {
        guard isOpen, worthKeeping else { return true }
        withAnimation(.easeOut(duration: 0.18)) { deleting = false; leaving = true }
        return false
    }

    private func show(_ loaded: EventBook.Loaded) {
        draft = loaded.draft
        beside = loaded.start
        spheres = book.spheres(including: loaded.draft.calendarID)
        picking = nil; problem = nil; deleting = false; leaving = false
        hours = nil; whole = nil
        event = loaded
        laid()
    }

    /// The arrow back: at once, or after the answer about the changes.
    func back() {
        guard free() else { return }
        let shown = shownID
        close()
        reveal(shown)
    }

    /// The list comes back at the event, once it has been read again.
    private func reveal(_ id: String?) {
        guard let id, !CalendarBoard.isOpen else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { NotchCalendarService.shared.revealing = id }
    }

    func close() {
        event = nil
        picking = nil; problem = nil; deleting = false; leaving = false
        laid()
    }

    /// The panel is going: an event only looked at goes with it.
    func panelLeft() { if isOpen, !worthKeeping { close() } }

    func dropChanges() {
        guard let event else { return }
        if leaving || isNew { close(); return }
        withAnimation(.easeOut(duration: 0.18)) { draft = event.draft; picking = nil; problem = nil }
    }

    func save(_ scope: EventScope) {
        guard let event, ready else { return }
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let saved = try book.save(event, draft, scope: scope)
            NotchCalendarService.shared.refresh()
            if saved.daysReturned, let again = book.load(saved.id, start: saved.start) {
                show(again)
                problem = ru ? "Сохранено, но вернулись дни, удалённые раньше. Проверьте следующие недели."
                    : "Saved, but days deleted before came back. Check the weeks ahead."
                return
            }
            close()
            reveal(Self.name(saved.id, saved.start))
        } catch { fail(error) }
    }

    func delete(_ scope: EventScope) {
        guard let event else { return }
        do {
            try book.delete(event, scope: scope)
            NotchCalendarService.shared.refresh()
            close()
        } catch { fail(error) }
    }

    private func fail(_ error: Error) {
        withAnimation(.easeOut(duration: 0.18)) { problem = (error as? EventBook.Problem)?.text ?? error.localizedDescription }
    }

    func setAllDay(_ on: Bool) {
        guard on != draft.allDay else { return }
        let now = draft
        draft.setAllDay(on)
        if on { hours = now } else { whole = now }
        guard let last = on ? whole : hours else { return }
        if on { draft.setDays(last.days()) } else {
            let length = last.end.timeIntervalSince(last.start)
            draft.setStart(minuteOfDay: EventDraft.minuteOfDay(last.start))
            draft.end = draft.start.addingTimeInterval(length)
        }
        draft.alerts = last.alerts
    }

    /// The drums: the start takes the end along, the end changes the length.
    func turnStart(_ minuteOfDay: Int) { draft.setStart(minuteOfDay: minuteOfDay) }
    func turnEnd(_ minuteOfDay: Int) {
        let days = event.map { !$0.draft.allDay && $0.draft.end.timeIntervalSince($0.draft.start) > 86400 } ?? false
        draft.setEnd(minuteOfDay: minuteOfDay, long: days && !Calendar.current.isDate(draft.start, inSameDayAs: draft.end))
    }
    func setLength(_ minutes: Int) { draft.end = draft.start.addingTimeInterval(TimeInterval(minutes * 60)) }

    /// Dragged in the week to another time or day.
    func drop(start: Date, end: Date) {
        guard let event, event.closed == nil, !draft.allDay else { return }
        draft.move(to: start)
        draft.end = end
        beside = start
    }

    private func laid() {
        EdgeDockService.shared.calendarTypes(isOpen)
        NotificationCenter.default.post(name: .edgeDockNeedsLayout, object: nil)
    }
}

// MARK: - The page

/// One event with everything about it to change: a page of its own in the
/// narrow calendar, a card beside the event in the wide one.
struct EventPage: View {
    var card = false
    let text: NotchCalendarStrings
    /// Shows it in Calendar, for what is not here.
    let openCalendar: () -> Void
    @ObservedObject private var editor = EventEditor.shared
    @FocusState private var titled: Bool
    private var ru: Bool { L10n.shared.language == .ru }
    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }
    private var open: Bool { editor.event?.closed == nil }

    /// The panel's room for the page: the rows, the note and the answer below.
    static let height: CGFloat = 520

    var body: some View {
        if let event = editor.event {
            VStack(alignment: .leading, spacing: 12) {
                header(event)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            title(event).padding(.bottom, 7)
                            rows(event)
                            note.padding(.top, 7)
                            if event.guests, open { quiet(ru ? "Участники узнают об изменении." : "The guests are told of a change.") }
                        }
                        .padding(.bottom, 12)
                    }
                    .scrollIndicators(.automatic)
                    .softEdges(top: 0, bottom: 12)
                    .onChange(of: editor.picking) { _, part in
                        guard part != nil else { return }
                        DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo("picking") } }
                    }
                }
                foot(event)
            }
            .onExitCommand { editor.back() }
            .onAppear { if editor.isNew { DispatchQueue.main.async { titled = true } } }
        }
    }

    // MARK: Head

    private func header(_ event: EventBook.Loaded) -> some View {
        HStack(spacing: 8) {
            if !card {
                StickerIcon(symbol: "chevron.left", help: ru ? "К календарю" : "Back to the calendar", size: 28) { editor.back() }
            }
            Text(editor.isNew ? (ru ? "Новое событие" : "New event") : (ru ? "Событие" : "Event"))
                .font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 6)
            if !editor.isNew {
                NotchMenuButton(title: ru ? "Ещё" : "More", items: [
                    NotchMenuItem(title: ru ? "Открыть в Календаре Apple" : "Open in Apple's Calendar", symbol: "arrow.up.forward.app", action: openCalendar)
                ], cornerRadius: 14) {
                    Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(.white.opacity(0.08)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
                        .contentShape(Circle())
                }
                .help(ru ? "Ещё" : "More")
                if open {
                    StickerIcon(symbol: "trash", help: ru ? "Удалить событие" : "Delete the event", size: 28, active: editor.deleting) {
                        withAnimation(.easeOut(duration: 0.18)) { editor.deleting.toggle() }
                    }
                }
            }
            if card {
                StickerIcon(symbol: "xmark", help: ru ? "Закрыть" : "Close", size: 28) { editor.back() }
            }
        }
        .frame(height: 28)
    }

    private var color: Color {
        (editor.sphere?.color ?? .fallback).color
    }

    private func title(_ event: EventBook.Loaded) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            TextField(ru ? "Название" : "Title", text: $editor.draft.title, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 17, weight: .bold)).lineLimit(1...3)
                .focused($titled).disabled(!open)
                .onSubmit { titled = false }
            Text(when).font(.system(size: 12)).monospacedDigit().foregroundStyle(.white.opacity(0.6)).lineLimit(1)
        }
        .padding(.leading, 13)
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3) }
    }

    /// «Сегодня, 15:45 – 16:40».
    private var when: String {
        let draft = editor.draft, day = FinanceDay.title(draft.start, ru: ru)
        if draft.allDay { return day + ", " + (ru ? "весь день" : "all day") }
        let next = Calendar.current.isDate(draft.start, inSameDayAs: draft.end) ? "" : " (" + FinanceDay.short(draft.end, ru: ru) + ")"
        return day + ", " + clock(draft.start) + " – " + clock(draft.end) + next
    }
    private func clock(_ date: Date) -> String { date.formatted(.dateTime.hour().minute().locale(L10n.shared.language.formattingLocale())) }

    // MARK: Rows

    @ViewBuilder private func rows(_ event: EventBook.Loaded) -> some View {
        let draft = editor.draft
        row("calendar", ru ? "День" : "Day") {
            capsule(dayName(draft.start), on: editor.picking == .day) { pick(.day) }
        }
        if editor.picking == .day {
            EventDays(ru: ru).padding(11).modifier(FinanceBlock()).id("picking")
        }
        row("clock", ru ? "Время" : "Time") {
            if draft.allDay {
                if draft.days() > 1 || editor.picking == .time { dayCount(draft) }
                capsule(ru ? "Весь день" : "All day", on: editor.picking == .time) { pick(.time) }
            } else {
                capsule(clock(draft.start), on: editor.picking == .time, chevron: false) { pick(.time) }
                Text("–").foregroundStyle(.white.opacity(0.45))
                capsule(clock(draft.end), on: editor.picking == .time, chevron: false) { pick(.time) }
                Text(length(draft.minutes)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1).fixedSize().padding(.leading, 2)
            }
        }
        if editor.picking == .time { clockPicker(draft).id("picking") }
        row("circle.grid.2x2", ru ? "Сфера" : "Calendar") { sphereMenu(event) }
        row("repeat", ru ? "Повтор" : "Repeat") {
            if let until = event.until, draft.repeats != .none {
                Text((ru ? "до " : "until ") + FinanceDay.short(until, ru: ru)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
            }
            repeatMenu(event)
        }
        if case .weekly(let days) = draft.repeats, open, days != EventRepeat.workdays || editor.event?.draft.repeats != draft.repeats { weekdays(days) }
        row("bell", ru ? "Напомнить" : "Remind") { alertMenu }
        if !event.draft.location.isEmpty {
            row("mappin", ru ? "Место" : "Place") {
                TextField("", text: $editor.draft.location).textFieldStyle(.plain).font(.system(size: 12)).multilineTextAlignment(.trailing).disabled(!open)
            }
        }
    }

    private func row<Content: View>(_ symbol: String, _ name: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).frame(width: 18)
            Text(name).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.65)).fixedSize()
            Spacer(minLength: 6)
            content()
        }
        .frame(height: 30)
    }

    private func capsule(_ title: String, on: Bool, chevron: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { face(title, on: on, chevron: chevron) }.buttonStyle(.plain).disabled(!open)
    }

    private func face(_ title: String, on: Bool = false, dot: Color? = nil, chevron: Bool = true) -> some View {
        HStack(spacing: 5) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            Text(title).font(.system(size: 12, weight: .medium)).monospacedDigit().lineLimit(1)
            if chevron, open { Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.5)) }
        }
        .padding(.horizontal, 11).frame(height: 26)
        .choice(on)
        .contentShape(Capsule())
    }

    private func pick(_ part: EventEditor.Part) {
        withAnimation(.easeOut(duration: 0.18)) { editor.picking = editor.picking == part ? nil : part }
    }

    /// «Ср, 23 дек».
    private func dayName(_ day: Date) -> String {
        let week = day.formatted(.dateTime.weekday(.abbreviated).locale(locale)).replacingOccurrences(of: ".", with: "")
        return week.prefix(1).uppercased() + week.dropFirst() + ", " + FinanceDay.short(day, ru: ru)
    }

    private func length(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        let h = ru ? "ч" : "h", m = ru ? "мин" : "min"
        if hours == 0 { return "\(rest) \(m)" }
        return rest == 0 ? "\(hours) \(h)" : "\(hours) \(h) \(rest) \(ru ? "м" : "m")"
    }

    // MARK: Time

    /// The drums of the start and the end, and the whole day under them.
    private func clockPicker(_ draft: EventDraft) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !draft.allDay { EventTimes(ru: ru) }
            HStack {
                Text(ru ? "Весь день" : "All day").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                Spacer()
                Toggle("", isOn: Binding(get: { editor.draft.allDay }, set: { on in withAnimation(.easeOut(duration: 0.18)) { editor.setAllDay(on) } }))
                    .toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(.orange)
            }
        }
        .padding(11).modifier(FinanceBlock())
    }

    private func step(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                .frame(width: 22, height: 18).choice(false).contentShape(Capsule())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }

    private func dayCount(_ draft: EventDraft) -> some View {
        let days = draft.days()
        return HStack(spacing: 5) {
            step("minus", ru ? "На день меньше" : "A day less") { editor.draft.setDays(max(1, days - 1)) }.disabled(days < 2)
            Text(ru ? "\(days) дн." : "\(days) d").font(.system(size: 11.5, weight: .medium)).monospacedDigit().fixedSize()
            step("plus", ru ? "На день больше" : "A day more") { editor.draft.setDays(min(60, days + 1)) }
        }
        .disabled(!open)
    }

    // MARK: Menus

    private func menu(_ help: String, _ title: String, dot: Color? = nil, items: [NotchMenuItem]) -> some View {
        NotchMenuButton(title: help, items: items, cornerRadius: 13) { face(title, dot: dot) }.disabled(!open)
    }

    private func sphereMenu(_ event: EventBook.Loaded) -> some View {
        let own = editor.sphere ?? event.sphere
        return menu(ru ? "Сфера" : "Calendar", own.title, dot: own.color.color, items: editor.spheres.map { sphere in
            NotchMenuItem(title: sphere.title, checked: sphere.id == own.id) { editor.draft.calendarID = sphere.id }
        })
    }

    @ViewBuilder private func repeatMenu(_ event: EventBook.Loaded) -> some View {
        let now = editor.draft.repeats
        if event.apart {
            face(now.title(ru), chevron: false).opacity(0.7)
                .help(ru ? "Этот день уже меняли отдельно от остальных" : "This day was changed apart from the rest before")
        } else {
            let day = Calendar.current.component(.weekday, from: editor.draft.start)
            let some: Bool = { if case .weekly(let days) = now { return days.count > 1 && days != EventRepeat.workdays } else { return false } }()
            let choices: [EventRepeat] = [.none, .daily, .weekly(EventRepeat.workdays), .weekly([day]), .monthly, .yearly]
            let kept: [NotchMenuItem] = { if case .other = event.draft.repeats { return [item(event.draft.repeats), .separator] } else { return [] } }()
            let days = NotchMenuItem(title: ru ? "По дням недели…" : "Days of the week…", checked: some) {
                if case .weekly = editor.draft.repeats, some { return }
                withAnimation(.easeOut(duration: 0.18)) { editor.draft.repeats = .weekly([day, day == 6 ? 3 : 6]) }
            }
            menu(ru ? "Повтор" : "Repeat", now.title(ru), items: kept + choices.prefix(4).map(item) + [days] + choices.suffix(2).map(item))
        }
    }

    private func item(_ choice: EventRepeat) -> NotchMenuItem {
        NotchMenuItem(title: choice.title(ru), checked: editor.draft.repeats == choice) {
            withAnimation(.easeOut(duration: 0.18)) { editor.draft.repeats = choice }
        }
    }

    private func weekdays(_ days: Set<Int>) -> some View {
        HStack(spacing: 4) {
            ForEach(EventRepeat.weekOrder, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    let next = on ? days.subtracting([day]) : days.union([day])
                    // One day at least is left.
                    if !next.isEmpty { editor.draft.repeats = next.count == 7 ? .daily : .weekly(next) }
                } label: {
                    Text(EventRepeat.dayName(day, ru: ru)).font(.system(size: 11, weight: on ? .semibold : .medium))
                        .foregroundStyle(.white.opacity(on ? 1 : 0.65))
                        .frame(maxWidth: .infinity).frame(height: 24).choice(on).contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.leading, 24).padding(.bottom, 3)
    }

    private var alertMenu: some View {
        let draft = editor.draft
        // An all-day event starts at midnight: nine in the morning, or the evening before.
        let choices = draft.allDay ? [-540, 360, 900] : [0, 5, 10, 15, 30, 60, 120, 1440]
        let title = draft.alerts.isEmpty ? (ru ? "Нет" : "None") : draft.alerts.map { alertName($0) }.joined(separator: ", ")
        return menu(ru ? "Напомнить" : "Remind", title, items: [
            NotchMenuItem(title: ru ? "Нет" : "None", checked: draft.alerts.isEmpty) { editor.draft.alerts = [] }, .separator
        ] + choices.map { minutes in
            NotchMenuItem(title: alertName(minutes), checked: draft.alerts.contains(minutes)) { editor.draft.alerts = [minutes] }
        })
    }

    private func alertName(_ minutes: Int) -> String {
        if editor.draft.allDay {
            let days = Int((Double(minutes) / 1440).rounded(.up)), clock = days * 1440 - minutes
            let time = String(format: "%d:%02d", clock / 60, clock % 60)
            switch days {
            case ...0: return (ru ? "В этот день, " : "That day, ") + time
            case 1: return (ru ? "Накануне, " : "The day before, ") + time
            default: return (ru ? "За \(days) дн., " : "\(days) days before, ") + time
            }
        }
        if minutes == 0 { return ru ? "В начале" : "At the start" }
        if minutes < 0 { return ru ? "Через \(length(-minutes))" : "\(length(-minutes)) after" }
        if minutes % 1440 == 0 { return ru ? "За \(minutes / 1440) дн." : "\(minutes / 1440) d before" }
        return ru ? "За \(length(minutes))" : "\(length(minutes)) before"
    }

    // MARK: Note

    private var note: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "text.alignleft").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).padding(.top, 1)
            ZStack(alignment: .topLeading) {
                // The same words, unseen, give the field its height.
                Text(editor.draft.note + "\n").font(.system(size: 12)).lineLimit(3...12).hidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                if editor.draft.note.isEmpty {
                    Text(ru ? "Заметка" : "Note").font(.system(size: 12)).foregroundStyle(.white.opacity(0.35)).allowsHitTesting(false)
                }
                TextEditor(text: $editor.draft.note)
                    .font(.system(size: 12)).scrollContentBackground(.hidden).scrollIndicators(.never)
                    .padding(.horizontal, -5)
                    .disabled(!open)
            }
        }
        .padding(10).modifier(FinanceBlock())
    }

    // MARK: Foot

    /// What is asked now: to save, to delete, or why nothing can be changed.
    @ViewBuilder private func foot(_ event: EventBook.Loaded) -> some View {
        if let closed = event.closed {
            shut(closed)
        } else if editor.deleting {
            VStack(alignment: .leading, spacing: 9) {
                asked(editor.problem ?? (event.recurring ? (ru ? "Событие повторяется. Что удалить?" : "It repeats. Delete which?")
                      : (ru ? "Удалить событие? Вернуть его будет нельзя." : "Delete the event? This cannot be undone.")),
                      cancel: ru ? "Отмена" : "Cancel") { withAnimation(.easeOut(duration: 0.18)) { editor.deleting = false } }
                HStack(spacing: 8) {
                    if event.recurring {
                        answer(ru ? "Этот и дальше" : "This and later", .quiet) { editor.delete(.onward) }
                        answer(ru ? "Только этот день" : "This day only", .danger) { editor.delete(.thisDay) }
                    } else {
                        answer(ru ? "Удалить" : "Delete", .danger) { editor.delete(.thisDay) }
                    }
                }
            }
            .padding(11).modifier(FinanceBlock(bright: true))
        } else if editor.isNew || editor.changed {
            VStack(alignment: .leading, spacing: 9) {
                asked(question(event), cancel: editor.isNew ? (ru ? "Отмена" : "Cancel") : (ru ? "Не сохранять" : "Discard")) { editor.dropChanges() }
                HStack(spacing: 8) {
                    if event.recurring {
                        if editor.endsRow { answer(ru ? "Убрать следующие дни" : "Remove the later days", .danger) { editor.save(.onward) } }
                        else if !editor.thisDayOnly { answer(ru ? "Этот и дальше" : "This and later", editor.onwardOnly ? .main : .quiet) { editor.save(.onward) } }
                        if !editor.onwardOnly { answer(ru ? "Только этот день" : "This day only", .main) { editor.save(.thisDay) } }
                    } else {
                        answer(editor.isNew ? (ru ? "Создать" : "Create") : (ru ? "Сохранить" : "Save"), .main) { editor.save(.thisDay) }
                    }
                }
                .disabled(!editor.ready).opacity(editor.ready ? 1 : 0.45)
            }
            .padding(11).modifier(FinanceBlock(bright: true))
        } else if let problem = editor.problem {
            Text(problem).font(.system(size: 11.5)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(11).modifier(FinanceBlock(bright: true))
        }
    }

    private func question(_ event: EventBook.Loaded) -> String {
        if let problem = editor.problem { return problem }
        if editor.draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return ru ? "Нужно название" : "It needs a title" }
        if editor.leaving { return ru ? "Сохранить изменения?" : "Save the changes?" }
        if editor.isNew { return ru ? "Появится и в календаре Apple" : "It goes to Apple's Calendar too" }
        guard event.recurring else { return ru ? "Есть изменения" : "Changed" }
        if editor.endsRow { return ru ? "Останется этот день, следующие удалятся" : "This day stays, the later ones go" }
        if editor.onwardOnly { return ru ? "Новый повтор — с этого дня" : "The new repeat starts from this day" }
        if editor.thisDayOnly { return ru ? "Перенесётся только этот день" : "Only this one moves to another day" }
        return ru ? "Событие повторяется. Что изменить?" : "It repeats. Change which?"
    }

    private func asked(_ words: String, cancel: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(words).font(.system(size: 11.5)).foregroundStyle(editor.problem != nil ? .orange : .white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(cancel, action: action).buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).fixedSize()
        }
    }

    private enum Weight { case main, quiet, danger }
    private func answer(_ title: String, _ weight: Weight, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 29)
                .background(Capsule().fill(weight == .main ? Color.orange : weight == .danger ? Color(red: 0.8, green: 0.22, blue: 0.2) : .white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(.white.opacity(weight == .quiet ? 0.14 : 0), lineWidth: 0.75))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func quiet(_ words: String) -> some View {
        Text(words).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
    }

    private func shut(_ closed: EventBook.Closed) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            switch closed {
            case .focusStep:
                quiet(ru ? "Это шаг из «Фокуса»: название и время меняются там." : "This is a Focus step: its title and time are changed there.")
                answer(ru ? "Открыть «Фокус»" : "Open Focus", .main) { editor.close(); EdgeDockService.shared.openPage(.tasks) }
            case .readOnly:
                quiet(ru ? "Этот календарь можно только смотреть." : "This calendar can only be read.")
            case .invitation:
                quiet(ru ? "Это приглашение: его меняет тот, кто пригласил." : "An invitation: only its organizer changes it.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11).modifier(FinanceBlock(bright: true))
    }
}
