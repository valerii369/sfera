// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The state's colours: moonlight below the heart, the heart's own green at
/// it, the sun's gold above.
enum StateStyle {
    static let below = Color(red: 0.45, green: 0.60, blue: 1.0)
    static let heart = Color(red: 0.25, green: 0.86, blue: 0.50)
    static let above = Color(red: 1.0, green: 0.82, blue: 0.38)

    static func color(_ level: Int) -> Color { color(Double(StateScale.clamped(level))) }

    /// Between two levels too, as the sun is dragged: green only right at the heart.
    static func color(_ value: Double) -> Color {
        let heart = Double(StateScale.heart)
        if value == heart { return self.heart }
        if value < heart {
            let t = max(0, min(1, value / 3))
            return Color(red: 0.56 - 0.11 * t, green: 0.44 + 0.18 * t, blue: 1.0)
        }
        let t = max(0, min(1, (value - 5) / 5))
        return Color(red: 1, green: 0.75 + 0.10 * t, blue: 0.56 - 0.20 * t)
    }

    /// The level an average burns at: the heart's green is only for one right
    /// at it; near it the fire is blue or gold.
    static func burning(_ average: Double) -> Double {
        let shown = (average * 10).rounded() / 10, heart = Double(StateScale.heart)
        return shown == heart ? heart : shown < heart ? min(shown, heart - 0.8) : max(shown, heart + 0.8)
    }

    static func color(_ side: StateScale.Side) -> Color {
        switch side {
        case .below: return below
        case .heart: return heart
        case .above: return above
        }
    }

    static func every(_ minutes: Int, _ ru: Bool) -> String {
        if minutes == 60 { return ru ? "Каждый час" : "Every hour" }
        if minutes % 30 == 0, minutes > 60 {
            let text = minutes % 60 == 0 ? "\(minutes / 60)" : number(Double(minutes) / 60, ru)
            return ru ? "Раз в \(text) часа" : "Every \(text) hours"
        }
        return ru ? "Раз в \(minutes) мин" : "Every \(minutes) min"
    }

    static func text(_ date: Date, _ format: String, _ ru: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: ru ? "ru_RU" : "en_US")
        f.setLocalizedDateFormatFromTemplate(format)
        return f.string(from: date)
    }

    /// «Декабрь 2026», without the «г.» a Russian year brings along.
    static func month(_ date: Date, _ ru: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: ru ? "ru_RU" : "en_US")
        f.dateFormat = "LLLL yyyy"
        return f.string(from: date).capitalized(with: f.locale)
    }

    static func marks(_ count: Int, _ ru: Bool) -> String {
        guard ru else { return count == 1 ? "1 mark" : "\(count) marks" }
        let tens = count % 100, ones = count % 10
        let word = (11...14).contains(tens) || ones == 0 || ones > 4 ? "отметок" : ones == 1 ? "отметка" : "отметки"
        return "\(count) \(word)"
    }

    /// "1 ч", "1,5 ч", "45 мин": for a small button.
    static func short(_ minutes: Int, _ ru: Bool) -> String {
        if minutes < 60 || minutes % 30 != 0 { return "\(minutes) " + (ru ? "мин" : "min") }
        return (minutes % 60 == 0 ? "\(minutes / 60)" : number(Double(minutes) / 60, ru)) + (ru ? " ч" : " h")
    }

    static func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    static func window(_ schedule: StateSchedule, _ ru: Bool) -> String {
        schedule.allDay ? (ru ? "весь день" : "all day") : clock(schedule.from) + "–" + clock(schedule.to)
    }

    static func number(_ value: Double, _ ru: Bool) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: ru ? "ru_RU" : "en_US")))
    }
}

// MARK: - The scene

/// The scale down the right side: a tap on a number marks it. The numbers
/// swell where one's state is, as it is dragged past them too.
private struct StateRuler: View, Animatable {
    /// Where the light stands; none, all are alike.
    var value: Double
    let shows: Bool
    var small = false
    var enabled = true
    let y: (Double) -> CGFloat
    let step: CGFloat
    @Binding var hovered: Int?
    let pick: (Int) -> Void
    static let width: CGFloat = 76

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    private static let largest: CGFloat = 34
    private var rest: CGFloat { small ? 16 : 18 }

    /// 1 right at the light, next to nothing two levels away.
    private func near(_ level: Int) -> CGFloat {
        guard shows else { return 0 }
        let away = Double(level) - value
        return CGFloat(exp(-away * away / 0.42))
    }

    var body: some View {
        let ru = L10n.shared.language == .ru
        ZStack {
            ForEach(StateScale.levels, id: \.self) { level in
                let near = near(level), over: CGFloat = level == hovered && near < 0.5 ? 1 : 0
                let size = rest + (Self.largest - (small ? 4 : 0) - rest) * near + 5 * over
                Button { pick(level) } label: {
                    HStack(spacing: 7) {
                        Capsule().fill(.white.opacity(0.42 + 0.55 * max(near, over * 0.6)))
                            .frame(width: 7 + 9 * max(near, over * 0.6), height: 1.5 + 0.7 * near)
                            .frame(width: 16, alignment: .trailing)
                            // The week's last day stands where they would be.
                            .opacity(enabled ? 1 : 0)
                        Group {
                            if level == StateScale.heart {
                                ZStack {
                                    Image(systemName: "heart.fill").font(.system(size: 40)).foregroundStyle(StateStyle.heart)
                                    Text("4").font(.system(size: 21, weight: .semibold)).foregroundStyle(.black.opacity(0.75)).offset(y: -1)
                                }
                                .scaleEffect(size * 1.28 / 40)
                            } else {
                                // Drawn at its largest and scaled, so it grows smoothly.
                                Text("\(level)").font(.system(size: Self.largest, weight: near > 0.5 ? .semibold : .medium)).monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.80 + 0.20 * max(near, over)))
                                    .shadow(color: .black.opacity(0.45), radius: 3)
                                    .fixedSize()
                                    .scaleEffect(size / Self.largest)
                            }
                        }
                        .frame(width: 38, height: step)
                    }
                    .padding(.trailing, 8)
                    .frame(width: Self.width, height: step, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    guard enabled else { return }
                    if inside { hovered = level } else if hovered == level { hovered = nil }
                }
                .accessibilityLabel("\(level), " + StateScale.name(level, ru))
                .position(x: Self.width / 2, y: y(Double(level)))
                .zIndex(Double(near))
            }
        }
        .frame(width: Self.width)
        .animation(.easeOut(duration: 0.15), value: hovered)
        .allowsHitTesting(enabled)
    }
}

