// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The side calendar opened wide: a whole month or a whole week, with the
/// events' names in the days, in place of the narrow list.
enum CalendarBoard {
    enum Mode: String, CaseIterable, Identifiable {
        case month, week
        var id: String { rawValue }
        func title(_ ru: Bool) -> String { self == .month ? (ru ? "Месяц" : "Month") : (ru ? "Неделя" : "Week") }
    }

    static var isOpen: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.edgeDockCalendarBoard) }

    /// Wide enough for the names in the days, and never most of the screen.
    static func size(maxHeight: CGFloat) -> CGSize {
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        return CGSize(width: min(860, max(560, screen.width * 0.62)).rounded(),
                      height: min(660, maxHeight).rounded())
    }

    /// The month's days in whole weeks: five rows where five are enough.
    static func weeks(containing date: Date, calendar: Calendar = .current) -> [[Date]] {
        let days = NotchCalendarSupport.monthDays(containing: date, calendar: calendar)
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
            .filter { week in week.contains { calendar.isDate($0, equalTo: date, toGranularity: .month) } }
    }

    /// «Декабрь 2026»: the month on its own, for «декабря» only follows a day.
    static func name(of date: Date, locale: Locale) -> String {
        let form = DateFormatter()
        form.locale = locale
        form.dateFormat = "LLLL yyyy"
        let name = form.string(from: date)
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Its start taken that many minutes down the day, by quarters of an hour.
    static func start(_ from: Date, on day: Date, by minutes: Double, calendar: Calendar = .current) -> Date {
        let own = calendar.component(.hour, from: from) * 60 + calendar.component(.minute, from: from)
        let minute = abs(minutes) < 7.5 ? own : max(0, min(1440 - 15, Int(((Double(own) + minutes) / 15).rounded()) * 15))
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) ?? from
    }

    /// Its end taken the same way: a quarter of an hour is the least left.
    static func end(_ last: Date, start: Date, by minutes: Double) -> Date {
        guard abs(minutes) >= 7.5 else { return last }
        let quarter = 900.0
        let end = ((last.timeIntervalSinceReferenceDate + minutes * 60) / quarter).rounded() * quarter
        return max(Date(timeIntervalSinceReferenceDate: end), start.addingTimeInterval(quarter))
    }

    struct Slot: Equatable {
        let event: NotchCalendarEvent
        /// Its start and end inside the day, in hours.
        let from: Double
        let to: Double
        var lane = 0
        var lanes = 1
    }

    /// A day's timed events side by side where they overlap.
    static func slots(_ events: [NotchCalendarEvent], on day: Date, calendar: Calendar = .current) -> [Slot] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        func hour(_ date: Date) -> Double {
            if date <= start { return 0 }
            if date >= end { return 24 }
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        }
        var slots = events.filter { !$0.allDay && $0.start < end && $0.end > start }
            .sorted { ($0.start, $1.end) < ($1.start, $0.end) }
            // A short one still takes the room its name needs.
            .map { event in Slot(event: event, from: hour(event.start), to: min(24, max(hour(event.end), hour(event.start) + 0.5))) }
        var group: [Int] = [], reach = 0.0
        func close() {
            let lanes = (group.map { slots[$0].lane }.max() ?? 0) + 1
            for index in group { slots[index].lanes = lanes }
            group = []
        }
        for index in slots.indices {
            if !group.isEmpty, slots[index].from >= reach { close(); reach = 0 }
            let taken = Set(group.filter { slots[$0].to > slots[index].from }.map { slots[$0].lane })
            slots[index].lane = (0...).first { !taken.contains($0) } ?? 0
            group.append(index)
            reach = max(reach, slots[index].to)
        }
        close()
        return slots
    }
}

/// A choice's name that takes its bold width always: picking one never moves
/// the others.
struct SteadyLabel: View {
    let text: String
    let size: CGFloat
    let on: Bool

