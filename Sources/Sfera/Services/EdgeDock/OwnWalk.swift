// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import SwiftUI

// MARK: - What stands there

/// One thing on a ring: what it says, and what its disc shows.
struct OwnStop: Identifiable {
    enum Face { case picture(String), count(Int), skill(OwnSkill), deed(Bool), plus }
    let id: String
    let face: Face
    let title: String
    let under: String
    let share: Double
    var full = false
    /// Nothing in it yet, or still far off.
    var pale = false
}

// MARK: - The ground

/// A place one can stand at, and which way it leads on.
struct OwnStand {
    var x = 0.0, z = 0.0, turn = 0.0

    /// So far from it, that much to the right of where it leads.
    func off(_ far: Double, _ aside: Double) -> OwnStand { OwnStand(x: x + sin(turn + aside) * far, z: z + cos(turn + aside) * far, turn: turn + aside) }
}

/// The half round about one, and the things on it: a true half of a circle,
/// close by, the same wherever one stands. Beyond each thing lies its own,
/// small until one has gone there.
enum OwnArch {
    /// The eye behind one and over the ground, how far it looks down, and where on the page.
    static let back = 620.0, high = 430.0, tilt = 0.345, level = 0.425
    static let round = 455.0, small = 200.0, wide = 160.0 * .pi / 180

    /// Its place on the half round: to the left of straight ahead, or to the right.
    static func aside(_ index: Int, _ count: Int) -> Double { (Double(index) - Double(count - 1) / 2) * min(0.6, wide / Double(max(1, count - 1))) }
    static func far(_ open: Double) -> Double { small + (round - small) * open }
    static func at(_ from: OwnStand, _ aside: Double, _ open: Double, _ spin: Double = 0, more: Double = 0) -> OwnStand {
        // The farther off, the narrower: each keeps to its own part.
        let shut = 0.4 * min(1, 266 / (small + more))
        return from.off(far(open) + more * (1 - open), aside * (shut + (1 - shut) * open) + spin)
    }
    /// From above: how high the eye is over one, where one is on the page, and how far a thing's own stand from it.
    static let top = 875.0, foot = 0.63, near = 102.0
    /// Straight ahead one looks along the floor: what lies beyond a thing there
    /// stands farther off, to be seen over it. From above there is no need.
    static func over(_ from: OwnStand, _ above: Double) -> Double { 290 * max(0, cos(from.turn)) * (1 - above) }
    /// Where one stands on the page.
    static var me: Double { (high * cos(tilt) - back * sin(tilt)) * 700 / (back * cos(tilt) + high * sin(tilt)) }
}

/// What moves: the eye, how far each half round has unfolded, and how it is
/// turned, to bring what one goes to right before one.
struct OwnStride: VectorArithmetic {
    /// The eye (3), the turn of one's own round, the look down, its place on the page, from above, the point unfolded, each sphere, and the turn of a sphere's round.
    var all: SIMD32<Double>
    static let most = 23
    static let zero = OwnStride(all: .zero)
    static func + (l: OwnStride, r: OwnStride) -> OwnStride { OwnStride(all: l.all + r.all) }
    static func - (l: OwnStride, r: OwnStride) -> OwnStride { OwnStride(all: l.all - r.all) }
    mutating func scale(by k: Double) { all *= k }
    var magnitudeSquared: Double { (all * all).sum() }

    subscript(_ index: Int) -> Double { get { all[index] } set { all[index] = newValue } }
    var over: Double { min(1, max(0, all[6])) }
    var spin: Double { get { all[3] } set { all[3] = newValue } }
    var spun: Double { get { all[31] } set { all[31] = newValue } }
    var point: Double { get { min(1, max(0, all[7])) } set { all[7] = newValue } }
    func open(_ sphere: Int) -> Double { sphere < Self.most ? min(1, max(0, all[8 + sphere])) : 0 }
    mutating func set(_ sphere: Int, _ open: Double) { if sphere < Self.most { all[8 + sphere] = open } }
    /// How far one has gone from oneself: 0 there, 1 on a sphere.
    var gone: Double { min(1, (0..<Self.most).reduce(0) { $0 + open($1) }) }
}

struct OwnLook {
    let stride: OwnStride
    let size: CGSize
    var zoom: Double { min(1.3, max(0.4, min(size.width / 862, size.height / 775))) }

    func see(_ x: Double, _ z: Double, _ y: Double = 0) -> (at: CGPoint, near: Double, deep: Double) {
        let q = (x: x - stride[0], y: y - stride[1], z: z - stride[2]), tilt = stride[4]
        let up = q.y * cos(tilt) + q.z * sin(tilt), deep = q.z * cos(tilt) - q.y * sin(tilt), near = 700 / max(60, deep)
        return (CGPoint(x: size.width / 2 + q.x * near * zoom, y: size.height * stride[5] - up * near * zoom), near, deep)
    }
    func see(_ s: OwnStand, _ y: Double = 0) -> (at: CGPoint, near: Double, deep: Double) { see(s.x, s.z, y) }
}

// MARK: - The walk