/// The scene's edge: barely there, so the scene and not its frame is seen.
private struct StateRim: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .clipShape(shape)
            .overlay {
                shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.035), location: 0), .init(color: .clear, location: 0.14)],
                                          startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom),
                                   lineWidth: 0.8)
                    .allowsHitTesting(false)
            }
    }
}

private extension GlassTransparency {
    /// How much of the glass shows through a scene's darkness.
    var clear: Double {
        switch self {
        case .low: return 0.30
        case .medium: return 0.52
        case .high: return 0.72
        }
    }
}

/// Where things stand in a scene of this size.
private struct StatePlan {
    let look: StateLook, size: CGSize, small: Bool
    var top: CGFloat { small ? 32 : 44 }
    var bottom: CGFloat { look == .flame ? (small ? 38 : 112) : top }
    var unit: CGFloat { (size.height - top - bottom) / 10 }
    var x: CGFloat { size.width * (small ? 0.40 : look == .flame ? 0.42 : 0.57) }
    var sun: CGFloat { small ? 29 : 36 }
    /// Below the level 0, what the fire stands on.
    var foot: CGFloat { size.height - bottom + 9 }
    func y(_ level: Double) -> CGFloat { size.height - bottom - unit * CGFloat(level) }
    func flame(_ level: Double) -> CGFloat { max(15, foot - y(level)) }
}

