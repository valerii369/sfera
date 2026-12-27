// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import SwiftUI

// An experiment: the mandala as the skills of a game. It only looks at what is
// there already: a level is ten in a hundred of a point's share, one ring of
// the wheel, and nothing of its own is saved but the look chosen.

/// How the flow shows: all the skills of all the spheres at once, one sphere as
/// a tree of its skills, or every link in one picture.
enum OwnMode: String, CaseIterable {
    case web, walk, map, grid

    func title(_ ru: Bool) -> String {
        switch self {
        case .map: ru ? "Схема" : "Map"
        case .walk: ru ? "Дерево" : "Tree"
        case .grid: ru ? "Сетка скиллов" : "Skill grid"
        case .web: ru ? "Созвездие" : "Constellation"
        }
    }

    var symbol: String {
        switch self {
        case .map: "point.3.connected.trianglepath.dotted"
        case .walk: "arrow.triangle.branch"
        case .grid: "circle.hexagongrid"
        case .web: "sparkles"
        }
    }

    func help(_ ru: Bool) -> String {
        switch self {
        case .map: ru ? "Все связи сфер одной схемой" : "Every link between the spheres in one picture"
        case .grid: ru ? "Все скиллы на одной карте: нажатый встаёт в центр и раскрывает свои ветки" : "Every skill on one map: the one pressed comes to the middle and unfolds"
        case .walk: ru ? "Вы идёте вперёд: нажмите, куда, и встанете там" : "You walk on: press where to, and you stand there"
        case .web: ru ? "Все сферы сразу: от каждой её установки, от них то, что вы выбираете" : "All the spheres at once: from each its points, from them their deeds"
        }
    }
}

/// Levels, and where the skills stand; told from numbers alone.
enum OwnLevel {
    static let top = 10

    static func of(_ share: Double) -> Int { min(top, max(0, Int((share * 100 + 0.000_1) / 10))) }
    /// How much of the way to the next one is behind, 0…1.
    static func part(_ share: Double) -> Double { of(share) >= top ? 1 : min(1, max(0, share * 10 - Double(of(share)))) }
    /// Whole days of doing everything until the next one.
    static func days(_ share: Double) -> Int {
        of(share) >= top ? 0 : max(1, Int((Double(of(share) + 1) * 10 - share * 100 - 0.000_1).rounded(.up)))
    }

    /// Under a skill there is room for what tells it from the others only.
    static func short(_ text: String) -> String {
        guard let begin = text.range(of: #"^я есть\s+((тот|та|то|человек),?\s+(кто|кому|кого|чей|который|которая)\s+)?"#, options: [.regularExpression, .caseInsensitive]), begin.upperBound < text.endIndex else { return text }
        let rest = text[begin.upperBound...]
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }

    /// The nearest to being one's own first: what is there, then the farther
    /// grown, then by the way.
    static func order(_ list: [(have: Bool, share: Double, place: Int)]) -> [Int] {
        list.indices.sorted { a, b in
            let x = list[a], y = list[b]
            if x.have != y.have { return x.have }
            if x.share != y.share { return x.share > y.share }
            return x.place != y.place ? x.place < y.place : a < b
        }
    }

}

extension OwnLanes {
    /// The links as they are seen: those of the one looked at in its colour, those
    /// that lead to it white, the others hardly there.
    static func draw(_ canvas: GraphicsContext, _ bends: [(from: Int, to: Int, way: [CGPoint])], front: Int?, tints: [OwnTint], light: Double = 1) {
        func rank(_ bend: (from: Int, to: Int, way: [CGPoint])) -> Int { bend.from == front ? 2 : bend.to == front ? 1 : 0 }
        for bend in bends.sorted(by: { rank($0) < rank($1) }) {
            let way = bend.way
            guard way.count > 5, let end = way.last, let begin = way.first else { continue }
            let on = rank(bend), tint = tints[bend.from].main, color: Color = on == 2 ? tint : .white, strong = [0.13, 0.55, 1][on] * light
            // Its head is its end.
            let from = way[way.count - 6], long = max(0.1, hypot(end.x - from.x, end.y - from.y)), u = CGPoint(x: (end.x - from.x) / long, y: (end.y - from.y) / long)
            let line = Path { $0.addLines(way.filter { hypot($0.x - end.x, $0.y - end.y) > 5 }) }
            if on == 2 { canvas.stroke(line, with: .color(tint.opacity(0.17 * light)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)) }
            canvas.stroke(line, with: .linearGradient(Gradient(colors: [color.opacity(strong * 0.4), color.opacity(strong)]), startPoint: begin, endPoint: end), style: StrokeStyle(lineWidth: on == 2 ? 2.2 : 1.4, lineCap: .round, lineJoin: .round))
            canvas.fill(Path { p in
                p.addLines([end, CGPoint(x: end.x - u.x * 8 - u.y * 4.5, y: end.y - u.y * 8 + u.x * 4.5), CGPoint(x: end.x - u.x * 8 + u.y * 4.5, y: end.y - u.y * 8 - u.x * 4.5)])
                p.closeSubpath()
            }, with: .color(color.opacity(strong)))
        }
    }
}

/// How links go round the middle without crossing: each by one side, the
/// longer nearer to the middle, and at a sphere in the order that keeps them
/// apart. Where the spheres' own order leaves a crossing, the fewest.
struct OwnLanes {
    struct Lane {
        let from: Int, to: Int
        /// Towards the higher numbers, and how many spheres on.
        let up: Bool, steps: Int
        /// 1, the outermost.
        var level = 1
        /// Its places at both ends, from the middle of that sphere.
        var out = 0.0, into = 0.0
    }
    private(set) var lanes: [Lane] = []
    private(set) var crossings = 0
    var levels: Int { lanes.map(\.level).max() ?? 1 }

    init(count n: Int, links: [(from: Int, to: Int)]) {
        guard n > 1 else { return }
        var up = links.map { ($0.to - $0.from + n) % n * 2 <= n }
        func arc(_ k: Int) -> (at: Int, long: Int) { up[k] ? (links[k].from, (links[k].to - links[k].from + n) % n) : (links[k].to, (links[k].from - links[k].to + n) % n) }
        func cross(_ a: Int, _ b: Int) -> Int {
            let x = arc(a), y = arc(b)
            return [-n, 0, n].filter { turn in let at = y.at + turn; return x.at < at && at < x.at + x.long && x.at + x.long < at + y.long || at < x.at && x.at < at + y.long && at + y.long < x.at + x.long }.count
        }
        func cost() -> Int { links.indices.reduce(0) { sum, a in sum + arc(a).long + (0..<a).reduce(0) { $0 + cross(a, $1) * 100 } } }
        // The other way round, wherever that is better.
        var best = cost(), better = true
        while better {
            better = false
            for k in links.indices { up[k].toggle(); let now = cost(); if now < best { best = now; better = true } else { up[k].toggle() } }
        }
        crossings = best / 100
        lanes = links.indices.map { Lane(from: links[$0].from, to: links[$0].to, up: up[$0], steps: arc($0).long) }
        for k in links.indices.sorted(by: { (arc($0).long, $0) < (arc($1).long, $1) }) {
            for other in links.indices where (arc(other).long, other) < (arc(k).long, k) {
                let x = arc(k), y = arc(other)
                // Over any part of the way together, each has a lane of its own.
                if cross(k, other) > 0 || [-n, 0, n].contains(where: { x.at <= y.at + $0 && y.at + $0 + y.long <= x.at + x.long }) { lanes[k].level = max(lanes[k].level, lanes[other].level + 1) }
            }
        }
        for sphere in 0..<n {
            var here: [(link: Int, start: Bool, up: Bool)] = []
            for k in links.indices {
                if links[k].from == sphere { here.append((k, true, up[k])) }
                if links[k].to == sphere { here.append((k, false, !up[k])) }
            }
            here.sort { a, b in
                if a.up != b.up { return !a.up }
                let x = (arc(a.link).long, a.link), y = (arc(b.link).long, b.link)
                return a.up ? x > y : x < y
            }
            for (place, end) in here.enumerated() {
                let off = Double(place) - Double(here.count - 1) / 2
                if end.start { lanes[end.link].out = off } else { lanes[end.link].into = off }
            }
        }
    }

