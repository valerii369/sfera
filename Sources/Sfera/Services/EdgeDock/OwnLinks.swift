// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import SwiftUI

// MARK: - What sets off what

/// Step five, and the mandala itself: the ring of spheres, turned to the
/// chosen one, and beside it the cards of its points, or of what it sets off
/// and what sets it off. Linking, the spheres it sets off are pressed. Set up,
/// it is a wheel of what is one's own already, under the way to all of it.
struct OwnLinks: View {
    @ObservedObject var model: SelfWorkModel
    @ObservedObject private var store = OwnMandalaStore.shared
    @ObservedObject private var programs = SelfStore.shared
    let title: String
    let size: CGSize
    /// Where the steps stand, over the ring.
    let top: CGFloat
    let ru: Bool
    @State private var over: UUID?
    @State private var turn = 0.0
    @AppStorage(DefaultsKey.selfWorkOwnFlow) private var flowing = false
    @AppStorage(DefaultsKey.selfWorkOwnMode) private var mode = OwnMode.walk
    @AppStorage(DefaultsKey.selfWorkOwnHues) private var hues = false
    @AppStorage(DefaultsKey.selfWorkOwnRound) private var round = false
    @AppStorage(DefaultsKey.selfWorkOwnLevels) private var levels = false
    @AppStorage(DefaultsKey.selfWorkOwnBare) private var bare = false
    /// The row at the top of every sphere's points.
    @State private var topRow: String?

    private var own: OwnMandala { store.mandala }
    private var lid: CGFloat { top + OwnSize.bar + 14 }
    private var start: CGFloat { lid + (way != nil ? OwnWayBar.height + 8 : own.spheres.count > 1 ? OwnSize.bar + 10 : 0) }
    /// The way shows once it is all set up.
    private var way: OwnWay? { own.isReady ? own.way : nil }
    /// The wheel of shares, not the ring with its links.
    private var segments: Bool { way != nil && !store.linking }
    /// Under the ring: its buttons, or where it is narrow the switch.
    private var under: CGFloat { own.isReady ? (size.width < 600 && model.alone ? 54 : 6) : OwnSize.button + 18 }
    private var wheel: OwnWheel {
        let room = max(200, size.height - start - under)
        // Set up, it stands on one glass, no taller than what is on it.
        return OwnWheel(size: CGSize(width: size.width, height: way == nil ? room : min(room, Self.tallest) - train), count: own.spheres.count)
    }
    /// The wheel at its largest, or fifteen points under their head.
    private static let tallest = OwnWheel.tall(15) + OwnTop.height + OwnWheel.gap + 42
    /// Under the finished picture: the order the links go in, or the way into
    /// a sphere and back.
    private var train: CGFloat { way != nil ? OwnTrain.height + 8 : 0 }
    /// What stands beside the picture is put away, and the picture is in the middle.
    private var alone: Bool { way != nil && bare }
    /// The card beside the skills.
    private var card: CGFloat { size.width < 760 ? 236 : 322 }
    /// How far the picture goes to be in the middle; its size stays.
    private var aside: CGFloat { !alone || flow && mode == .map ? 0 : flow ? (card + 22) / 2 : size.width / 2 - wheel.middle.x }
    /// The middle of the picture: what is under it stands there too.
    private var axis: CGFloat { (flow ? (mode == .map ? size.width : size.width - card - 22) / 2 : wheel.middle.x) + aside }
    /// The spheres looked at, and the links between them.
    private var spheres: [OwnMandala.Sphere] { store.shown }
    private var links: [OwnMandala.Link] { store.only.map { only in own.links.filter { only.contains($0.from) && only.contains($0.to) } } ?? own.links }
    private var chosen: OwnMandala.Sphere? { spheres.first { $0.id == store.tied } }
    /// Set up, with no sphere chosen: every sphere's points.
    private var all: Bool { own.isReady && chosen == nil }
    private var front: OwnMandala.Sphere? { chosen ?? (all ? spheres.first { $0.id == store.front } ?? spheres.first : nil) }
    /// The links as one picture from left to right: once it is all set up.
    private var flow: Bool { way != nil && store.linking && flowing }
    private var parts: [OwnSegments.Part] {
        spheres.map { OwnSegments.Part(id: $0.id, name: $0.name, symbol: $0.symbol, share: own.share(of: $0.id, in: programs.programs), plan: 0) }
    }
    /// Arrows are being drawn from the chosen sphere.
    private var drawing: Bool { store.linking && chosen != nil && !own.isReady }

    static func count(_ n: Int, _ ru: Bool) -> String {
        ru ? "\(n) \(IdeaStore.ruPlural(n, "пункт", "пункта", "пунктов"))" : "\(n) \(n == 1 ? "point" : "points")"
    }