/// The picture and what moves with it: drawn anew for every step of an
/// animation, so the number never leaves its sun or its fire.
private struct StateStage: View, Animatable {
    let plan: StatePlan
    var value: Double
    var presence: Double
    let known: Bool
    /// The day's path behind the sun, or the day's small fires.
    var path: [CGPoint] = []
    var fires: [SIMD4<Float>] = []
    var broad: CGFloat = 20
    let clear: Double
    let animate: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(value, presence) }
        set { (value, presence) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let heart = plan.y(Double(StateScale.heart))
        ZStack {
            if plan.look == .horizon {
                StateCanvas(moment: StateMoment(value: value, x: plan.x, heart: heart, unit: plan.unit, radius: plan.sun, presence: presence, clear: clear),
                            animate: animate)
                if !path.isEmpty {
                    StatePath(points: path + [CGPoint(x: plan.x - plan.sun * 1.04, y: plan.y(value))])
                        .stroke(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.75)], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                        .shadow(color: .black.opacity(0.35), radius: 2)
                }
                mark(plan.small ? 28 : 36, .black.opacity(0.72)).position(x: plan.x, y: plan.y(value))
            } else {
                let tall = plan.flame(value), inside = min(1, max(0, (value - 2.35) / 0.45))
                StateCanvas(moment: StateMoment(look: .flame, value: value, x: plan.x, heart: heart, unit: plan.unit, presence: presence,
                                                fires: [SIMD4(Float(plan.x), Float(plan.foot), Float(tall), Float(value))] + fires,
                                                clear: clear, broad: broad), animate: animate)
                // In the fire's heart; over it while it is too small to hold a number.
                mark(plan.small ? 30 : 38, .black.opacity(0.70)).opacity(inside)
                    .position(x: plan.x, y: plan.foot - min(tall * 0.19, 48))
                mark(plan.small ? 30 : 38, .white.opacity(0.92)).opacity(1 - inside)
                    .position(x: plan.x, y: plan.foot - tall - 27)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private func mark(_ size: CGFloat, _ color: Color) -> some View {
        if known {
            Text("\(Int(value.rounded()))").font(.system(size: size, weight: .medium)).monospacedDigit().foregroundStyle(color)
        } else {
            Image(systemName: "chevron.up.chevron.down").font(.system(size: size * 0.55, weight: .semibold)).foregroundStyle(color)
        }
    }
}

/// One's state over the heart's line, as a sun or as a fire: dragged up and
/// down, or sent to a number by a tap on it. With it, the day's marks.
struct StateScene: View {
    var look = StateLook.horizon
    /// The mark that says how one is now; none yet, or too old.
    let level: Int?
    /// The day's marks, oldest first, and which of them is the current one.
    var marks: [StateEntry] = []
    var current: UUID?
    var small = false
    var animate = true
    @Binding var hovered: Int?
    /// While dragged: where it is now.
    @Binding var drag: Double?
    @Binding var selected: UUID?
    let pick: (Int) -> Void
    @State private var start: Double?
    @AppStorage(DefaultsKey.glassTransparency) private var transparency = GlassTransparency.medium.rawValue

    private var value: Double? { drag ?? level.map(Double.init) }
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        GeometryReader { g in
            let plan = StatePlan(look: look, size: g.size, small: small)
            let shown = value ?? Double(StateScale.heart), known = value != nil
            let path = look == .horizon ? Self.thinned(marks.filter { $0.id != current }) : []
            let spots = spots(path, plan), hours = StateHours(marks, width: g.size.width)
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            ZStack {
                StateStage(plan: plan, value: shown, presence: known ? 1 : 0.55, known: known, path: spots,
                           fires: look == .flame && !small ? hours.fires(foot: g.size.height - 30) : [],
                           broad: hours.slot * 0.56,
                           clear: (GlassTransparency(rawValue: transparency) ?? .medium).clear, animate: animate)
                    .animation(drag == nil ? .spring(response: 0.7, dampingFraction: 0.82) : nil, value: shown)
                    .animation(.easeOut(duration: 0.4), value: known)
                if look == .horizon { dots(path, spots, g.size.height) } else if !small { strip(hours, g.size.height) }
                if let hovered, drag == nil, hovered != level { ghost(hovered, plan) }
                StateRuler(value: shown, shows: known, small: small, y: plan.y, step: plan.unit, hovered: $hovered) { level in
                    selected = nil
                    pick(level)
                }
                .animation(drag == nil ? .spring(response: 0.45, dampingFraction: 0.78) : nil, value: shown)
                .animation(.easeOut(duration: 0.25), value: known)
                .position(x: g.size.width - StateRuler.width / 2, y: g.size.height / 2)
            }
            .frame(width: g.size.width, height: g.size.height)
            .contentShape(shape)
            .gesture(DragGesture(minimumDistance: 3).onChanged { move in
                if start == nil {
                    start = level.map(Double.init) ?? Double(StateScale.heart)
                    selected = nil
                    hovered = nil
                }
                let before = drag.map { Int($0.rounded()) } ?? level
                let now = StateScale.dragged(from: start ?? 4, by: -Double(move.translation.height / plan.unit))
                drag = now
                if Int(now.rounded()) != before {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }.onEnded { _ in
                let landed = drag.map { Int($0.rounded()) }
                start = nil
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { drag = nil }
                // Brought back where it was, nothing was meant.
                if let landed, landed != level { pick(landed) }
            })
            .modifier(StateRim())
        }
    }

    /// Where a tap on the number under the pointer would send it.
    @ViewBuilder private func ghost(_ level: Int, _ plan: StatePlan) -> some View {
        let color = Color.white.opacity(0.75), dash = StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [3, 4])
        Group {
            if look == .horizon {
                Circle().strokeBorder(color, style: dash).frame(width: plan.sun * 2)
            } else {
                Path { p in
                    p.move(to: .zero)
                    p.addLine(to: CGPoint(x: 64, y: 0))
                }
                .stroke(color, style: dash).frame(width: 64, height: 1)
            }
        }
        .position(x: plan.x, y: plan.y(Double(level)))
        .allowsHitTesting(false)
    }

    private func words(_ entry: StateEntry) -> String {
        entry.date.formatted(date: .omitted, time: .shortened) + " · \(entry.level) · " + StateScale.name(entry.level, ru)
    }

    /// The hour's average, then its last few marks.
    private func told(_ entries: [StateEntry]) -> String {
        guard entries.count > 1, let average = StateShares.average(entries.map(\.level)) else { return entries.map(words).joined() }
        return ([(ru ? "в среднем " : "average ") + StateStyle.number(average, ru) + " · " + StateStyle.marks(entries.count, ru)]
                + entries.suffix(6).map(words)).joined(separator: "\n")
    }

    private func time(_ entry: StateEntry) -> some View {
        Text(entry.date.formatted(date: .omitted, time: .shortened)).font(.system(size: 11)).monospacedDigit()
            .foregroundStyle(.white.opacity(0.6)).fixedSize()
    }

    // MARK: The sun's path

    /// Marked every minute, the path would be all dots: then one an hour, at
    /// its average. The journal has them all.
    private static func thinned(_ marks: [StateEntry]) -> [StateEntry] {
        guard marks.count > 24 else { return marks }
        return Dictionary(grouping: marks) { Calendar.current.component(.hour, from: $0.date) }.values.compactMap { hour in
            guard let last = hour.last, let average = StateShares.average(hour.map(\.level)) else { return nil }
            return StateEntry(id: last.id, date: last.date, level: Int(average.rounded()))
        }
        .sorted { $0.date < $1.date }
    }

    /// Across by time, from the left to a little before the sun.
    private func spots(_ path: [StateEntry], _ plan: StatePlan) -> [CGPoint] {
        let left: CGFloat = 26, right = plan.x - 46
        guard let first = path.first?.date, let last = path.last?.date else { return [] }
        let span = last.timeIntervalSince(first)
        return path.map { entry in
            let share = span > 0 ? entry.date.timeIntervalSince(first) / span : 0.5
            return CGPoint(x: left + (right - left) * CGFloat(share), y: plan.y(Double(entry.level)))
        }
    }

    @ViewBuilder private func dots(_ path: [StateEntry], _ spots: [CGPoint], _ height: CGFloat) -> some View {
        ForEach(Array(path.enumerated()), id: \.element.id) { index, entry in
            let on = entry.id == selected, tint = StateStyle.color(entry.level)
            Button { selected = on ? nil : entry.id } label: {
                Circle().fill(RadialGradient(colors: [.white, tint], center: .center, startRadius: 0, endRadius: on ? 6 : 4))
                    .frame(width: on ? 11 : 7, height: on ? 11 : 7)
                    .overlay(Circle().strokeBorder(.white, lineWidth: on ? 1.5 : 0))
                    .shadow(color: tint, radius: on ? 6 : 3.5)
                    .opacity(on ? 1 : 0.6 + 0.4 * Double(index + 1) / Double(path.count))
                    .frame(width: 20, height: 20).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(words(entry))
            .position(spots[index])
        }
        ForEach(labels(spots), id: \.self) { index in
            time(path[index]).position(x: max(28, spots[index].x), y: height - 14).allowsHitTesting(false)
        }
    }

    /// The marks whose time is written: as many as fit side by side.
    private func labels(_ spots: [CGPoint]) -> [Int] {
        var taken: [Int] = []
        for index in spots.indices where taken.last.map({ spots[index].x - spots[$0].x >= 56 }) ?? true { taken.append(index) }
        return taken
    }

    // MARK: The day's small fires

    @ViewBuilder private func strip(_ hours: StateHours, _ height: CGFloat) -> some View {
        ForEach(Array(hours.range), id: \.self) { hour in
            let entries = hours.entries[hour] ?? [], x = hours.x(hour)
            if entries.isEmpty {
                Circle().fill(.white.opacity(0.16)).frame(width: 2.5, height: 2.5).position(x: x, y: height - 32)
            } else {
                let on = entries.contains { $0.id == selected }
                Button { selected = hours.after(selected, in: hour) } label: {
                    Capsule().fill(.white.opacity(on ? 0.9 : 0)).frame(width: 10, height: 2)
                        .frame(width: hours.slot, height: 54, alignment: .bottom).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(told(entries))
                .position(x: x, y: height - 51)
            }
            if (hour - hours.range.lowerBound) % 3 == 0 {
                Text("\(hour)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                    .position(x: x, y: height - 13)
            }
        }
    }
}

/// The day's marks hour by hour: nine to nine, wider if there are any outside.
private struct StateHours {
    let range: ClosedRange<Int>
    let entries: [Int: [StateEntry]]
    let slot: CGFloat
    private static let side: CGFloat = 10

    init(_ marks: [StateEntry], width: CGFloat) {
        entries = Dictionary(grouping: marks) { Calendar.current.component(.hour, from: $0.date) }
        range = min(9, entries.keys.min() ?? 9)...max(21, entries.keys.max() ?? 21)
        slot = (width - Self.side * 2) / CGFloat(range.count)
    }

    func x(_ hour: Int) -> CGFloat { Self.side + slot * (CGFloat(hour - range.lowerBound) + 0.5) }

    /// One fire an hour, as high as the hour's average.
    func fires(foot: CGFloat) -> [SIMD4<Float>] {
        range.compactMap { hour in
            StateShares.average((entries[hour] ?? []).map(\.level)).map {
                SIMD4(Float(x(hour)), Float(foot), 8 + Float($0) * 3.2, Float(StateStyle.burning($0)))
            }
        }
    }

    /// Tapped again, the hour's earlier mark, and after the first none.
    func after(_ selected: UUID?, in hour: Int) -> UUID? {
        guard let marks = entries[hour] else { return nil }
        guard let index = marks.firstIndex(where: { $0.id == selected }) else { return marks.last?.id }
        return index > 0 ? marks[index - 1].id : nil
    }
}

/// A soft line through the marks, level at each of them.
private struct StatePath: Shape {
    var points: [CGPoint]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: first)
        for (a, b) in zip(points, points.dropFirst()) {
            let middle = (a.x + b.x) / 2
            p.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
        }
        return p
    }
}

/// How much of the past the page shows.
enum StateSpan: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }

    static var current: StateSpan {
        UserDefaults.standard.string(forKey: DefaultsKey.stateTab).flatMap(StateSpan.init) ?? .day
    }

    func title(_ ru: Bool) -> String {
        switch self {
        case .day: return ru ? "День" : "Day"
        case .week: return ru ? "Неделя" : "Week"
        case .month: return ru ? "Месяц" : "Month"
        }
    }

    var symbol: String {
        switch self {
        case .day: return "sun.max"
        case .week: return "7.square"
        case .month: return "calendar"
        }
    }
}

