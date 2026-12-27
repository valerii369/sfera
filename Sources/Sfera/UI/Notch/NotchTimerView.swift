// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct NotchTimerView: View {
    let size: CGSize
    @ObservedObject private var service = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchTimerMode) private var mode: NotchTimerMode = .timer
    @AppStorage(DefaultsKey.notchPomodoroFocusMinutes) private var focusMinutes = 25
    @AppStorage(DefaultsKey.notchPomodoroShortBreakMinutes) private var shortBreakMinutes = 5
    @AppStorage(DefaultsKey.notchPomodoroLongBreakMinutes) private var longBreakMinutes = 15
    @AppStorage(DefaultsKey.notchPomodoroLongBreakInterval) private var longBreakInterval = 4
    @AppStorage(DefaultsKey.notchPomodoroTotalSessions) private var totalSessions = 4
    @AppStorage(DefaultsKey.notchTimerMinutes) private var savedMinutes = 15
    @AppStorage(DefaultsKey.notchBreathTriangle) private var triangleRaw = ""
    @AppStorage(DefaultsKey.notchBreathInterval) private var intervalRaw = ""
    @AppStorage(DefaultsKey.notchBreathMinutes) private var breathMinutesSaved = 5
    @AppStorage(DefaultsKey.tasksRingStyle) private var ringStyle = TaskRingStyle.single.rawValue
    /// Which value the large ruler sets in a practice: none, its minutes.
    @State private var rulerField: BreathField? = BreathField.atLaunch
    @Namespace private var modeSelection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchBand) private var band
    private var text: NotchActivityStrings { FeatureStrings.notchActivities(l10n.language) }

    var body: some View {
        Group {
            if service.session.hasSession { activeTimer }
            else { setup }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(.orange)
        // The island's top row holds what used to head the page: the modes
        // and Start while setting up, the phase and the way out once running.
        .notchBand {
            if service.session.hasSession { phaseReading }
            else if band.besideCamera { modeMenu }
            else {
                // A full row keeps the three words where they fit beside Start,
                // and the menu's whole name otherwise: the island's marks
                // after Start give way first.
                ViewThatFits(in: .horizontal) {
                    modePicker
                    modeMenu.fixedSize()
                }
            }
        } trailing: {
            if service.session.hasSession {
                NotchIconButton(symbol: "xmark",
                                title: service.session.completed ? l10n.s.supportIntroDoneButton : l10n.s.mediaCancel,
                                action: service.cancel)
            } else {
                startButton
            }
        }
    }

    /// The ruler's row, whatever the mode: the timer and the Pomodoro's
    /// focus set on the ruler beside their clock, the stopwatch's clock
    /// alone in that row. The Pomodoro adds one quiet line of readouts.
    private var setup: some View {
        let rulerHeight = NotchLayout.timerRulerHeight(mode: mode, height: size.height)
        let locale = Locale(identifier: l10n.language.rawValue)
        return VStack(spacing: NotchLayout.timerRowSpacing) {
            HStack(spacing: 12) {
                switch mode {
                case .timer:
                    NotchTimerRuler(minutes: timerMinutes, label: text.timer, locale: locale)
                        .frame(height: rulerHeight)
                case .pomodoro:
                    NotchTimerRuler(minutes: binding(.focus), label: text.focus, locale: locale)
                        .frame(height: rulerHeight)
                case .stopwatch:
                    Spacer(minLength: 0)
                case .triangle, .interval:
                    if let kind = mode.breathKind {
                        if let field = rulerField, field.belongs(to: kind) {
                            NotchTimerRuler(minutes: fieldBinding(kind, field), label: field.title(l10n.language == .ru),
                                            locale: locale, range: field.range, labelFor: field.tick,
                                            labelEvery: field.labelEvery,
                                            valueText: { field.text(field.value(fromRuler: $0), l10n.language == .ru) })
                                .id(field)
                                .frame(height: rulerHeight)
                        } else {
                            NotchTimerRuler(minutes: breathMinutes(kind), label: kind.title(l10n.language == .ru), locale: locale)
                                .frame(height: rulerHeight)
                        }
                    }
                }
                // Glass build: the digits as tall as the ruler's ticks (38 pt
                // at full height; a thin digit is about 0.72 of the size),
                // like the large digits of Apple's own timer.
                setupReading(size: PanelSurface.usesOwnWindow
                             ? 38 * rulerHeight / NotchLayout.timerRulerHeight / 0.72 * 0.95 : 26)
            }
            .frame(height: rulerHeight)
            if let kind = mode.breathKind {
                breathSettings(kind)
                    .frame(height: NotchLayout.timerSettingsRowHeight)
            }
            if mode == .pomodoro {
                pomodoroSettings
                    .frame(height: NotchLayout.timerSettingsRowHeight)
                    .onAppear {
                        // The sets repeat: the cycle runs to the longest allowed.
                        guard PanelSurface.usesOwnWindow else { return }
                        let longest = NotchPomodoroConfiguration.sessionRange.upperBound
                        if binding(.totalSessions).wrappedValue != longest {
                            binding(.totalSessions).wrappedValue = longest
                        }
                    }
            }
        }
        // A click anywhere but a value hands the ruler back to the whole time.
        .background {
            if rulerField != nil {
                Color.white.opacity(0.001).onTapGesture { rulerField = nil }
            }
        }
        .onChange(of: mode) { _, _ in rulerField = nil }
    }

    /// The clock beside the ruler; while the ruler sets a phase or the
    /// rounds, that value, named above it. A click goes back to minutes.
    @ViewBuilder private func setupReading(size: CGFloat) -> some View {
        if let kind = mode.breathKind, let field = rulerField, field.belongs(to: kind) {
            let ru = l10n.language == .ru
            VStack(alignment: .trailing, spacing: -4) {
                Text(field.title(ru)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                clock(field.text(field.read(breath(kind)), ru), size: size)
            }
            .contentShape(Rectangle())
            .onTapGesture { rulerField = nil }
            .help(ru ? "Нажмите — линейка снова задаёт минуты" : "Click: the ruler sets minutes again")
        } else {
            clock(setupClock, size: size)
        }
    }

    /// A small capsule in the top row, in the ruler's orange.
    private var startButton: some View {
        Button {
            if let kind = mode.breathKind { startBreath(kind) }
            else { service.start(mode: mode, minutes: timerMinutes.wrappedValue) }
        } label: {
            Text(text.start)
                .font(.system(size: NotchTimerSupport.StartButton.labelSize, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, NotchTimerSupport.StartButton.padding)
                .frame(height: NotchLayout.timerStartHeight)
                .foregroundStyle(.orange)
                .background(.orange.opacity(0.18), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: NotchLayout.timerStartHeight / 2))
        .help(mode == .pomodoro ? text.pomodoroHint : text.start)
    }

    /// Beside the camera the three words do not fit, so the modes are a
    /// menu named by the current one.
    private var modeMenu: some View {
        let current = title(for: mode)
        let named = !band.besideCamera
            || NotchTimerSupport.ModePicker.menuNamesFit(NotchTimerMode.allCases.map(title(for:)), in: band.leadingRoom)
        return NotchMenuButton(title: text.timer, items: NotchTimerMode.allCases.map { candidate in
            NotchMenuItem(title: title(for: candidate), checked: candidate == mode) {
                NotchService.shared.selectTimerMode(candidate)
            }
        }) {
            HStack(spacing: NotchTimerSupport.ModePicker.menuSpacing) {
                if named, PanelSurface.usesOwnWindow {
                    // Glass build: the name keeps its 14 pt beside the camera;
                    // a long one is cut short ("Секунд.") instead of shrinking.
                    ViewThatFits(in: .horizontal) {
                        Text(current).fixedSize()
                        Text(Self.abbreviated(current)).fixedSize()
                    }
                    .font(.system(size: NotchTimerSupport.ModePicker.labelSize, weight: .medium))
                    .lineLimit(1)
                } else if named {
                    // Beside a wide camera a long name narrows a little rather
                    // than losing its last letters.
                    Text(current)
                        .font(.system(size: NotchTimerSupport.ModePicker.labelSize, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(NotchTimerSupport.ModePicker.menuMinimumScale)
                } else {
                    // Past the sections button a side can be too narrow for
                    // a long name; the mode's glyph names it instead.
                    Image(systemName: NotchTimerSupport.ModePicker.symbol(for: mode))
                        .font(.system(size: NotchTimerSupport.ModePicker.labelSize, weight: .medium))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, NotchTimerSupport.ModePicker.labelPadding)
            .frame(height: NotchLayout.timerStartHeight)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .help(current)
        .accessibilityValue(current)
    }

    private var setupClock: String {
        switch mode {
        case .timer: return NotchTimerSupport.clockText(Double(timerMinutes.wrappedValue) * 60)
        case .pomodoro: return NotchTimerSupport.clockText(Double(binding(.focus).wrappedValue) * 60)
        case .stopwatch: return NotchTimerSupport.stopwatchText(0)
        case .triangle, .interval:
            guard let kind = mode.breathKind else { return "" }
            let seconds = breath(kind).cycleSeconds ?? breathMinutes(kind).wrappedValue * 60
            return NotchTimerSupport.clockText(Double(seconds))
        }
    }

    /// Three words in a row, the current one underlined in the ruler's
    /// orange: a heading beside Start, not a control with a box of its own.
    /// Each label is as wide as its word, so the three fit beside Start in
    /// every language from the compact preset's width on.
    private var modePicker: some View {
        HStack(spacing: NotchTimerSupport.ModePicker.spacing) {
            ForEach(NotchTimerMode.allCases, id: \.self) { candidate in
                let selected = mode == candidate
                Button { NotchService.shared.selectTimerMode(candidate) } label: {
                    Text(title(for: candidate))
                        .font(.system(size: NotchTimerSupport.ModePicker.labelSize, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(selected ? .white : .white.opacity(0.5))
                        .padding(.horizontal, NotchTimerSupport.ModePicker.labelPadding)
                        .frame(height: NotchTimerSupport.ModePicker.height)
                        .overlay(alignment: .bottom) {
                            if selected {
                                Capsule().fill(.orange).frame(height: 2)
                                    .padding(.horizontal, NotchTimerSupport.ModePicker.labelPadding)
                                    .matchedGeometryEffect(id: "selection", in: modeSelection)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 6, lifts: false))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text.timer)
    }

    private func title(for mode: NotchTimerMode) -> String {
        switch mode {
        case .timer: return text.timer
        case .pomodoro: return text.pomodoro
        case .stopwatch: return text.stopwatch
        case .triangle: return TaskKind.triangle.title(l10n.language == .ru)
        case .interval: return TaskKind.interval.title(l10n.language == .ru)
        }
    }

    /// The primary button and the clock; the phase and the way out are in
    /// the top row.
    @ViewBuilder private var activeTimer: some View {
        if service.breath != nil {
            breathActive
        } else {
            plainActive
        }
    }

    /// A breathing practice: pause on the left, its large ring in the middle,
    /// the phase's seconds inside in the timer's own thin orange.
    private var breathActive: some View {
        let height = NotchLayout.timer(mode: service.session.mode, hasSession: true, height: size.height, breath: true)
        return ZStack {
            // Done, the page keeps its size and its ring, closed.
            if !service.session.completed {
                HStack {
                    roundButton(symbol: service.session.isPaused ? "play.fill" : "pause.fill",
                                title: service.session.isPaused ? text.resume : l10n.s.actionPause,
                                action: service.pauseOrResume)
                    Spacer(minLength: 0)
                }
            }
            if service.session.completed { NotchFinishedRing(side: min(170, height - 16), island: true) }
            else { TaskBreathRing(side: min(170, height - 16), island: true) }
        }
        .frame(height: height)
    }

    private var plainActive: some View {
        HStack(spacing: 16) {
            if !service.session.completed {
                roundButton(symbol: service.session.isPaused ? "play.fill" : "pause.fill",
                            title: service.session.isPaused ? text.resume : l10n.s.actionPause,
                            action: service.pauseOrResume)
            } else if service.session.canStartNext {
                roundButton(symbol: "play.fill", title: text.start + " " + text.phase(service.session.nextPhase),
                            action: service.startNext)
            }
            Spacer(minLength: 0)
            if service.session.isRunning {
                TimelineView(.periodic(from: Date(timeIntervalSinceNow: NotchTimerSupport.tickScheduleOffset(
                    for: service.session, at: service.now)), by: 1)) { _ in reading }
            } else {
                reading
            }
        }
        .frame(height: NotchLayout.timer(mode: service.session.mode, hasSession: true, height: size.height))
    }

    private var phaseTitle: String {
        service.session.cycleFinished ? text.pomodoroFinished
            : service.session.completed ? text.finished : text.phase(service.session.phase)
    }

    /// The phase, and a Pomodoro's place in its cycle, on one line where
    /// they fit and on two short ones where they do not.
    @ViewBuilder private var phaseReading: some View {
        if service.breath != nil, !service.session.completed {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(service.label(l10n.language)).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(1)
                TimelineView(.periodic(from: Date(timeIntervalSinceNow: NotchTimerSupport.tickScheduleOffset(
                    for: service.session, at: service.now)), by: 1)) { _ in
                    Text(NotchTimerSupport.clockText(for: service.session, at: service.now))
                        .font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(.orange)
                }
            }
            .fixedSize()
        } else {
            plainPhaseReading
        }
    }

    private var plainPhaseReading: some View {
        let title = phaseTitle
        let session = service.session
        let setSize = max(1, session.configuration.longBreakInterval)
        // Glass build: the place in the current set ("2 of 4"); the sets repeat.
        let progress: String? = session.mode != .pomodoro ? nil
            : PanelSurface.usesOwnWindow
            ? String(format: text.sessionProgress, (max(1, session.sessionNumber) - 1) % setSize + 1, setSize)
            : String(format: text.sessionProgress, session.sessionNumber, session.configuration.totalSessions)
        // Glass build: the same 14 pt as the mode's name while setting up,
        // so the top row keeps one size from setup to the running timer.
        let large = PanelSurface.usesOwnWindow
        let phase = Text(title).font(.system(size: large ? 14 : 13, weight: .semibold)).foregroundStyle(.orange)
        let shortPhase = Text(Self.abbreviated(title)).font(.system(size: large ? 14 : 13, weight: .semibold))
            .foregroundStyle(.orange)
        let place = progress.map { Text($0).font(.system(size: large ? 13 : 12)).monospacedDigit().foregroundStyle(.secondary) }
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                phase
                place
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 0) {
                phase
                place
            }
            .fixedSize()
            // Too narrow even so (a long word beside the camera): cut short.
            VStack(alignment: .leading, spacing: 0) {
                shortPhase
                place
            }
            .lineLimit(1)
        }
        .help([title, progress].compactMap { $0 }.joined(separator: ", "))
        .accessibilityElement(children: .combine)
    }

    /// A long single word cut to six letters and a period ("Секунд."), kept
    /// whole when short or of several words.
    static func abbreviated(_ title: String) -> String {
        guard !title.contains(" "), title.count > 7 else { return title }
        return String(title.prefix(6)) + "."
    }

    private var reading: some View {
        let value = NotchTimerSupport.clockText(for: service.session, at: service.now)
        // Glass build: as large as while setting up (as tall as the ruler's
        // ticks); 62 ran past the island's edge.
        return clock(value, size: PanelSurface.usesOwnWindow ? 38 / 0.72 * 0.95 : 62)
            .modifier(NotchRollingDigits(value: value, countsDown: !service.session.countsUp))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(phaseTitle)
            .accessibilityValue(value)
    }

    /// The breaks and the sessions as readouts in the ruler's own language:
    /// the name small and dim, the value in orange, the usual values behind
    /// a native menu. They spread across a wide island and run sideways past
    /// a narrow one.
    private var pomodoroSettings: some View {
        // Glass build, the classic Pomodoro: one "Sessions" readout, the
        // sessions before each long break; the sets repeat until stopped.
        let readouts = NotchPomodoroOption.allCases.filter {
            $0 != .focus && !(PanelSurface.usesOwnWindow && $0 == .totalSessions)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(readouts) { readout($0).frame(maxWidth: .infinity, alignment: .leading) }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(readouts) { readout($0) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func readout(_ option: NotchPomodoroOption) -> some View {
        let merged = PanelSurface.usesOwnWindow && option == .longBreakInterval
        let value = merged ? sessionsBinding : binding(option)
        let title = merged ? sessionsHelp : title(option)
        let label = PanelSurface.usesOwnWindow ? shortTitle(option) : title
        let current = value.wrappedValue
        return NotchMenuButton(title: title, items: option.range.map { choice in
            NotchMenuItem(title: display(option, choice), checked: choice == current) { value.wrappedValue = choice }
        }, cornerRadius: PanelSurface.usesOwnWindow ? 10 : 6) {
            let large = PanelSurface.usesOwnWindow
            VStack(alignment: .leading, spacing: large ? 2 : 1) {
                Text(label)
                    .font(.system(size: large ? 10.5 : 9.5, weight: .medium)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.tail)
                HStack(spacing: large ? 4 : 3) {
                    Text(display(option, current))
                        .font(.system(size: large ? 16 : 12, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
                    Image(systemName: "chevron.down").font(.system(size: large ? 9 : 7, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, large ? 8 : 4)
            .frame(height: NotchLayout.timerSettingsRowHeight)
            .contentShape(RoundedRectangle(cornerRadius: large ? 10 : 6, style: .continuous))
        }
        .help(title)
        .accessibilityValue(display(option, current))
    }

    // MARK: Breathing in the island

    private func breath(_ kind: TaskKind) -> TaskBreath {
        let raw = kind == .triangle ? triangleRaw : intervalRaw
        if let data = raw.data(using: .utf8), let saved = try? JSONDecoder().decode(TaskBreath.self, from: data),
           saved.kind == kind { return saved }
        return TaskBreath(kind: kind)
    }

    private func editBreath(_ kind: TaskKind, _ change: (inout TaskBreath) -> Void) {
        var value = breath(kind)
        change(&value)
        guard let data = try? JSONEncoder().encode(value), let raw = String(data: data, encoding: .utf8) else { return }
        if kind == .triangle { triangleRaw = raw } else { intervalRaw = raw }
    }

    /// The ruler's minutes; set by rounds, the rounds' whole time, rounded
    /// up. Moving the ruler goes back to minutes.
    private func breathMinutes(_ kind: TaskKind) -> Binding<Int> {
        Binding(get: {
            if let seconds = breath(kind).cycleSeconds { return NotchTimerSupport.timerMinutes((seconds + 59) / 60) }
            return NotchTimerSupport.timerMinutes(breathMinutesSaved)
        }, set: { value in
            let value = NotchTimerSupport.timerMinutes(value)
            if let seconds = breath(kind).cycleSeconds {
                guard value != NotchTimerSupport.timerMinutes((seconds + 59) / 60) else { return }
                editBreath(kind) { $0.cycles = nil }
            }
            breathMinutesSaved = value
        })
    }

    private func startBreath(_ kind: TaskKind) {
        rulerField = nil
        let value = breath(kind)
        let title = kind.title(l10n.language == .ru)
        if let seconds = value.cycleSeconds {
            service.startTask(id: UUID(), title: title, seconds: seconds, breath: value)
        } else {
            service.startTask(id: UUID(), title: title, minutes: breathMinutes(kind).wrappedValue, breath: value)
        }
    }

    /// The phases' seconds, the ring's look and the rounds, as the
    /// Pomodoro's readouts: name small and dim, value in orange.
    private func breathSettings(_ kind: TaskKind) -> some View {
        let ru = l10n.language == .ru
        let value = breath(kind)
        let fields: [BreathField] = kind == .triangle ? [.inhale, .hold, .exhale] : [.work, .rest]
        var items: [BreathReadout] = fields.map { field in
            BreathReadout(label: field.title(ru), value: field.text(field.read(value), ru), field: field, items: [],
                          step: { steps in editBreath(kind) { field.write(&$0, field.step(field.read($0), by: steps)) } })
        }
        let style = TaskRingStyle(rawValue: ringStyle) ?? .single
        let styles = TaskRingStyle.allCases
        items.append(BreathReadout(label: ru ? "Вид" : "Look", value: style.short(ru), field: nil, items: styles.map { candidate in
            NotchMenuItem(title: candidate.title(ru), checked: candidate == style, symbol: candidate.symbol) {
                ringStyle = candidate.rawValue
                rulerField = nil
            }
        }, step: { steps in
            let index = styles.firstIndex(of: TaskRingStyle(rawValue: ringStyle) ?? .single) ?? 0
            ringStyle = styles[min(styles.count - 1, max(0, index + steps))].rawValue
        }))
        items.append(BreathReadout(label: BreathField.cycles.title(ru), value: value.cycles.map { "× \($0)" } ?? "—",
                                   field: .cycles, items: [],
                                   step: { steps in
                                       let next = (breath(kind).cycles ?? 0) + steps
                                       editBreath(kind) { $0.cycles = next > 0 ? min($0.maxCycles, next) : nil }
                                       // No rounds left: the ruler is the minutes' again.
                                       if next <= 0, rulerField == .cycles { rulerField = nil }
                                   }))
        return ViewThatFits(in: .horizontal) {
            // Even columns: each readout starts an equal share along, whole.
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { i in
                    breathReadout(items[i], kind: kind).fixedSize()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(items.indices, id: \.self) { i in breathReadout(items[i], kind: kind) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// The ruler takes this value; again, back to minutes. Rounds not set
    /// yet start from as many as fit the minutes chosen.
    private func pick(_ field: BreathField, _ kind: TaskKind) {
        if rulerField == field { rulerField = nil; return }
        if field == .cycles, breath(kind).cycles == nil {
            let round = max(1, breath(kind).roundSeconds)
            let rounds = max(1, min(breath(kind).maxCycles, Int((Double(breathMinutes(kind).wrappedValue * 60) / Double(round)).rounded())))
            editBreath(kind) { $0.cycles = rounds }
        }
        rulerField = field
    }

    private func fieldBinding(_ kind: TaskKind, _ field: BreathField) -> Binding<Int> {
        Binding(get: { field.ruler(from: field.read(breath(kind))) },
                set: { value in editBreath(kind) { field.write(&$0, field.value(fromRuler: value)) } })
    }

    @ViewBuilder private func breathReadout(_ readout: BreathReadout, kind: TaskKind) -> some View {
        if let field = readout.field {
            // A value the ruler sets: a click hands it the ruler, lit softly
            // as any chosen option; the wheel still steps it.
            let on = rulerField == field
            let large = PanelSurface.usesOwnWindow
            Button { pick(field, kind) } label: {
                VStack(alignment: .leading, spacing: large ? 2 : 1) {
                    Text(readout.label)
                        .font(.system(size: large ? 10.5 : 9.5, weight: .medium)).foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(readout.value)
                        .font(.system(size: large ? 16 : 12, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
                        .lineLimit(1)
                }
                .padding(.horizontal, large ? 8 : 4)
                .frame(height: NotchLayout.timerSettingsRowHeight)
                // Only the chosen one is lit, by a soft fill without a rim.
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: large ? 10 : 6, style: .continuous).fill(Color.white.opacity(0.12))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: large ? 10 : 6, style: .continuous))
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: large ? 10 : 6, lifts: false))
            .scrollSteps(readout.step)
            .help(l10n.language == .ru ? "\(readout.label): нажмите — задаётся линейкой; колёсико тоже листает"
                                       : "\(readout.label): click to set it on the ruler; the wheel steps it too")
            .accessibilityValue(readout.value)
            .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            menuReadout(readout)
        }
    }

    private func menuReadout(_ readout: BreathReadout) -> some View {
        let large = PanelSurface.usesOwnWindow
        let label = readout.label, value = readout.value
        return NotchMenuButton(title: label, items: readout.items, cornerRadius: large ? 10 : 6) {
            VStack(alignment: .leading, spacing: large ? 2 : 1) {
                Text(label)
                    .font(.system(size: large ? 10.5 : 9.5, weight: .medium)).foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: large ? 4 : 3) {
                    Text(value)
                        .font(.system(size: large ? 16 : 12, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: large ? 9 : 7, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, large ? 8 : 4)
            .frame(height: NotchLayout.timerSettingsRowHeight)
            .contentShape(RoundedRectangle(cornerRadius: large ? 10 : 6, style: .continuous))
        }
        .scrollSteps(readout.step)
        .help(l10n.language == .ru ? "\(label): меню или колёсико" : "\(label): menu or scroll")
        .accessibilityValue(value)
    }

    private var timerMinutes: Binding<Int> {
        Binding(get: { NotchTimerSupport.timerMinutes(savedMinutes) },
                set: { savedMinutes = NotchTimerSupport.timerMinutes($0) })
    }

    private func binding(_ option: NotchPomodoroOption) -> Binding<Int> {
        let stored: Binding<Int>
        switch option {
        case .focus: stored = $focusMinutes
        case .shortBreak: stored = $shortBreakMinutes
        case .longBreak: stored = $longBreakMinutes
        case .longBreakInterval: stored = $longBreakInterval
        case .totalSessions: stored = $totalSessions
        }
        let range = option.range
        return Binding(get: { min(range.upperBound, max(range.lowerBound, stored.wrappedValue)) },
                       set: { stored.wrappedValue = min(range.upperBound, max(range.lowerBound, $0)) })
    }

    /// The glass build's one sessions readout: its name, and the whole
    /// meaning in the tooltip.
    private func shortTitle(_ option: NotchPomodoroOption) -> String {
        guard option == .longBreakInterval else { return title(option) }
        switch l10n.language {
        case .ru: return "Сеансы"
        case .uk: return "Сеанси"
        default: return "Sessions"
        }
    }

    private var sessionsHelp: String {
        switch l10n.language {
        case .ru: return "Сеансов до длинного перерыва, потом всё повторяется"
        case .uk: return "Сеансів до довгої перерви, потім усе повторюється"
        default: return "Sessions before each long break, then it all repeats"
        }
    }

    /// The sessions before a long break. The cycle itself runs to the
    /// longest the app allows, so the sets repeat until the user stops.
    private var sessionsBinding: Binding<Int> {
        let total = binding(.totalSessions)
        let interval = binding(.longBreakInterval)
        return Binding(get: { interval.wrappedValue },
                       set: { interval.wrappedValue = $0
                              total.wrappedValue = NotchPomodoroConfiguration.sessionRange.upperBound })
    }

    private func title(_ option: NotchPomodoroOption) -> String {
        switch option {
        case .focus: return text.focus
        case .shortBreak: return text.shortBreak
        case .longBreak: return text.longBreak
        case .longBreakInterval: return text.longBreakInterval
        case .totalSessions: return text.totalSessions
        }
    }

    private func display(_ option: NotchPomodoroOption, _ value: Int) -> String {
        option.isDuration
            ? NotchTimerSupport.compactText(Double(value) * 60, locale: Locale(identifier: l10n.language.rawValue))
            : String(value)
    }

    private func clock(_ value: String, size: CGFloat) -> some View {
        Text(value)
            .font(.system(size: size, weight: .thin)).monospacedDigit()
            .foregroundStyle(.orange)
            .lineLimit(1).minimumScaleFactor(0.5)
    }

    private func roundButton(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 52, height: 52)
                .background(Color.orange.opacity(0.28), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 26))
        .accessibilityLabel(title)
        .help(title)
    }
}

/// One of the practice's readouts in the island: its name, its value, the
/// menu's few choices and a step for the wheel.
private struct BreathReadout {
    let label: String
    let value: String
    /// A value the ruler sets; none, a menu (the ring's look).
    let field: BreathField?
    let items: [NotchMenuItem]
    let step: (Int) -> Void
}

/// A practice's value the large ruler can set: a phase in seconds, or the
/// rounds. Practice and rest move by five seconds, the rest by one.
enum BreathField: String, Hashable {
    case inhale, hold, exhale, work, rest, cycles

    /// `--ruler-field hold`: the ruler on that value at launch, for screenshots.
    static let atLaunch: BreathField? = {
        guard let flag = CommandLine.arguments.firstIndex(of: "--ruler-field"),
              let raw = CommandLine.arguments.dropFirst(flag + 1).first else { return nil }
        return BreathField(rawValue: raw)
    }()

    func belongs(to kind: TaskKind) -> Bool {
        switch self {
        case .inhale, .hold, .exhale: return kind == .triangle
        case .work, .rest: return kind == .interval
        case .cycles: return true
        }
    }

    func title(_ ru: Bool) -> String {
        switch self {
        case .inhale: return ru ? "Вдох" : "In"
        case .hold: return ru ? "Задержка" : "Hold"
        case .exhale: return ru ? "Выдох" : "Out"
        case .work: return ru ? "Практика" : "Practice"
        case .rest: return ru ? "Перерыв" : "Rest"
        case .cycles: return ru ? "Циклы" : "Rounds"
        }
    }

    /// Seconds (or rounds) per tick of the ruler.
    private var unit: Int { self == .work || self == .rest ? 5 : 1 }

    /// The ruler's range, in ticks.
    var range: ClosedRange<Int> {
        switch self {
        case .inhale, .exhale: return 1...60
        case .hold: return 0...180
        case .work: return 3...360
        case .rest: return 1...120
        case .cycles: return 1...50
        }
    }

    /// A label every half minute for practice and rest, every five otherwise.
    var labelEvery: Int { self == .work || self == .rest ? 6 : 5 }

    func ruler(from value: Int) -> Int { min(range.upperBound, max(range.lowerBound, value / unit)) }
    func value(fromRuler tick: Int) -> Int { tick * unit }

    var tick: (Int) -> String {
        let unit = self.unit
        return { tick in
            let value = tick * unit
            if self == .cycles { return "\(value)" }
            return value >= 60 ? TaskBreath.clock(value) : "\(value)"
        }
    }

    func read(_ breath: TaskBreath) -> Int {
        switch self {
        case .inhale: return breath.inhale
        case .hold: return breath.hold
        case .exhale: return breath.exhale
        case .work: return breath.work
        case .rest: return breath.rest
        case .cycles: return breath.cycles ?? 0
        }
    }

    func write(_ breath: inout TaskBreath, _ value: Int) {
        switch self {
        case .inhale: breath.inhale = value
        case .hold: breath.hold = value
        case .exhale: breath.exhale = value
        case .work: breath.work = value
        case .rest: breath.rest = value
        case .cycles: breath.cycles = value > 0 ? min(value, breath.maxCycles) : nil
        }
        // Longer phases can leave too many rounds for three hours.
        if let cycles = breath.cycles, cycles > breath.maxCycles { breath.cycles = breath.maxCycles }
    }

    /// The wheel's step: one tick.
    func step(_ current: Int, by steps: Int) -> Int {
        value(fromRuler: min(range.upperBound, max(range.lowerBound, ruler(from: current) + steps)))
    }

    func text(_ value: Int, _ ru: Bool) -> String {
        self == .cycles ? (value > 0 ? "× \(value)" : "—") : TaskBreath.seconds(value, ru)
    }
}