/// One is always oneself. Before one is a half round with everything one can go
/// to; a press, and one walks there, stands on it, and has its own half round
/// before one. What one goes to first comes round to the front, so the way is
/// always straight on, and back is straight back.
struct OwnWalk: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let parts: [OwnSegments.Part]
    let skills: [UUID: [OwnSkill]]
    let deeds: [UUID: [SelfProgram]]
    let title: String
    let total: Double
    let today: Date
    let tints: [OwnTint]
    /// The sphere the rest of the page looks at.
    let front: UUID
    let size: CGSize
    /// The free room beyond each side: what stands at the ends goes on into it.
    let spill: CGFloat
    let ru: Bool
    let look: (UUID) -> Void
    let press: (UUID) -> Void
    @State private var stride = OwnStride.zero
    /// The point drawn unfolded: going back, it folds with what was before it.
    @State private var held: UUID?
    /// Counts the walks: one begun anew ends the one before.
    @State private var steps = 0
    @AppStorage(DefaultsKey.selfWorkOwnCloud) private var cloud = false
    @Environment(\.ownLevels) private var levels
    private static let still = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func list(_ sphere: Int) -> [OwnSkill] { skills[parts[sphere].id] ?? [] }
    private func place(_ id: UUID?) -> (sphere: Int, point: Int)? {
        guard let id else { return nil }
        for sphere in parts.indices { if let point = list(sphere).firstIndex(where: { $0.id == id }) { return (sphere, point) } }
        return nil
    }
    private var sphere: Int? { store.walk.sphere.flatMap { id in parts.firstIndex { $0.id == id } } }
    private func scene(_ held: UUID?) -> OwnScene {
        OwnScene(parts: parts, skills: parts.indices.map(list), held: place(held), deeds: held.flatMap { deeds[$0] } ?? [], all: deeds, today: today, levels: levels, ru: ru)
    }

    var body: some View {
        let scene = scene(held), line = line(scene)
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.white.opacity(0.001)).onTapGesture {}
            OwnRoadView(stride: stride, scene: scene, sphere: sphere, point: place(store.walk.point), tints: tints, size: size, spill: spill, writing: line != nil, crowded: line?.turned == true,
                        go: { sphere, point in go(OwnTrail(sphere: parts[sphere].id, point: point.map { list(sphere)[$0].id })) }, add: { store.adding = held })
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 70)
                    }
                    // A disc at the very end may go into the margin.
                    .padding(.horizontal, -max(spill, 18))
                }
            foot
            writer(line)
            crumbs.padding(.top, 4)
        }
        .frame(width: size.width, height: size.height)
        .onAppear {
            if let sphere = store.walk.sphere, sphere != front { store.walk = OwnTrail() }
            held = store.walk.point
            // One comes up to where one stands.
            var start = goal
            start[2] -= 380
            stride = start
            walk(1.1)
        }
        .onChange(of: store.walk) { old, new in
            if let point = new.point, point != held {
                held = point
                stride.point = 0
                stride.spun = 0
            }
            walk(1.05, turning: new.sphere != nil && (old.sphere == nil || old.sphere == new.sphere && old.point == nil && new.point != nil))
        }
        .onChange(of: store.above) { walk(1.1) }
        .onChange(of: front) { _, id in if store.walk.sphere != nil, store.walk.sphere != id { store.walk = OwnTrail(sphere: id) } }
        .onChange(of: parts.map(\.id)) { store.walk = OwnTrail(); held = nil; walk(0.5) }
        .onChange(of: skills.mapValues(\.count)) { walk(0.5) }
    }

    // MARK: Moving

    /// Where one comes to stand, all unfolded that is to be.
    private var goal: OwnStride {
        var out = OwnStride.zero
        let scene = scene(store.walk.point ?? held), at = place(store.walk.point)
        if let sphere {
            out.set(sphere, 1)
            out.spin = -scene.aside(sphere)
        }
        if let at {
            out.point = 1
            out.spun = -scene.aside(at.sphere, at.point)
        }
        let stand = scene.stand(sphere, at?.point, out)
        if store.above {
            // Right over oneself, who is always at the same place of the page.
            out[0] = stand.x
            out[1] = OwnArch.top
            out[2] = stand.z
            out[4] = .pi / 2
            out[5] = OwnArch.foot
            out[6] = 1
        } else {
            out[0] = stand.x
            out[1] = OwnArch.high
            out[2] = stand.z - OwnArch.back
            out[4] = OwnArch.tilt
            out[5] = OwnArch.level
        }
        return out
    }

    private func walk(_ time: Double, turning: Bool = false) {
        let end = goal, still = Self.still()
        steps += 1
        let mine = steps
        func on(_ after: Double) {
            DispatchQueue.main.asyncAfter(deadline: .now() + after) {
                guard mine == steps else { return }
                withAnimation(still ? nil : .timingCurve(0.45, 0, 0.16, 1, duration: time)) { stride = end }
            }
        }
        guard turning, !still else { return on(0) }
        // First it comes round to the front, then one walks to it.
        DispatchQueue.main.async {
            var first = stride
            first.spin = end.spin
            first.spun = end.spun
            withAnimation(.easeInOut(duration: 0.5)) { stride = first }
        }
        on(0.42)
    }

    private func go(_ next: OwnTrail) {
        store.adding = nil
        guard next != store.walk else { return }
        store.walk = next
        if let sphere = next.sphere { look(sphere) }
        if let point = next.point { press(point) }
    }

    // MARK: Oneself

    /// Oneself, where one stands, and what that is.
    private var foot: some View {
        let sun = MandalaStyle.sun, zoom = OwnLook(stride: stride, size: size).zoom, above = store.above
        // From above one is seen in the middle of the round, else standing on it.
        let y = above ? size.height * OwnArch.foot : size.height * OwnArch.level + OwnArch.me * zoom, low = above ? y + OwnFloorRound.outer * 700 / OwnArch.top * zoom : y + (OwnFloorRound.look(size).see(0, -OwnFloorRound.outer).at.y - y) * OwnFloorRound.flat
        let at = place(store.walk.point), skill = at.map { list($0.sphere)[$0.point] }, part = sphere.map { parts[$0] }, share = skill?.share ?? part?.share ?? total
        let said = skill?.state == .have ? (ru ? "это уже я" : "it is me already") : levels ? (ru ? "уровень \(OwnLevel.of(share)) из 10" : "level \(OwnLevel.of(share)) of 10") : skill != nil ? Int((share * 100).rounded()).inDays(ru) + (ru ? " из 100" : " of 100") : "\(Int((share * 100).rounded())) %"
        return ZStack(alignment: .topLeading) {
            Circle().fill(RadialGradient(colors: [sun.opacity(0.3), sun.opacity(0.08), .clear], center: .center, startRadius: 20, endRadius: 130)).frame(width: 260, height: 260).position(x: size.width / 2, y: y - 10).allowsHitTesting(false)
            OwnFloorRound(share: share, size: size, tint: sphere.map { tints[$0] } ?? .green, above: above ? 1 : 0).id("round \(store.walk.sphere?.uuidString ?? "")\(store.walk.point?.uuidString ?? "")")
            OwnGlassBall(size: (above ? 118 : 96) * zoom, letter: ru ? "Я" : "I").position(x: size.width / 2, y: above ? y : y - 38 * zoom).allowsHitTesting(false)
            VStack(spacing: 11) {
                VStack(spacing: 2) {
                    HStack(spacing: 7) {
                        if skill == nil, let symbol = part?.symbol { Image(systemName: symbol).font(.system(size: 14, weight: .medium)) }
                        Text(skill?.short ?? part?.name ?? title).font(.system(size: 17, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    Text(said).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.55))
                }
                .shadow(color: .black.opacity(0.9), radius: 4).allowsHitTesting(false)
                // Under oneself: back is that way.
                if store.walk.sphere != nil {
                    OwnButton(symbol: "arrow.down", title: ru ? "Назад" : "Back", help: ru ? "На шаг назад (Esc)" : "One step back (Esc)") { go(store.walk.fewer) }.fixedSize()
                }
            }
            .frame(width: min(420, size.width - 40), height: 120, alignment: .top).position(x: size.width / 2, y: low + 14 + 60)
            .id("\(store.walk.sphere?.uuidString ?? "")\(store.walk.point?.uuidString ?? "")").transition(.opacity)
        }
        .animation(.easeOut(duration: 0.35), value: store.walk).animation(Self.still() ? nil : .timingCurve(0.45, 0, 0.16, 1, duration: 1.1), value: store.above)
    }

    /// The line one more is written in, drawn out of its +.
    private func line(_ scene: OwnScene) -> (at: CGPoint, wide: CGFloat, turned: Bool)? {
        guard let id = store.adding, id == store.walk.point, scene.places > 0 else { return nil }
        let end = goal, at = OwnLook(stride: end, size: size).see(scene.deed(scene.places - 1, end), store.above ? 0 : OwnScene.plus / 2).at
        let line = OwnQuick.place(at.x, wide: 300, high: 34, from: 6 - spill, to: size.width + spill - 6)
        return (CGPoint(x: line.x, y: at.y), line.wide, line.turned)
    }

    @ViewBuilder private func writer(_ line: (at: CGPoint, wide: CGFloat, turned: Bool)?) -> some View {
        if let line, let id = store.adding {
            OwnQuick(point: id, cloud: cloud, turned: line.turned, ru: ru, high: 34).frame(width: line.wide, height: cloud ? 54 : 34).background(OwnPlate(radius: 17))
                .position(line.at).transition(.scale(scale: 0.3, anchor: line.turned ? .trailing : .leading).combined(with: .opacity))
        }
    }

    private var crumbs: some View {
        let skill = place(store.walk.point).map { list($0.sphere)[$0.point] }
        return HStack(spacing: 5) {
            crumb(ru ? "Я" : "I", last: sphere == nil) { go(OwnTrail()) }
            if let sphere { chevron; crumb(parts[sphere].name, last: skill == nil) { go(OwnTrail(sphere: parts[sphere].id)) } }
            if let skill { chevron; crumb(skill.short, last: true) {} }
        }
        .frame(maxWidth: max(120, size.width), alignment: .leading)
    }
    private var chevron: some View { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.3)) }
    private func crumb(_ words: String, last: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(words).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(last ? 1 : 0.55)).lineLimit(1).padding(.horizontal, 3).frame(height: 30).contentShape(Rectangle()) }
            .buttonStyle(.plain).allowsHitTesting(!last)
    }
}

