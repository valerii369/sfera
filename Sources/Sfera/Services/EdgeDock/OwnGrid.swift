// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import SwiftUI

// MARK: - Where one looks

/// The map as it lies at one moment: what is in the middle of the view, how far
/// the spheres stand from oneself, and what is unfolded. It moves as one thing.
struct OwnReach: VectorArithmetic {
    /// The middle (2), the spheres' distance (1), each sphere unfolded (12), the point unfolded (1).
    var all: SIMD16<Double>
    static let most = 12
    static let zero = OwnReach(all: .zero)
    static func + (l: OwnReach, r: OwnReach) -> OwnReach { OwnReach(all: l.all + r.all) }
    static func - (l: OwnReach, r: OwnReach) -> OwnReach { OwnReach(all: l.all - r.all) }
    mutating func scale(by k: Double) { all *= k }
    var magnitudeSquared: Double { (all * all).sum() }

    var middle: CGPoint { get { CGPoint(x: all[0], y: all[1]) } set { all[0] = newValue.x; all[1] = newValue.y } }
    var far: Double { get { all[2] } set { all[2] = newValue } }
    func open(_ sphere: Int) -> Double { sphere < Self.most ? min(1, max(0, all[3 + sphere])) : 0 }
    mutating func set(_ sphere: Int, _ open: Double) { if sphere < Self.most { all[3 + sphere] = open } }
    var point: Double { get { min(1, max(0, all[15])) } set { all[15] = newValue } }
}

/// Where each thing stands. All of it grows from the inside out: round oneself
/// the spheres, beyond each of them the fan of its points, and beyond a point
/// what shows it in deeds. Nothing ever turns back inward.
struct OwnGridPlan {
    let spheres: Int
    /// How many points each has.
    let counts: [Int]
    /// The point gone to, and how many places it has beyond it.
    let held: (sphere: Int, point: Int)?
    let deeds: Int

    static let home = 188.0, away = 560.0
    /// How far beyond the one gone to one looks: there is what grows from it.
    static let ahead = (sphere: 146.0, point: 84.0)

    private func at(_ from: CGPoint, _ angle: Double, _ far: Double) -> CGPoint { CGPoint(x: from.x + far * cos(angle), y: from.y + far * sin(angle)) }
    func angle(_ sphere: Int) -> Double { Double(sphere) / Double(max(1, spheres)) * 2 * .pi - .pi / 2 }
    func sphere(_ index: Int, _ reach: OwnReach) -> CGPoint { at(.zero, angle(index), reach.far) }

    /// One of a fan: evenly to both sides of straight outward.
    private static func turn(_ index: Int, _ count: Int, _ wide: Double, _ most: Double) -> Double { (Double(index) - Double(count - 1) / 2) * min(most, wide / Double(max(1, count - 1))) }
    /// How far the opened fan reaches: all of it on one round, wider for many.
    private static func wide(_ count: Int) -> Double { max(306, Double(count - 1) * 114 / 2.62) }

    func angle(_ sphere: Int, _ point: Int) -> Double { angle(sphere) + Self.turn(point, counts[sphere], 2.62, 0.6) }
    /// One has gone to a sphere: only what grows from it is seen.
    func shows(_ sphere: Int, _ reach: OwnReach) -> Double { let most = (0..<min(spheres, OwnReach.most)).map { reach.open($0) }.max() ?? 0; return max(0, 1 - most * 1.6) + reach.open(sphere) * min(1, most) }
    func point(_ sphere: Int, _ index: Int, _ reach: OwnReach) -> CGPoint {
        let open = reach.open(sphere), count = counts[sphere], more = held?.sphere == sphere ? reach.point : 0, wide = Self.wide(count)
        // Folded, they all stand on one round about oneself.
        let part = 2 * .pi / Double(max(1, spheres)), shut = at(.zero, angle(sphere) + Self.turn(index, count, part * 0.86, part / 6), reach.far + 116)
        let full = at(self.sphere(sphere, reach), angle(sphere, index), wide + (max(520, wide) - wide) * more)
        return CGPoint(x: shut.x + (full.x - shut.x) * open, y: shut.y + (full.y - shut.y) * open)
    }