    var body: some View {
        let wheel = self.wheel
        ZStack(alignment: .topLeading) {
            if way != nil {
                OwnGlass().frame(width: size.width + OwnGlass.over * 2, height: start + wheel.size.height + train + OwnGlass.over - top + OwnGlass.over)
                    .offset(x: -OwnGlass.over, y: top - OwnGlass.over)
                    .transition(.opacity)
            } else {
                // Being set up, the ring and its buttons stand on it, under the steps.
                OwnGlass().frame(width: size.width + OwnGlass.over * 2, height: size.height - lid + OwnGlass.over + 4)
                    .offset(x: -OwnGlass.over, y: lid - 6)
            }
            ZStack(alignment: .topLeading) {
                if let way, segments { shares(wheel, way).offset(x: aside) } else {
                    if flow, mode != .map, let way {
                        skills(wheel.size, way).transition(.opacity)
                    } else if flow {
                        OwnFlow(parts: parts, links: links, lit: front?.id, narrowed: store.only != nil, tints: tints, size: wheel.size, ru: ru) { store.tied = $0 }.transition(.opacity)
                    } else {
                        OwnRibbons(wheel: wheel, parts: parts, links: links, lit: front?.id, drawing: drawing, linking: store.linking, ru: ru, turn: turn, over: $over) { id in
                            // Set up, the one in front stays: links are only looked at.
                            if own.isReady { store.tied = id } else { store.press(id) }
                        }
                        .animation(.easeInOut(duration: 0.2), value: front?.id)
                        .animation(.easeOut(duration: 0.15), value: over)
                        .id(store.only)
                        .offset(x: aside)
                        .transition(.opacity)
                    }
                }
                if !flow, !alone { side(wheel).transition(.opacity) }
                if drawing { done.position(x: wheel.front.x + wheel.pairShift, y: wheel.front.y + 34 * wheel.scale + 28).transition(.opacity) }
            }
            .environment(\.ownRound, round)
            .environment(\.ownLevels, levels)
            .frame(width: wheel.size.width, height: wheel.size.height, alignment: .topLeading)
            .offset(y: start)
            if segments, let chosen {
                OwnButton(symbol: store.inside ? "chevron.left" : "arrow.up.left.and.arrow.down.right", title: store.inside ? (ru ? "Назад к сферам" : "Back to the spheres") : ru ? "Открыть «\(chosen.name)»" : "Open “\(chosen.name)”",
                          help: store.inside ? (ru ? "Колесо всех сфер" : "The wheel of every sphere") : ru ? "Колесо этой сферы: её пункты" : "This sphere's own wheel: its points") { store.inside.toggle() }
                    .fixedSize().position(x: axis, y: start + wheel.size.height + 8 + OwnTrain.height / 2).transition(.opacity)
            } else if train > 0, !segments {
                // Under it all: over it there are words enough.
                OwnTrain(parts: parts, links: links, lit: front?.id, narrowed: store.only != nil, width: size.width, ru: ru) { store.tied = $0 }
                    .position(x: axis, y: start + wheel.size.height + 8 + OwnTrain.height / 2).transition(.opacity)
            }
            // Under the finished picture, at its right.
            if train > 0, !segments {
                reset.frame(width: size.width, height: OwnTrain.height, alignment: .trailing).offset(y: start + wheel.size.height + 8).transition(.opacity)
            }
            if let way {
                OwnWayBar(way: way, today: programs.today, width: size.width, ru: ru).offset(y: top + OwnSize.bar + 14)
                if let index = store.timing, index <= way.last { term(way, index) }
                if let won = store.won { news(won).position(x: size.width / 2, y: min(size.height - OwnSize.button / 2 - 4, start + wheel.size.height + train + OwnGlass.over + 8 + OwnSize.button / 2)).transition(.opacity) }
            }
            if let told = store.told, let point = own.centre.points.first(where: { $0.id == told.point }), !point.within.isEmpty { words(point.within, by: told.row) }
            // Over the ring: what one is busy with.
            if !own.isReady, own.spheres.count > 1 { pair.position(x: wheel.middle.x, y: lid + 6 + OwnSize.bar / 2) }
            if !own.isReady { foot.position(x: size.width / 2, y: size.height - OwnSize.button / 2 - 4) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .coordinateSpace(.named(Self.space))
        .onAppear {
            // Opened again, all is as it was left; being set up, no sphere is held.
            if !own.isReady { store.beginLinks() } else if chosen == nil, own.spheres.count > 1, !(store.whole && store.tied == nil && !store.linking) { store.tied = store.firstTied }
            turn = Double(spheres.firstIndex { $0.id == front?.id } ?? 0)
        }
        // Another wheel altogether: it does not turn to where it is.
        .onChange(of: store.only) { turn = Double(spheres.firstIndex { $0.id == front?.id } ?? 0) }
        .onChange(of: front?.id) { _, id in spin(to: id) }
        .animation(.easeInOut(duration: 0.18), value: store.linking)
        .animation(.easeInOut(duration: 0.22), value: flowing)
        .animation(.easeInOut(duration: 0.22), value: mode)
        .animation(.easeInOut(duration: 0.2), value: store.tied)
        .animation(.easeOut(duration: 0.16), value: store.timing)
        .animation(.easeInOut(duration: 0.28), value: bare)
        .animation(.easeInOut(duration: 0.22), value: store.only)
        .animation(.easeOut(duration: 0.14), value: store.told?.point)
        .animation(.easeInOut(duration: 0.22), value: store.inside)
        .animation(.easeOut(duration: 0.2), value: store.won)
    }

    /// A sphere comes to the front by the short way. Gives the turn and how long it takes.
    private func way(to id: UUID?) -> (turn: Double, time: Double) {
        guard let index = spheres.firstIndex(where: { $0.id == id }) else { return (turn, 0) }
        let next = OwnWheel.turn(turn, to: index, count: spheres.count)
        let still = next == turn || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return (next, still ? 0 : 0.4 + 0.07 * abs(next - turn))
    }

    private func spin(to id: UUID?) {
        let next = way(to: id)
        withAnimation(next.time == 0 ? nil : .easeInOut(duration: next.time)) { turn = next.turn }
    }

    // MARK: The wheel of shares

    /// Every sphere, or with one opened its points.
    @ViewBuilder private func shares(_ wheel: OwnWheel, _ way: OwnWay) -> some View {
        let list = programs.programs
        if store.inside, let chosen {
            let points = own.points(in: chosen.id), many = points.count > OwnReply.best
            let parts = points.enumerated().map { index, point in
                OwnSegments.Part(id: point.id, name: point.text, number: many ? index + 1 : nil, share: own.share(of: point, in: list), plan: own.plan(of: point, by: store.aim, in: list))
            }
            OwnSegments(wheel: wheel, parts: parts, lit: nil, title: chosen.name, under: ru ? "все сферы" : "all spheres", symbol: chosen.symbol,
                        total: own.share(of: chosen.id, in: list), ru: ru, turn: 0, shares: OwnSegments.shares(parts), over: $over, press: { _ in }, centre: { store.inside = false })
                .animation(.easeInOut(duration: 0.45), value: parts.map { [$0.share, $0.plan] })
                .id(chosen.id)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
        } else {
            let weak = own.weakest(in: list)
            let parts = spheres.map {
                OwnSegments.Part(id: $0.id, name: $0.name, symbol: $0.symbol, weak: weak.contains($0.id), share: own.share(of: $0.id, in: list), plan: own.plan(of: $0.id, by: store.aim, in: list))
            }
            OwnSegments(wheel: wheel, parts: parts, lit: chosen?.id, title: title, under: store.only == nil ? (ru ? "прокачано" : "is there") : ru ? "\(parts.count) из \(own.spheres.count) сфер" : "\(parts.count) of \(own.spheres.count) spheres", symbol: "sun.max.fill",
                        total: parts.reduce(0) { $0 + $1.share } / Double(max(1, parts.count)), ru: ru, turn: turn, shares: OwnSegments.shares(parts), over: $over, press: { id in
                if store.tied == id { store.inside = true } else { store.tied = id }
            }, centre: { store.tied = store.tied == nil ? store.front ?? store.firstTied : nil })
                .animation(.easeInOut(duration: 0.45), value: parts.map { [$0.share, $0.plan] })
                .id(store.only)
                .transition(.opacity)
        }
    }

    private func term(_ way: OwnWay, _ index: Int) -> some View {
        let line = OwnWayBar.line(size.width), half = OwnTerm.width / 2, x = line.left + OwnTrack(way: way, width: line.width).x(index)
        return OwnTerm(way: way, index: index, ru: ru)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .offset(x: min(max(0, size.width - OwnTerm.width), max(0, x - half)), y: top + OwnSize.bar + 14 + OwnWayBar.height + 4)
            .transition(.opacity.combined(with: .offset(y: -6)))
    }

    static let space = "own links"

    /// The card with a point's joined words: under its row, or over it where
    /// it stands low.
    private func words(_ list: [String], by row: CGRect) -> some View {
        let low = row.maxY > size.height * 0.6
        return OwnTold(words: list, ru: ru)
            .onTapGesture { store.told = nil }
            .frame(width: size.width, height: low ? max(0, row.minY - 6) : size.height, alignment: low ? .bottomLeading : .topLeading)
            .offset(x: max(0, row.maxX - OwnTold.width), y: low ? 0 : row.maxY + 6)
            .transition(.opacity)
    }

    /// Its days are done: it is one's own now, and can be taken back.
    private func news(_ point: OwnMandala.Point) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(SelfWorkStyle.green)
            Text(ru ? "«\(point.text)» теперь в A" : "“\(point.text)” is in A now").lineLimit(1)
            Button(ru ? "Вернуть" : "Put back") { store.put(point.id, at: own.way?.index(of: point.stop) ?? 1) }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.6))
                .help(ru ? "Вернётся в свою точку и сам больше не перейдёт, пока шкала не наберётся заново" : "Goes back to its point, and does not come over by itself until its scale fills anew")
        }
        .font(.system(size: 12.5, weight: .medium)).padding(.horizontal, 16).frame(height: OwnSize.button)
        .background { AlertCardBackground(shape: RoundedRectangle(cornerRadius: OwnSize.button / 2, style: .circular), soft: true) }
        .frame(maxWidth: min(size.width, 560))
    }

    // MARK: Beside the ring

    @ViewBuilder private func side(_ wheel: OwnWheel) -> some View {
        let room = CGSize(width: wheel.cardsWidth, height: wheel.size.height)
        if let chosen {
            OwnCards(lines: store.linking ? ties(chosen, wheel) : (way.map { [head(chosen, $0, wheel.cardsWidth)] } ?? []) + points(chosen, wheel), size: room, wait: way(to: chosen.id).time * 0.6, top: .constant(nil))
                .id("\(chosen.id)\(store.linking)")
                .offset(x: wheel.cardsLeft)
                .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.12))))
        } else if all {
            every(wheel, room).offset(x: wheel.cardsLeft).transition(.opacity)
        } else {
            let width = min(340, room.width - 30)
            whole.frame(width: width, alignment: .leading)
                .position(x: wheel.cardsLeft + 30 + width / 2, y: room.height / 2).transition(.opacity)
        }
    }

    private func points(_ sphere: OwnMandala.Sphere, _ wheel: OwnWheel) -> [OwnLine] {
        let list = own.points(in: sphere.id), many = store.inside && list.count > OwnReply.best
        if list.isEmpty { return [OwnLine(id: "none \(sphere.id)", sphere: sphere.id, kind: .quiet(ru ? "Пунктов здесь пока нет" : "No points here yet"))] }
        return list.enumerated().flatMap { index, point -> [OwnLine] in
            let kind: OwnLine.Kind = way.map { .row(row(point, $0, wheel.cardsWidth, number: many ? index + 1 : nil)) }
                ?? .card(OwnCard(text: point.text, width: wheel.cardsWidth, help: point.text, press: {}))
            return [OwnLine(id: point.id.uuidString, sphere: sphere.id, kind: kind)] + (way != nil && store.opened == point.id ? under(point, sphere, wheel.cardsWidth) : [])
        }
    }

    /// Under an opened point: the choices that show it in deeds, and a place
    /// for one more.
    private func under(_ point: OwnMandala.Point, _ sphere: OwnMandala.Sphere, _ width: CGFloat) -> [OwnLine] {
        let choices = own.choices(of: point, in: programs.programs).map {
            OwnLine(id: "choice \($0.id)", sphere: sphere.id, kind: .choice(OwnChoice(program: $0, today: programs.today, width: width, ru: ru)))
        }
        return choices + [OwnLine(id: "field \(point.id)", sphere: sphere.id, kind: .field(OwnManner(point: point.id, width: width, ru: ru) { store.takeKeys?() }))]
    }

    private func act(_ point: OwnMandala.Point, _ way: OwnWay) -> OwnRow.Act {
        let place = own.place(of: point), aim = store.aim, list = programs.programs, shown = !own.choices(of: point, in: list).isEmpty
        return place == 0 ? .have : aim == 0 ? .take(ru ? "Уже есть" : "Is there") : place > aim ? .take(ru ? "в \(way.letter(aim))" : "to \(way.letter(aim))")
            : shown ? .grows(own.share(of: point, in: list)) : point.held == true ? .grows(nil) : .write
    }

    /// The points of the way to move it to.
    private func places(_ point: OwnMandala.Point, _ way: OwnWay) -> [NotchMenuItem] {
        (0..<way.count).map { index in
            NotchMenuItem(title: index == 0 ? (ru ? "A · уже есть" : "A · there already") : "\(way.letter(index)) · \(ru ? "к" : "by") \(OwnWayBar.day(way.date(index), ru))",
                          checked: index == own.place(of: point)) { store.put(point.id, at: index) }
        }
    }

    private func take(_ point: OwnMandala.Point, _ act: OwnRow.Act) {
        withAnimation(.easeOut(duration: 0.18)) { if case .write = act { store.hold(point.id, true); store.write(for: point.id) } else { store.put(point.id, at: store.aim) } }
    }

    // MARK: As skills

    private var tints: [OwnTint] { parts.map { part in hues ? OwnTint.of(own.spheres.firstIndex { $0.id == part.id } ?? 0) : .green } }

    /// A sphere's points as skills, the nearest to being one's own first.
    private func skills(of sphere: UUID, _ way: OwnWay, asWritten: Bool = false) -> [OwnSkill] {
        let list = programs.programs, points = own.points(in: sphere), shares = points.map { own.share(of: $0, in: list) }
        // Round the spheres they keep their places, whatever grows.
        return (asWritten ? Array(points.indices) : OwnLevel.order(points.indices.map { (points[$0].have == true, shares[$0], own.place(of: points[$0])) })).map { index in
            let point = points[index], place = own.place(of: point)
            let state: OwnSkill.State = place == 0 ? .have : point.held == true || !own.choices(of: point, in: list).isEmpty ? .grows : place <= max(1, store.aim) ? .open : .later
            return OwnSkill(id: point.id, sphere: sphere, name: point.text, letter: way.letter(place), share: shares[index], state: state)
        }
    }

    @ViewBuilder private func skills(_ size: CGSize, _ way: OwnWay) -> some View {
        if let front, let part = parts.first(where: { $0.id == front.id }) {
            let list = skills(of: front.id, way), room = CGSize(width: size.width - card - 22, height: size.height)
            // The one pressed, or the one to go on with: what grows, then what is open.
            let skill = list.first { $0.id == store.opened } ?? list.first { $0.state == .grows } ?? list.first { $0.state == .open } ?? list.first { $0.state == .later } ?? list.first
            HStack(spacing: 22) {
                if mode == .walk {
                    OwnWalk(parts: parts, skills: Dictionary(uniqueKeysWithValues: parts.map { ($0.id, skills(of: $0.id, way, asWritten: true)) }), deeds: Dictionary(own.centre.points.map { ($0.id, own.choices(of: $0, in: programs.programs)) }, uniquingKeysWith: { a, _ in a }),
                            title: title, total: parts.reduce(0) { $0 + $1.share } / Double(max(1, parts.count)), today: programs.today, tints: tints, front: front.id, size: room, spill: alone ? (card + 22) / 2 : 0, ru: ru, look: { store.tied = $0 }, press: { store.open($0, true) })
                        .offset(x: aside).transition(.opacity)
                } else if mode == .grid {
                    OwnGrid(parts: parts, skills: Dictionary(uniqueKeysWithValues: parts.map { ($0.id, skills(of: $0.id, way, asWritten: true)) }), links: links, deeds: Dictionary(own.centre.points.map { ($0.id, own.choices(of: $0, in: programs.programs)) }, uniquingKeysWith: { a, _ in a }),
                            title: title, total: parts.reduce(0) { $0 + $1.share } / Double(max(1, parts.count)), today: programs.today, tints: tints, front: front.id, size: room, ru: ru, look: { store.tied = $0 }, press: { store.open($0, true) })
                        .offset(x: aside).transition(.opacity)
                } else {
                    // What is written on it may go over the card.
                    OwnSky(parts: parts, skills: Dictionary(uniqueKeysWithValues: parts.map { ($0.id, skills(of: $0.id, way, asWritten: true)) }), links: links, title: title, total: parts.reduce(0) { $0 + $1.share } / Double(max(1, parts.count)),
                           front: front.id, lit: skill?.id, size: room, ru: ru,
                           deeds: Dictionary(own.centre.points.map { ($0.id, own.choices(of: $0, in: programs.programs)) }, uniquingKeysWith: { a, _ in a }), today: programs.today, tints: tints, press: { store.tied = $0.sphere; store.open($0.id, true) }, go: { store.tied = $0 })
                        .offset(x: aside)
                }
                if !alone, let skill, let point = own.centre.points.first(where: { $0.id == skill.id }) {
                    OwnSkillCard(skill: skill, sphere: part, mastered: list.filter { $0.state == .have }.count, count: list.count, within: point.within, way: way, place: own.place(of: point),
                                 choices: own.choices(of: point, in: programs.programs), today: programs.today, size: CGSize(width: card, height: size.height), ru: ru)
                        .transition(.opacity)
                }
            }
            .environment(\.ownTint, tints[parts.firstIndex { $0.id == front.id } ?? 0])
            .frame(width: size.width, height: size.height, alignment: .leading)
        }
    }

    /// The one thing to do with it: said to be there already, taken to the
    /// point looked at, or taken into Focus.
    private func row(_ point: OwnMandala.Point, _ way: OwnWay, _ width: CGFloat, number: Int?) -> OwnRow {
        let place = own.place(of: point), aim = store.aim
        let act = act(point, way), items = places(point, way)
        return OwnRow(text: point.text, within: point.within, telling: store.told?.point == point.id, letter: way.letter(place), number: number, aimed: place == aim, opened: store.opened == point.id, act: act, width: width, items: items, ru: ru, press: {
            take(point, act)
        }, add: {
            withAnimation(.easeOut(duration: 0.18)) { store.write(for: point.id) }
        }, open: { withAnimation(.easeOut(duration: 0.18)) { store.open(point.id) } }, hover: { on in
            guard store.inside else { return }
            if on { over = point.id } else if over == point.id { over = nil }
        }, tell: { place in store.told = store.told?.point == point.id ? nil : (point.id, place) })
    }

    private func head(_ sphere: OwnMandala.Sphere, _ way: OwnWay, _ width: CGFloat) -> OwnLine {
        let last = store.aim == way.last
        let hint = store.aim == 0 ? (ru ? "Отметьте то, что уже есть" : "Mark what is there already")
            : last ? (ru ? "Весь образ целиком" : "The whole of it")
            : ru ? "Возьмите в \(way.letter(store.aim)) то, что важно первым" : "Take to \(way.letter(store.aim)) what matters first"
        let icons = [NotchMenuItem(title: ru ? "По названию" : "By its name", checked: sphere.icon == nil, symbol: OwnSymbol.of(sphere.name)) { store.setIcon(sphere.id, nil) }, .separator]
            + OwnSymbol.all.enumerated().map { index, icon in NotchMenuItem(title: ru ? "Значок \(index + 1)" : "Picture \(index + 1)", checked: sphere.icon == icon, symbol: icon) { store.setIcon(sphere.id, icon) } }
        return OwnLine(id: "top \(sphere.id)", sphere: sphere.id, kind: .top(OwnTop(symbol: sphere.symbol, icons: icons, name: sphere.name, share: own.share(of: sphere.id, in: programs.programs),
            hint: hint, width: width, ru: ru)))
    }

    private func ties(_ sphere: OwnMandala.Sphere, _ wheel: OwnWheel) -> [OwnLine] {
        func group(_ id: String, _ title: String, _ links: [OwnMandala.Link], goes: Bool, none: String) -> [OwnLine] {
            let cards = links.map { link -> OwnLine in
                let other = goes ? link.to : link.from, name = own.spheres.first { $0.id == other }?.name ?? ""
                let card = OwnCard(text: name, arrow: goes, sign: own.isReady ? .none : .cross, width: wheel.cardsWidth, help: ru ? "Перейти к «\(name)»" : "Go to “\(name)”",
                               signHelp: ru ? "Убрать связь" : "Take the link away", onGlass: own.isReady, press: { store.tied = other }, cross: { store.tie(link) })
                return OwnLine(id: "\(id)/\(other)", sphere: sphere.id, kind: .card(card))
            }
            return [OwnLine(id: id, sphere: sphere.id, kind: .head(title, cards.count, nil))]
                + (cards.isEmpty ? [OwnLine(id: "no \(id)", sphere: sphere.id, kind: .quiet(none))] : cards)
        }
        let quiet = store.only == nil ? (ru ? "Ничего не отмечено" : "Nothing marked") : ru ? "Среди выбранных сфер – ничего" : "None of the spheres chosen"
        return group("out", ru ? "Она запускает" : "It sets off", links.filter { $0.from == sphere.id }, goes: true,
                     none: own.isReady ? quiet : ru ? "Нажмите сферы на круге" : "Press spheres on the ring")
            + group("back", ru ? "Её запускают" : "Set it off", links.filter { $0.to == sphere.id }, goes: false,
                    none: own.isReady ? quiet : ru ? "Появится само" : "Comes by itself")
    }

    /// Links first, then the points: a menu over the ring.
    private var pair: some View {
        OwnSwitch(parts: [
            .init(title: ru ? "Связи" : "Links", on: store.linking, help: ru ? "Отметить, какая сфера что запускает" : "Mark which sphere sets off which") { if !store.linking { store.beginLinks() } },
            .init(title: ru ? "Пункты" : "Points", on: !store.linking, help: ru ? "Пункты каждой сферы" : "The points of every sphere") { store.beginPoints() }
        ], least: size.width < 760 ? 96 : 132)
    }

    /// By the sphere held: its links are marked, and it is let go of.
    private var done: some View {
        OwnButton(symbol: "checkmark", title: ru ? "Готово" : "Done", main: true, leads: true,
                  help: ru ? "Связи этой сферы отмечены, можно выбрать другую (Esc)" : "This sphere's links are marked, another can be taken (Esc)") { store.letGo() }
            .fixedSize()
    }

    // MARK: Every sphere's points

    private func every(_ wheel: OwnWheel, _ room: CGSize) -> some View {
        let lines: [OwnLine] = spheres.flatMap { sphere -> [OwnLine] in
            let cards = points(sphere, wheel)
            return [OwnLine(id: sphere.id.uuidString, sphere: sphere.id, kind: .head(sphere.name, own.points(in: sphere.id).count) { store.tied = sphere.id })] + cards
        }
        return OwnCards(lines: lines, size: room, wait: nil, top: $topRow)
            .id(store.only)
            // The ring goes round with the list.
            .onChange(of: topRow) { _, id in
                if store.tied == nil, let line = lines.first(where: { $0.id == id }) { store.show(line.sphere) }
            }
            .onAppear { topRow = store.front?.uuidString }
    }

    // MARK: Being set up

    /// With no sphere chosen: which still have no link.
    private var whole: some View {
        let loose = own.spheres.filter { s in !own.links.contains { $0.to == s.id || $0.from == s.id } }.map(\.name)
        let how = ru ? "Нажмите сферу, отметьте на круге, что она запускает, и нажмите «Готово». Потом можно взять следующую." : "Press a sphere, mark on the ring what it sets off, and press “Done”. Then take the next one."
        let text = own.spheres.count < 2 ? (ru ? "Здесь отмечают, какая сфера что запускает." : "Here one marks which sphere sets off which.")
            : own.links.isEmpty ? how
            : (loose.isEmpty ? (ru ? "Связи отмечены у каждой сферы." : "Every sphere has its links.")
               : ru ? "Ещё без связей: \(loose.joined(separator: ", "))." : "Still without links: \(loose.joined(separator: ", ")).") + "\n\n" + how
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(ru ? "Связи" : "Links").font(.system(size: 16, weight: .semibold))
                if !own.links.isEmpty {
                    Text("\(own.links.count)").font(.system(size: 13)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                }
            }
            Text(text).font(.system(size: 13)).lineSpacing(3).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Every link away at once, asked about first; there only while there are
    /// links. Set up, it gives its place to the word that takes it back:
    /// being set up, that word stands at the left of the foot.
    @ViewBuilder private var reset: some View {
        if !own.links.isEmpty {
            let help = ru ? "Убрать все связи между сферами. Сферы и пункты останутся" : "Takes every link between the spheres away. Spheres and points stay"
            if size.width < 900 {
                SelfWorkRoundButton(symbol: "arrow.counterclockwise", size: OwnSize.button, help: help) { store.askClear(ru: ru) }
            } else {
                OwnButton(symbol: "arrow.counterclockwise", title: ru ? "Сбросить связи" : "Reset links", help: help) { store.askClear(ru: ru) }
            }
        } else if own.isReady, let before = store.before, !before.mandala.links.isEmpty {
            HStack(spacing: 8) {
                if size.width >= 900 { Text(before.did).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).fixedSize() }
                OwnButton(symbol: "arrow.uturn.backward", title: ru ? "Отменить" : "Undo", help: ru ? "Вернуть связи, как были" : "Puts the links back as they were") { withAnimation(.easeOut(duration: 0.18)) { store.undo() } }
            }
        }
    }

    private var hint: String {
        if own.spheres.count < 2 { return "" }
        if let chosen, drawing { return ru ? "Отметьте, что запускает «\(chosen.name)». Нажать ещё раз – убрать связь" : "Mark what “\(chosen.name)” sets off. Press again to take a link away" }
        if chosen != nil { return ru ? "Нажмите другую сферу, и кольцо повернётся к ней" : "Press another sphere, and the ring turns to it" }
        if store.linking { return ru ? "Нажмите сферу, от которой пойдут связи" : "Press the sphere the links go from" }
        return ru ? "Нажмите сферу, чтобы увидеть её пункты и связи" : "Press a sphere to see its points and links"
    }

    /// What an earlier step still lacks.
    private var lack: OwnStep? { store.gap ?? (store.done(.fill) ? nil : .fill) }

    private var foot: some View {
        HStack(spacing: 8) {
            if let news = store.news(ru) {
                Button { withAnimation(.easeOut(duration: 0.18)) { store.takeBack() } } label: {
                    HStack(spacing: 7) {
                        Text(news[0]).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        if let word = news.dropFirst().first { Text(word) }
                    }
                    .font(.system(size: 12.5, weight: .semibold)).frame(height: OwnSize.button).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                let gap = chosen == nil ? lack.map { OwnFoot.lacks($0, own, ru) + ". " } ?? "" : ""
                Text(gap + hint).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1).shadow(color: .black.opacity(0.5), radius: 3)
            }
            Spacer(minLength: 12)
            ways.fixedSize()
        }
        .frame(width: min(size.width, 1180), height: OwnSize.button)
    }

    @ViewBuilder private var ways: some View {
        if own.spheres.count < 2, let gap = store.gap {
            OwnFoot.back(gap, ru)
        } else {
            HStack(spacing: 8) {
                // Each side has its own: all the links, or this sphere's points.
                if store.linking { reset }
                if let chosen {
                    if !store.linking {
                        OwnButton(symbol: "square.and.pencil", title: ru ? "Изменить пункты" : "Change points", help: ru ? "На шаге 4, сразу в этой сфере" : "In step 4, in this sphere") {
                            withAnimation(.easeInOut(duration: 0.22)) { store.go(.fill); store.fill(chosen.id) }
                        }
                    }
                    // Linking, the next one that sets nothing off yet.
                    if let next = store.linking ? store.nextLoose : store.nextTied {
                        OwnButton(symbol: "arrow.right", title: ru ? "Следующая сфера" : "Next sphere", leads: true, help: next.name) { store.tied = next.id }
                    }
                } else if let next = store.nextLone {
                    OwnButton(symbol: "arrow.right", title: own.links.isEmpty ? (ru ? "Проставить связи" : "Mark links") : ru ? "Продолжить связи" : "Go on",
                              leads: true, help: next.name) { store.link(from: next.id) }
                }
                OwnButton(symbol: "checkmark", title: ru ? "Завершить настройку" : "Finish setting up", main: !drawing, leads: true,
                          help: ru ? "Связи и пункты можно дополнить потом: кнопка «Настроить»" : "Links and points can be added later, by “Set up”") {
                    withAnimation(.easeInOut(duration: 0.3)) { store.finishSetup() }
                }
            }
        }
    }
}

