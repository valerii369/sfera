// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import SwiftUI

// MARK: - What it tells

/// Where one is on the way to one of its points: how much of what is to be
/// there is there, and how much of the time to it has gone.
struct OwnGoal {
    let index: Int
    let letter: String
    /// Nothing, while no point is taken to it.
    let done: Double?
    let gone: Int, days: Int

    var left: Int { max(0, days - gone) }
    var time: Double { Double(gone) / Double(max(1, days)) }

    init?(_ own: OwnMandala, _ index: Int, _ programs: [SelfProgram], _ today: Date) {
        guard own.isReady, let way = own.way else { return nil }
        self.index = index
        letter = way.letter(index)
        done = own.reached(by: index, in: programs, today: today)
        days = max(1, OwnWay.days(way.date(0), way.date(index)))
        gone = min(days, max(0, OwnWay.days(way.date(0), today)))
    }

    /// The one chosen; at the start, the nearest one ahead.
    static func chosen(_ own: OwnMandala, _ aim: Int, _ programs: [SelfProgram], _ today: Date) -> OwnGoal? {
        guard let way = own.way else { return nil }
        return OwnGoal(own, aim > 0 ? min(aim, way.last) : way.near(today), programs, today)
    }

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded())) %" }

    func said(_ ru: Bool) -> String {
        let what = done.map { ru ? "готово \(Self.percent($0))" : "\(Self.percent($0)) is there" } ?? (ru ? "сюда ещё ничего не взято" : "nothing is taken to it yet")
        return ru ? "Цель \(letter): \(what). Времени прошло \(Self.percent(time)): \(gone) из \(days) дн., осталось \(left)"
            : "Point \(letter): \(what). \(Self.percent(time)) of the time has gone: \(gone) of \(days) days, \(left) left"
    }
}

/// Round the outside of a capsule from the middle of its top, clockwise.
private struct OwnRim: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.height / 2
        return Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.midY), radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            p.addArc(center: CGPoint(x: rect.minX + r, y: rect.midY), radius: r, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
            p.closeSubpath()
        }
    }
}

/// A point of the way as the levels 1 · 2 · 3 are, its rim as green as it is
/// reached; the one chosen may tell how much that is.
private struct OwnIslandStop: View {
    let letter: String
    let done: Double
    let on: Bool
    /// In words, for the one that opens.
    var tells: String?
    let size: CGFloat

