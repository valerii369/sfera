// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import SwiftUI

// MARK: - Ribbons

/// What sets off what, on the same wheel as the shares: every sphere an arc of
/// the rim, filled as far as it is one's own, and through the middle a ribbon
/// for each link, wide where it begins. From the sphere in front they are green.
struct OwnRibbons: View, Animatable {
    let wheel: OwnWheel
    let parts: [OwnSegments.Part]
    let links: [OwnMandala.Link]
    let lit: UUID?
    /// Pressing a sphere now ties it to the one in front.
    let drawing: Bool
    /// Only the links of the one in front are told apart from the rest.
    let linking: Bool
    let ru: Bool
    var turn: Double
    @Binding var over: UUID?
    let press: (UUID) -> Void

    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    private var rim: CGFloat { 224 * wheel.scale }
    private var outer: CGFloat { 240 * wheel.scale }
    private var width: Double { 2 * .pi / Double(max(1, parts.count)) }
    private func angle(_ index: Int) -> Double { (turn - Double(index)) * width }
    private func name(_ id: UUID?) -> String { parts.first { $0.id == id }?.name ?? "" }

    var body: some View {
        // While linking, only what is tied to the one in front is bright.
        let eye = drawing ? lit : over ?? lit
        let near = Set(links.flatMap { $0.from == eye || $0.to == eye ? [$0.from, $0.to] : [] } + [eye].compactMap { $0 })
        ZStack(alignment: .topLeading) {
            OwnTouch(wheel: wheel, parts: parts, inner: 0, turn: turn, tip: tip, over: $over, press: press)
            Canvas { canvas, _ in
                arcs(canvas, near, eye)
                ribbons(canvas, eye)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                OwnLabel(part: part, share: part.share, angle: angle(index), wheel: wheel, outer: outer, on: part.id == lit || part.id == over, lit: part.id == lit,
                         dim: eye != nil && !drawing && !near.contains(part.id) && part.id != over, ru: ru) { press(part.id) }
            }
        }
    }

    private func arcs(_ canvas: GraphicsContext, _ near: Set<UUID>, _ eye: UUID?) {
        for (index, part) in parts.enumerated() {
            func arc(_ from: Double, _ share: Double) -> Path {
                let gap = 0.018, full = width - gap * 2
                return OwnWedge(middle: wheel.middle, inner: rim, outer: outer, angle: angle(index) - width / 2 + gap + full * (from + share / 2), width: full * share, gap: 0).path
            }
            let on = part.id == lit || part.id == over
            canvas.fill(arc(0, 1), with: .color(.white.opacity(on ? 0.26 : 0.1)))
            if part.share > 0.004 { canvas.fill(arc(0, part.share), with: .color(SelfWorkStyle.green.opacity(eye == nil || near.contains(part.id) ? 0.9 : 0.3))) }
        }
    }