/// Days side by side over the same line, a week or a whole month: each
/// day's average a small sun, with a faint line from its lowest mark to its
/// highest; or a fire.
struct StateDaysScene: View {
    var look = StateLook.horizon
    let days: [StateDay]
    var animate = true
    /// The day under the pointer.
    @Binding var pointed: Date?
    var open: (StateDay) -> Void = { _ in }
    @AppStorage(DefaultsKey.glassTransparency) private var transparency = GlassTransparency.medium.rawValue
    private var ru: Bool { L10n.shared.language == .ru }
    private var many: Bool { days.count > 7 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, pad: CGFloat = 44, foot: CGFloat = many ? 46 : look == .flame ? 60 : 52
            let step = (h - pad - foot) / 10
            let y = { (l: Double) -> CGFloat in h - foot - step * CGFloat(l) }
            let left: CGFloat = 8, wide = (w - left - 50) / CGFloat(max(1, days.count))
            let x = { (i: Int) -> CGFloat in left + wide * (CGFloat(i) + 0.5) }
            let last = days.lastIndex { $0.average != nil }
            ZStack {
                StateCanvas(moment: moment(last, x: x, y: y, step: step, wide: wide), animate: animate)
                if look == .horizon {
                    StatePath(points: days.enumerated().compactMap { i, day in day.average.map { CGPoint(x: x(i), y: y($0)) } })
                        .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                }
                ForEach(Array(days.enumerated()), id: \.element.id) { i, day in
                    let today = Calendar.current.isDateInToday(day.day), on = day.day == pointed
                    if on {
                        RoundedRectangle(cornerRadius: min(10, wide / 2), style: .continuous).fill(.white.opacity(0.09))
                            .frame(width: wide, height: h - 12).position(x: x(i), y: h / 2)
                    }
                    if let average = day.average { mark(day, average, last: i == last, on: on, x: x(i), y: y) }
                    label(day.day, today: today, on: on).position(x: x(i), y: h - (many ? 15 : 20))
                    // The whole column answers to the pointer.
                    Button { if day.average != nil { open(day) } } label: {
                        Color.clear.frame(width: wide, height: h).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // Before it is placed: a placed view takes the whole scene.
                    .onHover { inside in
                        if inside { pointed = day.day } else if pointed == day.day { pointed = nil }
                    }
                    .accessibilityLabel(StateStyle.text(day.day, "d MMMM", ru) + (day.average.map { ", " + StateStyle.number($0, ru) } ?? ""))
                    .position(x: x(i), y: h / 2)
                }
                StateRuler(value: 4, shows: false, enabled: false, y: y, step: step, hovered: .constant(nil)) { _ in }
                    .position(x: w - StateRuler.width / 2, y: h / 2)
            }
            .frame(width: w, height: h)
            .modifier(StateRim())
        }
    }