    var body: some View {
        let full = done >= 1, green = SelfWorkStyle.green
        HStack(spacing: 5) {
            Text(letter).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(full && !on ? AnyShapeStyle(green) : AnyShapeStyle(.white.opacity(on ? 1 : 0.6)))
            if let tells { Text(tells).font(.system(size: size * 0.48, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(green).fixedSize() }
        }
        .padding(.horizontal, tells == nil ? 0 : 10)
        .frame(minWidth: size, minHeight: size, maxHeight: size)
        .background(Capsule().fill(full ? AnyShapeStyle(green.opacity(on ? 0.34 : 0.2)) : AnyShapeStyle(.white.opacity(on ? 0.2 : 0.06))))
        .overlay {
            ZStack {
                OwnRim().stroke(.white.opacity(on ? 0.3 : 0.16), lineWidth: 2)
                OwnRim().trim(from: 0, to: done).stroke(green, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .padding(1)
        }
        .contentShape(Capsule())
    }
}

private struct OwnIslandNumber: View {
    let text: String
    var green = false
    var body: some View {
        Text(text).font(.system(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
            .foregroundStyle(green ? AnyShapeStyle(SelfWorkStyle.green) : AnyShapeStyle(.white.opacity(0.75))).fixedSize()
    }
}

/// How much of the time has gone, beside how much is done, and the days: left,
/// or pressed, gone of all of them.
private struct OwnIslandTime: View {
    let goal: OwnGoal
    let ru: Bool
    @AppStorage(DefaultsKey.selfWorkOwnGone) private var gone = false

    var body: some View {
        Button { gone.toggle() } label: {
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    Image(systemName: "clock").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                    OwnIslandNumber(text: OwnGoal.percent(goal.time))
                }
                OwnIslandNumber(text: gone ? (ru ? "\(goal.gone) из \(goal.days) дн." : "\(goal.gone) of \(goal.days) d") : "\(goal.left) \(ru ? IdeaStore.ruPlural(goal.left, "день", "дня", "дней") : goal.left == 1 ? "day" : "days")")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(goal.said(ru) + (gone ? "" : ru ? ". Нажмите, чтобы видеть, сколько дней прошло" : ". Press to see how many days have gone"))
    }
}

private struct OwnIslandPinButton: View {
    let size: CGFloat
    let ru: Bool
    @AppStorage(DefaultsKey.selfWorkOwnPinned) private var pinned = false

    var body: some View {
        Button { pinned.toggle(); OwnIslandPin.shared.sync() } label: {
            Image(systemName: pinned ? "pin.fill" : "pin").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white.opacity(0.88))
                .frame(width: size, height: size).background(Circle().fill(.white.opacity(pinned ? 0.2 : 0.08))).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(pinned ? (ru ? "Открепить: рядом с островом цель больше не видна" : "Unpin: the point goes from beside the island")
              : ru ? "Закрепить: цель останется рядом с островом, когда аватар закрыт" : "Pin: the point stays beside the island once the avatar is closed")
        .accessibilityAddTraits(pinned ? .isSelected : [])
    }
}

// MARK: - In the island over the avatar

/// The points of the way, joined shortly; a press chooses one, as on the
/// page. While the avatar is being made, it says so.
struct OwnIslandWay: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    @ObservedObject private var programs = SelfStore.shared
    @AppStorage(DefaultsKey.selfWorkOwnBoth) private var both = false
    let size: CGFloat
    let ru: Bool
    /// About as wide as it comes, before it measures itself.
    static let width: CGFloat = 190

    var body: some View {
        let own = store.mandala
        if let way = own.way, let goal = OwnGoal.chosen(own, store.aim, programs.programs, programs.today) {
            HStack(spacing: 0) {
                ForEach(0..<way.count, id: \.self) { index in
                    let done = index == 0 ? 1 : own.reached(by: index, in: programs.programs, today: programs.today) ?? 0
                    if index > 0 {
                        // Green once the point before it is reached.
                        let past = index == 1 || (own.reached(by: index - 1, in: programs.programs, today: programs.today) ?? 0) >= 1
                        Capsule().fill(past ? SelfWorkStyle.green.opacity(0.8) : .white.opacity(0.18)).frame(width: 7, height: 1.6)
                    }
                    Button { if store.aim != index { store.press(stop: index) } } label: {
                        OwnIslandStop(letter: way.letter(index), done: done, on: store.aim == index, tells: !both && index == goal.index ? OwnGoal.percent(done) : nil, size: size)
                    }
                    .buttonStyle(.plain)
                    .help(index == 0 ? (ru ? "A: с чего всё началось и что уже есть" : "A: where it began, and what is there already") : OwnGoal(own, index, programs.programs, programs.today)?.said(ru) ?? "")
                }
                // The whole of the way stands at the right already.
                if both, goal.index < way.last {
                    HStack(spacing: 6) {
                        OwnIslandNumber(text: OwnGoal.percent(goal.done ?? 0), green: true)
                        OwnIslandTime(goal: goal, ru: ru)
                    }
                    .padding(.leading, 9)
                }
            }
            .animation(.easeInOut(duration: 0.22), value: store.aim)
            .animation(.easeInOut(duration: 0.22), value: both)
        } else {
            HStack(spacing: 7) {
                Image(systemName: EdgeDockItem.avatar.symbol).font(.system(size: 11.5, weight: .semibold))
                Text(ru ? "Настройка" : "Setting up").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.85)).padding(.leading, 6).frame(height: size)
        }
    }
}

/// At the right: the time to the point chosen, or the whole way; and the pin.
struct OwnIslandShare: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    @ObservedObject private var programs = SelfStore.shared
    @AppStorage(DefaultsKey.selfWorkOwnBoth) private var both = false
    let size: CGFloat
    let ru: Bool

    var body: some View {
        let own = store.mandala
        if let way = own.way, let goal = OwnGoal.chosen(own, store.aim, programs.programs, programs.today), let whole = OwnGoal(own, way.last, programs.programs, programs.today) {
            HStack(spacing: 8) {
                if both {
                    HStack(spacing: 6) {
                        Text(ru ? "Весь путь" : "All the way").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.7)).fixedSize()
                        OwnIslandNumber(text: OwnGoal.percent(whole.done ?? 0), green: true)
                        OwnIslandTime(goal: whole, ru: ru)
                    }
                    .padding(.horizontal, 10).frame(height: size).background(Capsule().fill(.white.opacity(0.1)))
                } else { OwnIslandTime(goal: goal, ru: ru) }
                OwnIslandPinButton(size: size, ru: ru)
            }
        } else {
            let steps = OwnStep.allCases.count, step = store.step.rawValue + 1
            Text(ru ? "шаг \(step) из \(steps)" : "step \(step) of \(steps)").font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.7)).fixedSize().padding(.trailing, 7)
        }
    }
}

