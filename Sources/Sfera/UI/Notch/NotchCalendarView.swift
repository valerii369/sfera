// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import EventKit

struct NotchCalendarView: View {
    let size: CGSize
    /// In the side panel: today whole with a red line at now, and events
    /// faded before or after it, as chosen in Settings.
    var edgeDock = false
    @AppStorage(DefaultsKey.edgeDockNowLine) private var nowLineOn = true
    @AppStorage(DefaultsKey.edgeDockCalendarFollow) private var followOn = false
    @AppStorage(DefaultsKey.edgeDockCalendarShown) private var edgeShownRaw = 5
    @AppStorage(DefaultsKey.edgeDockCalendarIncome) private var incomeOn = true
    @AppStorage(DefaultsKey.edgeDockCalendarBoard) private var boardOpen = false
    /// The side calendar's own row: the month and the button that opens it wide.
    static let dockHeader: CGFloat = 36
    @AppStorage(DefaultsKey.incomeRates) private var incomeRates = "{}"
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var incomeCurrency = PaymentCurrency.usd.rawValue
    @ObservedObject private var ledger = PaymentLedger.shared
    @AppStorage(DefaultsKey.edgeDockDimPast) private var dimPast = true
    @AppStorage(DefaultsKey.edgeDockDimPastLevel) private var dimPastLevel = 50.0
    @AppStorage(DefaultsKey.edgeDockDimFuture) private var dimFuture = false
    @AppStorage(DefaultsKey.edgeDockDimFutureLevel) private var dimFutureLevel = 30.0
    @Environment(\.notchSettingsPreview) private var preview
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var editor = EventEditor.shared
    @AppStorage(DefaultsKey.notchCalendarCountdown) private var countdownForEvery = false
    @AppStorage(NotchCalendarShown.key) private var shownRaw = 1
    private var shown: Int { NotchCalendarShown.choices.contains(shownRaw) ? shownRaw : 1 }
    private var glass: Bool { PanelSurface.usesOwnWindow }
    @Environment(\.notchBand) private var band
    /// The day the month grid or the week strip is built around.
    @State private var focus = Date()
    @State private var selectedDay: Date?
    /// The strip's month grid, in place of the strip and the cards.
    @State private var showingMonth = false
    private var text: NotchCalendarStrings { FeatureStrings.notchCalendar(l10n.language) }
    /// What each day brought: the side calendar's alone, and only once
    /// something has come in.
    private var income: IncomeByDay? {
        guard edgeDock, incomeOn, !ledger.records.isEmpty else { return nil }
        return IncomeByDay(ledger.records, in: PaymentCurrency(rawValue: incomeCurrency) ?? .usd,
                           rates: IncomeTable.read(incomeRates))
    }
    /// A month grid needs six rows beside an agenda; anything shorter shows
    /// the week as a strip above a vertical agenda.
    /// The glass build's taller page for more events keeps the strip.
    private var showsMonth: Bool { size.height >= 300 && size.width >= 420 && !(glass && shown > 1) }