// MARK: - Oneself

/// Clear glass with a light in it: hardly there in the middle, denser towards the
/// rim; what shines on it stands above, and what has come through gathers below.
struct OwnGlassBody: View {
    let size: CGFloat
    /// Its own colour, and that of the light in it.
    let tone: Color, light: Color
    /// What it stands on, seen on its underside.
    var under: Color?
    /// How much of what lies behind it is kept away.
    var solid = 0.0

    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.05, green: 0.055, blue: 0.065).opacity(solid))
            Circle().fill(RadialGradient(stops: [.init(color: tone.opacity(0.16), location: 0), .init(color: tone.opacity(0.2), location: 0.55), .init(color: tone.opacity(0.42), location: 0.85), .init(color: light.opacity(0.72), location: 1)], center: .center, startRadius: 0, endRadius: size / 2))
            Circle().fill(LinearGradient(colors: [.black.opacity(0.3), .black.opacity(0.06), .clear], startPoint: .top, endPoint: .bottom)).padding(size * 0.03)
            Ellipse().fill(RadialGradient(colors: [light.opacity(0.95), tone.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: size * 0.34)).frame(width: size * 0.74, height: size * 0.4).offset(y: size * 0.25).blur(radius: size * 0.05)
            if let under { Circle().trim(from: 0.12, to: 0.38).stroke(under.opacity(0.7), style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round)).padding(size * 0.05).blur(radius: size * 0.025) }
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

/// What shines on glass from above, and its rim: over what is in it.
struct OwnGlassShine: View {
    let size: CGFloat
    let light: Color

    var body: some View {
        ZStack {
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)).frame(width: size * 0.64, height: size * 0.32).offset(y: -size * 0.29).blur(radius: size * 0.012)
            Ellipse().fill(.white.opacity(0.95)).frame(width: size * 0.12, height: size * 0.07).rotationEffect(.degrees(-32)).offset(x: -size * 0.23, y: -size * 0.3).blur(radius: size * 0.012)
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.2), light.opacity(0.75)], startPoint: .top, endPoint: .bottom), lineWidth: max(0.8, min(1.1, size * 0.014)))
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

/// Oneself: a ball of glass with a warm light in it.
struct OwnGlassBall: View {
    let size: CGFloat
    let letter: String