    /// Each link as a line of points round the middle, which is at zero, from
    /// the rim of its sphere to the rim of the other. The spheres are told by
    /// their angle, which grows with their number, how far they stand and how
    /// large they are.
    func points(_ spheres: [(angle: Double, far: Double, size: Double)], heart: Double) -> [[CGPoint]] {
        // Past every sphere, and before the heart.
        let rim = (spheres.map { $0.far - $0.size / 2 }.min() ?? 0) - 11, gap = min(17, max(0, rim - heart / 2 - 9) / Double(max(1, levels)))
        func port(_ sphere: (angle: Double, far: Double, size: Double), _ off: Double, _ most: Double) -> (angle: Double, far: Double) {
            // All of them within the side of the sphere that faces the middle.
            let turn = off * min(0.12, 0.7 * sphere.size / 2 / sphere.far / max(1, most)), deep = sphere.size / 2 + 5
            return (sphere.angle + turn, sphere.far * cos(turn) - max(0, deep * deep - pow(sphere.far * sin(turn), 2)).squareRoot())
        }
        let most = lanes.flatMap { [abs($0.out), abs($0.into)] }.max() ?? 0
        return lanes.map { lane in
            let x = port(spheres[lane.from], lane.out, most), y = port(spheres[lane.to], lane.into, most), way: Double = lane.up ? 1 : -1
            var long = ((y.angle - x.angle) * way).truncatingRemainder(dividingBy: 2 * .pi)
            if long < 0 { long += 2 * .pi }
            let low = rim - gap * Double(lane.level - 1), soft = 0.2
            return (0...40).map { step in
                // Closer together at the ends, where it bends.
                let t = Double(step) / 40, along = (t - sin(2 * .pi * t) / (2 * .pi) * 0.75) * long
                let near = exp(-pow(along / soft, 1.35)), end = exp(-pow((long - along) / soft, 1.35)), far = low + (x.far - low) * near + (y.far - low) * end, angle = x.angle + way * along
                return CGPoint(x: far * cos(angle), y: far * sin(angle))
            }
        }
    }
}

/// A point of a sphere as a skill.
struct OwnSkill: Identifiable {
    enum State { case have, grows, open, later }
    let id: UUID
    let sphere: UUID
    let name: String
    let letter: String
    let share: Double
    let state: State

    var level: Int { OwnLevel.of(share) }
    /// Without what every one of them begins with: “I am the one who…”.
    var short: String { OwnLevel.short(name) }

    func said(_ ru: Bool) -> String {
        switch state {
        case .have: ru ? "Прокачано, это уже я" : "Mastered: it is me already"
        case .grows: ru ? "Прокачивается" : "Growing"
        case .open: ru ? "Открыто, можно начинать" : "Open: it can be begun"
        case .later: ru ? "Дальше на пути, точка \(letter)" : "Farther on the way, point \(letter)"
        }
    }
}

// MARK: - Lines

/// A bent line, and any place on it.
struct OwnBend {
    let a: CGPoint, c: CGPoint, d: CGPoint, b: CGPoint

    /// Out of one side and into the other.
    static func across(_ a: CGPoint, _ b: CGPoint) -> OwnBend {
        let half = (b.x - a.x) * 0.5
        return OwnBend(a: a, c: CGPoint(x: a.x + half, y: a.y), d: CGPoint(x: b.x - half, y: b.y), b: b)
    }

    static func straight(_ a: CGPoint, _ b: CGPoint) -> OwnBend { bowed(a, b, to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)) }

    static func bowed(_ a: CGPoint, _ b: CGPoint, to m: CGPoint) -> OwnBend {
        OwnBend(a: a, c: CGPoint(x: a.x + (m.x - a.x) * 2 / 3, y: a.y + (m.y - a.y) * 2 / 3), d: CGPoint(x: b.x + (m.x - b.x) * 2 / 3, y: b.y + (m.y - b.y) * 2 / 3), b: b)
    }

    func point(_ t: CGFloat) -> CGPoint {
        let u = 1 - t, w = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
        return CGPoint(x: w.0 * a.x + w.1 * c.x + w.2 * d.x + w.3 * b.x, y: w.0 * a.y + w.1 * c.y + w.2 * d.y + w.3 * b.y)
    }

    var points: [CGPoint] { (0...24).map { point(CGFloat($0) / 24) } }
    var path: Path { Path { $0.move(to: a); $0.addCurve(to: b, control1: c, control2: d) } }
}

/// Light running along the lines that are lit. With less motion asked for,
/// there is none.
struct OwnSparks: View {
    let ways: [[CGPoint]]
    var tint = SelfWorkStyle.green
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if !still, !ways.isEmpty {
            let long = ways.map { way in zip(way, way.dropFirst()).reduce(0) { $0 + Double(hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y)) } }
            // Only the place the lines take is drawn anew each time.
            let all = ways.joined(), left = (all.map(\.x).min() ?? 0) - 8, top = (all.map(\.y).min() ?? 0) - 8
            let size = CGSize(width: (all.map(\.x).max() ?? 0) + 8 - left, height: (all.map(\.y).max() ?? 0) + 8 - top)
            TimelineView(.animation(minimumInterval: 1 / 20)) { time in
                Canvas { canvas, _ in
                    canvas.translateBy(x: -left, y: -top)
                    let now = time.date.timeIntervalSinceReferenceDate
                    for (index, way) in ways.enumerated() where way.count > 1 {
                        let whole = max(1, long[index]), period = min(6, max(1.8, whole / 62))
                        for k in 0..<2 {
                            let t = (now / period + Double(k) / 2 + Double(index) * 0.17).truncatingRemainder(dividingBy: 1)
                            // A head and a short tail behind it, paler and paler.
                            for tail in 0..<5 {
                                let at = t - Double(tail) * 3.2 / whole
                                guard at > 0 else { continue }
                                let on = at * Double(way.count - 1), a = way[Int(on)], b = way[min(way.count - 1, Int(on) + 1)], part = CGFloat(on - on.rounded(.down))
                                let p = CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part), light = sin(at * .pi) * (1 - Double(tail) / 5), r = 2.1 - CGFloat(tail) * 0.3
                                if tail == 0 { canvas.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .radialGradient(Gradient(colors: [tint.opacity(0.55 * light), .clear]), center: p, startRadius: 0, endRadius: 6)) }
                                canvas.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.95 * light)))
                            }
                        }
                    }
                }
            }
            .frame(width: size.width, height: size.height).offset(x: left, y: top)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