    var body: some View {
        Group {
            if permissions.calendarAccess == .fullAccess {
                TimelineView(.everyMinute) { context in
                    Group {
                        if edgeDock && boardOpen {
                            CalendarBoardView(size: size, events: calendar.events, loading: calendar.loading, now: context.date,
                                              focus: $focus, income: income, ru: l10n.language == .ru, text: text,
                                              close: { setBoard(false) }, open: { openEvent($0) })
                                .overlay(alignment: .topLeading) {
                                    if editor.isOpen, !preview {
                                        EventCard(size: size, text: text, openCalendar: openEdited)
                                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                                    }
                                }
                        } else if edgeDock, editor.isOpen, !preview {
                            EventPage(text: text, openCalendar: openEdited)
                                .transition(.opacity)
                        } else if showsMonth && !edgeDock {
                            HStack(alignment: .top, spacing: 16) {
                                ScrollView { monthView(now: context.date) }
                                    .scrollIndicators(.automatic)
                                    .frame(width: 196)
                                Rectangle().fill(.white.opacity(0.12)).frame(width: 1)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 12) {
                                    agendaHeader
                                    agenda(now: context.date)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            }
                        } else if showingMonth {
                            monthGrid(now: context.date)
                        } else {
                            // Glass build: the gap moves inside the agenda,
                            // under its top fade, so the first label stays clear.
                            VStack(spacing: glass ? 0 : NotchLayout.rowSpacing) {
                                if edgeDock { dockTitle }
                                weekStrip(now: context.date)
                                agenda(now: context.date)
                            }
                        }
                    }
                    .onChange(of: Calendar.current.startOfDay(for: context.date)) { _, _ in
                        if selectedDay == nil { focus = context.date }
                    }
                }
                // The month's name and the way through it head the page from
                // the island's top row, the same in all three layouts.
                .notchBand { monthTitle } trailing: { navigation }
            } else {
                permissionCard
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: editor.isOpen)
        // Day and month names follow the app's language; the order of the
        // date and the 12/24-hour clock follow the user's region.
        .environment(\.locale, l10n.language.formattingLocale())
        .onAppear { if ownsMonth { calendar.showMonth(focus) } }
        // The side panel's room for the sums follows a payment put in or deleted.
        .onChange(of: ledger.records) { _, _ in
            if edgeDock, incomeOn { NotificationCenter.default.post(name: .edgeDockNeedsLayout, object: nil) }
        }
        .onChange(of: focus) { previous, date in
            // A month read already covers every week of that month, so
            // moving the strip within it keeps the loaded events.
            if !Calendar.current.isDate(previous, equalTo: date, toGranularity: .month) { calendar.showMonth(date) }
        }
        // Escape returns from the month grid to the strip before the island closes.
        .onChange(of: showingMonth && !showsMonth) { _, showing in
            guard !preview else { return }
            NotchService.shared.setPageLayer(.calendar, close: showing ? { showingMonth = false } : nil)
        }
        .onDisappear {
            if ownsMonth { calendar.showMonth(nil) }
            if !preview { NotchService.shared.setPageLayer(.calendar, close: nil); calendar.revealing = nil }
            if edgeDock, !preview { editor.panelLeft() }
        }
    }

    /// «Декабрь 2026» and, at the right, the way to the whole month or week.
    private var dockTitle: some View {
        HStack(spacing: 8) {
            Text(CalendarBoard.name(of: focus, locale: l10n.language.formattingLocale()))
                .font(.system(size: 14, weight: .semibold)).lineLimit(1)
                .padding(.leading, 4)
            Spacer(minLength: 6)
            StickerIcon(symbol: "plus", help: l10n.language == .ru ? "Новое событие" : "New event", size: 28) {
                editor.add(on: selectedDay ?? Date())
            }
            StickerIcon(symbol: "arrow.up.left.and.arrow.down.right",
                        help: l10n.language == .ru ? "Развернуть: месяц или неделя" : "Open wide: a month or a week",
                        size: 28) { setBoard(true) }
        }
        .frame(height: 28)
        .padding(.bottom, Self.dockHeader - 28)
    }

    private func setBoard(_ open: Bool) {
        selectedDay = nil
        if !open { focus = Date() }
        withAnimation(.easeInOut(duration: 0.25)) { boardOpen = open }
        NotificationCenter.default.post(name: .edgeDockNeedsLayout, object: nil)
    }

    /// The month the service reads belongs to the island's own page; a preview
    /// in Settings borrows it only while the island shows another page.
    private var ownsMonth: Bool {
        !preview || !(NotchService.shared.expanded && NotchService.shared.selected == .calendar)
    }

    private func monthView(now: Date) -> some View {
        NotchCalendarMonthView(month: focus, selectedDay: selectedDay, now: now,
                               events: calendar.events, text: text, select: select)
    }

    private func weekStrip(now: Date) -> some View {
        NotchCalendarWeekStrip(focus: focus, selectedDay: selectedDay, now: now,
                               events: calendar.events, text: text, select: select, week: {
            selectedDay = nil
            focus = now
        }, income: income)
    }

    /// Picking a day lands back on the strip with that day.
    private func monthGrid(now: Date) -> some View {
        NotchCalendarMonthGrid(month: focus, selectedDay: selectedDay, now: now, height: size.height,
                               events: calendar.events, text: text, income: income) { date in
            select(date)
            showingMonth = false
        }
    }

    /// The month the page shows, named in the language's own words: in full
    /// where the row has room, abbreviated where the camera leaves less. Over
    /// the week strip it opens the month grid, and over that grid it closes it.
    private var monthTitle: some View {
        let title = ViewThatFits(in: .horizontal) {
            Text(focus, format: .dateTime.month(.wide).year())
            Text(focus, format: .dateTime.month(.abbreviated).year())
        }
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1)
        // The row is drawn by the island, outside this page's own locale.
        .environment(\.locale, l10n.language.formattingLocale())
        return Group {
            if showsMonth {
                title.accessibilityAddTraits(.isHeader)
            } else {
                Button { showingMonth.toggle() } label: {
                    title
                        .padding(.horizontal, 7)
                        .frame(height: 28)
                        .background(.white.opacity(showingMonth ? 0.12 : 0),
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 9))
                .help(text.month)
                .accessibilityHint(text.month)
                .accessibilityAddTraits(showingMonth ? .isSelected : [])
            }
        }
    }