    private func ribbons(_ canvas: GraphicsContext, _ eye: UUID?) {
        let place = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1.id, $0) })
        let known = links.compactMap { link in place[link.from].flatMap { a in place[link.to].map { (link: link, from: a, to: $0) } } }
        let ends = OwnWheel.ends(known.map { (from: $0.from, to: $0.to) }, count: parts.count)
        // The quiet ones first, under those looked at.
        let order = known.indices.sorted { rank(known[$0].link, eye) < rank(known[$1].link, eye) }
        for index in order {
            let tie = known[index], rank = rank(tie.link, eye)
            let from = angle(tie.from) + ends[index].from, to = angle(tie.to) + ends[index].to
            let bright: (Color, Double, Double) = rank == 2 ? (SelfWorkStyle.green, 0.95, 0.45) : rank == 1 ? (.white, linking ? 0.55 : 0.4, 0.24) : eye == nil ? (.white, 0.3, 0.12) : (.white, 0.075, 0.03)
            ribbon(canvas, from, to, bright.0, bright.1, bright.2)
        }
    }

    /// 2, it goes from the one looked at; 1, it comes to it; 0, neither.
    private func rank(_ link: OwnMandala.Link, _ eye: UUID?) -> Int { link.from == eye ? 2 : link.to == eye ? 1 : 0 }

    private func ribbon(_ canvas: GraphicsContext, _ from: Double, _ to: Double, _ color: Color, _ start: Double, _ end: Double) {
        let s = wheel.scale, m = wheel.middle, begins = rim - 6 * s, ends = rim - 17 * s, tip = rim - 4 * s
        func at(_ r: CGFloat, _ a: Double) -> CGPoint { CGPoint(x: m.x + r * cos(a), y: m.y + r * sin(a)) }
        let a = at(begins, from), b = at(ends, to)
        // Neighbours bow a little, those across nearly through the middle.
        let far = hypot(a.x - b.x, a.y - b.y) / (2 * rim), pull = 0.62 - 0.55 * far
        let bend = CGPoint(x: m.x + ((a.x + b.x) / 2 - m.x) * pull, y: m.y + ((a.y + b.y) / 2 - m.y) * pull)
        let wide = 0.042, narrow = 0.008, point = 0.032
        var body = Path()
        body.move(to: at(begins, from - wide))
        body.addQuadCurve(to: at(ends, to + narrow), control: bend)
        body.addLine(to: at(ends, to - narrow))
        body.addQuadCurve(to: at(begins, from + wide), control: bend)
        body.closeSubpath()
        canvas.fill(body, with: .linearGradient(Gradient(colors: [color.opacity(start), color.opacity(end)]), startPoint: a, endPoint: b))
        var head = Path()
        head.move(to: at(tip, to))
        head.addLine(to: at(ends - s, to + point))
        head.addLine(to: at(ends - s, to - point))
        head.closeSubpath()
        canvas.fill(head, with: .color(color.opacity(min(1, start + 0.03))))
    }

    private func tip(_ part: OwnSegments.Part) -> String {
        guard drawing, let lit, part.id != lit else { return "\(part.name) · \(Int((part.share * 100).rounded())) %" }
        return links.contains(.init(from: lit, to: part.id)) ? (ru ? "Убрать связь" : "Take the link away")
            : ru ? "«\(name(lit))» запускает «\(part.name)»" : "“\(name(lit))” sets off “\(part.name)”"
    }
}

// MARK: - The flow

/// Every link in one picture, from left to right: where it all begins, what
/// that sets off, and what it comes to. Worked out from the links alone.
struct OwnMap {
    enum Stop: Hashable { case sphere(Int), pass(Int) }
    /// From left to right; a link longer than one step has a pass in each
    /// column between, so that it goes round the spheres and not under them.
    private(set) var columns: [[Stop]] = []
    /// Links that run back, against the order.
    private(set) var back: Set<Int> = []
    /// Spheres with no link at all.
    private(set) var loose: [Int] = []

