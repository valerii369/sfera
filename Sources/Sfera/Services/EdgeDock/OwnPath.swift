// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import SwiftUI

extension Int {
    /// “34 days”, as each language says it.
    func inDays(_ ru: Bool) -> String { ru ? "\(self) \(IdeaStore.ruPlural(self, "день", "дня", "дней"))" : "\(self) \(self == 1 ? "day" : "days")" }
}

// MARK: - The glass

/// Under all of the finished mandala: the very glass of the columns beside
/// it, matte or glossy as chosen for them all, and as dark as under the steps.
struct OwnGlass: View {
    /// How far it goes past what stands on it.
    static let over: CGFloat = 12

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        shape.fill(.black.opacity(0.3))
            .background(SelfWorkColumnShape(leftFlat: false, rightFlat: false))
            .contentShape(shape)
            // A click beside the points never closes self-work.
            .onTapGesture { OwnMandalaStore.shared.timing = nil; OwnMandalaStore.shared.told = nil }
    }
}

/// Under every card that comes out over the avatar: matte glass, as behind the
/// choices in Focus, whatever the glass of the page is, for what lies under a
/// card is not to be read through it.
struct OwnPlate: View {
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            matte(shape)
            // Light enough for the glass to be seen, even enough to read on.
            shape.fill(Color(white: 0.17).opacity(0.5))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 24, y: 11)
    }

    @ViewBuilder private func matte(_ shape: RoundedRectangle) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            Color.clear.glassEffect(.regular, in: shape).environment(\.appearsActive, true).materialActiveAppearance(.active)
        } else {
            shape.fill(.ultraThinMaterial)
        }
#else
        shape.fill(.ultraThinMaterial)
#endif
    }
}

/// The one switch of the avatar: the same everywhere on it.
struct OwnSwitch: View {
    struct Part { let title: String, on: Bool, help: String, action: () -> Void }
    let parts: [Part]
    /// A lesser choice beside the main one: no glass, no light.
    var plain = false
    /// Each at least so wide, where it stands on its own as a menu.
    var least: CGFloat?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                Button(action: part.action) {
                    Text(part.title).font(.system(size: plain ? 12 : 12.5, weight: plain ? .medium : .semibold)).foregroundStyle(.white.opacity(part.on ? 1 : 0.55)).lineLimit(1).fixedSize()
                        .padding(.horizontal, plain ? 12 : 18).frame(minWidth: least).frame(height: (plain ? OwnSize.button : OwnSize.bar) - 6)
                        .overlay(alignment: .leading) {
                            // A light by the one chosen.
                            if part.on, !plain { Circle().fill(SelfWorkStyle.green).frame(width: 5, height: 5).shadow(color: SelfWorkStyle.green, radius: 4).shadow(color: SelfWorkStyle.green.opacity(0.7), radius: 8).padding(.leading, least == nil ? 8 : 16) }
                        }
                        .background {
                            if part.on, plain { Capsule().fill(.white.opacity(0.16)) } else if part.on {
                                // Its glass is lit from within.
                                Capsule().fill(.white.opacity(0.17))
                                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9))
                                    .shadow(color: .white.opacity(0.28), radius: 7)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).help(part.help).accessibilityAddTraits(part.on ? .isSelected : [])
            }
        }
        .padding(3)
        .background {
            if plain { Capsule().fill(.white.opacity(0.06)).overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.75)) } else { AlertCardBackground(shape: RoundedRectangle(cornerRadius: OwnSize.bar / 2, style: .circular), soft: true) }
        }
        .fixedSize()
    }
}

// MARK: - The way over the wheel

/// Where the points of the way stand along its line: by their days, but
/// never so near that their words would meet.
struct OwnTrack {
    let way: OwnWay
    let width: CGFloat
    static let apart: CGFloat = 86

    private var stops: [CGFloat] {
        let n = way.count, gap = min(Self.apart, width / CGFloat(n - 1)), total = CGFloat(way.total)
        var x = (0..<n).map { width * CGFloat(OwnWay.days(way.date(0), way.date($0))) / total }
        for i in 1..<n { x[i] = max(x[i], x[i - 1] + gap) }
        x[n - 1] = width
        for i in stride(from: n - 2, through: 0, by: -1) { x[i] = min(x[i], x[i + 1] - gap) }
        x[0] = 0
        return x
    }

    func x(_ index: Int) -> CGFloat { stops[min(max(0, index), way.last)] }