    /// Calendar itself follows the arrows where the row has room for four
    /// buttons, the last one apart; the island's own update or pin give way
    /// to it. Elsewhere an empty agenda offers it, and every appointment card
    /// opens it as well.
    private var rowOpensCalendar: Bool { !band.besideCamera || band.side >= 28 * 4 + 6 }

    /// The arrows step by week over the strip and by month over a grid,
    /// around the way back to today, as Calendar's own toolbar does.
    private var navigation: some View {
        let byWeek = !showsMonth && !showingMonth
        // Glass build: the arrows packed tighter at the right, the number of
        // events the page shows to their left.
        let arrow: CGFloat = glass ? 22 : 28
        return HStack(spacing: glass ? 2 : 6) {
            if glass {
                NotchShownCountMenu(value: shown, choices: NotchCalendarShown.choices, help: shownHelp,
                                    showsInfo: false) {
                    shownRaw = $0
                }
            }
            HStack(spacing: 0) {
                NotchIconButton(symbol: "chevron.left", title: byWeek ? text.previousWeek : text.previousMonth,
                                width: arrow) {
                    byWeek ? moveWeek(-1) : moveMonth(-1)
                }
                NotchIconButton(symbol: "circle.circle", title: text.today, width: arrow) {
                    today(now: Date())
                    showingMonth = false
                }
                NotchIconButton(symbol: "chevron.right", title: byWeek ? text.nextWeek : text.nextMonth,
                                width: arrow) {
                    byWeek ? moveWeek(1) : moveMonth(1)
                }
            }
            if rowOpensCalendar {
                NotchIconButton(symbol: "arrow.up.forward.app", title: text.openCalendar) { openCalendar() }
            }
        }
    }

    private var shownHelp: String {
        switch l10n.language {
        case .ru: return "Количество ближайших событий"
        case .uk: return "Кількість найближчих подій"
        default: return "Number of upcoming events"
        }
    }

    private func moveWeek(_ offset: Int) {
        guard let date = Calendar.current.date(byAdding: .day, value: offset * 7, to: focus) else { return }
        selectedDay = Calendar.current.startOfDay(for: date)
        focus = date
    }