// MARK: - Discs

enum OwnGlow { static let light = UnitPoint(x: 0.34, y: 0.24) }

/// The light of what is one's own: green, or each sphere's own colour.
struct OwnTint: Equatable {
    let main: Color, pale: Color, deep: Color
    static let green = OwnTint(main: SelfWorkStyle.green, pale: Color(red: 0.74, green: 1, blue: 0.82), deep: Color(red: 0.1, green: 0.52, blue: 0.28))
    private static let all: [(Double, Double, Double)] = [(0.98, 0.46, 0.62), (0.35, 0.87, 0.55), (0.97, 0.8, 0.36), (0.36, 0.74, 0.99), (0.29, 0.83, 0.71), (0.71, 0.55, 0.98), (0.5, 0.89, 0.95), (0.55, 0.62, 1)]
    /// A sphere's own, by its place among them.
    static func of(_ index: Int) -> OwnTint {
        let c = all[index % all.count]
        func mix(_ to: Double, _ part: Double) -> Color { Color(red: c.0 + (to - c.0) * part, green: c.1 + (to - c.1) * part, blue: c.2 + (to - c.2) * part) }
        return OwnTint(main: mix(0, 0), pale: mix(1, 0.6), deep: mix(0, 0.45))
    }
}

private struct OwnTintKey: EnvironmentKey { static let defaultValue = OwnTint.green }
private struct OwnRoundKey: EnvironmentKey { static let defaultValue = false }
private struct OwnLevelsKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var ownTint: OwnTint { get { self[OwnTintKey.self] } set { self[OwnTintKey.self] = newValue } }
    /// Ten levels, not a hundred days.
    var ownLevels: Bool { get { self[OwnLevelsKey.self] } set { self[OwnLevelsKey.self] = newValue } }
    /// Balls with light on them, not flat discs.
    var ownRound: Bool { get { self[OwnRoundKey.self] } set { self[OwnRoundKey.self] = newValue } }
}

/// A ring in ten parts, one a level.
struct OwnGauge: View {
    let share: Double
    let size: CGFloat
    var line: CGFloat = 3
    var dim = false
    @Environment(\.ownTint) private var tint

    var body: some View {
        let round = .pi * (size - line), gap: CGFloat = size >= 40 ? min(4, size * 0.055) : 0
        let style = StrokeStyle(lineWidth: line, lineCap: gap > 0 ? .butt : .round, dash: gap > 0 ? [round / 10 - gap, gap] : [])
        ZStack {
            Circle().inset(by: line / 2).stroke(.white.opacity(dim ? 0.09 : 0.16), style: style)
            Circle().inset(by: line / 2).trim(from: 0, to: share)
                .stroke(AngularGradient(colors: [tint.main.opacity(0.75), tint.pale], center: .center, startAngle: .zero, endAngle: .degrees(max(1, 360 * share))), style: style)
        }
        // The first part begins right at the top.
        .rotationEffect(.degrees(-90 + (gap > 0 ? Double(gap / round) * 180 : 0)))
        .frame(width: size, height: size)
    }
}

/// The body of a disc: flat, or a dark ball with light on it from above.
struct OwnBall: View {
    var tint = Color.white
    let light: Double
    let size: CGFloat
    @Environment(\.ownRound) private var round

    var body: some View {
        ZStack {
            // What lies under it does not show through.
            Circle().fill(Color(red: 0.055, green: 0.06, blue: 0.07))
            if !round { Circle().fill(tint.opacity(light * 0.72)) } else {
            Circle().fill(RadialGradient(colors: [tint.opacity(min(1, light * 1.9)), tint.opacity(light * 0.75), tint.opacity(light * 0.25)], center: OwnGlow.light, startRadius: 0, endRadius: size * 0.82))
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(min(0.6, 0.1 + light)), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
            }
        }
        .frame(width: size, height: size)
    }
}

/// A skill: a tick once it is one's own, its level while it grows, else the
/// letter of its point of the way. Too small for words, it is only a light.
struct OwnNode: View {
    let skill: OwnSkill
    let size: CGFloat
    let lit: Bool
    let hot: Bool
    @Environment(\.ownTint) private var tint
    @Environment(\.ownRound) private var round
    @Environment(\.ownLevels) private var levels

    var body: some View {
        let line = max(1.6, size * 0.06)
        ZStack {
            switch skill.state {
            case .have:
                if round {
                    Circle().fill(RadialGradient(colors: [tint.pale, tint.main, tint.deep], center: OwnGlow.light, startRadius: 0, endRadius: size * 0.8))
                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                } else { Circle().fill(tint.main) }
                if size >= 22 { Image(systemName: "checkmark").font(.system(size: size * 0.33, weight: .bold)).foregroundStyle(Color.black.opacity(0.78)) }
            case .grows:
                OwnBall(tint: tint.main, light: 0.26, size: size)
                OwnGauge(share: skill.share, size: size, line: line)
                if size >= 22 { Text("\(levels ? skill.level : Int((skill.share * 100).rounded()))").font(.system(size: size * (levels || skill.share < 0.095 ? 0.38 : 0.34), weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white) }
            case .open:
                OwnBall(light: 0.2, size: size)
                Circle().inset(by: line / 2).stroke(.white.opacity(0.42), lineWidth: line * 0.7)
                if size >= 30 { Text(skill.letter).font(.system(size: size * 0.33, weight: .semibold)).foregroundStyle(.white.opacity(0.96)) }
                else { Circle().fill(.white.opacity(0.85)).frame(width: size * 0.3, height: size * 0.3) }
            case .later:
                if size >= 26 {
                    OwnBall(light: 0.055, size: size)
                    Circle().inset(by: line / 2).stroke(.white.opacity(0.15), lineWidth: 1)
                    Text(skill.letter).font(.system(size: size * 0.31, weight: .medium)).foregroundStyle(.white.opacity(0.42))
                } else { Circle().fill(.white.opacity(0.36)).padding(size * 0.14) }
            }
        }
        .frame(width: size, height: size)
        .background { if skill.state == .have || skill.state == .grows { halo } }
        .overlay { if lit || hot { Circle().stroke(.white.opacity(lit ? 0.95 : 0.5), lineWidth: 1.6).padding(-max(4, size * 0.1)) } }
        .scaleEffect(hot && !lit ? 1.08 : 1)
    }

    private var halo: some View {
        let strong = (skill.state == .have ? 0.42 : 0.12 + 0.22 * skill.share) * (round ? 1 : 0.7), wide = size * 2.3
        return Circle().fill(RadialGradient(colors: [tint.main.opacity(strong), tint.main.opacity(strong * 0.25), .clear], center: .center, startRadius: size * 0.3, endRadius: wide / 2))
            .frame(width: wide, height: wide)
    }
}

/// A sphere among its skills.
struct OwnHub: View {
    enum Note { case none, level, percent }
    let part: OwnSegments.Part
    let size: CGFloat
    let lit: Bool
    let hot: Bool
    var note = Note.none
    /// Light about it while it is lit; else only the disc is lighter.
    var glows = true
    let ru: Bool
    @Environment(\.ownTint) private var tint
    @Environment(\.ownRound) private var round
    @Environment(\.ownLevels) private var levels