    init(count: Int, links: [(from: Int, to: Int)]) {
        let tied = Set(links.flatMap { [$0.from, $0.to] })
        loose = (0..<count).filter { !tied.contains($0) }
        guard !tied.isEmpty else { return }
        // An order with as few links back as comes easily: what sets off more
        // than sets it off goes first.
        var rest = (0..<count).filter(tied.contains), first: [Int] = [], last: [Int] = []
        func out(_ v: Int) -> Int { links.filter { $0.from == v && rest.contains($0.to) }.count }
        func into(_ v: Int) -> Int { links.filter { $0.to == v && rest.contains($0.from) }.count }
        while !rest.isEmpty {
            if let v = rest.last(where: { out($0) == 0 }) { last.insert(v, at: 0); rest.removeAll { $0 == v } }
            else if let v = rest.first(where: { into($0) == 0 }) { first.append(v); rest.removeAll { $0 == v } }
            else if let v = rest.max(by: { (out($0) - into($0), -$0) < (out($1) - into($1), -$1) }) { first.append(v); rest.removeAll { $0 == v } }
        }
        let order = first + last, place = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        var on: [(from: Int, to: Int, link: Int)] = []
        for (index, link) in links.enumerated() {
            guard let a = place[link.from], let b = place[link.to], a != b else { continue }
            if a > b { back.insert(index); on.append((link.to, link.from, index)) } else { on.append((link.from, link.to, index)) }
        }
        var column: [Int: Int] = [:]
        for v in order { column[v] = on.filter { $0.to == v }.compactMap { column[$0.from] }.max().map { $0 + 1 } ?? 0 }
        // What nothing sets off stands right before what it sets off.
        for v in order where !on.contains(where: { $0.to == v }) { column[v] = max(0, (on.filter { $0.from == v }.compactMap { column[$0.to] }.min() ?? 1) - 1) }
        columns = Array(repeating: [], count: (column.values.max() ?? 0) + 1)
        for v in order { columns[column[v] ?? 0].append(.sphere(v)) }
        for link in on { for step in ((column[link.from] ?? 0) + 1)..<max((column[link.from] ?? 0) + 1, column[link.to] ?? 0) { columns[step].append(.pass(link.link)) } }

        // Each column in the order of what it is tied to beside it.
        var near: [Stop: Set<Stop>] = [:]
        for link in on {
            let way = [Stop.sphere(link.from)] + Array(repeating: Stop.pass(link.link), count: max(0, (column[link.to] ?? 0) - (column[link.from] ?? 0) - 1)) + [.sphere(link.to)]
            for (a, b) in zip(way, way.dropFirst()) { near[a, default: []].insert(b); near[b, default: []].insert(a) }
        }
        for round in 0..<8 {
            let steps = Array(columns.indices), going = round % 2 == 0 ? Array(steps.dropFirst()) : Array(steps.dropLast().reversed())
            for at in going {
                let beside = columns[round % 2 == 0 ? at - 1 : at + 1]
                func pull(_ stop: Stop, _ now: Int) -> Double {
                    let places = beside.indices.filter { beside[$0] == stop || near[stop]?.contains(beside[$0]) == true }
                    return places.isEmpty ? (Double(now) + 0.5) / Double(columns[at].count) : (Double(places.reduce(0, +)) / Double(places.count) + 0.5) / Double(beside.count)
                }
                columns[at] = columns[at].enumerated().map { ($1, pull($1, $0), $0) }.sorted { ($0.1, $0.2) < ($1.1, $1.2) }.map(\.0)
            }
        }
    }

    /// From a sphere on: what it sets off, what that sets off, and so on;
    /// each sphere once, where it comes first.
    static func waves(from start: Int, links: [(from: Int, to: Int)]) -> [[Int]] {
        var out = [[start]], known: Set<Int> = [start]
        while let last = out.last {
            var next: [Int] = []
            for v in last { for link in links where link.from == v && known.insert(link.to).inserted { next.append(link.to) } }
            if next.isEmpty { break }
            out.append(next)
        }
        return out
    }
}

struct OwnFlow: View {
    let parts: [OwnSegments.Part]
    let links: [OwnMandala.Link]
    let lit: UUID?
    /// Only some of the spheres are looked at.
    let narrowed: Bool
    let tints: [OwnTint]
    let size: CGSize
    let ru: Bool
    let press: (UUID) -> Void
    @State private var over: UUID?

    private static let head: CGFloat = 30, foot: CGFloat = 38, pass: CGFloat = 20