    private func moveMonth(_ offset: Int) {
        guard let start = Calendar.current.dateInterval(of: .month, for: focus)?.start,
              let date = Calendar.current.date(byAdding: .month, value: offset, to: start) else { return }
        selectedDay = date
        focus = date
    }

    private func select(_ date: Date) {
        selectedDay = date
        focus = date
    }

    private func today(now: Date) {
        selectedDay = Calendar.current.startOfDay(for: now)
        focus = now
    }

    private var agendaHeader: some View {
        HStack(spacing: 6) {
            Group {
                if let selectedDay {
                    Text(selectedDay, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                } else {
                    Text(text.week)
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            if selectedDay != nil {
                NotchIconButton(symbol: "calendar.badge.clock", title: text.week) {
                    selectedDay = nil
                    focus = Date()
                }
            }
        }
        .frame(minHeight: 32)
    }

    private struct DayGroup {
        let day: Date
        let events: [NotchCalendarEvent]
    }

    /// Side panel following the events: one ended, then the current and the
    /// next ones; the list moves on by itself as each event starts.
    private var follows: Bool { edgeDock && followOn && selectedDay == nil }

    private func followWindow(now: Date) -> [NotchCalendarEvent] {
        let shown = EdgeDockService.calendarChoices.contains(edgeShownRaw) ? edgeShownRaw : 5
        return NotchCalendarShown.followWindow(calendar.events, now: now,
                                               shown: shown == EdgeDockService.calendarAll ? 99 : shown)
    }

    private func groups(now: Date) -> [DayGroup] {
        if follows {
            let window = followWindow(now: now)
            return (0..<8).compactMap {
                Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: now))
            }
            .map { day in DayGroup(day: day, events: window.filter { Calendar.current.isDate($0.start, inSameDayAs: day) }) }
            .filter { !$0.events.isEmpty || income?.has($0.day) == true }
        }
        let days = selectedDay.map { [$0] } ?? (0..<7).compactMap {
            Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: now))
        }
        let events = selectedDay == nil ? NotchCalendarSupport.upcoming(calendar.events, now: now) : calendar.events
        return days.map { day in
            // With the now line, today keeps its ended events above the line.
            let wholeDay = showsNowLine && Calendar.current.isDate(day, inSameDayAs: now)
            return DayGroup(day: day, events: NotchCalendarSupport.events(wholeDay ? calendar.events : events, on: day))
        }
        .filter { !$0.events.isEmpty || income?.has($0.day) == true }
    }

    /// The side panel's time column, and the now line on today, follow the
    /// setting whether the week or one chosen day is shown.
    private var showsNowLine: Bool { edgeDock && nowLineOn }

    /// Where the line goes in today's cards: across the event under way, or
    /// before the first one yet to start (at the end when none is left).
    private func nowSlot(_ events: [NotchCalendarEvent], now: Date) -> (across: String?, before: Int?) {
        if let ongoing = events.first(where: { !$0.allDay && $0.start <= now && $0.end > now }) {
            return (ongoing.id, nil)
        }
        return (nil, events.firstIndex { !$0.allDay && $0.start > now } ?? events.count)
    }

    /// The scroll target that brings the line into view on opening.
    private func nowTarget(now: Date) -> String? {
        guard showsNowLine, !follows, let today = groups(now: now).first(where: { Calendar.current.isDate($0.day, inSameDayAs: now) })
        else { return nil }
        let slot = nowSlot(today.events, now: now)
        return slot.across ?? "edgeDockNowLine"
    }

    /// Ended events and those yet to start fade to the chosen level, so the
    /// glass shows through them.
    private func fade(_ event: NotchCalendarEvent, now: Date) -> Double {
        guard edgeDock else { return 1 }
        if event.end <= now { return dimPast ? 1 - min(90, dimPastLevel) / 100 : 1 }
        if event.start > now { return dimFuture ? 1 - min(90, dimFutureLevel) / 100 : 1 }
        return 1
    }

    /// Scrolls once to the countdown's event opened from the closed island,
    /// after the reload that opening the page starts has finished.
    private func agenda(now: Date) -> some View {
        ScrollViewReader { proxy in
            ScrollView { appointmentList(now: now) }
                .scrollIndicators(.automatic)
                // Glass build: cards fade out at the edges as they scroll
                // instead of being cut off by a straight line.
                .mask {
                    if glass {
                        VStack(spacing: 0) {
                            // Short and eased, as the bottom one.
                            LinearGradient(stops: [.init(color: .clear, location: 0),
                                                   .init(color: .black.opacity(0.04), location: 0.08),
                                                   .init(color: .black.opacity(0.18), location: 0.22),
                                                   .init(color: .black.opacity(0.5), location: 0.45),
                                                   .init(color: .black.opacity(0.84), location: 0.65),
                                                   .init(color: .black.opacity(0.97), location: 0.85),
                                                   .init(color: .black, location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 12)
                            Color.black
                            // Eased, so the cards thin out gently over a short edge.
                            LinearGradient(stops: [.init(color: .black, location: 0),
                                                   .init(color: .black.opacity(0.97), location: 0.15),
                                                   .init(color: .black.opacity(0.84), location: 0.35),
                                                   .init(color: .black.opacity(0.5), location: 0.55),
                                                   .init(color: .black.opacity(0.18), location: 0.78),
                                                   .init(color: .black.opacity(0.04), location: 0.92),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 14)
                        }
                    } else {
                        Color.black
                    }
                }
                .id(selectedDay)
                // Side panel: opens at the line, a little of the past above it.
                .onChange(of: calendar.loading, initial: true) { _, loading in
                    guard !loading, !preview, let target = nowTarget(now: now) else { return }
                    DispatchQueue.main.async { proxy.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.18)) }
                }
                .onChange(of: calendar.loading ? nil : calendar.revealing, initial: true) { _, target in
                    guard !preview, let target else { return }
                    DispatchQueue.main.async {
                        guard !calendar.loading, calendar.revealing == target else { return }
                        calendar.revealing = nil
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
        }
    }

    @ViewBuilder private func appointmentList(now: Date) -> some View {
        let groups = groups(now: now)
        let next = NotchCalendarSupport.next(calendar.events, now: now)
        if calendar.loading {
            ProgressView().controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 72)
        } else if groups.isEmpty {
            emptyAgenda.frame(maxWidth: .infinity, minHeight: 72)
        } else {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(groups, id: \.day) { group in
                    VStack(alignment: .leading, spacing: 7) {
                        // Glass build: today needs no label, the strip's red
                        // circle and the month above already say it.
                        if selectedDay == nil,
                           !(glass && Calendar.current.isDate(group.day, inSameDayAs: now)) {
                            dayLabel(group.day, now: now)
                        }
                        if let income, income.has(group.day) {
                            IncomeDayLine(income: income, day: group.day, ru: l10n.language == .ru)
                                .padding(.leading, showsNowLine ? EdgeDockNowLine.gutter + EdgeDockNowLine.gap : 0)
                        }
                        let isToday = showsNowLine && Calendar.current.isDate(group.day, inSameDayAs: now)
                        let slot = isToday ? nowSlot(group.events, now: now) : (across: nil, before: nil)
                        ForEach(Array(group.events.enumerated()), id: \.element.id) { index, event in
                            if slot.before == index {
                                EdgeDockNowLine(now: now).id("edgeDockNowLine")
                            }
                            NotchCalendarEventRow(event: event, day: group.day, now: now,
                                                  isNext: event.id == next?.id, text: text,
                                                  countdown: countdownChoice(event, now: now),
                                                  choose: { calendar.setCountdown($0, for: event) },
                                                  nowLine: slot.across == event.id) {
                                openEvent(event)
                            }
                            .opacity(fade(event, now: now))
                            // Apple's Calendar: each event's start in a column on
                            // the left, where the now pill runs too; laid over the
                            // row so it takes the card's height.
                            .padding(.leading, showsNowLine ? EdgeDockNowLine.gutter + EdgeDockNowLine.gap : 0)
                            .overlay(alignment: .leading) {
                                if showsNowLine {
                                    EdgeDockTimeGutter(event: event, now: now, across: slot.across == event.id,
                                                       text: text, faded: fade(event, now: now))
                                        .frame(maxHeight: .infinity)
                                }
                            }
                            .id(event.id)
                        }
                        if let before = slot.before, before == group.events.count {
                            EdgeDockNowLine(now: now).id("edgeDockNowLine")
                        }
                    }
                }
            }
            // Following the events, the cards slide up as one starts.
            .animation(follows ? .spring(response: 0.55, dampingFraction: 0.9) : nil,
                       value: follows ? followWindow(now: now).map(\.id) : [])
            .onChange(of: follows ? followWindow(now: now).map(\.id) : []) { _, _ in
                NotificationCenter.default.post(name: .edgeDockNeedsLayout, object: nil)
            }
            // Glass build: the strip's gap above the first label, under the
            // top fade, and room under the last card for the bottom fade.
            .padding(.top, glass ? 12 : 0)
            .padding(.bottom, glass ? 14 : 2)
        }
    }

    /// Whether a timed event yet to start counts down on its own, or nil when
    /// its menu has nothing to offer: the countdown for every event covers it.
    private func countdownChoice(_ event: NotchCalendarEvent, now: Date) -> Bool? {
        guard !countdownForEvery, !event.allDay, event.start > now, !event.countdownKey.isEmpty else { return nil }
        return calendar.isChosen(event)
    }

    /// Glass build: in line with the month's name above, which sits 7 pt
    /// into its button.
    private func dayLabel(_ day: Date, now: Date) -> some View {
        NotchCalendarDayLabel(day: day, now: now, text: text)
            .padding(.leading, glass ? 7 : 0)
    }

    private var emptyAgenda: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.white.opacity(0.45))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedDay == nil ? text.empty : text.emptyDay)
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                // With no card to open it from and no room for it in the row.
                if !rowOpensCalendar {
                    NotchPillButton(title: text.openCalendar) { openCalendar() }
                }
            }
        }
        .padding(.horizontal, 12)
    }

    private var permissionCard: some View {
        let blocked = permissions.calendarAccess == .denied || permissions.calendarAccess == .restricted
        return NotchEmptyView(symbol: "calendar.badge.clock", message: blocked ? text.denied : text.permission) {
            HStack(spacing: 10) {
                if blocked {
                    NotchPillButton(title: text.settings, prominent: true) { permissions.openCalendarSettings() }
                } else {
                    NotchPillButton(title: text.allow, prominent: true) {
                        NotchService.shared.open(.calendar)
                        permissions.requestCalendar()
                    }
                    .disabled(permissions.requestingCalendar)
                }
                if permissions.requestingCalendar { ProgressView().controlSize(.small) }
            }
            if permissions.calendarRequestFailed {
                Text(text.requestFailed).font(.caption).foregroundStyle(.orange)
            }
        }
    }

    /// An event opens here, to be changed: from the island, in the side
    /// panel's calendar. Only with no such calendar does Apple's open.
    private func openEvent(_ event: NotchCalendarEvent) {
        guard !preview else { return }
        if edgeDock { editor.open(event); return }
        guard EdgeDockService.shared.showsEvents else { openCalendar(showing: event); return }
        editor.open(event)
        EdgeDockService.shared.openPage(.calendar)
    }

    private func openEdited() {
        guard let event = editor.event else { return }
        openCalendar(showing: NotchCalendarEvent(id: editor.shownID ?? "", title: event.draft.title, calendar: event.sphere.title,
                                                 start: event.start, end: event.draft.end, allDay: event.draft.allDay, location: "",
                                                 calendarItemIdentifier: event.calendarItem, recurring: event.recurring || event.apart))
    }

    /// Calendar itself gets the link: another app claiming the `ical` scheme
    /// would not know EventKit's identifiers.
    private func openCalendar(showing event: NotchCalendarEvent? = nil) {
        guard let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        if let url = event.flatMap({ NotchCalendarSupport.eventURL($0) }) {
            NSWorkspace.shared.open([url], withApplicationAt: application, configuration: configuration)
        } else {
            NSWorkspace.shared.openApplication(at: application, configuration: configuration)
        }
    }
}