    var body: some View {
        let named = size >= 68
        VStack(spacing: size * 0.03) {
            Image(systemName: part.symbol ?? "circle").font(.system(size: size * (named ? 0.19 : 0.36), weight: .medium)).frame(height: size * (named ? 0.22 : 0.4))
            if named { Text(part.name).font(.system(size: max(9, size * 0.1), weight: .semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75).frame(width: size - 18) }
            if named, note != .none {
                Text(note == .percent || !levels ? "\(Int((part.share * 100).rounded())) %" : ru ? "ур. \(OwnLevel.of(part.share))" : "lv. \(OwnLevel.of(part.share))")
                    .font(.system(size: max(9.5, size * 0.09), weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(note == .level ? AnyShapeStyle(tint.main) : AnyShapeStyle(.white.opacity(0.6)))
            }
        }
        .foregroundStyle(.white.opacity(0.95))
        .frame(width: size, height: size)
        .background { OwnBall(light: lit ? 0.27 : hot ? 0.19 : 0.11, size: size) }
        .overlay { OwnGauge(share: part.share, size: size, line: max(2.2, size * 0.034)) }
        .background {
            let wide = size * 1.9
            Circle().fill(RadialGradient(colors: [tint.main.opacity((lit && glows ? 0.3 : 0.03 + 0.2 * part.share) * (round ? 1 : 0.6)), .clear], center: .center, startRadius: size * 0.4, endRadius: wide / 2)).frame(width: wide, height: wide)
        }
        .contentShape(Circle())
    }
}

/// What the looks of the discs mean.
private struct OwnLegend: View {
    let ru: Bool
    var deeds = false
    @Environment(\.ownTint) private var tint
    var body: some View {
        HStack(spacing: 18) {
            item(ru ? "прокачано" : "mastered") { Circle().fill(tint.main) }
            item(ru ? "растёт" : "growing") { ZStack { Circle().stroke(.white.opacity(0.18), lineWidth: 2); Circle().trim(from: 0, to: 0.4).stroke(tint.main, lineWidth: 2).rotationEffect(.degrees(-90)) } }
            item(ru ? "открыто" : "open") { ZStack { Circle().stroke(.white.opacity(0.5), lineWidth: 1.4); Circle().fill(.white.opacity(0.85)).padding(3.2) } }
            item(ru ? "дальше на пути" : "farther on the way") { Circle().fill(.white.opacity(0.32)).padding(2) }
            if deeds { item(ru ? "«Выбираю», галочка – отмечено сегодня" : "a choice, ticked when done today") { Circle().fill(tint.main.opacity(0.85)).overlay { Image(systemName: "checkmark").font(.system(size: 5, weight: .black)).foregroundStyle(.black.opacity(0.8)) }.padding(0.5) } }
        }
        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize().allowsHitTesting(false)
    }

    private func item(_ words: String, @ViewBuilder _ mark: () -> some View) -> some View {
        HStack(spacing: 6) { mark().frame(width: 10, height: 10); Text(words) }
    }
}

/// Behind the discs: the dark deepens towards the middle, so that they stand
/// out on any glass, and small lights lie in it. Always the same ones.
struct OwnNight: View, Equatable {
    enum Lights { case stars, grid }
    let lights: Lights
    let middle: CGPoint
    let reach: CGSize

    var body: some View {
        Canvas { canvas, size in
            canvas.drawLayer { layer in
                layer.translateBy(x: middle.x, y: middle.y)
                layer.scaleBy(x: reach.width / 100, y: reach.height / 100)
                layer.fill(Path(ellipseIn: CGRect(x: -115, y: -115, width: 230, height: 230)), with: .radialGradient(Gradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .black.opacity(0.3), location: 0.55), .init(color: .clear, location: 1)]), center: .zero, startRadius: 0, endRadius: 115))
            }
            func fade(_ p: CGPoint) -> Double { max(0, 1 - Double(pow((p.x - middle.x) / (reach.width * 1.08), 2) + pow((p.y - middle.y) / (reach.height * 1.08), 2))) }
            switch lights {
            case .grid:
                let step: CGFloat = 27
                for column in -40...40 { for row in -30...30 {
                    let p = CGPoint(x: middle.x + CGFloat(column) * step, y: middle.y + CGFloat(row) * step), light = fade(p)
                    guard light > 0.02, p.x > 0, p.y > 0, p.x < size.width, p.y < size.height else { continue }
                    canvas.fill(Path(ellipseIn: CGRect(x: p.x - 0.8, y: p.y - 0.8, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.15 * light)))
                } }
            case .stars:
                var seed: UInt64 = 11
                func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10_000) / 10_000 }
                for _ in 0..<190 {
                    let far = next().squareRoot() * 1.06, angle = next() * 2 * .pi, r = 0.45 + pow(next(), 3) * 0.95, light = 0.1 + 0.3 * Double(next())
                    let p = CGPoint(x: middle.x + cos(angle) * far * reach.width, y: middle.y + sin(angle) * far * reach.height)
                    canvas.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(light)))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A press on a disc, and the pointer over it.
struct OwnPress: ViewModifier {
    let id: UUID
    @Binding var over: UUID?
    let words: String
    let lit: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(Circle())
            .onHover { inside in if inside { over = id } else if over == id { over = nil } }
            .onTapGesture(perform: action)
            .help(words)
            .accessibilityElement(children: .ignore).accessibilityLabel(words)
            .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }
}

// MARK: - The constellation

/// All the spheres round who one is: from each all of its points, side by side
/// on one round and always in their places, and beyond them the deeds that show
/// them. By the point chosen there is a place for one more.
struct OwnSky: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let parts: [OwnSegments.Part]
    let skills: [UUID: [OwnSkill]]
    let links: [OwnMandala.Link]
    let title: String
    let total: Double
    /// The sphere chosen, and the skill.
    let front: UUID?
    let lit: UUID?
    let size: CGSize
    let ru: Bool
    /// The deeds of each point.
    let deeds: [UUID: [SelfProgram]]
    let today: Date
    /// Each sphere's light, in the order of the parts.
    let tints: [OwnTint]
    let press: (OwnSkill) -> Void
    let go: (UUID) -> Void
    @State private var over: UUID?
    @State private var overAdd = false
    @State private var breath = false
    @AppStorage(DefaultsKey.selfWorkOwnCloud) private var cloud = false
    @Environment(\.ownRound) private var round
    @Environment(\.ownLevels) private var levels

    private struct Place { let angle: Double, at: CGPoint }

    private var high: CGFloat { size.height - 30 }
    private var reach: CGFloat { max(120, min(high / 2 - 18, size.width / 2 - 8)) }
    private var middle: CGPoint { CGPoint(x: size.width / 2, y: high / 2) }
    private var ring: CGFloat { reach * 0.385 }
    private var heart: CGFloat { max(50, ring * 0.68) }
    /// A sphere's part of the round.
    private var wide: Double { 2 * .pi / Double(max(1, parts.count)) }
    private var hub: CGFloat { min(84, parts.count > 2 ? 2 * ring * CGFloat(sin(wide / 2)) * 0.8 : ring * 0.6) }

    private func at(_ angle: Double, _ far: CGFloat) -> CGPoint { CGPoint(x: middle.x + far * cos(angle), y: middle.y + far * sin(angle)) }