// MARK: - Pinned beside the island

/// The point chosen, short, for when the avatar is closed.
struct OwnIslandPinned: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    @ObservedObject private var programs = SelfStore.shared
    @ObservedObject private var l10n = L10n.shared
    let height: CGFloat

    var body: some View {
        let ru = l10n.language == .ru, size = max(16, min(26, height - 8)), pad = (height - size) / 2
        if let goal = OwnGoal.chosen(store.mandala, store.aim, programs.programs, programs.today) {
            HStack(spacing: 7) {
                HStack(spacing: 7) {
                    OwnIslandStop(letter: goal.letter, done: goal.done ?? 0, on: true, size: size)
                    OwnIslandNumber(text: OwnGoal.percent(goal.done ?? 0), green: true)
                }
                .contentShape(Rectangle())
                .onTapGesture { SelfWorkService.shared.open(avatar: true) }
                .help(ru ? "Открыть аватар" : "Open the avatar")
                OwnIslandTime(goal: goal, ru: ru)
                OwnIslandPinButton(size: size, ru: ru)
            }
            .padding(.horizontal, pad).frame(height: height)
            .background(Capsule().fill(.black)).overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 0.75))
            .fixedSize().environment(\.colorScheme, .dark)
        }
    }
}

/// Keeps it beside the island on the island's own screen: not over it, for the
/// island is still to be opened and has its own to tell. It goes while the
/// island is open, and is not there in full screen.
final class OwnIslandPin {
    static let shared = OwnIslandPin()
    private var panel: NSPanel?
    private var timer: Timer?

    static var on: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.selfWorkOwnPinned) }

    func sync() {
        guard Self.on, !SelfWorkService.shared.isOpen else { hide(); return }
        SelfStore.shared.start()
        OwnMandalaStore.shared.start()
        guard panel == nil else { place(); return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        self.panel = panel
        place()
        // The island grows and moves by itself.
        let timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.place() }
        timer.tolerance = 0.4
        self.timer = timer
    }

    private func hide() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func place() {
        guard let panel else { return }
        let service = NotchService.shared, geometry = service.geometry, resting = geometry.restingSize(showsContent: false)
        guard let screen = NSScreen.screens.first(where: { $0.frame == geometry.screen }), SelfIslandControls.available(on: screen),
              !service.expanded, service.notice == nil, OwnMandalaStore.shared.mandala.isReady else { panel.orderOut(nil); return }
        if panel.contentView == nil || panel.contentView?.frame.height != resting.height || !(panel.contentView is NSHostingView<OwnIslandPinned>) {
            panel.contentView = NSHostingView(rootView: OwnIslandPinned(height: resting.height))
        }
        guard let size = panel.contentView?.fittingSize, size.width > 0 else { return }
        let width = max(resting.width, service.surfaceSize.width), top = geometry.floats ? geometry.floatingDrop : 0
        let target = CGRect(x: (screen.frame.midX + width / 2 + 8).rounded(), y: screen.frame.maxY - top - resting.height, width: size.width, height: resting.height)
        if panel.frame.integral != target.integral { panel.setFrame(target, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}