private struct NotchCalendarDayLabel: View {
    let day: Date
    let now: Date
    let text: NotchCalendarStrings

    var body: some View {
        HStack(spacing: 5) {
            if Calendar.current.isDate(day, inSameDayAs: now) {
                Text(text.today).foregroundStyle(.white)
            } else {
                Text(day, format: .dateTime.weekday(.abbreviated))
            }
            Text(day, format: .dateTime.day().month(.abbreviated))
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.white.opacity(0.5))
        .lineLimit(1)
    }
}

private struct NotchCalendarEventRow: View {
    let event: NotchCalendarEvent
    let day: Date
    let now: Date
    let isNext: Bool
    let text: NotchCalendarStrings
    /// Whether the event counts down on its own; nil when it cannot.
    let countdown: Bool?
    let choose: (Bool) -> Void
    /// The side panel's red line, across this event where now falls in it.
    var nowLine = false
    let open: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    private var ongoing: Bool { !event.allDay && event.start <= now && event.end > now }
    private var ended: Bool { event.end <= now }

    var body: some View {
        Button(action: open) { card }
            .buttonStyle(NotchButtonStyle(cornerRadius: 11, lifts: false))
            .help(L10n.shared.language == .ru ? "Открыть событие" : "Open the event")
            .modifier(NotchCountdownChoice(chosen: countdown, text: text, choose: choose))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            if ongoing || isNext {
                Text(ongoing ? text.ongoing : text.next)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ongoing ? .mint : .white.opacity(0.7))
                    .lineLimit(1)
            }
            Text(event.title.isEmpty ? text.untitled : event.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(ended ? 0.65 : 1))
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Group {
                    if event.allDay {
                        Text(text.allDay)
                    } else if Calendar.current.isDate(event.start, inSameDayAs: day)
                                && Calendar.current.isDate(event.end.addingTimeInterval(-1), inSameDayAs: day) {
                        Text(event.start, format: .dateTime.hour().minute())
                            + Text(" · ") + Text(event.end, format: .dateTime.hour().minute())
                    } else {
                        Text(event.start, format: .dateTime.day().month(.abbreviated).hour().minute())
                            + Text(" → ") + Text(event.end, format: .dateTime.day().month(.abbreviated).hour().minute())
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                // The mark of an event chosen to count down on its own.
                if countdown == true {
                    Image(systemName: "timer")
                        .accessibilityLabel(text.countdown)
                }
            }
            .font(.system(size: 11)).monospacedDigit()
            .foregroundStyle(.white.opacity(0.75))
            Text(event.calendar)
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            if !event.location.isEmpty {
                Label(event.location, systemImage: "mappin")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(event.color.color)
                .frame(width: 3)
                .accessibilityHidden(true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(event.color.color.opacity(ongoing ? 0.2 : 0.1))
            // Under the text, where now falls between the start and the end.
            if nowLine {
                GeometryReader { proxy in
                    let share = event.end.timeIntervalSince(event.start) > 0
                        ? now.timeIntervalSince(event.start) / event.end.timeIntervalSince(event.start) : 0
                    EdgeDockNowLine.line
                        .frame(width: proxy.size.width)
                        .position(x: proxy.size.width / 2, y: EdgeDockNowLine.y(share, in: proxy.size.height))
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(.white.opacity(contrast == .increased ? 0.5 : ongoing ? 0.16 : 0.05), lineWidth: 0.75)
        }
        .clipped()
    }
}

/// A timed event yet to start offers its own countdown from its menu, and
/// to VoiceOver as an action, while the countdown for every event is off.
private struct NotchCountdownChoice: ViewModifier {
    let chosen: Bool?
    let text: NotchCalendarStrings
    let choose: (Bool) -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if let chosen {
            let title = chosen ? text.removeCountdown : text.addCountdown
            content
                .contextMenu { Button(title) { choose(!chosen) } }
                .accessibilityAction(named: Text(title)) { choose(!chosen) }
        } else {
            content
        }
    }
}

extension NotchCalendarColor {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}

/// The side calendar's mark of now, as Apple's Calendar draws it: the time
/// in a red pill in the column of times on the left, a dot and a thin red
/// line running right from it across the cards.
struct EdgeDockNowLine: View {
    let now: Date
    /// The column of times on the left.
    static let gutter: CGFloat = 44
    /// Between the column and the cards.
    static let gap: CGFloat = 10
    /// The pill's side padding; the column's times keep it too, so their
    /// digits end in line with the pill's.
    static let pillInset: CGFloat = 5
    static let red = Color(red: 1, green: 0.27, blue: 0.23)

    var body: some View {
        // The line runs straight out of the pill, no dot between.
        HStack(spacing: 0) {
            Self.pill(now).frame(width: Self.gutter, alignment: .trailing)
            Self.line
        }
        .frame(height: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(now, format: .dateTime.hour().minute()))
    }

    static func pill(_ now: Date) -> some View {
        Text(now, format: .dateTime.hour().minute())
            .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
            .foregroundStyle(.white)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, pillInset).padding(.vertical, 2)
            .background(Capsule().fill(red))
    }

    static var line: some View {
        Rectangle().fill(red).frame(height: 1.5)
    }

    /// Where in a card now falls, kept clear of its rounded ends.
    static func y(_ share: Double, in height: CGFloat) -> CGFloat {
        min(height - 9, max(9, height * CGFloat(share)))
    }
}

/// An event's start time beside its card, and, for the event under way, the
/// now pill at the height where now falls in it.
struct EdgeDockTimeGutter: View {
    let event: NotchCalendarEvent
    let now: Date
    let across: Bool
    let text: NotchCalendarStrings
    let faded: Double