    private var places: [Place] {
        parts.indices.map { let angle = Double($0) * wide - .pi / 2; return Place(angle: angle, at: at(angle, ring)) }
    }

    private func spots(_ place: Place, _ count: Int) -> [CGPoint] {
        let fan = min(wide * 0.86, 2.4)
        return (0..<count).map { at(place.angle + (count > 1 ? (Double($0) / Double(count - 1) - 0.5) * fan : 0), reach * 0.75) }
    }

    /// The point one more deed can be written for: the one chosen, until it is
    /// one's own.
    private func grows(_ skill: OwnSkill) -> Bool { skill.id == lit && skill.state != .have }
    /// How many places each point has beyond it, the one for a new deed last.
    private func counts(_ list: [OwnSkill]) -> [Int] { list.map { (deeds[$0.id]?.count ?? 0) + (grows($0) ? 1 : 0) } }

    /// Beyond the points their deeds, each as near to its own point as the
    /// others let it; where there are many, in two rows.
    private func beyond(_ spots: [CGPoint], _ counts: [Int]) -> [[CGPoint]] {
        var angles: [Double] = [], own: [Double] = []
        for (k, spot) in spots.enumerated() {
            let angle = atan2(spot.y - middle.y, spot.x - middle.x)
            // Along the fan, not over the seam of the circle.
            let from = own.last.map { last in angle + ((last - angle) / (2 * .pi)).rounded() * 2 * .pi } ?? angle
            own.append(from)
            angles += (0..<counts[k]).map { from + (Double($0) - Double(counts[k] - 1) / 2) * 0.001 }
        }
        let rows = Double(angles.count) * 18 > Double(reach) * 0.92 * 2 * .pi / Double(max(1, parts.count)) ? 2 : 1, apart = 18.5 / Double(reach * 0.92) / Double(rows)
        for _ in 0..<60 {
            for k in angles.indices.dropLast() where angles[k + 1] - angles[k] < apart {
                let more = (apart - (angles[k + 1] - angles[k])) / 2
                angles[k] -= more; angles[k + 1] += more
            }
        }
        var next = 0
        return counts.map { count in (0..<count).map { _ in defer { next += 1 }; return at(angles[next], reach * (rows == 2 ? (next % 2 == 0 ? 0.9 : 0.96) : 0.93)) } }
    }

    private func disc(_ skill: OwnSkill) -> CGFloat {
        let size: CGFloat = switch skill.state {
        case .have: 23
        case .grows: 26
        case .open: 18
        case .later: 11
        }
        return size * min(1, max(0.62, reach / 370)) * min(1, 8 / CGFloat(max(1, skills[skill.sphere]?.count ?? 1)) + 0.25)
    }

    /// The links on their lanes round the heart, as lines of points.
    private func lines(_ places: [Place], _ known: [(from: Int, to: Int)]) -> [[CGPoint]] {
        OwnLanes(count: places.count, links: known)
            .points(places.map { ($0.angle, Double(ring), Double(hub)) }, heart: Double(heart))
            .map { $0.map { CGPoint(x: middle.x + $0.x, y: middle.y + $0.y) } }
    }