    /// Outward from a point: on along its own branch.
    func out(_ sphere: Int, _ point: Int) -> Double { angle(sphere, point) }
    func deed(_ index: Int, _ reach: OwnReach) -> CGPoint {
        guard let held else { return .zero }
        return at(point(held.sphere, held.point, reach), out(held.sphere, held.point) + Self.turn(index, deeds, 2.8, 0.86), max(196, Double(deeds - 1) * 128 / 2.8) * reach.point)
    }
    /// The small round to come beyond a point.
    func bud(_ sphere: Int, _ point: Int, _ index: Int, of count: Int, _ reach: OwnReach) -> CGPoint { at(self.point(sphere, point, reach), out(sphere, point) + Self.turn(index, count, 1.9, 0.5), 60) }
    /// The middle of the view, with what lies beyond the one gone to in it too.
    func middle(_ sphere: Int?, _ point: Int?, _ reach: OwnReach) -> CGPoint {
        guard let sphere else { return .zero }
        guard let point else { return at(self.sphere(sphere, reach), angle(sphere), Self.ahead.sphere) }
        return at(self.point(sphere, point, reach), out(sphere, point), Self.ahead.point)
    }
}

// MARK: - The grid

/// Every skill on one flat map, seen from above. What is pressed comes to the
/// middle and unfolds, and one goes on from it along its branches; towards the
/// edge everything melts away.
struct OwnGrid: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let parts: [OwnSegments.Part]
    let skills: [UUID: [OwnSkill]]
    let links: [OwnMandala.Link]
    let deeds: [UUID: [SelfProgram]]
    let title: String
    let total: Double
    let today: Date
    let tints: [OwnTint]
    /// The sphere the rest of the page looks at.
    let front: UUID
    let size: CGSize
    let ru: Bool
    let look: (UUID) -> Void
    let press: (UUID) -> Void
    @State private var reach = OwnReach.zero
    /// The point drawn unfolded: going back, it folds with what was round it.
    @State private var held: UUID?
    @State private var pulled: CGPoint?
    @AppStorage(DefaultsKey.selfWorkOwnCloud) private var cloud = false
    private static let still = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func list(_ sphere: Int) -> [OwnSkill] { skills[parts[sphere].id] ?? [] }
    private func place(_ id: UUID?) -> (sphere: Int, point: Int)? {
        guard let id else { return nil }
        for sphere in parts.indices { if let point = list(sphere).firstIndex(where: { $0.id == id }) { return (sphere, point) } }
        return nil
    }
    /// The links between the spheres, by their places.
    private var known: [(from: Int, to: Int)] { let at = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1.id, $0) }); return links.compactMap { link in at[link.from].flatMap { a in at[link.to].map { (a, $0) } } } }
    private func grows(_ id: UUID?) -> Bool { place(id).map { list($0.sphere)[$0.point].state != .have } ?? false }
    private func plan(_ held: UUID?) -> OwnGridPlan {
        OwnGridPlan(spheres: parts.count, counts: parts.indices.map { list($0).count }, held: place(held), deeds: held.map { (deeds[$0]?.count ?? 0) + (grows($0) ? 1 : 0) } ?? 0)
    }
    private var zoom: Double { min(1.25, max(0.4, min(size.width / 836, size.height / 800))) }

    var body: some View {
        let focus = store.web
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.white.opacity(0.001)).onTapGesture {}
            OwnGridView(reach: reach, plan: plan(held), parts: parts, skills: skills, links: known, front: parts.firstIndex { $0.id == front }, deeds: held.flatMap { deeds[$0] } ?? [], all: deeds, held: held, focus: focus, grows: grows(held), title: title, total: total, today: today, tints: tints, size: size, zoom: zoom, ru: ru,
                        home: { go(OwnTrail()) }, sphere: { go(OwnTrail(sphere: $0)) }, point: { go(OwnTrail(sphere: $0, point: $1)) }, more: { store.adding = held })
                .mask {
                    // Clear where one looks; towards the edge it goes out.
                    RadialGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.78), .init(color: .black.opacity(0.5), location: 0.9), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 500)
                        .frame(width: 1000, height: 1000).scaleEffect(x: size.width / 1000 * 1.04, y: size.height / 1000 * 1.06)
                }
            writer
            crumbs.padding(.top, 4)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .simultaneousGesture(drag)
        .onAppear {
            if let sphere = store.web.sphere, sphere != front { store.web = OwnTrail() }
            held = store.web.point
            var start = goal
            start.far *= 0.82
            reach = start
            settle(0.8)
        }
        .animation(.easeOut(duration: 0.25), value: store.web)
        .onChange(of: store.web) { _, new in
            if let point = new.point, point != held {
                held = point
                reach.point = 0
            }
            settle(0.85)
        }
        .onChange(of: front) { _, id in if store.web.sphere != nil, store.web.sphere != id { store.web = OwnTrail(sphere: id) } }
        .onChange(of: parts.map(\.id)) { store.web = OwnTrail(); held = nil; settle(0.5) }
        .onChange(of: skills.mapValues(\.count)) { settle(0.5) }
    }

    /// Where the map comes to rest for what one has gone to.
    private var goal: OwnReach {
        let focus = store.web, sphere = focus.sphere.flatMap { id in parts.firstIndex { $0.id == id } }, plan = plan(focus.point ?? held)
        var out = OwnReach.zero
        out.far = sphere == nil ? OwnGridPlan.home : OwnGridPlan.away
        if let sphere { out.set(sphere, 1) }
        out.point = focus.point != nil ? 1 : 0
        out.middle = plan.middle(sphere, place(focus.point)?.point, out)
        return out
    }

    private func settle(_ time: Double) {
        let end = goal
        DispatchQueue.main.async { withAnimation(Self.still() ? nil : .timingCurve(0.3, 0, 0.1, 1, duration: time)) { reach = end } }
    }

    private func go(_ next: OwnTrail) {
        store.adding = nil
        guard next != store.web else { return }
        store.web = next
        if let sphere = next.sphere { look(sphere) }
        if let point = next.point { press(point) }
    }

    /// The map is drawn along by hand; let go, what is nearest comes to the middle.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard store.adding == nil else { return }
                let from = pulled ?? reach.middle
                pulled = from
                reach.middle = CGPoint(x: from.x - value.translation.width / zoom, y: from.y - value.translation.height / zoom)
            }
            .onEnded { value in
                guard let from = pulled else { return }
                pulled = nil
                let end = CGPoint(x: from.x - value.predictedEndTranslation.width / zoom, y: from.y - value.predictedEndTranslation.height / zoom), plan = plan(held), focus = store.web
                var best = (far: hypot(end.x, end.y), trail: OwnTrail())
                func near(_ at: CGPoint, _ trail: OwnTrail) { let far = hypot(at.x - end.x, at.y - end.y); if far < best.far { best = (far, trail) } }
                for sphere in parts.indices {
                    near(plan.middle(sphere, nil, reach), OwnTrail(sphere: parts[sphere].id))
                    if parts[sphere].id == focus.sphere { for (index, skill) in list(sphere).enumerated() { near(plan.middle(sphere, index, reach), OwnTrail(sphere: parts[sphere].id, point: skill.id)) } }
                }
                if best.trail == focus { settle(0.45) } else { go(best.trail) }
            }
    }

    @ViewBuilder private var writer: some View {
        if let id = store.adding, id == store.web.point {
            let end = goal, plan = plan(id), at = plan.deed(plan.deeds - 1, end), wide = min(280, size.width - 20)
            let x = size.width / 2 + (at.x - end.middle.x) * zoom, y = size.height / 2 + (at.y - end.middle.y) * zoom
            let line = OwnQuick.place(x, wide: wide, high: 34, from: 6, to: size.width - 6)
            OwnQuick(point: id, cloud: cloud, turned: line.turned, ru: ru, high: 34).frame(width: line.wide, height: cloud ? 54 : 34).background(OwnPlate(radius: 17))
                .position(x: line.x, y: y).transition(.scale(scale: 0.3, anchor: line.turned ? .trailing : .leading).combined(with: .opacity))
        }
    }

    private var crumbs: some View {
        let focus = store.web, sphere = parts.first { $0.id == focus.sphere }, point = place(focus.point).map { list($0.sphere)[$0.point] }
        return HStack(spacing: 5) {
            // One step nearer to oneself; before the way one has come.
            if sphere != nil {
                OwnButton(symbol: "arrow.left", title: ru ? "Назад" : "Back", help: ru ? "На шаг назад (Esc)" : "One step back (Esc)") { go(focus.fewer) }
                    .fixedSize().padding(.trailing, 6).transition(.opacity)
            }
            crumb(ru ? "Я" : "I", last: sphere == nil) { go(OwnTrail()) }
            if let sphere { chevron; crumb(sphere.name, last: point == nil) { go(OwnTrail(sphere: sphere.id)) } }
            if let point { chevron; crumb(point.short, last: true) {} }
        }
        .frame(maxWidth: size.width - 12, alignment: .leading)
    }
    private var chevron: some View { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.3)) }
    private func crumb(_ words: String, last: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(words).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(last ? 1 : 0.55)).lineLimit(1).padding(.horizontal, 3).frame(height: 30).contentShape(Rectangle()) }
            .buttonStyle(.plain).allowsHitTesting(!last)
    }
}