    var body: some View {
        Text(text).font(.system(size: size, weight: .semibold)).lineLimit(1).hidden()
            .overlay { Text(text).font(.system(size: size, weight: on ? .semibold : .medium)).lineLimit(1).fixedSize() }
            .fixedSize()
    }
}

extension View {
    /// What scrolls fades at the edges in place of a straight cut.
    func softEdges(top: CGFloat, bottom: CGFloat) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
            }
        }
    }
}

/// The event's card over the wide calendar, beside the event's day.
struct EventCard: View {
    let size: CGSize
    let text: NotchCalendarStrings
    let openCalendar: () -> Void
    @ObservedObject private var editor = EventEditor.shared
    static let width: CGFloat = 320

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let height = min(EventPage.height + 20, size.height - 44)
        EventPage(card: true, text: text, openCalendar: openCalendar)
            .padding(14)
            .frame(width: Self.width, height: height)
            .background {
                // Dark matte glass, under glossy panels too: the week behind
                // is blurred away, so its words do not mix with the small figures.
                ZStack {
                    frost(shape)
                    shape.fill(LinearGradient(colors: [.black.opacity(0.30), .black.opacity(0.20)], startPoint: .top, endPoint: .bottom))
                }
                .background(shape.fill(.black).shadow(color: .black.opacity(0.5), radius: 18, y: 8).mask(ShadowRing(radius: 20).fill(style: FillStyle(eoFill: true))))
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.09)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .contentShape(shape)
            .offset(x: x, y: 40 + (size.height - 44 - height) / 2)
    }

    @ViewBuilder private func frost(_ shape: RoundedRectangle) -> some View {
        let material = shape.fill(.ultraThinMaterial).environment(\.appearsActive, true)
        if #available(macOS 15.0, *) { material.materialActiveAppearance(.active) } else { material }
    }

    /// Everything around the card and nothing under it: its shadow must not
    /// darken what the glass shows.
    private struct ShadowRing: Shape {
        let radius: CGFloat
        func path(in rect: CGRect) -> Path {
            var path = Path(rect.insetBy(dx: -60, dy: -60))
            path.addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
            return path
        }
    }

    /// Right of the day where there is room, left of it otherwise.
    private var x: CGFloat {
        let axis: CGFloat = 40, column = (size.width - axis) / 7
        let days = NotchCalendarSupport.weekDays(containing: editor.beside)
        let index = CGFloat(days.firstIndex { Calendar.current.isDate($0, inSameDayAs: editor.beside) } ?? 3)
        let right = axis + (index + 1) * column + 6
        if right + Self.width <= size.width { return right }
        return min(max(0, axis + index * column - 6 - Self.width), size.width - Self.width)
    }
}

struct CalendarBoardView: View {
    let size: CGSize
    let events: [NotchCalendarEvent]
    let loading: Bool
    let now: Date
    @Binding var focus: Date
    let income: IncomeByDay?
    let ru: Bool
    let text: NotchCalendarStrings
    let close: () -> Void
    let open: (NotchCalendarEvent) -> Void
    @ObservedObject private var editor = EventEditor.shared
    @AppStorage(DefaultsKey.edgeDockCalendarBoardMode) private var modeID = CalendarBoard.Mode.month.rawValue
    /// What was read last: shown while another month is being read, so the
    /// days both share do not blink.
    @State private var held: [NotchCalendarEvent] = []
    @State private var hovered: Date?
    @State private var drag: Move?
    /// Where the drag under way began.
    @State private var pulled: Move?
    @State private var pulledAt = CGPoint.zero