    @ViewBuilder private func mark(_ day: StateDay, _ average: Double, last: Bool, on: Bool, x: CGFloat, y: (Double) -> CGFloat) -> some View {
        if look == .horizon {
            let low = y(Double(day.levels.min() ?? 0)), high = y(Double(day.levels.max() ?? 0))
            Capsule().fill(.white.opacity(on ? 0.45 : 0.22)).frame(width: many ? 2 : 3, height: max(3, low - high))
                .position(x: x, y: (low + high) / 2)
            StateDaySun(average: average, last: last, many: many, on: on, ru: ru).position(x: x, y: y(average))
        } else if !many || on {
            Text(StateStyle.number(average, ru)).font(.system(size: last || on ? 15 : 12.5, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.white.opacity(last || on ? 1 : 0.8)).shadow(color: .black.opacity(0.5), radius: 3).fixedSize()
                .position(x: x, y: y(average) - 14)
        }
    }

    @ViewBuilder private func label(_ day: Date, today: Bool, on: Bool) -> some View {
        VStack(spacing: 0) {
            if !many { Text(StateStyle.text(day, "EEE", ru)) }
            Text("\(Calendar.current.component(.day, from: day))")
        }
        .font(.system(size: 11, weight: today ? .bold : .regular)).monospacedDigit()
        .foregroundStyle(.white.opacity(today || on ? 1 : many && day > Date() ? 0.3 : 0.6))
        .fixedSize()
    }

    private func moment(_ last: Int?, x: (Int) -> CGFloat, y: (Double) -> CGFloat, step: CGFloat, wide: CGFloat) -> StateMoment {
        var moment = StateMoment(look: look, value: last.flatMap { days[$0].average } ?? Double(StateScale.heart), x: x(last ?? days.count - 1),
                                 heart: y(Double(StateScale.heart)), unit: step, radius: 0,
                                 clear: (GlassTransparency(rawValue: transparency) ?? .medium).clear, broad: wide * (many ? 0.40 : 0.42))
        if look == .flame {
            moment.fires = days.enumerated().compactMap { i, day in
                day.average.map { SIMD4(Float(x(i)), Float(y(0)) + 8, max(12, Float(step) * Float($0) + 8), Float(StateStyle.burning($0))) }
            }
        }
        return moment
    }
}

private struct StateDaySun: View {
    let average: Double, last: Bool, many: Bool, on: Bool, ru: Bool
    var body: some View {
        // An average is the heart's green when it reads as 4.
        let shown = (average * 10).rounded() / 10, tint = StateStyle.color(shown)
        let numbered = !many || on, size: CGFloat = numbered ? (last || on ? 38 : 31) : last ? 16 : 12
        Circle().fill(RadialGradient(colors: [.white, tint], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 1, endRadius: size * 0.7))
            .frame(width: size, height: size)
            .overlay {
                if numbered {
                    Text(StateStyle.number(average, ru)).font(.system(size: last || on ? 14 : 12, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(.black.opacity(0.75)).fixedSize()
                }
            }
            .shadow(color: tint.opacity(last || on ? 0.9 : 0.5), radius: last || on ? 10 : 5)
            .zIndex(on ? 1 : 0)
    }
}

/// A week or a month with its line below: how many marks were above the
/// heart, at it and below it, or the day under the pointer; for a month,
/// also which one, and the way to those before it.
private struct StateDaysView: View {
    let span: StateSpan
    let look: StateLook
    let log: StateLog
    let now: Date
    let animate: Bool
    /// Months back from this one.
    let back: Int
    @State private var pointed: Date?
    /// The day whose journal is open.
    @State private var opened: Date?
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        let shown = Calendar.current.date(byAdding: .month, value: -back, to: now) ?? now
        let days = span == .month ? log.month(shown) : log.week(now)
        VStack(spacing: 10) {
            if let opened {
                let marks = log.on(opened)
                StateJournal(marks: marks) { StateStore.shared.remove($0) }
                StateJournalLine(title: StateStyle.text(opened, "EE d MMMM", ru), marks: marks) { self.opened = nil }
            } else {
                scene(days)
            }
        }
        .animation(.easeOut(duration: 0.18), value: opened)
        .onChange(of: back) { _, _ in
            pointed = nil
            opened = nil
        }
    }

    @ViewBuilder private func scene(_ days: [StateDay]) -> some View {
        StateDaysScene(look: look, days: days, animate: animate, pointed: $pointed) { day in
            pointed = nil
            opened = day.day
        }
        HStack(spacing: 8) {
            if let day = days.first(where: { $0.day == pointed }) {
                Text(StateStyle.text(day.day, span == .month ? "EEEE d MMMM" : "EE d MMMM", ru)).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 4)
                if let average = day.average {
                    StateAverage(label: StateStyle.marks(day.levels.count, ru), value: average)
                } else {
                    Text(ru ? "нет отметок" : "no marks").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                }
            } else {
                shares(days)
                Spacer(minLength: 4)
                if let average = StateShares.average(of: days) {
                    StateAverage(label: span == .month ? (ru ? "среднее месяца" : "month average") : (ru ? "среднее недели" : "week average"),
                                 value: average)
                }
            }
        }
        .lineLimit(1)
        .frame(height: 28)
    }