    private var known: [(from: Int, to: Int)] {
        let place = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1.id, $0) })
        return links.compactMap { link in place[link.from].flatMap { a in place[link.to].map { (from: a, to: $0) } } }
    }

    /// Where everything stands, and how large the spheres are.
    private func plan(_ map: OwnMap) -> (disc: CGFloat, spots: [[CGPoint]]) {
        let room = size.height - Self.head - (map.loose.isEmpty ? 8 : Self.foot), n = CGFloat(max(1, map.columns.count))
        var disc = min(146, (size.width - 24) / (n + (n - 1) * 0.5))
        for column in map.columns {
            let spheres = CGFloat(column.filter { if case .sphere = $0 { true } else { false } }.count), passes = CGFloat(column.count) - spheres
            if spheres > 0 { disc = min(disc, (room - passes * Self.pass - CGFloat(column.count - 1) * 12) / spheres) }
        }
        disc = max(50, disc)
        let step = n > 1 ? min(disc * 2.5, (size.width - 24 - disc) / (n - 1)) : 0, left = size.width / 2 - step * (n - 1) / 2
        let spots = map.columns.enumerated().map { index, column -> [CGPoint] in
            let heights = column.map { stop -> CGFloat in if case .sphere = stop { disc } else { Self.pass } }, all = heights.reduce(0, +)
            // Apart as the room lets them, and in the middle of it.
            let gap = min(disc * 0.42, column.count > 1 ? (room - all) / CGFloat(column.count - 1) : 0)
            var y = Self.head + (room - all - gap * CGFloat(max(0, column.count - 1))) / 2
            return heights.map { h in defer { y += h + gap }; return CGPoint(x: left + step * CGFloat(index), y: y + h / 2) }
        }
        return (disc, spots)
    }

    var body: some View {
        let known = known, map = OwnMap(count: parts.count, links: known), (disc, spots) = plan(map)
        let eye = parts.firstIndex { $0.id == (over ?? lit) }
        let waves = eye.map { OwnMap.waves(from: $0, links: known) } ?? []
        let depth = Dictionary(uniqueKeysWithValues: waves.enumerated().flatMap { wave, list in list.map { ($0, wave) } })
        let before = Set(known.filter { $0.to == eye }.map(\.from))
        let ways = ways(map, known, disc, spots)
        ZStack(alignment: .topLeading) {
            // Beside the spheres: self-work stays open.
            Rectangle().fill(.white.opacity(0.001)).onTapGesture {}
            OwnNight(lights: .grid, middle: CGPoint(x: size.width / 2, y: size.height / 2), reach: CGSize(width: size.width * 0.52, height: size.height * 0.52)).equatable()
            Canvas { canvas, _ in draw(canvas, map, known, ways, depth, eye) }.allowsHitTesting(false).accessibilityHidden(true)
            // Light runs on from the one looked at.
            OwnSparks(ways: known.indices.filter { rank(known[$0], depth, eye) > 1 && !map.back.contains($0) }.map { index in zip(ways[index], ways[index].dropFirst()).flatMap { OwnBend.across($0, $1).points } })
            if map.columns.count > 1, let first = spots.first?.first, let last = spots.last?.first {
                side(ru ? "Начало" : "Where it begins").position(x: first.x, y: 20)
                side(ru ? "Результат" : "What it comes to").position(x: last.x, y: 20)
            }
            ForEach(Array(map.columns.enumerated()), id: \.offset) { column, stops in
                ForEach(Array(stops.enumerated()), id: \.element) { row, stop in
                    if case .sphere(let index) = stop {
                        ball(parts[index], disc, tint: tints[index], wave: depth[index], dim: eye != nil && depth[index] == nil && !before.contains(index)).position(spots[column][row])
                    }
                }
            }
            if known.isEmpty {
                Text(narrowed ? (parts.count == 1 ? (ru ? "Связь видна между двумя сферами. Добавьте ещё одну в фильтре справа вверху" : "A link takes two spheres. Add one more in the filter at the top right")
                                 : ru ? "Между выбранными сферами связей нет" : "No links between the spheres chosen")
                     : ru ? "Связей пока нет. Их отмечают в «Настроить», на шаге 5" : "No links yet. They are marked in “Set up”, in step 5")
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.5)).position(x: size.width / 2, y: size.height / 2)
            } else if !map.loose.isEmpty {
                Text((narrowed ? (ru ? "Без связей с выбранными: " : "Not linked to those chosen: ") : ru ? "Без связей: " : "Without links: ") + map.loose.map { parts[$0].name }.joined(separator: ", "))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).lineLimit(1).frame(width: size.width).position(x: size.width / 2, y: size.height - 12)
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.16), value: over)
    }

    private func side(_ words: String) -> some View {
        Text(words).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.42)).fixedSize()
    }

    /// Each link as it runs: from its beginning, by its passes, to its end.
    private func ways(_ map: OwnMap, _ known: [(from: Int, to: Int)], _ disc: CGFloat, _ spots: [[CGPoint]]) -> [[CGPoint]] {
        var place: [OwnMap.Stop: CGPoint] = [:], passes: [Int: [CGPoint]] = [:]
        for (column, stops) in map.columns.enumerated() {
            for (row, stop) in stops.enumerated() { if case .pass(let link) = stop { passes[link, default: []].append(spots[column][row]) } else { place[stop] = spots[column][row] } }
        }
        var ways: [[CGPoint]] = known.enumerated().map { index, link in
            guard let a = place[.sphere(link.from)], let b = place[.sphere(link.to)] else { return [] }
            return [a] + (map.back.contains(index) ? (passes[index] ?? []).reversed() : passes[index] ?? []) + [b]
        }
        // On each side of a sphere its links stand one under another, in the order of where they go.
        for sphere in parts.indices {
            for right in [true, false] {
                var here: [(way: Int, end: Bool, y: CGFloat)] = []
                for (index, link) in known.enumerated() where ways[index].count > 1 {
                    if link.from == sphere, (ways[index][1].x > ways[index][0].x) == right { here.append((index, false, ways[index][1].y)) }
                    if link.to == sphere, (ways[index][ways[index].count - 2].x > ways[index][ways[index].count - 1].x) == right { here.append((index, true, ways[index][ways[index].count - 2].y)) }
                }
                here.sort { ($0.y, $0.way) < ($1.y, $1.way) }
                let apart = min(18, disc * 0.66 / CGFloat(max(1, here.count)))
                for (order, end) in here.enumerated() {
                    let dy = (CGFloat(order) - CGFloat(here.count - 1) / 2) * apart, r = disc / 2 + 2, dx = max(0, r * r - dy * dy).squareRoot()
                    let at = end.end ? ways[end.way].count - 1 : 0
                    ways[end.way][at].x += right ? dx : -dx
                    ways[end.way][at].y += dy
                }
            }
        }
        return ways
    }

    private func draw(_ canvas: GraphicsContext, _ map: OwnMap, _ known: [(from: Int, to: Int)], _ ways: [[CGPoint]], _ depth: [Int: Int], _ eye: Int?) {
        for index in known.indices.sorted(by: { rank(known[$0], depth, eye) < rank(known[$1], depth, eye) }) where ways[index].count > 1 {
            let link = known[index], bright = rank(link, depth, eye)
            let look: (Color, Double, Double) = eye == nil ? (.white, 0.34, 0.14)
                : bright > 1 ? (SelfWorkStyle.green, max(0.34, 0.95 - 0.24 * Double(depth[link.from] ?? 0)), max(0.18, 0.5 - 0.12 * Double(depth[link.from] ?? 0)))
                : bright == 1 ? (.white, 0.55, 0.3) : (.white, 0.11, 0.05)
            stream(canvas, ways[index], look, back: map.back.contains(index))
        }
    }

    /// 2 and more, it is on the way from the one looked at, the nearer the
    /// more; 1, it comes to it; 0, neither.
    private func rank(_ link: (from: Int, to: Int), _ depth: [Int: Int], _ eye: Int?) -> Int {
        if let a = depth[link.from], let b = depth[link.to], b == a + 1 { return 20 - a }
        return link.to == eye ? 1 : 0
    }

    /// Wide where it begins, a head where it ends; one that runs back is dotted.
    private func stream(_ canvas: GraphicsContext, _ way: [CGPoint], _ look: (Color, Double, Double), back: Bool) {
        var line: [CGPoint] = []
        for (a, b) in zip(way, way.dropFirst()) {
            let half = (b.x - a.x) / 2, steps = 32
            for step in (line.isEmpty ? 0 : 1)...steps {
                let t = CGFloat(step) / CGFloat(steps), u = 1 - t
                let x = u * u * u * a.x + 3 * u * u * t * (a.x + half) + 3 * u * t * t * (b.x - half) + t * t * t * b.x
                line.append(CGPoint(x: x, y: (u * u * u + 3 * u * u * t) * a.y + (3 * u * t * t + t * t * t) * b.y))
            }
        }
        guard let first = line.first, let end = line.last, line.count > 2 else { return }
        let toward: CGFloat = end.x > way[way.count - 2].x ? 1 : -1, tip = end, shade = Gradient(colors: [look.0.opacity(look.1), look.0.opacity(look.2)])
        line[line.count - 1].x -= toward * 8
        if back {
            var path = Path()
            path.addLines(line)
            canvas.stroke(path, with: .linearGradient(shade, startPoint: first, endPoint: end), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1.5, 5.5]))
        } else {
            var upper: [CGPoint] = [], lower: [CGPoint] = []
            for (index, p) in line.enumerated() {
                let q = line[min(index + 1, line.count - 1)], o = line[max(index - 1, 0)], long = max(0.01, hypot(q.x - o.x, q.y - o.y))
                let wide = 6 - 4.4 * CGFloat(index) / CGFloat(line.count - 1), nx = -(q.y - o.y) / long * wide, ny = (q.x - o.x) / long * wide
                upper.append(CGPoint(x: p.x + nx, y: p.y + ny)); lower.append(CGPoint(x: p.x - nx, y: p.y - ny))
            }
            var path = Path()
            path.addLines(upper + lower.reversed())
            path.closeSubpath()
            if look.1 > 0.3, look.0 != .white { canvas.stroke(path, with: .color(look.0.opacity(0.1)), style: StrokeStyle(lineWidth: 7, lineJoin: .round)) }
            canvas.fill(path, with: .linearGradient(shade, startPoint: first, endPoint: end))
        }
        var head = Path()
        head.addLines([tip, CGPoint(x: tip.x - toward * 9, y: tip.y - 5), CGPoint(x: tip.x - toward * 9, y: tip.y + 5)])
        head.closeSubpath()
        canvas.fill(head, with: .color(look.0.opacity(min(1, look.1))))
    }

    private func ball(_ part: OwnSegments.Part, _ d: CGFloat, tint: OwnTint, wave: Int?, dim: Bool) -> some View {
        let front = part.id == lit, hot = over == part.id, percent = Int((part.share * 100).rounded())
        return OwnHub(part: part, size: d, lit: front, hot: hot, note: .percent, ru: ru).environment(\.ownTint, tint)
        .opacity(dim ? 0.45 : 1)
        .overlay(alignment: .topLeading) {
            // Its turn on the way from the one looked at.
            if let wave, wave > 0 { OwnTrain.turn(wave).offset(x: d * 0.04, y: d * 0.04) }
        }
        .contentShape(Circle())
        .onHover { inside in if inside { over = part.id } else if over == part.id { over = nil } }
        .onTapGesture { press(part.id) }
        .help(ru ? "\(part.name): прокачано \(percent) %" : "\(part.name): \(percent) % is there")
        .accessibilityElement(children: .ignore).accessibilityLabel("\(part.name), \(percent) %")
        .accessibilityAddTraits(front ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { press(part.id) }
    }
}