// MARK: - Set up

/// Over the finished mandala: back to the steps, the two columns beside it, and
/// whether the shares show or the links.
struct OwnReadyBar: View {
    @ObservedObject var model: SelfWorkModel
    @ObservedObject private var store = OwnMandalaStore.shared
    let width: CGFloat
    let ru: Bool
    @AppStorage(DefaultsKey.selfWorkOwnFlow) private var flowing = false
    @AppStorage(DefaultsKey.selfWorkOwnMode) private var mode = OwnMode.walk
    @AppStorage(DefaultsKey.selfWorkOwnBare) private var bare = false
    @State private var spheres = OwnFilter()
    private var flow: Bool { store.linking && flowing }

    var body: some View {
        let wide = width >= 900
        ZStack {
            HStack(spacing: 8) {
                buttons(wide)
                if !wide {
                    choice
                    if flow { looks(false).transition(.opacity); if mode == .walk { eye(false).transition(.opacity) } }
                }
                Spacer(minLength: 0)
                list
            }
            // Alone, it is closed at the right.
            .padding(.trailing, width >= 600 && model.alone ? OwnSize.button + 8 : 0)
            if wide {
                // The switch stays in the middle; the flow's looks come out at its right.
                choice.overlay(alignment: .trailing) {
                    HStack(spacing: 8) {
                        if flow {
                            looks(width >= 1100).transition(.opacity.combined(with: .offset(x: -8)))
                            if mode == .walk { eye(width >= 1100).transition(.opacity.combined(with: .offset(x: -8))) }
                        }
                    }
                        .frame(width: 0, alignment: .leading).offset(x: 8)
                }
            }
        }
        .animation(.easeOut(duration: 0.18), value: flow).animation(.easeOut(duration: 0.18), value: mode)
        .frame(width: width)
    }