    /// How many marks were above the heart, at it and below it: a sign and a
    /// number each, the words under the pointer.
    @ViewBuilder private func shares(_ days: [StateDay]) -> some View {
        let shares = StateShares(days.flatMap(\.levels))
        if shares.total == 0 {
            Text(span == .month ? (ru ? "В этом месяце нет отметок" : "No marks in this month")
                                : (ru ? "За неделю пока без отметок" : "No marks this week yet"))
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
        } else {
            HStack(spacing: 14) {
                ForEach([StateScale.Side.above, .heart, .below], id: \.self) { side in
                    HStack(spacing: 5) {
                        Image(systemName: side == .above ? "arrow.up.heart.fill" : side == .heart ? "heart.fill" : "arrow.down.heart.fill")
                            .font(.system(size: 15))
                        Text("\(shares.count(side))").font(.system(size: 16, weight: .semibold)).monospacedDigit()
                    }
                    .foregroundStyle(StateStyle.color(side))
                    .fixedSize()
                    .contentShape(Rectangle())
                    .help(StateScale.sideName(side, ru).capitalizedFirst + ": " + StateStyle.marks(shares.count(side), ru))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(StateScale.sideName(side, ru) + ", " + StateStyle.marks(shares.count(side), ru))
                }
            }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// An average told the same way everywhere: its name, small, then the
/// number in its own colour.
private struct StateAverage: View {
    let label: String
    let value: Double
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(label).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
            Text(StateStyle.number(value, L10n.shared.language == .ru)).font(.system(size: 21, weight: .semibold)).monospacedDigit()
                .foregroundStyle(StateStyle.color((value * 10).rounded() / 10))
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// «‹ Декабрь 2026 ›» at the top of a month.
private struct StateMonths: View {
    @Binding var back: Int
    let now: Date
    let first: Date?
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        let shown = Calendar.current.date(byAdding: .month, value: -back, to: now) ?? now
        let earlier = Calendar.current.compare(shown, to: first ?? now, toGranularity: .month) == .orderedDescending
        HStack(spacing: 6) {
            arrow("chevron.left", ru ? "Месяц раньше" : "A month earlier", earlier) { back += 1 }
            // As wide as the longest month, so the arrow stays under the pointer.
            Text(StateStyle.month(shown, ru)).font(.system(size: 14, weight: .semibold)).monospacedDigit().frame(width: 128)
            arrow("chevron.right", ru ? "Месяц позже" : "A month later", back > 0) { back -= 1 }
        }
    }

    private func arrow(_ symbol: String, _ help: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.8))
                .frame(width: 26, height: 26).modifier(StateGlass(shape: Circle())).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .opacity(on ? 1 : 0.35)
        .help(help)
    }
}

// MARK: - Page

/// The side panel's state page: the scene, one line on where one is, and
/// one on when the next question comes.
struct EdgeDockStateView: View {
    var preview = false
    var openSettings: () -> Void = {}
    @ObservedObject private var store = StateStore.shared
    @AppStorage(DefaultsKey.stateAsk) private var asks = false
    @AppStorage(DefaultsKey.stateAskEvery) private var every = StateSchedule.standard.every
    @AppStorage(DefaultsKey.stateAskFrom) private var from = StateSchedule.standard.from
    @AppStorage(DefaultsKey.stateAskTo) private var to = StateSchedule.standard.to
    @AppStorage(DefaultsKey.stateTab) private var tab = StateSpan.day.rawValue
    @AppStorage(DefaultsKey.stateLook) private var lookRaw = StateLook.standard.rawValue
    @State private var hovered: Int?
    @State private var drag: Double?
    @State private var selected: UUID?
    @State private var journal = false
    /// Months back from this one, in the month.
    @State private var back = 0

    private var ru: Bool { L10n.shared.language == .ru }
    private var schedule: StateSchedule { StateSchedule(every: every, from: from, to: to) }
    private var span: StateSpan { StateSpan(rawValue: tab) ?? .day }
    private var look: StateLook { StateLook(rawValue: lookRaw) ?? .standard }