// MARK: - Its picture

private struct OwnGridView: View, Animatable {
    var reach: OwnReach
    let plan: OwnGridPlan
    let parts: [OwnSegments.Part]
    let skills: [UUID: [OwnSkill]]
    let links: [(from: Int, to: Int)]
    /// The sphere whose links are looked at, until the pointer is on another.
    let front: Int?
    let deeds: [SelfProgram]
    let all: [UUID: [SelfProgram]]
    let held: UUID?
    let focus: OwnTrail
    let grows: Bool
    let title: String
    let total: Double
    let today: Date
    let tints: [OwnTint]
    let size: CGSize
    let zoom: Double
    let ru: Bool
    let home: () -> Void
    let sphere: (UUID) -> Void
    let point: (UUID, UUID) -> Void
    let more: () -> Void
    @State private var over: UUID?
    @State private var overMe = false
    @ObservedObject private var store = OwnMandalaStore.shared
    @Environment(\.ownLevels) private var levels

    var animatableData: OwnReach {
        get { reach }
        set { reach = newValue }
    }

    private func see(_ p: CGPoint) -> CGPoint { CGPoint(x: size.width / 2 + (p.x - reach.middle.x) * zoom, y: size.height / 2 + (p.y - reach.middle.y) * zoom) }
    /// How far from the middle of the view, 0 there and 1 at its edge.
    private func far(_ at: CGPoint) -> Double { hypot((at.x - size.width / 2) / (size.width * 0.55), (at.y - size.height / 2) / (size.height * 0.55)) }
    /// A little smaller the farther from where one looks.
    private func lens(_ at: CGPoint) -> Double { 1 - 0.26 * min(1, far(at)) * min(1, max(0, (reach.far - OwnGridPlan.home) / (OwnGridPlan.away - OwnGridPlan.home))) }
    private func share(_ deed: SelfProgram) -> Double { Double((deed.score(today: today) ?? SelfProgram.low) - SelfProgram.low) / Double(SelfProgram.high - SelfProgram.low) }
    private func said(_ share: Double) -> String { levels ? (ru ? "уровень \(OwnLevel.of(share))" : "level \(OwnLevel.of(share))") : Int((share * 100).rounded()).inDays(ru) }
    /// How far one has gone into a sphere: the links are of the whole, and go.
    private var gone: Double { min(1, max(0, (reach.far - OwnGridPlan.home) / (OwnGridPlan.away - OwnGridPlan.home) * 1.6)) }
    private var seen: Int? { over.flatMap { id in parts.firstIndex { $0.id == id } } ?? front }
    /// The links on their lanes round oneself, as in the constellation.
    private func bends(_ me: CGPoint) -> [(from: Int, to: Int, way: [CGPoint])] {
        guard gone < 1, parts.count > 1 else { return [] }
        let far = reach.far * zoom, spheres = parts.indices.map { (angle: plan.angle($0), far: far, size: Double(hub($0))) }
        return zip(links, OwnLanes(count: parts.count, links: links).points(spheres, heart: 118 * zoom)).map { link, way in (link.from, link.to, way.map { CGPoint(x: me.x + $0.x, y: me.y + $0.y) }) }
    }
    /// The current in the net: strong in the links of the sphere looked at, quieter
    /// in the others, and along every branch as much as there is of its skill.
    private func currents(_ bends: [(from: Int, to: Int, way: [CGPoint])], _ seen: Int?) -> [OwnCurrent.Line] {
        var lines = bends.map { bend -> OwnCurrent.Line in
            let mine = bend.from == seen
            return OwnCurrent.Line(way: Array(bend.way.dropLast()), strong: (mine ? 1 : bend.to == seen ? 0.55 : 0.34) * (1 - gone), stray: mine ? 9 : 6, threads: mine ? 3 : 2)
        }
        func branch(_ a: CGPoint, _ b: CGPoint, _ from: CGFloat, _ to: CGFloat, _ strong: Double, _ stray: Double, _ threads: Int) {
            let long = hypot(b.x - a.x, b.y - a.y)
            guard strong > 0.03, long > from + to + 12, min(far(a), far(b)) < 1.05 else { return }
            let u = CGPoint(x: (b.x - a.x) / long, y: (b.y - a.y) / long)
            lines.append(OwnCurrent.Line(way: [CGPoint(x: a.x + u.x * from, y: a.y + u.y * from), CGPoint(x: b.x - u.x * to, y: b.y - u.y * to)], strong: strong, stray: stray, threads: threads))
        }
        for (index, part) in parts.enumerated() {
            let at = see(plan.sphere(index, reach)), open = reach.open(index), shows = min(1, plan.shows(index, reach)), out = plan.angle(index), rim = hub(index) * lens(at) / 2 + 3
            guard shows > 0.03, far(at) < 1.5 else { continue }
            for (n, skill) in (skills[part.id] ?? []).enumerated() {
                let spot = see(plan.point(index, n, reach)), mine = skill.id == held
                let strong = shows * (0.4 + 0.45 * skill.share + 0.05 * open) * (mine ? 1 : 1 - 0.8 * reach.point * open), long = hypot(spot.x - at.x, spot.y - at.y), to = node(index, mine) * lens(spot) / 2 + 2
                guard strong > 0.04, long > rim + to + 10, far(spot) < 1.1 else { continue }
                // It leaves the sphere near its neighbours, and parts from them on its way.
                var turn = atan2(spot.y - at.y, spot.x - at.x) - out
                turn = atan2(sin(turn), cos(turn))
                let from = out + turn * (0.62 + 0.1 * open), a = CGPoint(x: at.x + cos(from) * rim, y: at.y + sin(from) * rim), u = CGPoint(x: (spot.x - at.x) / long, y: (spot.y - at.y) / long), b = CGPoint(x: spot.x - u.x * to, y: spot.y - u.y * to), deep = (long - rim - to) * 0.45
                let c = CGPoint(x: a.x + cos(from) * deep, y: a.y + sin(from) * deep), d = CGPoint(x: b.x - u.x * deep * 0.7, y: b.y - u.y * deep * 0.7)
                lines.append(OwnCurrent.Line(way: OwnBend(a: a, c: c, d: d, b: b).points, strong: strong, stray: 4 + 5 * open, threads: 2))
            }
        }
        if let held = plan.held, reach.point > 0.1 {
            let from = see(plan.point(held.sphere, held.point, reach))
            for index in 0..<plan.deeds { branch(from, see(plan.deed(index, reach)), node(held.sphere, true) / 2 + 6, 27 * zoom + 3, reach.point * (index < deeds.count ? 0.85 : 0.35), 7, index < deeds.count ? 2 : 1) }
        }
        return lines
    }
    private func hub(_ index: Int) -> CGFloat { (96 + 30 * reach.open(index)) * zoom }
    private func node(_ index: Int, _ mine: Bool) -> CGFloat { (18 + 38 * reach.open(index) + (mine ? 50 * reach.point : 0)) * zoom }