    var body: some View {
        let places = places, index = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1.id, $0) })
        let known = links.compactMap { link in index[link.from].flatMap { a in index[link.to].map { (link: link, ends: (from: a, to: $0)) } } }
        let bends = zip(known, lines(places, known.map(\.ends))).map { (link: $0.link, way: $1) }
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.white.opacity(0.001)).onTapGesture { store.adding = nil }
            OwnNight(lights: .stars, middle: middle, reach: CGSize(width: reach, height: reach)).equatable()
            Canvas { canvas, _ in draw(canvas, places, bends) }.allowsHitTesting(false).accessibilityHidden(true)
            OwnSparks(ways: bends.filter { $0.link.from == front }.map(\.way), tint: parts.firstIndex { $0.id == front }.map { tints[$0].main } ?? SelfWorkStyle.green)
            core.position(middle)
            ForEach(Array(parts.enumerated()), id: \.element.id) { k, part in
                let list = skills[part.id] ?? [], place = places[k], spots = spots(place, list.count)
                let out = beyond(spots, counts(list))
                ForEach(Array(list.enumerated()), id: \.element.id) { n, skill in
                    star(skill, spots[n], dim: part.id != front)
                    small(skill, deeds[skill.id] ?? [], out[n], dim: part.id != front)
                    if grows(skill), let end = out[n].last { more(skill, end) }
                }
                .environment(\.ownTint, tints[k])
                let tied = links.contains { $0.from == front && $0.to == part.id || $0.to == front && $0.from == part.id }
                OwnHub(part: part, size: hub, lit: part.id == front, hot: part.id == over, ru: ru)
                    .opacity(part.id == front || part.id == over || tied ? 1 : 0.72)
                    .modifier(OwnPress(id: part.id, over: $over, words: ru ? "\(part.name): уровень \(OwnLevel.of(part.share)) из 10" : "\(part.name): level \(OwnLevel.of(part.share)) of 10", lit: part.id == front) { go(part.id) })
                    .environment(\.ownTint, tints[k])
                    .position(place.at)
            }
            if store.adding == nil { told(places) }
            writer(places)
            OwnLegend(ru: ru, deeds: true).position(x: size.width / 2, y: size.height - 10).opacity(size.width >= 520 ? 1 : 0)
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.14), value: over)
        .animation(.easeOut(duration: 0.14), value: overAdd)
        .animation(.easeOut(duration: 0.18), value: store.adding)
    }

    private func star(_ skill: OwnSkill, _ at: CGPoint, dim: Bool) -> some View {
        let d = disc(skill)
        return OwnNode(skill: skill, size: d, lit: skill.id == lit, hot: skill.id == over)
            .opacity(dim && skill.id != lit && skill.id != over ? 0.74 : 1)
            // Easy to hit, however small it is.
            .frame(width: max(26, d), height: max(26, d))
            .modifier(OwnPress(id: skill.id, over: $over, words: "\(skill.name)\n\(skill.said(ru))", lit: skill.id == lit) { press(skill) })
            .position(at)
    }

    /// The place for one more deed, beyond the point chosen.
    private func more(_ skill: OwnSkill, _ at: CGPoint) -> some View {
        let on = store.adding == skill.id
        // Drawn out into a line, it is that line's own.
        let gone = on && !cloud && !line(at).beside
        return Button { store.adding = on ? nil : skill.id } label: {
            Image(systemName: "plus").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white).rotationEffect(.degrees(on ? 45 : 0))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color(red: 0.055, green: 0.06, blue: 0.07))).background(Circle().fill(.white.opacity(0.1)))
                .overlay(Circle().fill(.white.opacity(on || overAdd ? 0.24 : 0.12))).overlay(Circle().strokeBorder(.white.opacity(on || overAdd ? 0.9 : 0.55), lineWidth: 1))
                .scaleEffect(overAdd ? 1.12 : 1).contentShape(Circle().inset(by: -4))
        }
        .buttonStyle(.plain).onHover { overAdd = $0 }.opacity(gone ? 0 : 1)
        .help(ru ? "Написать, чем вы это проявите: появится в «Выбираю»" : "Write how you show it: goes to Choosing")
        .position(at)
    }

    private static let quick: CGFloat = 214
    /// Where the line goes from its +: outward, or where the edge is near back
    /// over the map, then beside the + and off the point's own row. Turned, its
    /// + is at its right end.
    private func line(_ spot: CGPoint) -> (at: CGPoint, turned: Bool, beside: Bool) {
        let right = spot.x >= middle.x, half = Self.quick / 2 - 13, out = spot.x + (right ? half : -half)
        if out + Self.quick / 2 < size.width, out - Self.quick / 2 > 0 { return (CGPoint(x: out, y: spot.y), !right, false) }
        return (CGPoint(x: spot.x + (right ? -half : half), y: spot.y + (spot.y < middle.y ? -30 : 30)), right, true)
    }

    /// Where it is written: the + drawn out into a line, away from the middle,
    /// or a small cloud by it. Return adds it and waits for the next.
    @ViewBuilder private func writer(_ places: [Place]) -> some View {
        if let id = store.adding, id == lit, let k = parts.firstIndex(where: { skills[$0.id]?.contains { $0.id == id } == true }), let list = skills[parts[k].id],
           let n = list.firstIndex(where: { $0.id == id }), let spot = beyond(spots(places[k], list.count), counts(list))[n].last {
            Group {
                if cloud {
                    let width: CGFloat = 206, over = spot.y > 74 && spot.y < middle.y, beside = spot.y <= 74 || spot.y > high - 80
                    let x = beside ? spot.x + (spot.x < middle.x ? -1 : 1) * (width / 2 + 20) : min(max(spot.x, width / 2 + 4), size.width - width / 2 - 4)
                    OwnQuick(point: id, cloud: true, turned: false, ru: ru)
                        .frame(width: width, height: 54)
                        .background(OwnPlate(radius: 17))
                        .overlay(alignment: over ? .bottom : .top) {
                            // It points at its +.
                            if !beside {
                                Image(systemName: "arrowtriangle.down.fill").font(.system(size: 8)).foregroundStyle(.white.opacity(0.3)).rotationEffect(.degrees(over ? 0 : 180))
                                    .offset(x: min(max(spot.x - x, 16 - width / 2), width / 2 - 16), y: over ? 8 : -8)
                            }
                        }
                        .position(x: x, y: beside ? max(29, spot.y) : over ? spot.y - 47 : spot.y + 47)
                } else {
                    let line = line(spot)
                    OwnQuick(point: id, cloud: false, turned: line.turned, ru: ru)
                        .frame(width: Self.quick, height: 28)
                        .background(OwnPlate(radius: 14))
                        .position(line.at)
                        .transition(.scale(scale: 0.2, anchor: line.turned ? .trailing : .leading).combined(with: .opacity))
                }
            }
            .id("\(id)\(cloud)")
        }
    }

    /// The deeds that show it: a small disc each, its ring as full as its scale,
    /// with a tick on the days it is done.
    private func small(_ skill: OwnSkill, _ list: [SelfProgram], _ spots: [CGPoint], dim: Bool) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.id) { n, deed in
            OwnDeed(share: Double((deed.score(today: today) ?? SelfProgram.low) - SelfProgram.low) / Double(SelfProgram.high - SelfProgram.low), done: deed.isDone(on: today), hot: deed.id == over)
                .opacity(dim && deed.id != over ? 0.74 : 1)
                .frame(width: 18, height: 18)
                .modifier(OwnPress(id: deed.id, over: $over, words: deed.positive ?? "", lit: false) { press(skill) })
                .position(spots[n])
        }
    }

    /// The name of the small one under the pointer.
    @ViewBuilder private func told(_ places: [Place]) -> some View {
        if let over, let skill = skills.values.joined().first(where: { deeds[$0.id]?.contains { $0.id == over } == true }), let k = parts.firstIndex(where: { $0.id == skill.sphere }),
           let list = skills[skill.sphere], let n = list.firstIndex(where: { $0.id == skill.id }), let all = deeds[skill.id], let one = all.firstIndex(where: { $0.id == over }) {
            note(all[one].positive ?? "", ru ? "для «\(skill.short)»" : "for “\(skill.short)”", beyond(spots(places[k], list.count), counts(list))[n][one])
        } else if let over, let k = parts.firstIndex(where: { skills[$0.id]?.contains { $0.id == over } == true }),
           let list = skills[parts[k].id], let n = list.firstIndex(where: { $0.id == over }) {
            let spot = spots(places[k], list.count)[n], skill = list[n]
            note(skill.short, skill.said(ru), spot)
        }
    }

    private func note(_ words: String, _ under: String, _ spot: CGPoint) -> some View {
        VStack(spacing: 2) {
            Text(words).font(.system(size: 12, weight: .semibold)).lineLimit(3)
            Text(under).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 190).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(OwnPlate(radius: 14))
        .position(x: min(max(spot.x, 110), size.width - 110), y: spot.y < 90 ? spot.y + 48 : spot.y - 46)
        .allowsHitTesting(false).transition(.opacity)
    }

    /// Who one is: the sun of it, breathing slowly.
    private var core: some View {
        let d = heart
        return ZStack {
            Circle().fill(Color(red: 0.09, green: 0.055, blue: 0.03))
            if !round { Circle().fill(MandalaStyle.sun.opacity(0.13)) } else { Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.76, blue: 0.42).opacity(0.62), MandalaStyle.sun.opacity(0.26), MandalaStyle.sun.opacity(0.06)], center: OwnGlow.light, startRadius: 0, endRadius: d * 0.85)) }
            Circle().strokeBorder(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.64).opacity(round ? 0.8 : 0.5), MandalaStyle.sun.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            VStack(spacing: 1) {
                Text(!levels ? "\(Int((total * 100).rounded())) %" : ru ? "ур. \(OwnLevel.of(total))" : "lv. \(OwnLevel.of(total))").font(.system(size: d * 0.2, weight: .bold, design: .rounded)).monospacedDigit()
                if d > 84 { Text(title).font(.system(size: max(9.5, d * 0.09), weight: .medium)).foregroundStyle(.white.opacity(0.78)).multilineTextAlignment(.center).lineLimit(2).frame(width: d - 24) }
            }
        }
        .frame(width: d, height: d)
        .background {
            Circle().fill(RadialGradient(colors: [MandalaStyle.sun.opacity(0.42), MandalaStyle.sun.opacity(0.12), .clear], center: .center, startRadius: d * 0.3, endRadius: d * 0.95))
                .frame(width: d * 1.9, height: d * 1.9).scaleEffect(breath ? 1.06 : 0.95).opacity(breath ? 1 : 0.75)
        }
        .help(ru ? "Среднее по всем сферам на небе" : "The mean of the spheres in this sky")
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) { breath = true }
        }
    }

    private func draw(_ canvas: GraphicsContext, _ places: [Place], _ bends: [(link: OwnMandala.Link, way: [CGPoint])]) {
        // The rounds they stand on.
        for (far, strong) in [(ring, 0.1), (reach * 0.75, 0.06), (reach * 0.93, 0.045)] {
            canvas.stroke(Path(ellipseIn: CGRect(x: middle.x - far, y: middle.y - far, width: far * 2, height: far * 2)), with: .color(.white.opacity(strong)), lineWidth: 0.8)
        }
        for (index, part) in parts.enumerated() {
            let place = places[index], list = skills[part.id] ?? [], spots = spots(place, list.count), out = beyond(spots, counts(list)), tint = tints[index], front = part.id == self.front ? 1 : 0.25
            // The more of a sphere is one's own, the more its part of the sky glows.
            let cloud = at(place.angle, reach * 0.74), wide = reach * (0.3 + 0.2 * CGFloat(front))
            canvas.fill(Path(ellipseIn: CGRect(x: cloud.x - wide, y: cloud.y - wide, width: wide * 2, height: wide * 2)),
                        with: .radialGradient(Gradient(colors: [tint.main.opacity(0.03 + 0.2 * part.share + 0.03 * front), .clear]), center: cloud, startRadius: 0, endRadius: wide))
            // From rim to rim: they are seen through.
            func line(_ a: CGPoint, _ b: CGPoint, _ out: CGFloat, _ into: CGFloat, _ share: Double) {
                let long = max(1, hypot(b.x - a.x, b.y - a.y)), u = CGPoint(x: (b.x - a.x) / long, y: (b.y - a.y) / long)
                let way = OwnBend.straight(CGPoint(x: a.x + u.x * out, y: a.y + u.y * out), CGPoint(x: b.x - u.x * into, y: b.y - u.y * into))
                canvas.stroke(way.path, with: .color(.white.opacity(0.1 + 0.1 * front)), lineWidth: 0.9 + 0.5 * front)
                guard share > 0.004 else { return }
                let done = way.path.trimmedPath(from: 0, to: share)
                canvas.stroke(done, with: .color(tint.main.opacity(0.1 + 0.1 * front)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                canvas.stroke(done, with: .color(tint.main.opacity(0.6 + 0.4 * front)), style: StrokeStyle(lineWidth: 1.2 + 1 * front, lineCap: .round))
            }
            func rim(_ k: Int) -> CGFloat { disc(list[k]) / 2 + 3 }
            for (k, spot) in spots.enumerated() {
                line(place.at, spot, hub / 2 + 4, rim(k), list[k].share)
                let all = deeds[list[k].id] ?? []
                for (n, end) in out[k].enumerated() { line(spot, end, rim(k), n < all.count ? 9 : 12, n < all.count && all[n].isDone(on: today) ? 1 : 0) }
            }
        }
        let index = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1.id, $0) })
        OwnLanes.draw(canvas, bends.compactMap { bend in index[bend.link.from].flatMap { a in index[bend.link.to].map { (from: a, to: $0, way: bend.way) } } }, front: front.flatMap { index[$0] }, tints: tints)
    }
}

