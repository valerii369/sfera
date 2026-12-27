// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// MARK: - Drums

/// What a drum turns through: the hours one by one, the minutes by fives.
/// Both go round, and an exact minute (14:32) stands between its fives.
enum DrumScale {
    case hours, minutes
    var count: Int { self == .hours ? 24 : 60 }

    /// The value that many rows below the chosen one, or above it.
    func value(_ rows: Int, from value: Int) -> Int {
        guard rows != 0 else { return value }
        if self == .hours { return Self.wrap(value + rows, 24) }
        let five = rows > 0 ? value / 5 : (value + 4) / 5
        return Self.wrap((five + rows) * 5, 60)
    }

    private static func wrap(_ value: Int, _ count: Int) -> Int { ((value % count) + count) % count }
}

/// Where the rows stand between two values while a drum turns, in rows.
struct DrumTurn: Equatable {
    /// How far the drum is past the chosen value, never over half a row.
    private(set) var offset: Double = 0

    /// Turned by that many rows: how many values it went over.
    mutating func move(_ rows: Double) -> Int {
        let to = offset + rows, whole = Int(to.rounded())
        offset = to - Double(whole)
        return whole
    }
    mutating func set(_ rows: Double) { offset = rows }
}

/// One drum of the time: scrolled with two fingers or the wheel, dragged, or
/// clicked. A click on the chosen number lets it be typed.
struct TimeDrum: View {
    let scale: DrumScale
    let value: Int
    /// The value at this very moment: a fast turn sends several steps before
    /// the page is drawn again, and each goes on from the one before.
    let now: () -> Int
    let name: String
    @State private var turn = DrumTurn()
    /// The drum a number is typed into, of the four: turning any ends it.
    @Binding var typedInto: String?
    let pick: (Int) -> Void
    @State private var typed = ""
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    static let width: CGFloat = 40
    static let height: CGFloat = 128
    static let row: CGFloat = 29
    private var open: Bool { typedInto == name }
    private static let radius = 61.0, angle = 0.4957

    var body: some View {
        ZStack {
            ForEach(-3...3, id: \.self) { rows in
                if rows != 0 || !open { number(rows) }
            }
            if open { field }
            DrumHandle(active: !open, turned: turned, settled: settle, clicked: click)
        }
        .frame(width: Self.width, height: Self.height)
        .clipped()
        .onChange(of: typing) { _, on in if !on, open { typedInto = nil } }
        .accessibilityElement(children: open ? .contain : .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: pick(scale.value(1, from: now()))
            case .decrement: pick(scale.value(-1, from: now()))
            @unknown default: break
            }
        }
    }

    private func number(_ rows: Int) -> some View {
        let place = Double(rows) - turn.offset, far = abs(place), turned = place * Self.angle
        return Text(String(format: "%02d", scale.value(rows, from: value)))
            .font(.system(size: 21, weight: far < 0.5 ? .semibold : .medium)).monospacedDigit().fixedSize()
            .foregroundStyle(.white.opacity(Self.light(far)))
            .scaleEffect(x: 1 - min(far, 3) * 0.13, y: max(0.01, cos(min(abs(turned), .pi / 2))))
            .offset(y: Self.radius * sin(max(-.pi / 2, min(.pi / 2, turned))))
    }

    private static func light(_ far: Double) -> Double {
        let steps = [1, 0.46, 0.2, 0]
        guard far < 3 else { return 0 }
        let low = Int(far)
        return steps[low] + (steps[low + 1] - steps[low]) * (far - Double(low))
    }

    // MARK: Turning

    private func turned(_ points: CGFloat) {
        if typedInto != nil { typedInto = nil }
        var next = turn
        let rows = next.move(Double(points / Self.row))
        turn = next
        guard rows != 0 else { return }
        pick(scale.value(rows, from: now()))
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// Let go between two numbers, it comes to the nearer one.
    private func settle() {
        guard turn.offset != 0 else { return }
        withAnimation(still ? nil : .spring(response: 0.26, dampingFraction: 0.86)) { turn.set(0) }
    }

    /// A click on another row brings that row to the middle.
    private func click(_ y: CGFloat) {
        let from = y - Self.height / 2
        let rows = abs(from) < 16 ? 0 : (abs(from) < 42 ? 1 : 2) * (from > 0 ? 1 : -1)
        guard rows != 0 else {
            typed = ""; typedInto = name
            DispatchQueue.main.async { typing = true }
            // Without the keyboard there is nothing to type with: the drum comes back.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if !typing, open { typedInto = nil } }
            return
        }
        typedInto = nil
        pick(scale.value(rows, from: now()))
        turn.set(Double(-rows))
        DispatchQueue.main.async { settle() }
    }

    // MARK: Typing

    /// What is typed counts at once, so nothing is lost by a click elsewhere.
    private var field: some View {
        TextField("", text: Binding(get: { typed }, set: { text in
            let digits = String(text.filter(\.isNumber).suffix(2))
            typed = digits
            if let number = Int(digits), number < scale.count, number != now() { pick(number) }
        }), prompt: Text(String(format: "%02d", value)).foregroundStyle(.white.opacity(0.4)))
        .textFieldStyle(.plain).multilineTextAlignment(.center)
        .font(.system(size: 21, weight: .semibold)).monospacedDigit()
        .frame(width: 38, height: 28)
        .focused($typing)
        .onSubmit { typedInto = nil }
        .onExitCommand { typedInto = nil }
    }
}