    @ViewBuilder private func buttons(_ wide: Bool) -> some View {
        let steps = ru ? "Настроить: вернуться к шагам: пункты, сферы, связи" : "Set up: back to the steps: points, spheres, links"
        let columns = model.withSides ? (ru ? "Спрятать «Отпускаю» и «Выбираю»" : "Put Letting go and Choosing away") : ru ? "Показать «Отпускаю» слева и «Выбираю» справа" : "Show Letting go at the left and Choosing at the right"
        disc("slider.horizontal.3", on: false, help: steps, action: back)
        // Dark and light: what one lets go of, and what one chooses.
        disc("circle.lefthalf.filled", on: model.withSides, help: columns) { model.withSides.toggle(); store.sides = model.withSides }
        filter(wide)
    }

    /// A round button, lit while what it shows is there.
    private func disc(_ symbol: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(on ? 1 : 0.85))
                .frame(width: OwnSize.button, height: OwnSize.button)
                .background(Circle().fill(.white.opacity(on ? 0.16 : 0.08)))
                .overlay(Circle().strokeBorder(.white.opacity(on ? 0.3 : 0.14), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// What stands beside the picture, put away and back.
    private var list: some View {
        // The map has nothing beside it.
        let none = flow && mode == .map
        return disc("sidebar.right", on: !bare && !none, help: none ? (ru ? "В «Схеме» справа ничего нет" : "The map has nothing at the right") : bare ? (ru ? "Показать список справа" : "Show the list at the right") : ru ? "Скрыть список справа" : "Put the list at the right away") { store.told = nil; bare.toggle() }
            .disabled(none).opacity(none ? 0.4 : 1)
    }

    /// The tree before one, or from above; where there is little room, one round button.
    @ViewBuilder private func eye(_ named: Bool) -> some View {
        let up = ru ? "Смотреть на дерево сверху" : "Look at the tree from above", on = ru ? "Идти по дереву вперёд" : "Walk on along the tree"
        if named {
            OwnSwitch(parts: [.init(title: "3D", on: !store.above, help: on) { look(from: false) }, .init(title: ru ? "Сверху" : "From above", on: store.above, help: up) { look(from: true) }], plain: true)
        } else {
            disc(store.above ? "view.2d" : "view.3d", on: store.above, help: store.above ? on : up) { look(from: !store.above) }
        }
    }

    private func look(from above: Bool) { store.adding = nil; store.above = above }

    /// The looks of the flow, in a small menu.
    private func looks(_ named: Bool) -> some View {
        NotchMenuButton(title: ru ? "Вид потока" : "The flow's look",
                        items: OwnMode.allCases.map { one in NotchMenuItem(title: one.title(ru), checked: mode == one, symbol: one.symbol) { store.adding = nil; mode = one } },
                        cornerRadius: OwnSize.button / 2) {
            HStack(spacing: 6) {
                Image(systemName: mode.symbol).font(.system(size: 11.5, weight: .semibold))
                if named { Text(mode.title(ru)).font(.system(size: 12, weight: .medium)).lineLimit(1).fixedSize() }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, named ? 13 : 10).frame(height: OwnSize.button)
            .background(Capsule().fill(.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .fixedSize()
        .help(mode.help(ru))
    }

    /// Which spheres are looked at; white while it is not all of them.
    private func filter(_ wide: Bool) -> some View {
        let shown = store.shown, some = store.only != nil
        let title = !some ? (ru ? "Все сферы" : "All spheres") : shown.count == 1 ? shown[0].name : ru ? "\(shown.count) из \(store.mandala.spheres.count) сфер" : "\(shown.count) of \(store.mandala.spheres.count)"
        return Button { store.timing = nil; store.told = nil; spheres.popUp(ru: ru) } label: {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 11.5, weight: .semibold))
                if wide {
                    Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1).frame(maxWidth: width < 1060 ? (flow ? 80 : 120) : flow && width < 1400 ? (width < 1200 ? 90 : 120) : 170).fixedSize()
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55))
                }
            }
            .foregroundStyle(.white.opacity(some ? 1 : 0.9))
            .padding(.horizontal, wide ? 13 : 0).frame(width: wide ? nil : OwnSize.button, height: OwnSize.button)
            .background(Capsule().fill(.white.opacity(some ? 0.16 : 0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(some ? 0.3 : 0.14), lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(OwnFilterAnchor(menu: spheres))
        .help(some ? (ru ? "Показаны: " : "Shown: ") + shown.map(\.name).joined(separator: ", ") : ru ? "Показать только нужные сферы" : "Show only the spheres you want")
        .accessibilityLabel((ru ? "Сферы: " : "Spheres: ") + title)
    }

    private func back() { withAnimation(.easeInOut(duration: 0.25)) { store.resumeSetup() } }

    private var choice: some View {
        OwnSwitch(parts: [
            .init(title: ru ? "Сегменты" : "Segments", on: !store.linking, help: ru ? "Насколько прокачана каждая сфера" : "How much of every sphere is there") { store.linking = false },
            .init(title: ru ? "Ленты" : "Ribbons", on: store.linking && !flowing, help: ru ? "Связи: какая сфера что запускает, на том же колесе" : "Links: which sphere sets off which, on the same wheel") { links(false) },
            .init(title: ru ? "Поток" : "Flow", on: store.linking && flowing, help: ru ? "Сферы как умения: созвездие, дерево и схема" : "The spheres as skills: the constellation, the tree and the map") { links(true) }
        ])
    }

    private func links(_ flow: Bool) {
        store.adding = nil
        store.inside = false
        store.timing = nil
        store.told = nil
        flowing = flow
        store.linking = true
        if store.tied == nil { store.tied = store.front ?? store.firstTied }
    }
}