    var body: some View {
        GeometryReader { proxy in
            let share = event.end.timeIntervalSince(event.start) > 0
                ? now.timeIntervalSince(event.start) / event.end.timeIntervalSince(event.start) : 0
            let pillY = EdgeDockNowLine.y(share, in: proxy.size.height)
            ZStack(alignment: .topTrailing) {
                // The start, hidden when the pill sits over it.
                Group {
                    if event.allDay {
                        Text(text.allDay).lineLimit(2).multilineTextAlignment(.trailing)
                    } else {
                        Text(event.start, format: .dateTime.hour().minute())
                    }
                }
                .font(.system(size: 10.5, weight: .medium)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.6))
                .opacity(across && pillY < 22 ? 0 : faded)
                .padding(.top, 11)
                .padding(.trailing, EdgeDockNowLine.pillInset)
                .frame(width: EdgeDockNowLine.gutter, alignment: .trailing)
                if across {
                    // The pill, and the line across the gap to the card.
                    HStack(spacing: 0) {
                        EdgeDockNowLine.pill(now).frame(width: EdgeDockNowLine.gutter, alignment: .trailing)
                        EdgeDockNowLine.line.frame(width: EdgeDockNowLine.gap)
                    }
                    .frame(width: EdgeDockNowLine.gutter + EdgeDockNowLine.gap, height: 18)
                    .position(x: (EdgeDockNowLine.gutter + EdgeDockNowLine.gap) / 2, y: pillY)
                }
            }
        }
        .frame(width: EdgeDockNowLine.gutter)
    }
}