/// Takes the wheel, the drag and the click over a drum, before the page
/// around it scrolls.
private struct DrumHandle: NSViewRepresentable {
    let active: Bool
    let turned: (CGFloat) -> Void
    let settled: () -> Void
    let clicked: (CGFloat) -> Void

    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) {
        view.active = active
        view.turned = turned; view.settled = settled; view.clicked = clicked
    }

    final class Handle: NSView {
        var active = true
        var turned: ((CGFloat) -> Void)?
        var settled: (() -> Void)?
        var clicked: ((CGFloat) -> Void)?
        private var last: CGFloat?
        private var pulled = false
        private var rest: DispatchWorkItem?

        override var isFlipped: Bool { true }
        /// While a number is typed the field takes the clicks, the wheel still turns.
        override func hitTest(_ point: NSPoint) -> NSView? {
            active || NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(point) : nil
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func scrollWheel(with event: NSEvent) {
            rest?.cancel()
            guard event.hasPreciseScrollingDeltas else {
                // A wheel with clicks: one number for each.
                if event.scrollingDeltaY != 0 { turned?(event.scrollingDeltaY > 0 ? -TimeDrum.row : TimeDrum.row) }
                return
            }
            if event.scrollingDeltaY != 0 { turned?(-event.scrollingDeltaY) }
            // Fingers still down hold it where it is; the glide after them
            // may begin a moment later.
            if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) { settled?() }
            else if event.phase.contains(.ended) || event.phase.contains(.cancelled) || (event.phase.isEmpty && event.momentumPhase.isEmpty) { settle(after: 0.06) }
        }

        private func settle(after seconds: TimeInterval) {
            let work = DispatchWorkItem { [weak self] in self?.settled?() }
            rest = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        }

        override func mouseDown(with event: NSEvent) {
            rest?.cancel()
            last = convert(event.locationInWindow, from: nil).y
            pulled = false
        }

        override func mouseDragged(with event: NSEvent) {
            let y = convert(event.locationInWindow, from: nil).y
            guard let last, pulled || abs(y - last) > 3 else { return }
            pulled = true
            turned?(last - y)
            self.last = y
        }

        override func mouseUp(with event: NSEvent) {
            defer { last = nil; pulled = false }
            guard last != nil else { return }
            if pulled { settled?() } else { clicked?(convert(event.locationInWindow, from: nil).y) }
        }
    }
}

/// The start and the end side by side, and how long it takes under them.
struct EventTimes: View {
    let ru: Bool
    @ObservedObject private var editor = EventEditor.shared
    @State private var typedInto: String?