    var body: some View {
        let current = store.current
        VStack(spacing: 10) {
            header
            Group {
                if span == .day {
                    VStack(spacing: 10) {
                        if journal {
                            StateJournal(marks: store.today.reversed()) { store.remove($0) }
                            StateJournalLine(title: ru ? "Журнал дня" : "The day's journal", marks: store.today) { journal = false }
                        } else {
                            StateScene(look: look, level: current?.level, marks: store.today.reversed(), current: current?.id,
                                       animate: !preview, hovered: $hovered, drag: $drag, selected: $selected) { store.set($0) }
                            dayLine(current).frame(height: 28)
                        }
                    }
                    .animation(.easeOut(duration: 0.18), value: journal)
                } else {
                    StateDaysView(span: span, look: look, log: store.log, now: store.now, animate: !preview, back: back).id(span)
                }
            }
            .frame(maxHeight: .infinity)
            .transition(.opacity)
            askLine
        }
        .padding(.horizontal, 4)
        .onChange(of: asks) { _, _ in StateAskService.shared.check() }
        .onChange(of: every) { _, _ in StateAskService.shared.check() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(ru ? "Состояние" : "State").font(.system(size: 15, weight: .bold))
            Spacer(minLength: 4)
            StateTabs(span: Binding { span } set: { next in
                selected = nil
                journal = false
                back = 0
                tab = next.rawValue
            }, ru: ru)
            NotchMenuButton(title: ru ? "Вид и опрос" : "Look and questions", items: menu, cornerRadius: 15) {
                Image(systemName: "gearshape").font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
                    .frame(width: 30, height: 30)
                    .modifier(StateGlass(shape: Circle()))
                    .contentShape(Circle())
            }
            .help(ru ? "Вид и опрос" : "Look and questions")
        }
        .frame(height: 30)
        .overlay {
            if span == .month { StateMonths(back: $back, now: store.now, first: store.log.entries.first?.date).transition(.opacity) }
        }
    }

    /// Where one is, or the mark looked at, and the day's average. Marks are
    /// taken away in the journal.
    private func dayLine(_ current: StateEntry?) -> some View {
        let looked = selected.flatMap { id in store.today.first { $0.id == id } }
        let aimed = drag.map { Int($0.rounded()) } ?? hovered
        return HStack(alignment: .center, spacing: 8) {
            if let level = aimed ?? looked?.level ?? current?.level {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(StateScale.name(level, ru)).font(.system(size: 18, weight: .semibold)).foregroundStyle(StateStyle.color(level))
                        .minimumScaleFactor(0.75)
                    if aimed == nil, let looked {
                        Text(looked.date.formatted(date: .omitted, time: .shortened)).font(.system(size: 12)).monospacedDigit()
                            .foregroundStyle(.white.opacity(0.6)).fixedSize()
                    }
                }
            } else {
                Text(ru ? "Как вы сейчас?" : "How are you now?").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            }
            Spacer(minLength: 4)
            if let average = StateShares.average(store.today.map(\.level)) {
                StateAverage(label: ru ? "среднее дня" : "day average", value: average)
                StateJournalButton(on: false) { journal = true }
            } else if aimed == nil {
                Text(ru ? "потяните вверх или вниз" : "drag up or down").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55))
            }
        }
        .lineLimit(1)
    }

    /// The questions: when the next one comes, how often, and the switch.
    private var askLine: some View {
        HStack(spacing: 10) {
            Image(systemName: asks ? "bell.fill" : "bell").font(.system(size: 13, weight: .medium))
                .foregroundStyle(asks ? StateStyle.heart : .white.opacity(0.6))
                .frame(width: 30, height: 30)
                .background(Circle().fill(asks ? StateStyle.heart.opacity(0.17) : .white.opacity(0.07)))
            VStack(alignment: .leading, spacing: 1) {
                Text(ru ? "Спрашивать меня" : "Ask me").font(.system(size: 12.5, weight: .semibold))
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(askText(context.date)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.55))
                }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            NotchMenuButton(title: ru ? "Как часто" : "How often", items: intervals, cornerRadius: 12) {
                HStack(spacing: 4) {
                    Text(StateStyle.short(every, ru)).font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.6)
                }
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 9).frame(height: 24)
                .modifier(StateGlass(shape: Capsule()))
                .contentShape(Capsule())
            }
            .help(StateStyle.every(every, ru) + ", " + StateStyle.window(schedule, ru))
            .opacity(asks ? 1 : 0.45)
            Toggle(ru ? "Спрашивать меня" : "Ask me", isOn: $asks).labelsHidden()
                .toggleStyle(PanelSwitchStyle(onColor: StateStyle.heart))
                .help(ru ? "Спрашивать меня о состоянии" : "Ask me how I am")
        }
        .padding(.leading, 9).padding(.trailing, 15)
        .frame(height: 50)
        // Round to its ends, as the switch above and the panel around it.
        .modifier(StateGlass(shape: Capsule()))
        .animation(.easeOut(duration: 0.2), value: asks)
    }

    private func askText(_ now: Date) -> String {
        guard asks, let next = StateAskService.next(now) else { return StateStyle.window(schedule, ru) }
        let time = next.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDate(next, inSameDayAs: now) ? (ru ? "спрошу в " : "next at ") + time
            : (ru ? "спрошу завтра в " : "tomorrow at ") + time
    }

    private var intervals: [NotchMenuItem] {
        var choices = StateSchedule.everyChoices
        if !choices.contains(every) { choices = (choices + [every]).sorted() }
        return choices.map { minutes in
            NotchMenuItem(title: StateStyle.every(minutes, ru), checked: minutes == every) { every = minutes }
        }
    }

    private var menu: [NotchMenuItem] {
        var items = StateLook.allCases.map { choice in
            NotchMenuItem(title: (ru ? "Вид: " : "Look: ") + choice.title(ru), checked: choice == look) { lookRaw = choice.rawValue }
        }
        items.append(.separator)
        items.append(NotchMenuItem(title: ru ? "Время и звук опроса…" : "Hours and sound…", symbol: "slider.horizontal.3") {
            openSettings()
        })
        return items
    }
}

// MARK: - Journal