    /// A day's place, between the points as they stand.
    func x(day: Int) -> CGFloat {
        let at = (0..<way.count).map { OwnWay.days(way.date(0), way.date($0)) }, x = stops
        for i in 1..<way.count where day <= at[i] {
            return x[i - 1] + (x[i] - x[i - 1]) * CGFloat(day - at[i - 1]) / CGFloat(max(1, at[i] - at[i - 1]))
        }
        return width
    }
}

/// How many days are left and how much time has gone, and between them the
/// line of the way, filling day by day.
struct OwnWayBar: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let way: OwnWay
    let today: Date
    let width: CGFloat
    let ru: Bool

    static let height: CGFloat = 82
    private static let line: CGFloat = 30
    private var wide: Bool { width >= 900 }
    private var side: CGFloat { Self.side(width) }
    static func side(_ width: CGFloat) -> CGFloat { width >= 900 ? 196 : 84 }
    /// The line's left end, and its length.
    static func line(_ width: CGFloat) -> (left: CGFloat, width: CGFloat) {
        let edge = side(width) + 44
        return (edge, max(120, width - edge * 2))
    }

    static func day(_ date: Date, year: Bool = false, _ ru: Bool) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: ru ? "ru_RU" : "en_US")
        format.dateFormat = ru ? (year ? "d MMMM yyyy" : "d MMMM") : (year ? "MMMM d, yyyy" : "MMMM d")
        return format.string(from: date)
    }

    static func term(_ way: OwnWay, _ index: Int, _ ru: Bool) -> String {
        if index == 0 { return ru ? "Старт" : "Start" }
        if index == way.last { return ru ? "Финал" : "Finish" }
        if let n = way.months(index) { return ru ? "\(n) \(IdeaStore.ruPlural(n, "месяц", "месяца", "месяцев"))" : "\(n) \(n == 1 ? "month" : "months")" }
        let n = OwnWay.days(way.date(0), way.date(index))
        return ru ? "\(n) \(IdeaStore.ruPlural(n, "день", "дня", "дней"))" : "\(n) \(n == 1 ? "day" : "days")"
    }

    var body: some View {
        let line = Self.line(width), track = OwnTrack(way: way, width: line.width), passed = way.passed(today), left = way.left(today)
        ZStack(alignment: .topLeading) {
            // Beside the points: self-work stays open.
            Rectangle().fill(.white.opacity(0.001)).onTapGesture { store.timing = nil }
            number("\(left)", wide ? (ru ? IdeaStore.ruPlural(left, "день", "дня", "дней") : left == 1 ? "day" : "days") : ru ? "дн." : "d",
                   ru ? "осталось до \(Self.day(way.date(way.last), year: true, ru))" : "left till \(Self.day(way.date(way.last), year: true, ru))", short: ru ? "осталось" : "left")
                .frame(width: side, alignment: .leading)
            number("\(passed * 100 / way.total)", "%", ru ? "времени прошло" : "of the time gone", short: ru ? "времени" : "of time", trailing: true)
                .frame(width: side, alignment: .trailing).offset(x: width - side)
            Capsule().fill(.white.opacity(0.11)).frame(width: line.width, height: 5).offset(x: line.left, y: Self.line - 2.5).allowsHitTesting(false)
            Capsule().fill(LinearGradient(colors: [SelfWorkStyle.green.opacity(0.55), SelfWorkStyle.green], startPoint: .leading, endPoint: .trailing))
                .frame(width: track.x(day: passed), height: 5).offset(x: line.left, y: Self.line - 2.5).allowsHitTesting(false)
            ForEach(0..<way.last, id: \.self) { index in
                if way.between(index) != nil, track.x(index + 1) - track.x(index) >= 88 {
                    plus(index).position(x: line.left + (track.x(index) + track.x(index + 1)) / 2, y: Self.line)
                }
            }
            ForEach(0..<way.count, id: \.self) { index in
                stop(index).position(x: line.left + track.x(index), y: Self.line + 21)
            }
            if passed > 0, passed < way.total {
                Circle().fill(.white).frame(width: 11, height: 11)
                    .shadow(color: SelfWorkStyle.green, radius: 6)
                    .position(x: line.left + track.x(day: passed), y: Self.line)
                    // The + it may pass over stays pressed through it.
                    .allowsHitTesting(false)
                    .accessibilityLabel(ru ? "Сегодня, \(Self.day(today, ru))" : "Today, \(Self.day(today, ru))")
            }
        }
        .frame(width: width, height: Self.height)
        .animation(.easeInOut(duration: 0.25), value: way)
        .animation(.easeOut(duration: 0.18), value: store.aim)
    }

    private func number(_ value: String, _ unit: String, _ under: String, short: String, trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).font(.system(size: wide ? 30 : 21, weight: .medium)).monospacedDigit()
                Text(unit).font(.system(size: wide ? 15 : 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
            Text(wide ? under : short).font(.system(size: wide ? 12.5 : 11)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
        }
        .padding(.top, 6)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(value) \(unit) \(under)")
    }

    private func stop(_ index: Int) -> some View {
        let on = store.aim == index, past = way.date(index) <= today, size: CGFloat = 38
        let term = Self.term(way, index, ru), day = Self.day(way.date(index), ru)
        return VStack(spacing: 5) {
            Text(way.letter(index)).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(past && !on ? SelfWorkStyle.green : .white.opacity(on ? 1 : 0.65))
                .frame(width: size, height: size)
                .background(Circle().fill(Color(white: on ? 0.27 : 0.1)))
                .overlay(Circle().strokeBorder(past ? SelfWorkStyle.green.opacity(0.8) : .white.opacity(on ? 0.5 : 0.18), lineWidth: 1))
            VStack(spacing: 1) {
                Text(term).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(on ? 1 : 0.6))
                Text(day).font(.system(size: 11)).foregroundStyle(.white.opacity(on ? 0.6 : 0.42))
            }
            .lineLimit(1).fixedSize()
        }
        .frame(width: OwnTrack.apart - 4, height: 80, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { store.press(stop: index) }
        .help(index == 0 ? (ru ? "Что уже есть" : "What is there already") : !on ? (ru ? "Каким всё станет к этому дню" : "How it all is to be by this day")
              : ru ? "Нажмите ещё раз, чтобы сменить срок" : "Press again to change the day")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(way.letter(index)), \(term), \(day)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { store.press(stop: index) }
    }

    private func plus(_ index: Int) -> some View {
        Button { store.addStop(after: index) } label: {
            Image(systemName: "plus").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                .frame(width: 22, height: 22).background(Circle().fill(Color(white: 0.1)))
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
                .contentShape(Circle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .help(ru ? "Добавить точку между \(way.letter(index)) и \(way.letter(index + 1))" : "Add a point between \(way.letter(index)) and \(way.letter(index + 1))")
    }
}

/// Under a point of the way: the day it is to be there by.
struct OwnTerm: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let way: OwnWay
    let index: Int
    let ru: Bool
    static let width: CGFloat = 344

    private var final: Bool { index == way.last }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous), now = way.months(index)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(final ? (ru ? "Финал" : "Finish") : ru ? "Точка \(way.letter(index))" : "Point \(way.letter(index))").font(.system(size: 15, weight: .bold))
                Spacer()
                Text(OwnWayBar.day(way.date(index), year: true, ru)).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6))
            }
            if !final {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? "Через сколько месяцев от старта" : "Months from the start").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                        ForEach(1...12, id: \.self) { n in month(n, on: n == now) }
                    }
                }
            }
            HStack {
                Text(ru ? "Точный день" : "The very day").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                DatePicker("", selection: Binding(get: { way.date(index) }, set: { store.move(stop: index, to: OwnWay.key($0)) }), in: range, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.stepperField).environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            }
            HStack {
                if !final {
                    Button(ru ? "Убрать точку" : "Take it away") { store.removeStop(index) }
                        .buttonStyle(.plain).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.65))
                        .help(ru ? "Её пункты перейдут к следующей точке" : "What is to be there by it moves to the next point")
                }
                Spacer()
                OwnButton(symbol: "checkmark", title: ru ? "Готово" : "Done", main: true, leads: true, help: "Esc") { store.timing = nil }
            }
        }
        .padding(18)
        .frame(width: Self.width)
        .background(OwnPlate(radius: 22))
        .contentShape(shape)
        .onTapGesture {}
    }

    private var range: ClosedRange<Date> {
        let calendar = Calendar.current
        let after = calendar.date(byAdding: .day, value: 1, to: way.date(final ? way.last - 1 : 0)) ?? way.date(0)
        let before = final ? calendar.date(byAdding: .year, value: 10, to: after) : calendar.date(byAdding: .day, value: -1, to: way.date(way.last))
        return after...max(after, before ?? after)
    }

    private func month(_ n: Int, on: Bool) -> some View {
        let day = way.month(n), can = way.allows(day, for: way.stop(at: index))
        return Button { store.move(stop: index, to: day) } label: {
            Text("\(n)").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(on ? 1 : 0.7))
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(Capsule().fill(.white.opacity(on ? 0.16 : 0.06)))
                .overlay(Capsule().strokeBorder(.white.opacity(on ? 0.2 : 0), lineWidth: 0.8))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).disabled(!can).opacity(can ? 1 : 0.3)
        .accessibilityLabel(ru ? "\(n) мес." : "\(n) mo.").accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - The wheel