// MARK: - The train

/// Under the links: the order in which things are set off, from the sphere
/// chosen on, one carriage after another; at its left, what sets it off.
/// A light runs along it once, from the engine to the last carriage.
struct OwnTrain: View {
    static let height: CGFloat = 38
    let parts: [OwnSegments.Part]
    let links: [OwnMandala.Link]
    let lit: UUID?
    /// Only some of the spheres are looked at.
    let narrowed: Bool
    let width: CGFloat
    let ru: Bool
    let press: (UUID) -> Void
    @State private var light = -1

    static func turn(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.black.opacity(0.85))
            .frame(width: 17, height: 17).background(Circle().fill(SelfWorkStyle.green))
    }

    var body: some View {
        let place = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1.id, $0) })
        let known = links.compactMap { link in place[link.from].flatMap { a in place[link.to].map { (from: a, to: $0) } } }
        if let lit, let start = place[lit] {
            let waves = OwnMap.waves(from: start, links: known), before = known.filter { $0.to == start }.map(\.from)
            train(waves, before)
            .frame(width: width, height: Self.height)
            .task(id: "\(lit)\(known.count)") { await run(waves.count) }
        }
    }

    /// The light goes from carriage to carriage, and goes out.
    private func run(_ count: Int) async {
        light = -1
        guard count > 1, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        for index in 0..<count {
            withAnimation(.easeInOut(duration: 0.3)) { light = index }
            try? await Task.sleep(nanoseconds: 420_000_000)
            if Task.isCancelled { return }
        }
        withAnimation(.easeOut(duration: 0.5)) { light = -1 }
    }

    /// Pictures only: the names are in the picture over it, and under the pointer.
    private func train(_ waves: [[Int]], _ before: [Int]) -> some View {
        HStack(spacing: 7) {
            if !before.isEmpty {
                carriage(before, tint: .white, glow: false).opacity(0.62)
                    .help((ru ? "Её запускают: " : "Set off by: ") + before.map { parts[$0].name }.joined(separator: ", "))
                arrow(false)
            }
            ForEach(Array(waves.enumerated()), id: \.offset) { index, wave in
                if index > 0 { arrow(light >= index) }
                HStack(spacing: 6) {
                    if index > 0 { Self.turn(index) }
                    carriage(wave, tint: SelfWorkStyle.green, glow: light == index, front: index == 0)
                }
            }
            if waves.count == 1 {
                Text(narrowed ? (ru ? "среди выбранных дальше никого" : "none of those chosen after it") : ru ? "дальше никого не запускает" : "sets nothing off").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).padding(.leading, 4)
            }
        }
        .fixedSize()
    }

    private func arrow(_ on: Bool) -> some View {
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(on ? AnyShapeStyle(SelfWorkStyle.green) : AnyShapeStyle(.white.opacity(0.35)))
    }

    private func carriage(_ list: [Int], tint: Color, glow: Bool, front: Bool = false) -> some View {
        HStack(spacing: 2) {
            ForEach(list, id: \.self) { index in
                Button { press(parts[index].id) } label: {
                    Image(systemName: parts[index].symbol ?? "circle").font(.system(size: 14, weight: front ? .semibold : .regular))
                        .foregroundStyle(.white.opacity(front ? 1 : 0.88)).frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(parts[index].name).accessibilityLabel(parts[index].name)
            }
        }
        .padding(.horizontal, front ? 4 : 5).frame(height: 30)
        .background(Capsule().fill(glow ? tint.opacity(0.24) : .white.opacity(front ? 0.16 : 0.07)))
        .overlay(Capsule().strokeBorder(tint.opacity(glow ? 0.9 : front ? 0.5 : 0.24), lineWidth: 0.9))
        .shadow(color: glow ? tint.opacity(0.5) : .clear, radius: 7)
    }
}