    var body: some View {
        let warm = Color(red: 1, green: 0.84, blue: 0.56)
        ZStack {
            OwnGlassBody(size: size, tone: MandalaStyle.sun, light: warm, under: SelfWorkStyle.green)
            Text(letter).font(.system(size: size * 0.38, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: size * 0.04, y: size * 0.015)
            OwnGlassShine(size: size, light: warm)
        }
    }
}

/// On the floor about oneself a round of fifty segments, all alike: two per cent
/// each. As one comes, light runs once about it and leaves lit as much as is there
/// of what one stands on; then, now and again, it runs along that. With less
/// motion asked for, it only shows how much there is.
struct OwnFloorRound: View, Animatable {
    let share: Double
    let size: CGSize
    let tint: OwnTint
    /// 0 before one, 1 looked down at from above.
    var above = 0.0
    @State private var begin = Date()
    @Environment(\.accessibilityReduceMotion) private var calm
    static let outer = 150.0, flat = 0.7
    private static let count = 50

    var animatableData: Double {
        get { above }
        set { above = newValue }
    }

    /// The eye where it always is, behind oneself.
    static func look(_ size: CGSize, _ above: Double = 0) -> OwnLook {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * above }
        var stride = OwnStride.zero
        stride[1] = mix(OwnArch.high, OwnArch.top)
        stride[2] = mix(-OwnArch.back, 0)
        stride[4] = mix(OwnArch.tilt, .pi / 2)
        stride[5] = mix(OwnArch.level, OwnArch.foot)
        return OwnLook(stride: stride, size: size)
    }

    var body: some View {
        let look = Self.look(size, above), left = look.see(-190, 0).at.x, right = look.see(190, 0).at.x, top = look.see(0, 190).at.y, low = look.see(0, -190).at.y, box = CGRect(x: left, y: top, width: right - left, height: low - top)
        TimelineView(.animation(minimumInterval: 1 / 24, paused: calm)) { time in
            Canvas { canvas, _ in
                var floor = canvas
                floor.translateBy(x: -box.minX, y: -box.minY)
                draw(floor, look, calm ? nil : time.date.timeIntervalSince(begin))
            }
        }
        .frame(width: box.width, height: box.height).position(x: box.midX, y: box.midY).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func draw(_ canvas: GraphicsContext, _ look: OwnLook, _ time: Double?) {
        let mid = look.see(0, 0).at.y
        // It lies flatter still than the floor is seen.
        func at(_ turn: Double, _ r: Double) -> CGPoint { let p = look.see(sin(turn * 2 * .pi) * r, cos(turn * 2 * .pi) * r).at; return CGPoint(x: p.x, y: mid + (p.y - mid) * (Self.flat + (1 - Self.flat) * above)) }
        // The first time all the way round; afterwards only as far as it is full.
        let first = 1.9, long = 5.5, come = time.map { $0 < first } ?? false, now = time.map { come ? $0 / first : (($0 - first).truncatingRemainder(dividingBy: long)) / long * 2.2 } ?? 2
        let edge = { let t = min(1, now); return (come ? 1 : max(share, 0.0001)) * t * t * (3 - 2 * t) }(), runs = time != nil && now < 1 && (come || share > 0.03)
        func light(_ s: Double) -> Double {
            // The last one is lit in part: the round is exactly as full as the per cent.
            let full = min(1, max(0, (share - s) * Double(Self.count) + 0.5)), own = 0.09 + 0.73 * (!come || s <= edge ? full : 0), flash = runs && s <= edge ? exp(-(edge - s) * (come ? 11 : 20)) : 0
            return min(1, own + 0.75 * flash)
        }
        for (r, strong) in [(92.0, 0.13), (Self.outer, 0.1)] { canvas.stroke(Path { p in p.addLines((0...72).map { at(Double($0) / 72, r) }) }, with: .color(.white.opacity(strong)), lineWidth: 1) }
        for k in 0..<Self.count {
            let from = (Double(k) + 0.2) / Double(Self.count), to = (Double(k) + 0.8) / Double(Self.count), on = light((Double(k) + 0.5) / Double(Self.count))
            func piece(_ more: Double) -> Path { Path { p in p.addLines([at(from - more * 0.0012, 105 - more), at(from - more * 0.0012, 137 + more), at(to + more * 0.0012, 137 + more), at(to + more * 0.0012, 105 - more)]); p.closeSubpath() } }
            if on > 0.14 { for (more, o) in [(11.0, 0.07), (6, 0.12), (2.5, 0.2)] { canvas.fill(piece(more), with: .color(tint.main.opacity(o * on))) } }
            canvas.fill(piece(0), with: .color(on > 0.14 ? tint.main.opacity(0.25 + 0.75 * on) : .white.opacity(0.13)))
            if on > 0.8 { canvas.fill(piece(-4), with: .color(tint.pale.opacity((on - 0.8) * 4))) }
        }
        // The light that runs ahead of it, with its tail.
        if runs {
            for k in 0..<22 {
                let s = edge - Double(k) * 0.0068
                guard s > 0 else { break }
                let p = at(s, Self.outer + 2), fade = 1 - Double(k) / 22, r = 2.7 * fade + 0.4
                if k == 0 { canvas.fill(Path(ellipseIn: CGRect(x: p.x - 13, y: p.y - 13, width: 26, height: 26)), with: .radialGradient(Gradient(colors: [tint.pale.opacity(0.6), .clear]), center: p, startRadius: 0, endRadius: 13)) }
                canvas.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color((k == 0 ? Color.white : tint.pale).opacity(0.9 * fade * fade)))
            }
        }
    }
}

// MARK: - The scene

/// Everything that stands there, and where.
struct OwnScene {
    let parts: [OwnSegments.Part]
    let skills: [[OwnSkill]]
    let held: (sphere: Int, point: Int)?
    let deeds: [SelfProgram]
    let all: [UUID: [SelfProgram]]
    let today: Date
    let levels: Bool
    let ru: Bool