/// One line for one more choice, on the map itself.
struct OwnQuick: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let point: UUID
    let cloud: Bool
    let turned: Bool
    let ru: Bool
    /// How high the line is: its + stands as far from the end as from above and below.
    var high: CGFloat = 28
    @FocusState private var on: Bool
    private static let inset: CGFloat = 4

    /// Where a line goes from its +, which stays where it was: to the right, as
    /// long as there is room, or where the edge is near to the left.
    static func place(_ x: CGFloat, wide: CGFloat, high: CGFloat, from: CGFloat, to: CGFloat) -> (x: CGFloat, wide: CGFloat, turned: Bool) {
        let right = to - (x - high / 2), left = x + high / 2 - from, turned = right < min(210, wide) && left > right, long = max(120, min(wide, turned ? left : right))
        return (turned ? x + high / 2 - long / 2 : x - high / 2 + long / 2, long, turned)
    }

    private var words: Binding<String> { Binding(get: { store.manners[point] ?? "" }, set: { store.manners[point] = $0.isEmpty ? nil : $0 }) }
    private var typed: Bool { !words.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Group {
            if cloud {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ru ? "Выбираю" : "Choosing").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 6) { field; sign("checkmark", 20) }.frame(height: 20)
                }
                .padding(.leading, 14).padding(.trailing, 9)
            } else {
                let back = Image(systemName: "return").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(typed ? 0.7 : 0.3))
                HStack(spacing: 7) { if turned { back; field; sign("plus", high - Self.inset * 2) } else { sign("plus", high - Self.inset * 2); field; back } }
                    .padding(.leading, turned ? high * 0.4 : Self.inset).padding(.trailing, turned ? Self.inset : high * 0.4)
            }
        }
        .contentShape(Rectangle()).onTapGesture { on = true }
        .onAppear { store.takeKeys?(); DispatchQueue.main.async { on = true } }
    }

    private var field: some View {
        TextField("", text: words, prompt: Text(ru ? "Чем я это проявлю?" : "How do I show it?").foregroundStyle(.white.opacity(0.45)))
            .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(.white).focused($on).onSubmit(add)
    }

    private func sign(_ symbol: String, _ size: CGFloat) -> some View {
        Button(action: add) {
            Image(systemName: symbol).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(typed ? .black.opacity(0.8) : .white.opacity(0.9))
                .frame(width: size, height: size).background(Circle().fill(typed ? AnyShapeStyle(SelfWorkStyle.green) : AnyShapeStyle(.white.opacity(0.18)))).contentShape(Circle())
        }
        .buttonStyle(.plain).help(ru ? "Добавить в «Выбираю» (Return). Esc закрывает строку" : "Add to Choosing (Return). Esc closes the line")
    }

    /// Nothing written, Return puts the line away.
    private func add() {
        guard typed else { store.adding = nil; return }
        withAnimation(.easeOut(duration: 0.18)) { _ = store.addManner(for: point) }
        DispatchQueue.main.async { on = true }
    }
}

/// A deed beyond the point it shows: smaller than a point, and with no level.
private struct OwnDeed: View {
    let share: Double
    let done: Bool
    let hot: Bool
    @Environment(\.ownTint) private var tint

    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.055, green: 0.06, blue: 0.07))
            Circle().fill(tint.main.opacity(done ? 0.85 : 0.16))
            if done { Image(systemName: "checkmark").font(.system(size: 6.5, weight: .black)).foregroundStyle(.black.opacity(0.8)) } else {
                Circle().inset(by: 0.8).stroke(tint.main.opacity(0.38), lineWidth: 1.6)
                Circle().inset(by: 0.8).trim(from: 0, to: share).stroke(tint.pale, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).rotationEffect(.degrees(-90))
            }
        }
        .frame(width: 13, height: 13)
        .shadow(color: done ? tint.main.opacity(0.8) : .clear, radius: 4)
        .scaleEffect(hot ? 1.3 : 1)
    }
}

// MARK: - The skill's card