    private static let axis: CGFloat = 40
    private static let hourHeight: CGFloat = 46
    private var mode: CalendarBoard.Mode { CalendarBoard.Mode(rawValue: modeID) ?? .month }
    private var calendar: Calendar { .current }
    private var shown: [NotchCalendarEvent] { loading ? held : events }
    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header.frame(height: 28)
            if mode == .month { month } else { week }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onAppear { held = events }
        .onChange(of: loading) { _, loading in if !loading { held = events } }
        .onChange(of: events) { _, events in if !loading { held = events } }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 18, weight: .semibold)).lineLimit(1)
            if let income { sum(income) }
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                arrow("chevron.left", ru ? "Назад" : "Back") { move(-1) }
                Button { withAnimation(.easeOut(duration: 0.18)) { focus = now } } label: {
                    Text(ru ? "Сегодня" : "Today").font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 6).frame(height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                arrow("chevron.right", ru ? "Вперёд" : "Forward") { move(1) }
            }
            .choice(false)
            modes
            StickerIcon(symbol: "plus", help: ru ? "Новое событие" : "New event", size: 28) {
                editor.add(on: calendar.isDate(focus, inSameDayAs: now) ? now : focus)
            }
            StickerIcon(symbol: "arrow.down.right.and.arrow.up.left", help: ru ? "Свернуть календарь" : "Fold the calendar", size: 28, action: close)
        }
    }

    private var title: String {
        if mode == .month { return CalendarBoard.name(of: focus, locale: locale) }
        let days = NotchCalendarSupport.weekDays(containing: focus)
        guard let first = days.first, let last = days.last else { return "" }
        let month = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(locale)
        func short(_ date: Date) -> String { date.formatted(month).replacingOccurrences(of: ".", with: "") }
        if ru, calendar.isDate(first, equalTo: last, toGranularity: .month) {
            return "\(calendar.component(.day, from: first))–\(last.formatted(.dateTime.day().month(.wide).locale(locale)))"
        }
        return "\(short(first)) – \(short(last))"
    }

    /// What the month or the week shown brought in all.
    @ViewBuilder private func sum(_ income: IncomeByDay) -> some View {
        let days = mode == .month
            ? CalendarBoard.weeks(containing: focus).flatMap { $0 }.filter { calendar.isDate($0, equalTo: focus, toGranularity: .month) }
            : NotchCalendarSupport.weekDays(containing: focus)
        if let total = income.total(days) {
            Text("+" + income.full(total)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                .foregroundStyle(incomeGreen).lineLimit(1)
                .padding(.horizontal, 9).frame(height: 22)
                .background(Capsule().fill(incomeGreen.opacity(0.12)))
                .help(mode == .month ? (ru ? "Поступило за месяц" : "Came in this month") : (ru ? "Поступило за неделю" : "Came in this week"))
        }
    }

    private var modes: some View {
        HStack(spacing: 0) {
            ForEach(CalendarBoard.Mode.allCases) { item in
                let on = item == mode
                Button { withAnimation(.easeInOut(duration: 0.2)) { modeID = item.rawValue } } label: {
                    SteadyLabel(text: item.title(ru), size: 11.5, on: on)
                        .foregroundStyle(.white.opacity(on ? 1 : 0.55))
                        .padding(.horizontal, 12).frame(height: 24)
                        .background(Capsule().fill(.white.opacity(on ? 0.16 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }

    private func arrow(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help)
    }

    private func move(_ step: Int) {
        // By month from its first day: the 31st has no place in every month.
        let from = mode == .month ? calendar.dateInterval(of: .month, for: focus)?.start ?? focus : focus
        guard let date = calendar.date(byAdding: mode == .month ? .month : .weekOfYear, value: step, to: from) else { return }
        withAnimation(.easeOut(duration: 0.18)) {
            focus = calendar.isDate(date, equalTo: now, toGranularity: mode == .month ? .month : .weekOfYear) ? now : date
        }
    }

    // MARK: Month

    private var month: some View {
        let daily = dailyTitles
        let weeks = CalendarBoard.weeks(containing: focus)
        let gap: CGFloat = 5
        let height = (size.height - 28 - 12 - 18 - gap * CGFloat(weeks.count)) / CGFloat(max(1, weeks.count))
        return VStack(spacing: gap) {
            HStack(spacing: gap) {
                ForEach(weeks.first ?? [], id: \.self) { day in
                    Text(day.formatted(.dateTime.weekday(.abbreviated).locale(locale)).uppercased())
                        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 18)
            ForEach(weeks, id: \.first) { week in
                HStack(spacing: gap) { ForEach(week, id: \.self) { cell($0, height: height, daily: daily) } }
            }
        }
    }

    /// The titles met on three days or more of the weeks shown: a day's own
    /// affairs come before the routine, which keeps one order in every day.
    private var dailyTitles: Set<String> {
        var days: [String: Set<Date>] = [:]
        for event in shown where !event.allDay { days[event.title, default: []].insert(calendar.startOfDay(for: event.start)) }
        return Set(days.filter { $0.value.count > 2 }.keys)
    }

    private func cell(_ day: Date, height: CGFloat, daily: Set<String>) -> some View {
        let own = calendar.isDate(day, equalTo: focus, toGranularity: .month)
        let today = calendar.isDate(day, inSameDayAs: now)
        let found = NotchCalendarSupport.events(shown, on: day)
        let all = found.filter { !daily.contains($0.title) } + found.filter { daily.contains($0.title) }
        // Today, what is over gives way to what is still to come.
        let list = today ? all.filter { $0.end > now } + all.filter { $0.end <= now } : all
        let room = max(1, Int((height - 30) / 17))
        // The last line says how many more, when they do not all fit.
        let fit = list.count > room ? room - 1 : list.count
        return Button { withAnimation(.easeInOut(duration: 0.2)) { focus = day; modeID = CalendarBoard.Mode.week.rawValue } } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    number(day, today: today, size: 13)
                    Spacer(minLength: 2)
                    if let income { income.short(day, size: 10.5) }
                }
                .frame(height: 22)
                ForEach(list.prefix(max(0, fit))) { event in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5).fill(event.color.color).frame(width: 2.5, height: 10)
                        Text(event.title.isEmpty ? text.untitled : event.title)
                            .font(.system(size: 10.5, weight: .medium)).lineLimit(1)
                            .foregroundStyle(.white.opacity(event.end <= now ? 0.5 : 0.9))
                        Spacer(minLength: 0)
                    }
                    .frame(height: 14)
                }
                if list.count > fit {
                    Text(ru ? "ещё \(list.count - max(0, fit))" : "\(list.count - max(0, fit)) more")
                        .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).padding(.leading, 6.5).frame(height: 14)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).padding(.top, 4)
            .frame(maxWidth: .infinity).frame(height: height, alignment: .top)
            .background(.white.opacity(hovered == day ? 0.11 : own ? 0.055 : 0.02), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(today ? 0.28 : 0.065), lineWidth: today ? 1 : 0.5))
            .opacity(own ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? day : (hovered == day ? nil : hovered) }
        .help(ru ? "Открыть неделю с этим днём" : "Open this day's week")
    }

    private func number(_ day: Date, today: Bool, size: CGFloat) -> some View {
        Text(day, format: .dateTime.day())
            .font(.system(size: size, weight: .semibold)).monospacedDigit()
            .foregroundStyle(.white)
            .frame(minWidth: size + 9, minHeight: size + 9)
            .background { if today { Circle().fill(EdgeDockNowLine.red) } }
    }

    // MARK: Week

    private var week: some View {
        let days = NotchCalendarSupport.weekDays(containing: focus)
        let slots = days.map { CalendarBoard.slots(shown, on: $0) }
        let whole = days.map { day in NotchCalendarSupport.events(shown, on: day).filter(\.allDay) }
        // Room for an event being taken outside the hours of the rest, too.
        let taken = drag == nil ? moved.flatMap { move in days.contains { calendar.isDate($0, inSameDayAs: move.start) } ? move : nil } : nil
        let begins = taken.map { Double(EventDraft.minuteOfDay($0.start)) / 60 }
        let ends = taken.map { min(24, Double(EventDraft.minuteOfDay($0.start)) / 60 + $0.end.timeIntervalSince($0.start) / 3600) }
        let first = Int(min(8, slots.joined().map(\.from).min() ?? 8, begins ?? 8))
        let last = Int(max(22, slots.joined().map(\.to).max() ?? 22, ends ?? 22).rounded(.up))
        return VStack(spacing: 8) {
            HStack(spacing: 0) {
                Color.clear.frame(width: Self.axis, height: 1)
                ForEach(days, id: \.self) { day in
                    let today = calendar.isDate(day, inSameDayAs: now)
                    VStack(spacing: 2) {
                        HStack(spacing: 4) {
                            Text(day.formatted(.dateTime.weekday(.abbreviated).locale(locale)).uppercased())
                                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                            number(day, today: today, size: 14)
                        }
                        if let income { income.short(day, size: 10.5).frame(height: 12) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if whole.contains(where: { !$0.isEmpty }) {
                HStack(alignment: .top, spacing: 0) {
                    Text(text.allDay).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
                        .lineLimit(2).multilineTextAlignment(.trailing)
                        .frame(width: Self.axis - 8, alignment: .trailing).padding(.trailing, 8)
                    ForEach(Array(whole.enumerated()), id: \.offset) { _, list in
                        VStack(spacing: 2) {
                            ForEach(list.prefix(2)) { event in
                                Button { open(event) } label: {
                                    Text(event.title.isEmpty ? text.untitled : event.title)
                                        .font(.system(size: 10.5, weight: .medium)).lineLimit(1)
                                        .padding(.horizontal, 5).frame(maxWidth: .infinity, alignment: .leading).frame(height: 17)
                                        .background(event.color.color.opacity(0.28), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).help(event.title)
                            }
                            if list.count > 2 {
                                Text("+\(list.count - 2)").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5))
                            }
                        }
                        .padding(.horizontal, 2).frame(maxWidth: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    hours(days, slots, first: first, last: last).padding(.top, 6)
                }
                .scrollIndicators(.hidden)
                .softEdges(top: 6, bottom: 12)
                .padding(.top, -6)
                .onAppear { proxy.scrollTo(max(first, min(last - 1, calendar.component(.hour, from: now) - 2)), anchor: .top) }
            }
        }
    }

    private func hours(_ days: [Date], _ slots: [[CalendarBoard.Slot]], first: Int, last: Int) -> some View {
        let height = CGFloat(last - first) * Self.hourHeight
        return HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                ForEach(first..<last, id: \.self) { hour in
                    Text("\(hour):00")
                        .font(.system(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.45))
                        .frame(width: Self.axis - 8, height: Self.hourHeight, alignment: .topTrailing)
                        .padding(.trailing, 8)
                        .offset(y: -6)
                        .id(hour)
                }
            }
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                GeometryReader { g in
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(slots[index].enumerated()), id: \.element.event.id) { _, slot in
                            block(slot, day: day, column: g.size.width, first: first)
                        }
                        if calendar.isDate(day, inSameDayAs: now) { nowLine(first: first, last: last) }
                    }
                    .frame(width: g.size.width, height: height, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity).frame(height: height)
                .background(.white.opacity(calendar.isDate(day, inSameDayAs: now) ? 0.045 : 0))
                .overlay(alignment: .leading) { Rectangle().fill(.white.opacity(0.07)).frame(width: 0.5) }
            }
        }
        // Over all the days, so it goes from one to another in one piece.
        .overlay(alignment: .topLeading) {
            if let moved, let index = days.firstIndex(where: { calendar.isDate($0, inSameDayAs: moved.start) }) {
                GeometryReader { g in
                    let column = (g.size.width - Self.axis) / CGFloat(max(1, days.count))
                    ghost(moved, first: first, last: last, width: column)
                        .offset(x: Self.axis + column * CGFloat(index))
                }
                .frame(height: height)
            }
        }
        .background(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(first..<last, id: \.self) { _ in
                    Rectangle().fill(.white.opacity(0.07)).frame(height: 0.5)
                        .frame(height: Self.hourHeight, alignment: .top)
                }
            }
            .padding(.leading, Self.axis)
        }
        .padding(.bottom, 8)
    }

    private func block(_ slot: CalendarBoard.Slot, day: Date, column: CGFloat, first: Int) -> some View {
        let lane = (column - 4) / CGFloat(slot.lanes)
        let height = max(20, CGFloat(slot.to - slot.from) * Self.hourHeight - 2)
        let begins = calendar.isDate(slot.event.start, inSameDayAs: day), ends = calendar.isDate(slot.event.end.addingTimeInterval(-1), inSameDayAs: day)
        let origin = { () -> Move in
            // Moved before and not saved yet, it goes on from there.
            if editor.shownID == slot.event.id, let moved { return moved }
            return Move(id: slot.event.id, title: slot.event.title, color: slot.event.color, start: slot.event.start, end: slot.event.end)
        }
        let opened = { editor.shownID == slot.event.id || editor.open(slot.event) }
        let event = slot.event, moving = moved != nil && moved?.id == event.id
        return face(event.title, color: event.color.color, time: height > 34 ? clock(event.start) : nil,
                    // Two lines only where a word fits one: a narrow lane broke it in half.
                    lines: height > 46 && lane > 84 ? 2 : 1)
            .frame(width: max(8, lane - 2), height: height, alignment: .topLeading)
            .background(event.color.color.opacity(0.24), in: Self.shape)
            .clipShape(Self.shape)
            .overlay { if editor.shownID == event.id, !moving { Self.shape.strokeBorder(.white.opacity(0.5), lineWidth: 1) } }
            .contentShape(Self.shape)
            .opacity(moving ? 0.35 : event.end <= now ? 0.55 : 1)
            .onTapGesture { open(event) }
            .gesture(dragging(column: column, edge: false, from: origin, open: opened), including: begins ? .all : .subviews)
            .overlay(alignment: .bottom) { if ends, height >= 24 { edge(column, from: origin, open: opened) } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(event.title.isEmpty ? text.untitled : event.title)
            .accessibilityValue(clock(event.start) + " – " + clock(event.end))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open(event) }
            .help("\(event.title)\n\(clock(event.start)) – \(clock(event.end))")
            .offset(x: 2 + lane * CGFloat(slot.lane), y: CGFloat(slot.from - Double(first)) * Self.hourHeight + 1)
    }

    private static let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    private func face(_ title: String, color: Color, time: String?, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.isEmpty ? text.untitled : title).font(.system(size: 11, weight: .semibold)).lineLimit(lines)
            if let time { Text(time).font(.system(size: 10)).monospacedDigit().foregroundStyle(.white.opacity(0.65)).lineLimit(1) }
        }
        .padding(.leading, 8).padding(.trailing, 3).padding(.top, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 2.5).padding(.vertical, 4).padding(.leading, 2.5)
        }
    }

    // MARK: Moving

    /// Where an event is being taken: under the pointer, then as its card has it.
    private struct Move: Equatable {
        let id: String?
        let title: String
        let color: NotchCalendarColor
        var start: Date
        var end: Date
    }

    private var moved: Move? {
        if let drag { return drag }
        let draft = editor.draft
        guard editor.isOpen, !draft.allDay,
              editor.isNew || draft.start != editor.event?.draft.start || draft.end != editor.event?.draft.end else { return nil }
        return Move(id: editor.shownID, title: draft.title, color: editor.sphere?.color ?? .fallback, start: draft.start, end: draft.end)
    }

    /// The whole block moves by quarters of an hour and by days; its lower
    /// edge alone makes it longer or shorter.
    private func dragging(column: CGFloat, edge: Bool, from origin: @escaping () -> Move, open: @escaping () -> Bool) -> some Gesture {
        // By the screen: the block itself moves under the pointer.
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                // A drag cut short leaves its start behind: the pointer's tells.
                let from = pulledAt == value.startLocation ? pulled ?? origin() : origin()
                if pulled == nil || pulledAt != value.startLocation { pulled = from; pulledAt = value.startLocation }
                guard column > 0 else { return }
                let minutes = Double(value.translation.height / Self.hourHeight) * 60
                let days = NotchCalendarSupport.weekDays(containing: from.start)
                var next = from
                if edge {
                    next.end = CalendarBoard.end(from.end, start: from.start, by: minutes)
                } else if let index = days.firstIndex(where: { calendar.isDate($0, inSameDayAs: from.start) }) {
                    let to = max(0, min(days.count - 1, index + Int((value.translation.width / column).rounded())))
                    next.start = CalendarBoard.start(from.start, on: days[to], by: minutes)
                    next.end = next.start.addingTimeInterval(from.end.timeIntervalSince(from.start))
                }
                if next != drag { drag = next }
            }
            .onEnded { _ in
                let from = pulled, done = drag
                pulled = nil; drag = nil
                guard let from, let done, done != from else { return }
                // Another event's changes want their answer first.
                if open() { editor.drop(start: done.start, end: done.end) }
            }
    }

    /// The lower edge, to take the end by.
    private func edge(_ column: CGFloat, from origin: @escaping () -> Move, open: @escaping () -> Bool) -> some View {
        Color.clear.frame(height: 8).contentShape(Rectangle())
            .onHover { ($0 ? NSCursor.resizeUpDown : .arrow).set() }
            .gesture(dragging(column: column, edge: true, from: origin, open: open))
    }

    private func ghost(_ move: Move, first: Int, last: Int, width: CGFloat) -> some View {
        let minute = EventDraft.minuteOfDay(move.start)
        let from = max(Double(first), Double(minute) / 60)
        let to = min(Double(last), Double(minute) / 60 + move.end.timeIntervalSince(move.start) / 3600)
        let height = max(20, CGFloat(to - from) * Self.hourHeight - 2)
        let time = clock(move.start) + " – " + clock(move.end)
        return face(move.title.isEmpty && editor.isNew ? (ru ? "Новое событие" : "New event") : move.title,
                    color: move.color.color, time: height > 34 ? time : nil, lines: 1)
            .frame(width: max(8, width - 4), height: height, alignment: .topLeading)
            .background(move.color.color.opacity(0.4), in: Self.shape)
            .clipShape(Self.shape)
            .background(Self.shape.fill(Color(white: 0.12)).shadow(color: .black.opacity(0.4), radius: 6, y: 2))
            .overlay(Self.shape.strokeBorder(.white.opacity(0.6), lineWidth: 1))
            .overlay(alignment: .bottom) { Capsule().fill(.white).frame(width: 16, height: 2.5).offset(y: 1) }
            .contentShape(Self.shape)
            .gesture(dragging(column: width, edge: false, from: { move }, open: { editor.isOpen }))
            .overlay(alignment: .bottom) { if height >= 24 { edge(width, from: { move }, open: { editor.isOpen }) } }
            .offset(x: 2, y: CGFloat(from - Double(first)) * Self.hourHeight + 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder private func nowLine(first: Int, last: Int) -> some View {
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let hour = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        if hour >= Double(first), hour <= Double(last) {
            HStack(spacing: 0) {
                Circle().fill(EdgeDockNowLine.red).frame(width: 7, height: 7)
                EdgeDockNowLine.line
            }
            .offset(x: -3, y: CGFloat(hour - Double(first)) * Self.hourHeight - 3.5)
            .allowsHitTesting(false)
        }
    }
}