    /// How large the + is.
    static let plus = 84.0
    /// What shows the point gone to, and the place for one more.
    var grows: Bool { held.map { skills[$0.sphere][$0.point].state != .have } ?? false }
    var places: Int { held == nil ? 0 : deeds.count + (grows ? 1 : 0) }

    func aside(_ sphere: Int) -> Double { OwnArch.aside(sphere, parts.count) }
    func aside(_ sphere: Int, _ point: Int) -> Double { OwnArch.aside(point, skills[sphere].count) }
    private func spin(_ sphere: Int, _ stride: OwnStride) -> Double { held?.sphere == sphere ? stride.spun : 0 }
    func sphere(_ index: Int, _ stride: OwnStride) -> OwnStand { OwnArch.at(OwnStand(), aside(index), 1, stride.spin) }
    func skill(_ sphere: Int, _ index: Int, _ stride: OwnStride) -> OwnStand { let from = self.sphere(sphere, stride); return OwnArch.at(from, aside(sphere, index), stride.open(sphere), spin(sphere, stride), more: OwnArch.over(from, stride.over)) }
    func deed(_ index: Int, _ stride: OwnStride) -> OwnStand {
        guard let held else { return OwnStand() }
        return OwnArch.at(skill(held.sphere, held.point, stride), OwnArch.aside(index, places), stride.point)
    }
    /// The small round to come beyond a point: what shows it already, and the place for one more.
    func buds(_ sphere: Int, _ index: Int, _ stride: OwnStride) -> [(stand: OwnStand, share: Double?)] {
        let skill = skills[sphere][index], list = all[skill.id] ?? [], count = list.count + (skill.state == .have ? 0 : 1), from = self.skill(sphere, index, stride)
        return (0..<count).map { k in (from.off(OwnArch.small + (OwnArch.near - OwnArch.small) * stride.over + OwnArch.over(from, stride.over), OwnArch.aside(k, count) * 0.6), k < list.count ? share(list[k]) : nil) }
    }
    private func share(_ deed: SelfProgram) -> Double { Double((deed.score(today: today) ?? SelfProgram.low) - SelfProgram.low) / Double(SelfProgram.high - SelfProgram.low) }
    func stand(_ sphere: Int?, _ point: Int?, _ stride: OwnStride) -> OwnStand { sphere.map { s in point.map { skill(s, $0, stride) } ?? self.sphere(s, stride) } ?? OwnStand() }

    private func said(_ share: Double) -> String { levels ? (ru ? "уровень \(OwnLevel.of(share))" : "level \(OwnLevel.of(share))") : Int((share * 100).rounded()).inDays(ru) }
    func stop(_ part: OwnSegments.Part) -> OwnStop { OwnStop(id: part.id.uuidString, face: .picture(part.symbol ?? "circle"), title: part.name, under: levels ? said(part.share) : "\(Int((part.share * 100).rounded())) %", share: part.share) }
    func stop(_ skill: OwnSkill) -> OwnStop {
        OwnStop(id: skill.id.uuidString, face: .skill(skill), title: skill.short, under: skill.state == .have ? (ru ? "уже я" : "me already") : skill.state == .grows ? said(skill.share) : ru ? "точка \(skill.letter)" : "point \(skill.letter)", share: skill.share, full: skill.state == .have)
    }
    func stop(_ index: Int) -> OwnStop {
        guard deeds.indices.contains(index) else { return OwnStop(id: "plus", face: .plus, title: ru ? "Чем я это проявлю?" : "How do I show it?", under: ru ? "написать в «Выбираю»" : "goes to Choosing", share: 0) }
        let deed = deeds[index], share = share(deed), done = deed.isDone(on: today)
        return OwnStop(id: "\(deed.id)", face: .deed(done), title: deed.positive ?? "", under: said(share) + (done ? (ru ? " · сегодня отмечено" : " · done today") : ""), share: share, full: done)
    }
}

// MARK: - Its picture

private struct OwnRoadView: View, Animatable {
    var stride: OwnStride
    let scene: OwnScene
    /// Where one stands.
    let sphere: Int?
    let point: (sphere: Int, point: Int)?
    let tints: [OwnTint]
    let size: CGSize
    let spill: CGFloat
    /// The + is drawn out into its line, and not there itself.
    let writing: Bool
    /// Its line lies over the others: their names wait.
    let crowded: Bool
    let go: (Int, Int?) -> Void
    let add: () -> Void
    @State private var over: String?

    var animatableData: OwnStride {
        get { stride }
        set { stride = newValue }
    }

    private struct Thing: Identifiable {
        let id: String, stop: OwnStop, stand: OwnStand, at: CGPoint, near: Double, base: Double
        /// How bright it is, how much its name is seen, and whether one can go there.
        let light: Double, name: Double, live: Bool
        let count: Int, tint: Int, act: () -> Void
    }