    var body: some View {
        let me = see(.zero), bends = bends(me), seen = seen
        ZStack(alignment: .topLeading) {
            Canvas { canvas, _ in
                draw(canvas)
                OwnLanes.draw(canvas, bends, front: seen, tints: tints.map { _ in OwnVolt.tint }, light: 0.3 * (1 - gone))
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            OwnCurrent(lines: currents(bends, seen), size: size)
            if far(me) < 1.25 { core(me) }
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                let at = see(plan.sphere(index, reach))
                if far(at) < 1.6 {
                    Group {
                        ForEach(Array((skills[part.id] ?? []).enumerated()), id: \.element.id) { n, skill in place(skill, part, index, n) }
                        let d = hub(index) * lens(at)
                        OwnHub(part: part, size: d, lit: focus.sphere == nil ? index == seen : part.id == focus.sphere && focus.point == nil, hot: part.id == over, note: d > 100 ? .level : .none, glows: false, ru: ru)
                            .modifier(OwnPress(id: part.id, over: $over, words: part.name, lit: part.id == focus.sphere) { sphere(part.id) })
                            .opacity(part.id == focus.sphere ? 1 - 0.35 * reach.point : 1).position(at)
                    }
                    .environment(\.ownTint, tints[index])
                }
            }
            if let held = plan.held {
                ForEach(Array(deeds.enumerated()), id: \.element.id) { index, deed in if index < plan.deeds { done(deed, see(plan.deed(index, reach))) } }.environment(\.ownTint, tints[held.sphere])
                if grows, plan.deeds > 0 { add(see(plan.deed(plan.deeds - 1, reach))).environment(\.ownTint, tints[held.sphere]) }
            }
            told
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.14), value: over)
        .animation(.easeOut(duration: 0.16), value: store.adding)
    }

    @ViewBuilder private func place(_ skill: OwnSkill, _ part: OwnSegments.Part, _ index: Int, _ n: Int) -> some View {
        let at = see(plan.point(index, n, reach)), mine = skill.id == held, d = node(index, mine) * lens(at), open = reach.open(index)
        if far(at) < 1.3, plan.shows(index, reach) > 0.02 {
            // One gone to: the others round its sphere step back.
            let light = min(1, plan.shows(index, reach)) * (mine ? 1 : 1 - 0.55 * reach.point * open)
            OwnNode(skill: skill, size: d, lit: skill.id == focus.point, hot: skill.id == over)
                .frame(width: max(26, d), height: max(26, d))
                .modifier(OwnPress(id: skill.id, over: $over, words: "\(skill.name)\n\(skill.said(ru))", lit: skill.id == focus.point) { point(part.id, skill.id) })
                .opacity(light).position(at)
            let under = skill.state == .have ? (ru ? "уже я" : "me already") : skill.state == .grows ? said(skill.share) : ru ? "точка \(skill.letter)" : "point \(skill.letter)"
            let down = sin(plan.out(index, n)) > 0.2
            // At the sides a name stands beyond its disc, else under it.
            let way = cos(plan.angle(index)), aside = abs(way) > 0.5 && cos(plan.out(index, n)) * way > 0.12 && !(mine && reach.point > 0.5) ? (way > 0 ? 1.0 : -1) : 0
            let named = mine ? max(open * 2 - 1, reach.point) : max(0, open * 2 - 1) * (1 - reach.point)
            name(skill.short, under, at, d, named, wide: mine ? 114 + 114 * reach.point : 114, gap: 34 * max(0, sin(plan.out(index, n))) * (mine ? 1 - reach.point : 1), large: mine ? reach.point : 0, pale: skill.state == .later, over: mine && reach.point > 0.5 && down, side: aside, beyond: skill.state == .have && (all[skill.id] ?? []).isEmpty ? 14 : 46)
        }
    }

    private func name(_ words: String, _ under: String, _ at: CGPoint, _ d: CGFloat, _ light: Double, wide: CGFloat, gap: CGFloat = 0, large: Double = 0, pale: Bool = false, over: Bool = false, side: CGFloat = 0, beyond: CGFloat = 46) -> some View {
        VStack(alignment: side > 0 ? .leading : side < 0 ? .trailing : .center, spacing: 2) {
            Text(words).font(.system(size: 12.5 + 4 * large, weight: .semibold)).foregroundStyle(.white.opacity(pale ? 0.72 : 1)).lineLimit(3).multilineTextAlignment(side > 0 ? .leading : side < 0 ? .trailing : .center)
            Text(under).font(.system(size: 11 + large)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
        }
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(red: 0.03, green: 0.035, blue: 0.04).opacity(0.75)).padding(.horizontal, -8).padding(.vertical, -3).blur(radius: 6) }
        // Its branches go down: its name stands over it.
        .frame(width: side == 0 ? wide : 134, height: 86, alignment: side > 0 ? .leading : side < 0 ? .trailing : over ? .bottom : .top)
        .position(x: at.x + side * (d / 2 + beyond + 67), y: side != 0 ? at.y : over ? at.y - d / 2 - 16 - 43 : at.y + d / 2 + 10 + gap + 43).opacity(light).allowsHitTesting(false)
    }

    @ViewBuilder private func done(_ deed: SelfProgram, _ at: CGPoint) -> some View {
        let share = share(deed), done = deed.isDone(on: today), d = 54 * zoom * reach.point
        if reach.point > 0.05 {
            OwnRoadDisc(stop: OwnStop(id: "", face: .deed(done), title: "", under: "", share: share, full: done), size: d).help(deed.positive ?? "").position(at).opacity(reach.point)
            name(deed.positive ?? "", said(share) + (done ? (ru ? " · сегодня отмечено" : " · done today") : ""), at, d, max(0, reach.point * 2 - 1), wide: 150)
        }
    }

    @ViewBuilder private func add(_ at: CGPoint) -> some View {
        let d = 48 * zoom * reach.point, on = store.adding != nil
        if reach.point > 0.05 {
            Button(action: more) { OwnRoadDisc(stop: OwnStop(id: "", face: .plus, title: "", under: "", share: 0), size: d).contentShape(Circle()) }
                .buttonStyle(.plain).help(ru ? "Написать, чем вы это проявите: появится в «Выбираю»" : "Write how you show it: goes to Choosing").position(at).opacity(on ? 0 : reach.point)
            if !on { name(ru ? "Чем я это проявлю?" : "How do I show it?", ru ? "в «Выбираю»" : "to Choosing", at, d, max(0, reach.point * 2 - 1), wide: 150, pale: true) }
        }
    }

    /// Folded, a skill is only a light: its name comes under the pointer.
    @ViewBuilder private var told: some View {
        if let over, let index = parts.firstIndex(where: { skills[$0.id]?.contains { $0.id == over } == true }), reach.open(index) < 0.5, let list = skills[parts[index].id], let n = list.firstIndex(where: { $0.id == over }) {
            let at = see(plan.point(index, n, reach))
            VStack(spacing: 2) {
                Text(list[n].short).font(.system(size: 12, weight: .semibold)).lineLimit(3)
                Text(list[n].said(ru)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
            }
            .multilineTextAlignment(.center).frame(maxWidth: 190).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.vertical, 8).background(OwnPlate(radius: 14))
            .position(x: min(max(at.x, 110), size.width - 110), y: at.y < 90 ? at.y + 44 : at.y - 42).allowsHitTesting(false).transition(.opacity)
        }
    }

    private func core(_ at: CGPoint) -> some View {
        // A disc as every sphere's, with a letter for its picture.
        let d = 108 * zoom * lens(at)
        return VStack(spacing: d * 0.02) {
            Text(ru ? "Я" : "I").font(.system(size: d * 0.27, weight: .semibold))
            Text(levels ? (ru ? "ур. \(OwnLevel.of(total))" : "lv. \(OwnLevel.of(total))") : "\(Int((total * 100).rounded())) %").font(.system(size: max(9.5, d * 0.115), weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
        }
        .foregroundStyle(.white.opacity(0.95)).frame(width: d, height: d)
        .background { OwnBall(light: overMe ? 0.19 : 0.11, size: d) }
        .overlay { OwnGauge(share: total, size: d, line: max(2.2, d * 0.034)) }
        .overlay { if overMe, focus.sphere != nil { Circle().stroke(.white.opacity(0.5), lineWidth: 1.4).padding(-6) } }
        .contentShape(Circle()).onHover { overMe = $0 }.onTapGesture(perform: home)
        .help(focus.sphere == nil ? title : ru ? "Вся сетка" : "The whole grid").accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        .position(at)
    }

    // MARK: The net and the branches

    private func draw(_ canvas: GraphicsContext) {
        let middle = CGPoint(x: size.width / 2, y: size.height / 2), me = see(.zero), wide = max(size.width, size.height) * 0.6
        canvas.fill(Path(ellipseIn: CGRect(x: middle.x - wide, y: middle.y - wide, width: wide * 2, height: wide * 2)), with: .radialGradient(Gradient(colors: [.black.opacity(0.44), .black.opacity(0.3), .clear]), center: middle, startRadius: 0, endRadius: wide))
        // The net: rounds about oneself, and rays between them. It moves with the map.
        let step = 112.0 * zoom, gone = hypot(me.x - middle.x, me.y - middle.y), first = max(1, Int((gone - wide) / step)), last = Int((gone + wide) / step) + 1
        for k in first...max(first, last) {
            let r = Double(k) * step
            canvas.stroke(Path(ellipseIn: CGRect(x: me.x - r, y: me.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(k % 3 == 0 ? 0.06 : 0.032)), lineWidth: 1)
        }
        for k in 0..<48 {
            let a = Double(k) / 48 * 2 * .pi, from = Double(k % 2 == 0 ? 1 : 4) * step, to = Double(last) * step
            guard from < to else { continue }
            canvas.stroke(Path { $0.move(to: CGPoint(x: me.x + cos(a) * from, y: me.y + sin(a) * from)); $0.addLine(to: CGPoint(x: me.x + cos(a) * to, y: me.y + sin(a) * to)) }, with: .color(.white.opacity(k % 6 == 0 ? 0.045 : 0.02)), lineWidth: 1)
        }
        // Fine orbits just beyond the skills.
        if gone < 1 {
            let r = (OwnGridPlan.home + 116 + 25) * zoom
            for (index, o) in [0.2, 0.12, 0.08].enumerated() {
                let shift = Double(index) * 2.1, path = Path { p in p.addLines((0...140).map { let a = Double($0) / 140 * 2 * .pi, far = r + Double(index) * 4 + 2.6 * sin(a * 3 + shift) + 1.4 * sin(a * 5 - shift * 2); return CGPoint(x: me.x + cos(a) * far, y: me.y + sin(a) * far) }); p.closeSubpath() }
                canvas.stroke(path, with: .color((index == 1 ? SelfWorkStyle.green : .white).opacity(o * (1 - gone))), lineWidth: 1)
            }
        }
        // The light where one looks.
        let at = parts.firstIndex { $0.id == focus.sphere }, glow = 300 * zoom, tint = at.map { tints[$0].main } ?? MandalaStyle.sun
        canvas.fill(Path(ellipseIn: CGRect(x: middle.x - glow, y: middle.y - glow, width: glow * 2, height: glow * 2)), with: .radialGradient(Gradient(colors: [tint.opacity(at == nil ? 0 : 0.13), tint.opacity(at == nil ? 0 : 0.04), .clear]), center: middle, startRadius: 0, endRadius: glow))

        func branch(_ a: CGPoint, _ b: CGPoint, _ out: CGFloat, _ into: CGFloat, _ share: Double, _ color: Color, _ strong: Double, _ thick: CGFloat) {
            let long = hypot(b.x - a.x, b.y - a.y)
            guard long > out + into + 2, strong > 0.01, min(far(a), far(b)) < 1.3 else { return }
            let u = CGPoint(x: (b.x - a.x) / long, y: (b.y - a.y) / long), from = CGPoint(x: a.x + u.x * out, y: a.y + u.y * out), to = CGPoint(x: b.x - u.x * into, y: b.y - u.y * into)
            func line(_ part: Double) -> Path { Path { $0.move(to: from); $0.addLine(to: CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)) } }
            canvas.stroke(line(1), with: .color(.white.opacity(0.08 * strong)), style: StrokeStyle(lineWidth: thick, lineCap: .round))
            guard share > 0.004 else { return }
            // As much of it as is there of the skill.
            for (m, o) in [(5.0, 0.05), (2.4, 0.1), (0.9, 0.3)] { canvas.stroke(line(share), with: .color(color.opacity(o * strong)), style: StrokeStyle(lineWidth: thick * m, lineCap: .round)) }
        }
        for (index, part) in parts.enumerated() {
            let hub = see(plan.sphere(index, reach)), open = reach.open(index), color = tints[index].main
            guard far(hub) < 1.6 else { continue }
            for (n, skill) in (skills[part.id] ?? []).enumerated() {
                let spot = see(plan.point(index, n, reach))
                // The next round, small: what shows it already, and the place for one more.
                let light = max(0, open * 2 - 1) * (1 - reach.point)
                guard light > 0.02 else { continue }
                let list = all[skill.id] ?? [], count = list.count + (skill.state == .have ? 0 : 1)
                for k in 0..<count {
                    let to = see(plan.bud(index, n, k, of: count, reach)), r = 5.5 * zoom, dot = CGRect(x: to.x - r, y: to.y - r, width: r * 2, height: r * 2)
                    canvas.stroke(Path { $0.move(to: spot); $0.addLine(to: to) }, with: .color(color.opacity(0.3 * light)), lineWidth: 1)
                    if k < list.count { canvas.fill(Path(ellipseIn: dot), with: .color(color.opacity((0.45 + 0.5 * share(list[k])) * light))) } else {
                        canvas.fill(Path(ellipseIn: dot), with: .color(Color(white: 0.06).opacity(light)))
                        canvas.stroke(Path(ellipseIn: dot), with: .color(.white.opacity(0.45 * light)), lineWidth: 1)
                    }
                }
            }
        }
        if let held = plan.held, reach.point > 0.05 {
            let from = see(plan.point(held.sphere, held.point, reach)), r = node(held.sphere, true) / 2 + 5
            for index in 0..<plan.deeds { branch(from, see(plan.deed(index, reach)), r, 27 * zoom + 3, index < deeds.count ? share(deeds[index]) : 0, OwnVolt.main, reach.point, 2) }
        }
    }
}