/// Numbers that move together from what they were to what they are.
struct OwnShares: VectorArithmetic {
    var v: [Double] = []
    static var zero: OwnShares { OwnShares() }
    private static func both(_ a: OwnShares, _ b: OwnShares, _ f: (Double, Double) -> Double) -> OwnShares {
        OwnShares(v: (0..<max(a.v.count, b.v.count)).map { f($0 < a.v.count ? a.v[$0] : 0, $0 < b.v.count ? b.v[$0] : 0) })
    }
    static func + (a: OwnShares, b: OwnShares) -> OwnShares { both(a, b, +) }
    static func - (a: OwnShares, b: OwnShares) -> OwnShares { both(a, b, -) }
    mutating func scale(by rhs: Double) { v = v.map { $0 * rhs } }
    var magnitudeSquared: Double { v.reduce(0) { $0 + $1 * $1 } }
}

/// A part of the ring between two circles: its sides as far from its
/// neighbours' near the middle as at the rim.
struct OwnWedge {
    var middle: CGPoint
    var inner: CGFloat, outer: CGFloat
    var angle: Double, width: Double
    var gap: CGFloat

    var path: Path {
        func edge(_ r: CGFloat) -> Double { Double(gap / 2 / max(1, r)) }
        let a = angle - width / 2, b = angle + width / 2
        var path = Path()
        path.addArc(center: middle, radius: outer, startAngle: .radians(a + edge(outer)), endAngle: .radians(b - edge(outer)), clockwise: false)
        path.addArc(center: middle, radius: inner, startAngle: .radians(b - edge(inner)), endAngle: .radians(a + edge(inner)), clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// The spheres as one wheel: the more of a sphere is one's own, the farther
/// from the middle it is filled. A quieter light shows how far it is to be
/// by the point of the way looked at.
struct OwnSegments: View, Animatable {
    struct Part: Identifiable {
        let id: UUID
        let name: String
        var symbol: String?
        /// Instead of its name, where the names would not fit.
        var number: Int?
        /// To be pulled up first.
        var weak = false
        let share: Double, plan: Double
    }

    let wheel: OwnWheel
    let parts: [Part]
    let lit: UUID?
    let title: String
    let under: String
    let symbol: String
    let total: Double
    let ru: Bool
    var turn: Double
    var shares: OwnShares
    @Binding var over: UUID?
    let press: (UUID) -> Void
    let centre: () -> Void

    /// From nothing at the middle to all at the rim, ten in a hundred each.
    private static let steps = 10

    var animatableData: AnimatablePair<Double, OwnShares> {
        get { .init(turn, shares) }
        set { turn = newValue.first; shares = newValue.second }
    }

    private var inner: CGFloat { 92 * wheel.scale }
    private var outer: CGFloat { 240 * wheel.scale }
    private var gap: CGFloat { max(2.5, 6 * wheel.scale) }
    private var width: Double { 2 * .pi / Double(max(1, parts.count)) }
    private func angle(_ index: Int) -> Double { (turn - Double(index)) * width }
    private func share(_ index: Int) -> Double { index < shares.v.count ? shares.v[index] : 0 }
    private func plan(_ index: Int) -> Double { index + parts.count < shares.v.count ? shares.v[index + parts.count] : 0 }

    static func shares(_ parts: [Part]) -> OwnShares { OwnShares(v: parts.map(\.share) + parts.map(\.plan)) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            touch
            filled
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                OwnLabel(part: part, share: share(index), angle: angle(index), wheel: wheel, outer: outer, on: part.id == lit || part.id == over, lit: part.id == lit, ru: ru) { press(part.id) }
            }
            measure
            core.position(wheel.middle)
        }
    }

    /// What the rings are worth, up along a line between two parts.
    private var measure: some View {
        let line = (((.pi / 2) / width - 0.5).rounded() + 0.5) * width
        return ForEach([20, 40, 60, 80, 100], id: \.self) { n in
            let far = inner + (outer - inner) * CGFloat(n) / 100
            Text("\(n)").font(.system(size: max(8, 9 * wheel.scale), weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.72))
                .padding(.horizontal, 3.5).padding(.vertical, 0.5).background(Capsule().fill(Color(white: 0.09).opacity(0.92))).fixedSize()
                .position(x: wheel.middle.x + far * cos(line), y: wheel.middle.y - far * sin(line))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var filled: some View {
        Canvas { canvas, _ in
            let step = (outer - inner) / CGFloat(Self.steps), line = max(1.6, 3 * wheel.scale)
            for (index, part) in parts.enumerated() {
                let on = part.id == lit || part.id == over, own = share(index) * Double(Self.steps), to = plan(index) * Double(Self.steps)
                for k in 0..<Self.steps {
                    let from = inner + CGFloat(k) * step + line / 2, end = from + step - line
                    func wedge(_ share: Double) -> Path {
                        OwnWedge(middle: wheel.middle, inner: from, outer: from + (end - from) * share, angle: angle(index), width: width, gap: gap).path
                    }
                    let planned = min(1, max(0, to - Double(k))), done = min(1, max(0, own - Double(k)))
                    canvas.fill(wedge(1), with: .color(.white.opacity(on ? 0.1 : 0.055)))
                    if planned > 0.02 { canvas.fill(wedge(planned), with: .color(.white.opacity(0.13))) }
                    if done > 0.02 { canvas.fill(wedge(done), with: .color(SelfWorkStyle.green.opacity(0.5 + 0.42 * Double(k) / Double(Self.steps - 1)))) }
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var touch: some View {
        OwnTouch(wheel: wheel, parts: parts, inner: inner, turn: turn, tip: tip, over: $over, press: press)
    }

    /// The part at an angle from the middle, as the wheel is turned.
    static func index(_ angle: Double, turn: Double, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let at = Int((turn - angle * Double(count) / (2 * .pi)).rounded()) % count
        return at < 0 ? at + count : at
    }

    private func tip(_ part: Part) -> String {
        part.id == lit && part.symbol != nil ? (ru ? "Открыть колесо этой сферы" : "Open this sphere's wheel") : "\(part.name) · \(Int((part.share * 100).rounded())) %"
    }

    private var core: some View {
        let size = (inner - 9 * wheel.scale) * 2
        return VStack(spacing: size * 0.02) {
            Image(systemName: symbol).font(.system(size: size * 0.13)).foregroundStyle(symbol == "sun.max.fill" ? AnyShapeStyle(MandalaStyle.sun) : AnyShapeStyle(.white.opacity(0.9)))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(Int((total * 100).rounded()))").font(.system(size: size * 0.2, weight: .medium)).monospacedDigit()
                Text("%").font(.system(size: size * 0.1, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
            Text(title).font(.system(size: max(10, size * 0.076), weight: .semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).frame(width: size - 26)
            if size > 120 { Text(under).font(.system(size: max(9.5, size * 0.064))).foregroundStyle(.white.opacity(0.5)).lineLimit(1) }
        }
        .modifier(MandalaDisc(size: size, lift: 0, rim: lit == nil ? 0.42 : 0.2))
        .background(Circle().fill(MandalaStyle.sun.opacity(0.13)).blur(radius: 12))
        .onTapGesture(perform: centre)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, centre)
    }
}

/// One place for every press on a wheel, the names round its rim with it:
/// which part it is on, the angle tells. Beside the parts, self-work stays open.
struct OwnTouch: View {
    let wheel: OwnWheel
    let parts: [OwnSegments.Part]
    let inner: CGFloat
    let turn: Double
    let tip: (OwnSegments.Part) -> String
    @Binding var over: UUID?
    let press: (UUID) -> Void

    private var size: CGFloat { wheel.radius * 2 + wheel.disc }
    private func part(_ at: CGPoint) -> OwnSegments.Part? {
        let x = at.x - size / 2, y = at.y - size / 2
        guard hypot(x, y) > inner else { return nil }
        return OwnSegments.index(atan2(y, x), turn: turn, count: parts.count).map { parts[$0] }
    }

    var body: some View {
        Circle().fill(.white.opacity(0.001)).contentShape(Circle())
            .onContinuousHover { phase in
                var now: UUID?
                if case .active(let at) = phase { now = part(at)?.id }
                if over != now { over = now }
            }
            .gesture(SpatialTapGesture().onEnded { tap in if let part = part(tap.location) { press(part.id) } })
            .help(parts.first { $0.id == over }.map(tip) ?? "")
            .frame(width: size, height: size).position(wheel.middle)
            .accessibilityHidden(true)
    }
}

/// A part's picture, name and share, outside the rim.
struct OwnLabel: View {
    let part: OwnSegments.Part
    let share: Double
    let angle: Double
    let wheel: OwnWheel
    let outer: CGFloat
    let on: Bool
    let lit: Bool
    var dim = false
    let ru: Bool
    let press: () -> Void

    var body: some View {
        let s = wheel.scale, percent = Int((share * 100).rounded())
        let far = outer + (part.number == nil ? 46 : 18) * max(0.7, s), aside = part.number == nil ? 16 * s : 0
        VStack(spacing: 2) {
            if let symbol = part.symbol {
                Image(systemName: symbol).font(.system(size: max(11, 17 * s))).foregroundStyle(.white.opacity(on ? 1 : 0.8)).frame(height: max(13, 20 * s))
            }
            if let number = part.number {
                Text("\(number)").font(.system(size: max(10, 12.5 * s), weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(on ? 1 : 0.7))
            } else {
                Text(part.name).font(.system(size: max(10, 12.5 * s), weight: .semibold)).foregroundStyle(.white.opacity(on ? 1 : 0.86))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).frame(width: max(64, 98 * s)).fixedSize(horizontal: false, vertical: true)
                if s > 0.55 {
                    Text("\(percent) %").font(.system(size: max(10, 11.5 * s))).monospacedDigit().foregroundStyle(.white.opacity(0.55))
                    if part.weak { Text(ru ? "подтянуть" : "pull up").font(.system(size: max(9.5, 10.5 * s), weight: .medium)).foregroundStyle(MandalaStyle.sun) }
                }
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 3)
        .opacity(dim ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(part.name), \(Int((part.share * 100).rounded())) %")
        .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { press() }
        .position(x: wheel.middle.x + (far + aside) * cos(angle), y: wheel.middle.y + far * sin(angle))
        .allowsHitTesting(false)
    }
}

// MARK: - A point's row

/// A point beside the wheel: where it stands on the way, its words, and the
/// one thing to do with it now.
struct OwnRow: View {
    enum Act {
        case have
        /// Among the beliefs: how far it has come, once anything shows it.
        case grows(Double?)
        /// Not shown in deeds yet.
        case write
        case take(String)
    }
    let text: String
    /// One's own words joined in it.
    var within: [String] = []
    var telling = false
    let letter: String
    /// Its number on the sphere's own wheel.
    var number: Int?
    /// It is to be there by the point looked at.
    let aimed: Bool
    var opened = false
    let act: Act
    let width: CGFloat
    let items: [NotchMenuItem]
    let ru: Bool
    let press: () -> Void
    /// One more choice that shows it.
    let add: () -> Void
    /// Its choices under it, at a press on the row itself.
    let open: () -> Void
    var hover: (Bool) -> Void = { _ in }
    var tell: (CGRect) -> Void = { _ in }
    @State private var over = false
    /// Where it stands, for the card with those words.
    @State private var place: CGRect = .zero

    private var have: Bool { if case .have = act { return true } else { return false } }

    var body: some View {
        HStack(spacing: 9) {
            if let number { Text("\(number)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.5)).frame(width: 15) }
            NotchMenuButton(title: ru ? "Точка \(letter), перенести" : "Point \(letter), move", items: items, cornerRadius: 13) {
                Group {
                    if have { Image(systemName: "checkmark").font(.system(size: 10.5, weight: .bold)).foregroundStyle(SelfWorkStyle.green) }
                    else { Text(letter).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.85)) }
                }
                .frame(width: 26, height: 26).background(Circle().fill(.white.opacity(0.08))).contentShape(Circle())
            }
            .help(ru ? "Перенести в другую точку пути" : "Move to another point of the way")
            Text(text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.94))
                .lineLimit(2).minimumScaleFactor(0.9).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                .help(ru ? "\(text)\nНажмите, чтобы увидеть, чем вы это проявляете" : "\(text)\nPress to see how you show it")
            if !within.isEmpty { info }
            mark
        }
        // As far from the round ends as from above and below.
        .padding(.leading, number == nil ? 8 : 13).padding(.trailing, 8)
        .frame(width: width, height: OwnWheel.card)
        .background(Capsule().fill(.white.opacity((aimed || opened ? 0.13 : 0.07) + (over ? 0.03 : 0))))
        .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(aimed ? 0.3 : 0.16), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
        .contentShape(Capsule())
        .onHover { over = $0; hover($0) }
        .onTapGesture(perform: open)
        .accessibilityAction(.default, open)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(OwnLinks.space)) } action: { place = $0 }
        .animation(.easeOut(duration: 0.12), value: over)
    }

    /// What it was joined from, out of the way until asked for.
    private var info: some View {
        Button { tell(place) } label: {
            Image(systemName: "info.circle").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(telling ? 0.95 : over ? 0.7 : 0.42))
                .frame(width: 22, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(ru ? "Что здесь объединено" : "What is joined here")
    }

    @ViewBuilder private var mark: some View {
        switch act {
        case .have: EmptyView()
        case .grows(let share):
            HStack(spacing: 7) {
                if let share { grown(share) }
                Button(action: add) {
                    Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                        .frame(width: 26, height: 26).background(Circle().fill(.white.opacity(over ? 0.2 : 0.12))).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(ru ? "Написать, чем ещё вы это проявите: появится в «Выбираю»" : "Write one more way you show it: goes to Choosing")
            }
        case .write:
            pill(ru ? "Проявить" : "Show it", help: ru ? "Поставить в «Установки» и написать, чем вы это проявите" : "Put it among the beliefs and write how you show it")
        case .take(let title):
            pill(title, help: ru ? "Перенести в точку, что выбрана на пути" : "Move to the point chosen on the way")
        }
    }

    private func grown(_ share: Double) -> some View {
        HStack(spacing: 7) {
            if width >= 280 { Text("\(Int((share * 100).rounded())) %").font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.62)).fixedSize() }
            ZStack {
                Circle().stroke(SelfWorkStyle.green.opacity(0.17), lineWidth: 2.6)
                Circle().trim(from: 0, to: share).stroke(SelfWorkStyle.green, style: StrokeStyle(lineWidth: 2.6, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .frame(width: 16, height: 16)
        }
        .help(ru ? "Сделанный день: +1 %, пропущенный: −1 %. На 100 % пункт сам перейдёт в A" : "A day done: +1 %, a day missed: −1 %. At 100 % it moves to A by itself")
    }

    private func pill(_ title: String, help: String) -> some View {
        Button(action: press) {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).fixedSize()
                .padding(.horizontal, 11).frame(height: 26).background(Capsule().fill(.white.opacity(over ? 0.2 : 0.12))).contentShape(Capsule())
        }
        .buttonStyle(.plain).help(help)
    }
}

/// One's own words joined in a point, on a card by its row.
struct OwnTold: View {
    let words: [String]
    let ru: Bool
    static let width: CGFloat = 300

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            Text(words.count == 1 ? (ru ? "Ваши слова" : "Your words") : ru ? "Объединяет \(words.count)" : "Holds \(words.count)").font(.system(size: 13, weight: .semibold))
            ForEach(Array(words.enumerated()), id: \.offset) { _, text in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(MandalaStyle.sun).frame(width: 4, height: 4).offset(y: -3)
                    Text(text).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background(OwnPlate(radius: 20))
        .contentShape(shape)
    }
}

/// A choice under the point it shows in deeds: how far it has come, and into
/// Focus, where it is ticked.
struct OwnChoice: View {
    static let height: CGFloat = 34
    /// Set in from the point it belongs to.
    static let inset: CGFloat = 26
    let program: SelfProgram
    let today: Date
    let width: CGFloat
    let ru: Bool
    /// Counted in days, not in a hundred parts.
    var inDays = false
    private var days: String? { inDays ? Int((share * 100).rounded()).inDays(ru) : nil }

    private var share: Double { Double((program.score(today: today) ?? SelfProgram.low) - SelfProgram.low) / Double(SelfProgram.high - SelfProgram.low) }

    var body: some View {
        let done = program.isDone(on: today)
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "arrow.turn.down.right").font(.system(size: done ? 13 : 10.5, weight: .semibold))
                .foregroundStyle(done ? AnyShapeStyle(SelfWorkStyle.green) : AnyShapeStyle(.white.opacity(0.45))).frame(width: 16)
                .help(done ? (ru ? "Сегодня сделано" : "Done today") : "")
            Text(program.positive ?? "").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading).help(program.positive ?? "")
            if program.taskID == nil {
                Button { SelfStore.shared.addTask(program.id) } label: {
                    Text(ru ? "В фокус" : "To Focus").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).fixedSize()
                        .padding(.horizontal, 10).frame(height: 24).background(Capsule().fill(.white.opacity(0.12))).contentShape(Capsule())
                }
                .buttonStyle(.plain).help(ru ? "Появится в «Фокусе» на каждый день, там и отмечается" : "Goes to Focus for every day; it is ticked there")
            } else {
                Text(days.map { "\($0)" } ?? "\(Int((share * 100).rounded())) %").font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.62)).fixedSize()
                    .padding(.trailing, 5).help(ru ? "Отмеченный день: +1, пропущенный: −1" : "A day ticked: +1, a day missed: −1")
            }
        }
        .padding(.leading, 11).padding(.trailing, 5)
        .frame(width: width - Self.inset, height: Self.height)
        .background(Capsule().fill(SelfWorkStyle.green.opacity(0.07)))
        .overlay(Capsule().strokeBorder(LinearGradient(colors: [SelfWorkStyle.green.opacity(0.36), .white.opacity(0.05)], startPoint: .leading, endPoint: .trailing), lineWidth: 0.8))
        .contentShape(Capsule()).onTapGesture {}
        .padding(.leading, Self.inset)
    }
}

/// Where one writes how a point is shown in deeds, right under it; Return
/// adds it to the green column and waits for one more.
struct OwnManner: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    @ObservedObject private var programs = SelfStore.shared
    let point: UUID
    /// As wide as its place for none.
    let width: CGFloat?
    let ru: Bool
    /// Gives the keys to the window it stands in.
    let keys: () -> Void
    @FocusState private var on: Bool

    /// Those in the green column that are no point's yet.
    private var free: [NotchMenuItem] {
        let own = store.mandala
        return programs.inPlus.filter { choice in choice.depth == 1 && !own.centre.points.contains { !own.choices(of: $0, in: [choice]).isEmpty } }
            .map { choice in NotchMenuItem(title: choice.positive ?? "") { withAnimation(.easeOut(duration: 0.18)) { programs.setPoint(choice.id, point) } } }
    }

    private var words: Binding<String> { Binding(get: { store.manners[point] ?? "" }, set: { store.manners[point] = $0.isEmpty ? nil : $0 }) }

    var body: some View {
        let typed = !words.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty
        HStack(spacing: 8) {
            Image(systemName: "arrow.turn.down.right").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.45)).frame(width: 16)
            TextField("", text: words, prompt: Text(ru ? "Чем я это проявлю сегодня?" : "How do I show it today?").foregroundStyle(.white.opacity(0.42)))
                .textFieldStyle(.plain).font(.system(size: 12.5)).foregroundStyle(.white).focused($on).onSubmit(add)
            if typed {
                Button(action: add) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 24, height: 24).background(Circle().fill(SelfWorkStyle.green.opacity(0.5))).contentShape(Circle())
                }
                .buttonStyle(.plain).help(ru ? "Добавить в «Выбираю» (Return)" : "Add to Choosing (Return)")
            } else if !free.isEmpty {
                NotchMenuButton(title: ru ? "Взять из «Выбираю»" : "Take from Choosing", items: free, cornerRadius: 12) {
                    Image(systemName: "link").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                        .frame(width: 24, height: 24).background(Circle().fill(.white.opacity(0.1))).contentShape(Circle())
                }
                .help(ru ? "Назначить готовую запись из «Выбираю»" : "Give it one that is in Choosing already")
            }
        }
        .padding(.leading, 11).padding(.trailing, 5)
        .frame(width: width.map { $0 - OwnChoice.inset }, height: OwnChoice.height)
        .background(Capsule().fill(.white.opacity(on ? 0.1 : 0.04)))
        .overlay(Capsule().strokeBorder(.white.opacity(on ? 0.34 : 0.14), lineWidth: 0.8))
        .contentShape(Capsule()).onTapGesture { ready() }
        .padding(.leading, OwnChoice.inset)
        // Only looked at, it leaves the keys where they are.
        .onAppear { if width == nil || store.asked == point { ready() } }
        .onChange(of: store.writing) { if width != nil, store.asked == point { ready() } }
    }

    private func add() {
        let added = withAnimation(.easeOut(duration: 0.18)) { store.addManner(for: point) }
        if added { ready() } else { on = false }
    }

    private func ready() {
        store.asked = nil
        keys()
        DispatchQueue.main.async { on = true }
    }
}

/// Over a sphere's points: its picture, how much of it is one's own, and
/// what to do at the point of the way looked at.
struct OwnTop: View {
    static let height: CGFloat = 46
    let symbol: String
    let icons: [NotchMenuItem]
    let name: String
    let share: Double
    let hint: String
    let width: CGFloat
    let ru: Bool

    var body: some View {
        // In a narrow place the name comes first.
        let wide = width >= 280
        HStack(spacing: 10) {
            if wide { NotchMenuButton(title: ru ? "Сменить значок" : "Change the picture", items: icons, cornerRadius: 16) {
                Image(systemName: symbol).font(.system(size: 14)).frame(width: 32, height: 32).background(Circle().fill(.white.opacity(0.08))).contentShape(Circle())
            }
            .help(ru ? "Сменить значок сферы" : "Change the sphere's picture") }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 7) {
                    Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text("\(Int((share * 100).rounded())) %").font(.system(size: 12)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                }
                Text(hint).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1).help(hint)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(width: width, height: Self.height, alignment: .center)
    }
}