    private func things(_ look: OwnLook) -> [Thing] {
        var out: [Thing] = []
        let gone = stride.gone, deeper = stride.point, above = stride.over
        func put(_ stop: OwnStop, _ stand: OwnStand, base: Double, light: Double, name: Double, live: Bool, count: Int, tint: Int, _ act: @escaping () -> Void) {
            let seen = look.see(stand, base / 2 * (1 - above))
            // At the very edge it goes out, and is not cut.
            let near = min(1, max(0, (seen.deep - 200) / 240)) * min(1, max(0, (min(seen.at.x, size.width - seen.at.x) + spill - 4) / 30))
            guard light * near > 0.012, seen.deep > 150, seen.at.x > -60 - spill, seen.at.x < size.width + 60 + spill else { return }
            out.append(Thing(id: "\(tint)/\(stop.id)", stop: stop, stand: stand, at: seen.at, near: seen.near, base: base, light: light * near, name: name, live: live, count: count, tint: tint, act: act))
        }
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        for (s, part) in scene.parts.enumerated() {
            let mine = stride.open(s), here = sphere == s
            // One stands on it: it is under one, and the others are left aside.
            let light = (1 - mine) * (1 - (0.95 + 0.05 * above) * gone)
            put(scene.stop(part), scene.sphere(s, stride), base: 102, light: light, name: 1 - gone, live: sphere == nil, count: scene.parts.count, tint: s) { go(s, nil) }
            let list = scene.skills[s]
            for (k, skill) in list.enumerated() {
                let held = scene.held.map { $0.sphere == s && $0.point == k } ?? false
                let ahead = 0.6 * (1 - gone) * (1 - above), full = held ? 1 - deeper : 1 - (0.95 + 0.05 * above) * deeper
                let light = mix(ahead, full, mine)
                put(scene.stop(skill), scene.skill(s, k, stride), base: mix(27, 98, mine), light: light, name: max(0, mine * 2 - 1) * (1 - deeper), live: here && point == nil, count: list.count, tint: s) { go(s, k) }
            }
        }
        if let held = scene.held {
            for k in 0..<scene.places { let stop = scene.stop(k), plus = k >= scene.deeds.count; put(stop, scene.deed(k, stride), base: plus ? OwnScene.plus : 94, light: plus && writing ? 0 : deeper, name: crowded ? 0 : max(0, deeper * 2 - 1), live: plus && point != nil, count: scene.places, tint: held.sphere) { if plus { add() } } }
        }
        return out
    }