    private static let lengths = [30, 60, 90, 120, 180]
    /// The two times stand close, as one line: «14:30 – 16:00».
    private static let colon: CGFloat = 8, dash: CGFloat = 34
    private static let side = TimeDrum.width * 2 + colon

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: Self.dash) {
                caption(ru ? "Начало" : "Starts")
                caption(ru ? "Конец" : "Ends")
            }
            HStack(spacing: 0) {
                pair(ru ? "Начало" : "Start", { EventDraft.minuteOfDay(editor.draft.start) }) { editor.turnStart($0) }
                Text("–").font(.system(size: 18, weight: .medium)).foregroundStyle(.white.opacity(0.5)).offset(y: -1)
                    .frame(width: Self.dash).accessibilityHidden(true)
                pair(ru ? "Конец" : "End", { EventDraft.minuteOfDay(editor.draft.end) }) { editor.turnEnd($0) }
            }
            .frame(maxWidth: .infinity)
            .background {
                let lens = RoundedRectangle(cornerRadius: 10, style: .continuous)
                lens.fill(.white.opacity(0.10)).overlay(lens.strokeBorder(.white.opacity(0.16), lineWidth: 1)).frame(height: 33)
            }
            HStack(spacing: 5) {
                ForEach(Self.lengths, id: \.self) { minutes in
                    PickerChip(title: name(minutes), on: editor.draft.minutes == minutes, fills: true) { typedInto = nil; editor.setLength(minutes) }
                }
            }
        }
    }

    private func caption(_ words: String) -> some View {
        Text(words).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1).frame(width: Self.side)
    }

    private func pair(_ name: String, _ minute: @escaping () -> Int, set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            TimeDrum(scale: .hours, value: minute() / 60, now: { minute() / 60 }, name: name + (ru ? ", часы" : ", hours"), typedInto: $typedInto) { set($0 * 60 + minute() % 60) }
            Text(":").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).offset(y: -1.5).frame(width: Self.colon).accessibilityHidden(true)
            TimeDrum(scale: .minutes, value: minute() % 60, now: { minute() % 60 }, name: name + (ru ? ", минуты" : ", minutes"), typedInto: $typedInto) { set(minute() / 60 * 60 + $0) }
        }
    }

    private func name(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) " + (ru ? "мин" : "min") }
        let hours = minutes / 60, half = minutes % 60 != 0
        return "\(hours)" + (half ? (ru ? ",5" : ".5") : "") + (ru ? " ч" : " h")
    }
}

/// A ready choice in a picker; its name keeps its bold width.
struct PickerChip: View {
    let title: String
    let on: Bool
    var fills = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).hidden()
                .overlay { Text(title).font(.system(size: 11.5, weight: on ? .semibold : .medium)).foregroundStyle(.white.opacity(on ? 1 : 0.75)).fixedSize() }
                .lineLimit(1).fixedSize()
                .padding(.horizontal, fills ? 0 : 11).frame(maxWidth: fills ? .infinity : nil).frame(height: 25)
                .choice(on).contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - The month

/// The month to pick a day in: dots in the calendars' colours show where
/// something already is.
struct EventDays: View {
    let ru: Bool
    @ObservedObject private var editor = EventEditor.shared
    @State private var month: Date
    @State private var dots: [Date: [NotchCalendarColor]] = [:]
    @State private var hovered: Date?

    private var calendar: Calendar { .current }
    private var day: Date { editor.draft.start }

    init(ru: Bool) {
        self.ru = ru
        _month = State(initialValue: EventEditor.shared.draft.start)
    }