/// The point chosen: how far it has come, in days or in levels, by when it is to
/// be one's own, and what one chooses to do for it.
struct OwnSkillCard: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let skill: OwnSkill
    let sphere: OwnSegments.Part
    let mastered: Int, count: Int
    let within: [String]
    let way: OwnWay
    /// Where it stands on the way.
    let place: Int
    let choices: [SelfProgram]
    let today: Date
    let size: CGSize
    let ru: Bool
    @State private var telling = false
    @Environment(\.ownTint) private var tint
    @Environment(\.ownLevels) private var levels

    private var have: Bool { skill.state == .have }
    private var days: Int { Int((skill.share * 100).rounded()) }
    private var ticked: Bool { choices.contains { $0.isDone(on: today) } }

    private var main: String {
        if have { return ru ? "Это уже я" : "It is me already" }
        return levels ? (ru ? "Уровень \(skill.level) из 10" : "Level \(skill.level) of 10") : ru ? "\(days) из 100 дней" : "\(days) of 100 days"
    }

    private var under: String {
        if have { return ru ? "Все 100 дней или было раньше" : "All of the 100 days, or from before" }
        if choices.isEmpty { return ru ? "Ещё не начато" : "Not begun yet" }
        if levels, !ticked { let more = OwnLevel.days(skill.share); return ru ? "Ещё \(more.inDays(ru)) до уровня \(skill.level + 1)" : "\(more.inDays(ru)) more to level \(skill.level + 1)" }
        if ticked { return ru ? "Сегодня отмечено" : "Ticked today" }
        return choices.contains { $0.taskID != nil } ? (ru ? "Сегодня ещё не отмечено" : "Not ticked today yet") : ru ? "Возьмите в фокус, чтобы отмечать" : "Take it to Focus to tick it"
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: sphere.symbol ?? "circle").font(.system(size: 12))
                    Text(sphere.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text((levels ? (ru ? "ур. \(OwnLevel.of(sphere.share))" : "lv. \(OwnLevel.of(sphere.share))") : "\(Int((sphere.share * 100).rounded())) %") + (ru ? " · \(mastered) из \(count)" : " · \(mastered) of \(count)"))
                        .font(.system(size: 12)).monospacedDigit().foregroundStyle(.white.opacity(0.5)).fixedSize()
                        .help(ru ? "Насколько прокачана сфера и сколько её установок уже есть" : "How much of the sphere is there, and how many of its points are whole")
                }
                .foregroundStyle(.white.opacity(0.75))
                card
                if !have && store.adding != skill.id || !choices.isEmpty { chosen }
            }
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        .frame(width: size.width, height: size.height)
        .onChange(of: skill.id) { telling = false }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                Text(skill.name).font(.system(size: 16, weight: .semibold)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button { withAnimation(.easeOut(duration: 0.16)) { telling.toggle() } } label: {
                    Image(systemName: "info.circle").font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(telling ? 1 : 0.5)).frame(width: 24, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(ru ? "Как это считается" : "How it is counted")
            }
            if telling { told.transition(.opacity) }
            HStack(spacing: 13) {
                ring
                VStack(alignment: .leading, spacing: 3) {
                    Text(main).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                    Text(under).font(.system(size: 12)).foregroundStyle(have || ticked ? AnyShapeStyle(tint.main) : AnyShapeStyle(.white.opacity(0.55))).fixedSize(horizontal: false, vertical: true)
                }
            }
            if levels { HStack(spacing: 4) { ForEach(0..<OwnLevel.top, id: \.self) { step($0) } }.frame(height: 7) } else { bar(skill.share).frame(height: 7) }
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(ru ? "Когда это станет мной" : "When it is to be me")
                    Spacer(minLength: 4)
                    if place > 0 { Text(ru ? "к \(OwnWayBar.day(way.date(place), ru))" : "by \(OwnWayBar.day(way.date(place), ru))") }
                }
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                goals
            }
        }
        .padding(18)
        .frame(width: size.width, alignment: .leading)
        .background { ZStack { shape.fill(.black.opacity(0.22)); shape.fill(LinearGradient(colors: [.white.opacity(0.085), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom)) } }
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
    }

    private var ring: some View {
        ZStack {
            Circle().fill(tint.main.opacity(have ? 0.9 : skill.share > 0 ? 0.14 : 0.06))
            if !have {
                Circle().inset(by: 2).stroke(tint.main.opacity(0.17), lineWidth: 4)
                Circle().inset(by: 2).trim(from: 0, to: skill.share).stroke(tint.main, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(levels ? skill.level : days)").font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit()
            } else { Image(systemName: "checkmark").font(.system(size: 20, weight: .bold)).foregroundStyle(.black.opacity(0.78)) }
        }
        .frame(width: 60, height: 60)
    }

    /// How it is counted, and the words joined in it.
    private var told: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ru ? "Напишите в «Выбираю», чем вы это проявите, и возьмите в фокус. Отметили день в «Фокусе» – плюс день, пропустили – минус день. \(levels ? "Каждые 10 дней – новый уровень. " : "")Набралось 100 – это уже вы."
                 : "Write in Choosing how you show it, and take it to Focus. A day ticked there is a day more, a day missed is one less. \(levels ? "Every ten days are a new level. " : "")At a hundred it is you.")
            if !within.isEmpty {
                Text(ru ? "Здесь объединено:" : "Joined here:").fontWeight(.semibold)
                ForEach(Array(within.enumerated()), id: \.offset) { Text("· \($1)") }
            }
        }
        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.07)))
    }

    /// The points of the way in one row: a press takes it to one.
    private var goals: some View {
        let short = size.width < 300 || way.count > 5
        return HStack(spacing: 2) {
            ForEach(0..<way.count, id: \.self) { index in
                let on = index == place
                Button { withAnimation(.easeOut(duration: 0.18)) { store.put(skill.id, at: index) } } label: {
                    Text(index == 0 && !short ? (ru ? "Уже есть" : "Is there") : way.letter(index)).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
                        .foregroundStyle(.white.opacity(on ? 1 : 0.55)).padding(.horizontal, index == 0 && !short ? 12 : 0)
                        .frame(maxWidth: index == 0 && !short ? nil : .infinity).frame(height: 28)
                        .background(Capsule().fill(.white.opacity(on ? 0.16 : 0.001))).contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(index == 0 ? (ru ? "Это уже про меня" : "It is me already") : ru ? "Станет мной к \(OwnWayBar.day(way.date(index), year: true, ru))" : "To be me by \(OwnWayBar.day(way.date(index), year: true, ru))")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(Capsule().fill(.black.opacity(0.3))).overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.8))
    }

    private func step(_ index: Int) -> some View { bar(index < skill.level ? 1 : index == skill.level ? OwnLevel.part(skill.share) : 0) }

    private func bar(_ full: Double) -> some View {
        GeometryReader { place in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                if full > 0 { Capsule().fill(tint.main).frame(width: max(7, place.size.width * full)) }
            }
        }
    }

    private var chosen: some View {
        let done = choices.filter { $0.isDone(on: today) }.count, width = size.width + OwnChoice.inset
        return VStack(alignment: .leading, spacing: OwnWheel.gap) {
            HStack(spacing: 8) {
                Text(ru ? "Выбираю" : "Choosing").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 4)
                if !choices.isEmpty { Text(ru ? "сегодня \(done) из \(choices.count)" : "today \(done) of \(choices.count)").font(.system(size: 11.5)).monospacedDigit().foregroundStyle(done > 0 ? AnyShapeStyle(SelfWorkStyle.green) : AnyShapeStyle(.white.opacity(0.5))) }
            }
            .padding(.horizontal, 6)
            // Under the card they stand as wide as it is.
            Group {
                ForEach(choices) { OwnChoice(program: $0, today: today, width: width, ru: ru, inDays: !levels) }
                if !have, store.adding != skill.id { OwnManner(point: skill.id, width: width, ru: ru) { store.takeKeys?() }.id(skill.id) }
            }
            .padding(.leading, -OwnChoice.inset)
        }
    }
}