    var body: some View {
        let look = OwnLook(stride: stride, size: size), things = things(look)
        ZStack(alignment: .topLeading) {
            Canvas { canvas, _ in
                var wide = canvas
                wide.translateBy(x: spill, y: 0)
                draw(wide, look, things)
            }
                .frame(width: size.width + spill * 2, height: size.height).allowsHitTesting(false).accessibilityHidden(true)
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 40)
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 40)
                    }
                }
                // Wider than its place, it takes no more of it.
                .offset(x: -spill).frame(width: size.width, height: size.height, alignment: .topLeading)
            ForEach(things) { disc($0, look.zoom).zIndex($0.near).transition(.identity) }
            ForEach(things) { words($0, look.zoom).zIndex(20).transition(.identity) }
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.14), value: over)
    }

    private func wide(_ thing: Thing, _ zoom: Double) -> CGFloat { max(4, thing.base * thing.near * zoom * (1 + 0.15 * stride.over)) }

    private func disc(_ thing: Thing, _ zoom: Double) -> some View {
        let d = wide(thing, zoom), hot = over == thing.id && thing.live
        return OwnRoadDisc(stop: thing.stop, size: d, glass: true)
            // What it shows changes at once; only its place moves.
            .transaction { $0.animation = nil }
            .overlay { if hot { Circle().stroke(.white.opacity(0.75), lineWidth: 1.4).padding(-5) } }
            .scaleEffect(hot ? 1.06 : 1)
            .opacity(thing.light)
            .environment(\.ownTint, tints[thing.tint])
            .frame(width: max(24, d), height: max(24, d)).contentShape(Circle())
            .onHover { inside in if inside { over = thing.id } else if over == thing.id { over = nil } }
            .onTapGesture(perform: thing.act)
            .help(thing.stop.title)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(thing.stop.title), \(thing.stop.under)").accessibilityAddTraits(.isButton)
            .allowsHitTesting(thing.live && thing.light > 0.3)
            .position(thing.at)
    }

    @ViewBuilder private func words(_ thing: Thing, _ zoom: Double) -> some View {
        if thing.name > 0.02 {
            let d = wide(thing, zoom), room: CGFloat = (thing.count > 5 ? 104 : 148) * max(0.9, zoom), above = stride.over
            // Before one a name stands under its disc; from above on the side of oneself, within the round.
            let me = OwnLook(stride: stride, size: size).see(scene.stand(sphere, point?.point, stride)).at, long = max(1, hypot(me.x - thing.at.x, me.y - thing.at.y)), u = CGPoint(x: (me.x - thing.at.x) / long, y: (me.y - thing.at.y) / long)
            let far = d / 2 + 8 + min(room / 2 / max(0.01, abs(u.x)), 26 / max(0.01, abs(u.y))), under = CGPoint(x: thing.at.x, y: thing.at.y + d / 2 + 10 + 48), within = CGPoint(x: thing.at.x + u.x * far, y: thing.at.y + u.y * far + 22)
            VStack(spacing: 2) {
                Text(thing.stop.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(thing.stop.full || thing.stop.share > 0 ? 1 : 0.8)).lineLimit(3).multilineTextAlignment(.center)
                Text(thing.stop.under).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            .shadow(color: .black, radius: 3).shadow(color: .black.opacity(0.7), radius: 6)
            .frame(width: room, height: 96, alignment: .top)
            .position(x: min(max(mix(under.x, within.x, above), room / 2 - spill), size.width - room / 2 + spill), y: mix(under.y, within.y, above)).opacity(thing.name).allowsHitTesting(false)
        }
    }


    // MARK: The ground

    private func draw(_ canvas: GraphicsContext, _ look: OwnLook, _ things: [Thing]) {
        let above = stride.over, level = size.height * stride[5], sun = MandalaStyle.sun, tint = sphere.map { tints[$0].main } ?? tints.first?.main ?? SelfWorkStyle.green
        func soft(_ at: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ color: Color, _ strong: Double) {
            guard rx > 1, ry > 0.5, strong > 0.004 else { return }
            var layer = canvas
            layer.translateBy(x: at.x, y: at.y)
            layer.scaleBy(x: rx / 100, y: ry / 100)
            layer.fill(Path(ellipseIn: CGRect(x: -100, y: -100, width: 200, height: 200)), with: .radialGradient(Gradient(stops: [.init(color: color.opacity(strong), location: 0), .init(color: color.opacity(strong * 0.45), location: 0.4), .init(color: color.opacity(strong * 0.1), location: 0.75), .init(color: color.opacity(0), location: 1)]), center: .zero, startRadius: 0, endRadius: 100))
        }
        soft(CGPoint(x: size.width / 2, y: size.height * 0.5), size.width * 0.62, size.height * 0.62, .black, 0.5)
        soft(CGPoint(x: size.width / 2, y: level + 26), size.width * 0.44, size.height * 0.17, tint, 0.17 * (1 - above))
        let own = 0.13 * (1 - stride.gone) * (1 - above)
        soft(CGPoint(x: size.width * 0.17, y: size.height * 0.72), size.width * 0.19, size.height * 0.3, sun, own)
        soft(CGPoint(x: size.width * 0.83, y: size.height * 0.72), size.width * 0.19, size.height * 0.3, sun, own)

        // The floor: small lights that stay where they are. By them one feels each step.
        let row = 170.0, reach = 13, ahead = (x: stride[0], z: stride[2] + 1150 * (1 - above)), cx = (ahead.x / row).rounded(), cz = (ahead.z / row).rounded()
        do {
            for i in -reach...reach { for j in -reach...reach {
                let x = (cx + Double(i)) * row, z = (cz + Double(j)) * row, seen = look.see(x, z), gone = hypot(x - ahead.x, z - ahead.z) / (row * Double(reach))
                guard seen.deep > 200, gone < 1, seen.at.x > -spill, seen.at.x < size.width + spill, seen.at.y < size.height else { continue }
                let r = min(1.9, max(0.5, 1.6 * seen.near))
                canvas.fill(Path(ellipseIn: CGRect(x: seen.at.x - r, y: seen.at.y - r * 0.75, width: r * 2, height: r * 1.5)), with: .color(.white.opacity(0.26 * (1 - gone) * min(1, (seen.deep - 200) / 260))))
            } }
        }

        /// The half round about a place: a soft band on the floor with a lit edge.
        func arch(_ from: OwnStand, _ open: Double, _ spin: Double, _ strong: Double) {
            guard strong > 0.02 else { return }
            let far = OwnArch.far(open), reach = OwnArch.wide * 0.55 * (0.4 + 0.6 * open), parts = 36
            for k in 0..<parts {
                // It goes out softly at both its ends.
                let a = (Double(k) / Double(parts) * 2 - 1) * reach + spin, b = (Double(k + 1) / Double(parts) * 2 - 1) * reach + spin, end = abs((Double(k) + 0.5) / Double(parts) * 2 - 1), light = strong * (1 - pow(end, 7 - 4 * above))
                for (wide, o) in [(44.0, 0.014), (28, 0.02), (15, 0.03), (1.6, 0.36)] {
                    let spots = [look.see(from.off(far - wide, a)), look.see(from.off(far + wide, a)), look.see(from.off(far + wide, b)), look.see(from.off(far - wide, b))]
                    guard spots.allSatisfy({ $0.deep > 160 }) else { continue }
                    canvas.fill(Path { $0.addLines(spots.map(\.at)); $0.closeSubpath() }, with: .color(.white.opacity(o * light)))
                }
            }
        }
        arch(OwnStand(), 1, stride.spin, 1 - (0.96 + 0.04 * above) * stride.gone)
        for s in scene.parts.indices { let open = stride.open(s); arch(scene.sphere(s, stride), open, scene.held?.sphere == s ? stride.spun : 0, open * (1 - (0.96 + 0.04 * above) * stride.point)) }
        if let held = scene.held { arch(scene.skill(held.sphere, held.point, stride), stride.point, 0, stride.point) }

        /// A quiet ray outward, wider and fainter the farther it goes.
        func ray(_ from: OwnStand, _ long: Double, _ color: Color, _ strong: Double, _ wide: Double) {
            guard strong > 0.004 else { return }
            let ends = (0...8).map { Double($0) / 8 * long }.filter { look.see(from.off($0, 0)).deep > 180 }
            guard let a = ends.first, let b = ends.last, ends.count > 1 else { return }
            for k in 0..<6 {
                let part = 1 - Double(k) / 6
                func edge(_ r: Double, _ way: Double) -> CGPoint { let half = (4 + r * wide) * part * way; return look.see(from.x + sin(from.turn) * r + cos(from.turn) * half, from.z + cos(from.turn) * r - sin(from.turn) * half).at }
                canvas.fill(Path { $0.addLines(ends.map { edge($0, 1) } + ends.reversed().map { edge($0, -1) }); $0.closeSubpath() }, with: .linearGradient(Gradient(colors: [color.opacity(strong), color.opacity(0)]), startPoint: look.see(from.off(a, 0)).at, endPoint: look.see(from.off(b, 0)).at))
            }
        }
        for thing in things where thing.stop.id != "plus" && thing.light > 0.05 {
            let live = thing.stop.full || thing.stop.share > 0
            ray(thing.stand, 420 - 230 * above, live ? tints[thing.tint].main : .white, (live ? 0.034 : 0.02) * thing.light * (thing.name > 0.4 ? 1 : 0.35) * (1 - 0.45 * above), 0.075 + 0.12 * above)
        }
        // From each sphere hardly seen threads to what grows from it.
        for s in scene.parts.indices {
            let from = look.see(scene.sphere(s, stride)), strong = 0.17 * (1 - stride.gone) * (1 - above)
            guard strong > 0.01, from.deep > 160 else { continue }
            for k in scene.skills[s].indices {
                let to = look.see(scene.skill(s, k, stride))
                guard to.deep > 160 else { continue }
                canvas.stroke(Path { $0.move(to: from.at); $0.addLine(to: to.at) }, with: .color(tints[s].main.opacity(strong)), lineWidth: 1)
            }
        }
        // And from each point before one the small round that is to come.
        for s in scene.parts.indices where stride.open(s) > 0.4 {
            let strong = (stride.open(s) - 0.4) / 0.6 * (1 - stride.point)
            guard strong > 0.02 else { continue }
            for k in scene.skills[s].indices {
                let from = look.see(scene.skill(s, k, stride))
                guard from.deep > 160 else { continue }
                for bud in scene.buds(s, k, stride) {
                    let to = look.see(bud.stand), r = 9.5 * to.near * look.zoom, spot = CGRect(x: to.at.x - r, y: to.at.y - r, width: r * 2, height: r * 2)
                    canvas.stroke(Path { $0.move(to: from.at); $0.addLine(to: to.at) }, with: .color(tints[s].main.opacity(0.3 * strong * (1 - above))), lineWidth: 1)
                    if let share = bud.share { canvas.fill(Path(ellipseIn: spot), with: .color(tints[s].main.opacity((0.4 + 0.5 * share) * strong))) } else {
                        canvas.fill(Path(ellipseIn: spot), with: .color(Color(white: 0.07).opacity(strong)))
                        canvas.stroke(Path(ellipseIn: spot), with: .color(.white.opacity(0.42 * strong)), lineWidth: 1)
                    }
                }
            }
        }
        // The way to the one under the pointer: one clean line, from oneself to it.
        if let over, let thing = things.first(where: { $0.id == over && $0.live }) {
            let me = look.see(scene.stand(sphere, point?.point, stride), 40 * (1 - above)).at, to = thing.at, color = thing.stop.id == "plus" ? Color.white : tints[thing.tint].main
            let line = Path { $0.move(to: me); $0.addLine(to: to) }
            for (wide, strong) in [(20.0, 0.035), (13, 0.05), (8, 0.09), (4.5, 0.2), (2, 0.95)] {
                canvas.stroke(line, with: .linearGradient(Gradient(stops: [.init(color: sun.opacity(strong), location: 0.1), .init(color: color.opacity(strong), location: 0.55), .init(color: color.opacity(strong), location: 1)]), startPoint: me, endPoint: to), style: StrokeStyle(lineWidth: wide, lineCap: .round))
            }
        }

        // Each thing stands in a pool of its own light, and does not float.
        for thing in things {
            let seen = look.see(thing.stand), r = thing.base * 0.95 * seen.near * look.zoom, live = thing.stop.full || thing.stop.share > 0
            soft(seen.at, r, r * (0.55 + 0.4 * above), live ? tints[thing.tint].main : .white, (thing.stop.full ? 0.5 : 0.16 + 0.3 * thing.stop.share) * thing.light)
        }
    }
    private func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
}