/// Every mark of a day as it was made, newest first, hour by hour with the
/// hour's average; any of them can be taken away.
private struct StateJournal: View {
    /// Oldest first.
    let marks: [StateEntry]
    let remove: (UUID) -> Void
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        let hours = Dictionary(grouping: marks) { Calendar.current.component(.hour, from: $0.date) }
        ScrollView {
            LazyVStack(spacing: 5) {
                ForEach(hours.keys.sorted(by: >), id: \.self) { hour in
                    let entries = hours[hour] ?? []
                    HStack(spacing: 6) {
                        Text(String(format: "%02d:00", hour))
                        Spacer(minLength: 4)
                        if entries.count > 1, let average = StateShares.average(entries.map(\.level)) {
                            Text(StateStyle.marks(entries.count, ru) + (ru ? " · в среднем " : " · average ") + StateStyle.number(average, ru))
                        }
                    }
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                    .padding(.horizontal, 6).padding(.top, 7)
                    ForEach(entries.reversed()) { row($0) }
                }
                if marks.isEmpty {
                    Text(ru ? "Отметок нет" : "No marks").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)).padding(.top, 40)
                }
            }
            .padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 26)
        }
        .scrollIndicators(.hidden)
        // Fades at the bottom instead of being cut.
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.22))
        .modifier(StateRim())
    }

    private func row(_ entry: StateEntry) -> some View {
        HStack(spacing: 10) {
            Circle().fill(StateStyle.color(entry.level)).frame(width: 8, height: 8).shadow(color: StateStyle.color(entry.level).opacity(0.7), radius: 3)
            Text(entry.date.formatted(date: .omitted, time: .shortened)).font(.system(size: 12.5)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.65)).frame(minWidth: 38, alignment: .leading)
            Text(StateScale.name(entry.level, ru)).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
            Spacer(minLength: 4)
            Text("\(entry.level)").font(.system(size: 16, weight: .semibold)).monospacedDigit().foregroundStyle(StateStyle.color(entry.level))
            Button { remove(entry.id) } label: {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white.opacity(0.45))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(ru ? "Убрать эту отметку" : "Remove this mark")
        }
        .padding(.leading, 11).padding(.trailing, 5).frame(height: 34)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Under an open journal: whose it is, its average, and the way back.
private struct StateJournalLine: View {
    let title: String
    let marks: [StateEntry]
    let close: () -> Void
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 16, weight: .semibold))
            Spacer(minLength: 4)
            if let average = StateShares.average(marks.map(\.level)) {
                Text(StateStyle.marks(marks.count, ru)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                Text(StateStyle.number(average, ru)).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(StateStyle.color((average * 10).rounded() / 10))
            }
            StateJournalButton(on: true, action: close)
        }
        .lineLimit(1)
        .frame(height: 28)
    }
}

private struct StateJournalButton: View {
    let on: Bool
    let action: () -> Void
    var body: some View {
        let ru = L10n.shared.language == .ru
        Button(action: action) {
            Image(systemName: "list.bullet").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(on ? 1 : 0.7))
                .frame(width: 24, height: 24)
                .background(Circle().fill(.white.opacity(on ? 0.14 : 0)))
                .modifier(StateGlass(shape: Circle()))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(on ? (ru ? "Закрыть журнал" : "Close the journal") : (ru ? "Журнал отметок" : "Journal of marks"))
    }
}

/// A quiet piece of glass for the page's controls: a thin fill, its edge lit
/// from above.
private struct StateGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    func body(content: Content) -> some View {
        content
            .background(shape.fill(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom),
                                        lineWidth: 0.8).allowsHitTesting(false))
    }
}

/// Day, week, month: one glass capsule of three signs. The chosen one opens
/// to its name, the others tell theirs under the pointer; opening and
/// folding, the capsule itself keeps its width.
private struct StateTabs: View {
    @Binding var span: StateSpan
    let ru: Bool
    @Namespace private var glass
    @State private var over: StateSpan?
    private static let height: CGFloat = 24, folded: CGFloat = 34

    var body: some View {
        let open: CGFloat = ru ? 90 : 80
        HStack(spacing: 0) {
            ForEach(StateSpan.allCases) { item in
                let on = item == span
                Button { span = item } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.symbol).font(.system(size: 12, weight: on ? .semibold : .medium))
                        if on {
                            Text(item.title(ru)).font(.system(size: 12, weight: .semibold)).fixedSize()
                                .transition(.opacity)
                        }
                    }
                    .foregroundStyle(.white.opacity(on ? 1 : over == item ? 0.9 : 0.6))
                    .frame(width: on ? open : Self.folded, height: Self.height)
                    .clipped()
                    .background {
                        if on {
                            Capsule().fill(.white.opacity(0.16))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.8))
                                .matchedGeometryEffect(id: "chosen", in: glass)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { over = item } else if over == item { over = nil }
                }
                .help(item.title(ru))
                .accessibilityLabel(item.title(ru))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .modifier(StateGlass(shape: Capsule()))
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: span)
    }
}

// MARK: - Button

/// Around the heart in the panel: how high one's state is, as a ring in its
/// colour, and the number itself at the corner.
struct EdgeDockStateRing: View {
    @ObservedObject private var store = StateStore.shared

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            if let level = store.current?.level {
                let tint = StateStyle.color(level)
                Circle()
                    .trim(from: 0, to: max(0.02, Double(level) / 10))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1.5)
                    .shadow(color: tint.opacity(0.35), radius: 3)
                Text("\(level)")
                    .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(width: 17, height: 17)
                    .background(Circle().fill(Color(red: 30 / 255, green: 29 / 255, blue: 33 / 255)))
                    .overlay(Circle().strokeBorder(tint, lineWidth: 1))
                    .offset(x: 2, y: 2)
            }
        }
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: store.current?.level)
        .allowsHitTesting(false)
    }
}