    var body: some View {
        let days = NotchCalendarSupport.monthDays(containing: month)
        VStack(spacing: 7) {
            HStack(spacing: 5) {
                ready(ru ? "Сегодня" : "Today", 0, fills: true)
                ready(ru ? "Завтра" : "Tomorrow", 1, fills: true)
                ready(ru ? "Через неделю" : "In a week", 7)
            }
            HStack(spacing: 5) {
                Text(CalendarBoard.name(of: month, locale: Locale(identifier: ru ? "ru_RU" : "en_US")))
                    .font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 6)
                turn("chevron.left", ru ? "Прошлый месяц" : "The month before", by: -1)
                turn("chevron.right", ru ? "Следующий месяц" : "The next month", by: 1)
            }
            .padding(.top, 3)
            HStack(spacing: 0) {
                ForEach(Array(days.prefix(7)), id: \.self) { date in
                    Text(EventRepeat.dayName(calendar.component(.weekday, from: date), ru: ru))
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(calendar.isDateInWeekend(date) ? 0.34 : 0.5))
                        .frame(maxWidth: .infinity)
                }
            }
            // Six rows always: the page under it stays where it is.
            VStack(spacing: 1) {
                ForEach(0..<6, id: \.self) { week in
                    HStack(spacing: 0) {
                        ForEach(Array(days.dropFirst(week * 7).prefix(7)), id: \.self) { cell($0) }
                    }
                }
            }
        }
        .task(id: calendar.dateInterval(of: .month, for: month)?.start) { await read(days) }
        .onChange(of: calendar.startOfDay(for: day)) { _, day in
            if !calendar.isDate(day, equalTo: month, toGranularity: .month) { month = day }
        }
    }

    private func ready(_ title: String, _ ahead: Int, fills: Bool = false) -> some View {
        let date = calendar.date(byAdding: .day, value: ahead, to: calendar.startOfDay(for: Date())) ?? Date()
        return PickerChip(title: title, on: calendar.isDate(date, inSameDayAs: day), fills: fills) {
            editor.draft.move(toDay: date)
            month = date
        }
    }

    private func turn(_ symbol: String, _ help: String, by months: Int) -> some View {
        Button {
            let first = calendar.dateInterval(of: .month, for: month)?.start ?? month
            month = calendar.date(byAdding: .month, value: months, to: first) ?? month
        } label: {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                .frame(width: 26, height: 22).choice(false).contentShape(Capsule())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }

    private func cell(_ date: Date) -> some View {
        let on = calendar.isDate(date, inSameDayAs: day), today = calendar.isDateInToday(date)
        let inside = calendar.isDate(date, equalTo: month, toGranularity: .month)
        let past = date < calendar.startOfDay(for: Date())
        let light: Double = on ? 1 : !inside ? 0.2 : past ? 0.42 : calendar.isDateInWeekend(date) ? 0.64 : 0.95
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { editor.draft.move(toDay: date) } label: {
            VStack(spacing: 1) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.system(size: 13, weight: on || today ? .semibold : .medium)).monospacedDigit()
                    .foregroundStyle(today ? AnyShapeStyle(Color.red.opacity(inside ? 1 : 0.5)) : AnyShapeStyle(.white.opacity(light)))
                HStack(spacing: 2) {
                    ForEach(Array((dots[date] ?? []).enumerated()), id: \.offset) { Circle().fill($0.element.color).frame(width: 4, height: 4) }
                }
                .frame(height: 4).opacity(on ? 1 : !inside ? 0.3 : past ? 0.5 : 1)
            }
            .frame(width: 36, height: 29)
            .background {
                if on { shape.fill(.white.opacity(0.16)).overlay(shape.strokeBorder(.white.opacity(0.28), lineWidth: 1)) }
                else if hovered == date { shape.fill(.white.opacity(0.07)) }
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in if inside { hovered = date } else if hovered == date { hovered = nil } }
        .accessibilityLabel(FinanceDay.title(date, ru: ru))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The colours of each day of the grid, three at most.
    private func read(_ days: [Date]) async {
        guard let first = days.first, let last = days.last, let end = calendar.date(byAdding: .day, value: 1, to: last) else { return }
        let events = await NotchCalendarService.shared.events(in: DateInterval(start: first, end: end))
        guard !Task.isCancelled else { return }
        for day in days {
            var colors: [NotchCalendarColor] = []
            for event in NotchCalendarSupport.events(events, on: day) where colors.count < 3 && !colors.contains(event.color) { colors.append(event.color) }
            dots[day] = colors
        }
    }
}