/// The disc of one thing on the road.
struct OwnRoadDisc: View {
    let stop: OwnStop
    let size: CGFloat
    /// Glass, as oneself is: grey until something of it is there.
    var glass = false
    @Environment(\.ownTint) private var tint

    var body: some View {
        let live = stop.share > 0 || stop.full
        ZStack {
            if glass, size > 26 {
                // Grey glass, all of it; what is there only lights it a little from
                // within, so that the round of parts about it tells how much.
                let grey = Color(red: 0.6, green: 0.63, blue: 0.68)
                OwnGlassBody(size: size, tone: grey.opacity(0.6), light: Color(white: 0.86).opacity(0.46), solid: 0.66)
                if live { Circle().fill(RadialGradient(colors: [tint.main.opacity(stop.full ? 0.62 : 0.3), tint.main.opacity(stop.full ? 0.3 : 0.08), .clear], center: UnitPoint(x: 0.5, y: 0.74), startRadius: 0, endRadius: size * 0.52)) }
                if case .plus = stop.face { Circle().strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: max(1, size * 0.014), dash: [size * 0.05, size * 0.04])) }
            } else if stop.full {
                Circle().fill(Color(red: 0.055, green: 0.06, blue: 0.07))
                Circle().fill(RadialGradient(colors: [tint.pale, tint.main, tint.deep], center: OwnGlow.light, startRadius: 0, endRadius: size * 0.82))
            } else {
                OwnBall(tint: live ? tint.main : .white, light: stop.pale ? 0.05 : live ? 0.27 : 0.14, size: size)
                if case .plus = stop.face { Circle().strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: max(1, size * 0.014), dash: [size * 0.05, size * 0.04])) }
                else if live { OwnGauge(share: stop.share, size: size, line: max(1.6, size * 0.042)) } else { Circle().strokeBorder(.white.opacity(stop.pale ? 0.1 : 0.24), lineWidth: max(0.8, size * 0.012)) }
            }
            if size > 17 { face.foregroundStyle(stop.full && !(glass && size > 26) ? .black.opacity(0.78) : .white.opacity(stop.pale ? 0.35 : 0.96)).shadow(color: .black.opacity(glass ? 0.45 : 0), radius: size * 0.035, y: size * 0.012) }
            if glass, size > 26 {
                OwnGlassShine(size: size, light: Color(white: 0.8)).opacity(0.7)
                if case .plus = stop.face {} else {
                    // Over the glass: nothing on it hides the parts.
                    Circle().strokeBorder(Color(red: 0.05, green: 0.055, blue: 0.065).opacity(0.72), lineWidth: max(2.6, size * 0.075))
                    OwnGauge(share: stop.full ? 1 : stop.share, size: size, line: max(2, size * 0.055))
                }
            }
        }
        .frame(width: size, height: size)
        .environment(\.ownRound, true)
    }

    @ViewBuilder private var face: some View {
        switch stop.face {
        case .picture(let name): Image(systemName: name).font(.system(size: size * 0.34, weight: .medium))
        case .count(let n): Text("\(n)").font(.system(size: size * 0.36, weight: .bold, design: .rounded))
        case .deed(let done): if done { tick } else { Text("\(Int((stop.share * 100).rounded()))").font(.system(size: size * 0.3, weight: .bold, design: .rounded)) }
        case .plus: Image(systemName: "plus").font(.system(size: size * 0.34, weight: .semibold))
        case .skill(let skill):
            if stop.full { tick } else if skill.state == .grows { Text("\(Int((skill.share * 100).rounded()))").font(.system(size: size * 0.3, weight: .bold, design: .rounded)) } else { Text(skill.letter).font(.system(size: size * 0.32, weight: .semibold)).opacity(0.75) }
        }
    }
    private var tick: some View { Image(systemName: "checkmark").font(.system(size: size * 0.32, weight: .bold)) }
}
