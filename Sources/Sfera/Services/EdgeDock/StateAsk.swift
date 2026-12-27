// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// MARK: - Store

/// One's state through the day, 0…10 with the heart at 4, mark by mark.
final class StateStore: ObservableObject {
    static let shared = StateStore()

    @Published private(set) var log = StateLog()
    /// Drawn against: the day, and whether the last mark is still fresh.
    @Published private(set) var now = Date()

    private init() {
        if case .loaded(let saved) = SafeData.load([StateEntry].self, from: file) { log = StateLog(saved) }
    }

    private var file: URL? { DataFiles.folder?.appendingPathComponent("state.json") }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(log.entries) { SafeData.save(data, to: file) }
    }

    var current: StateEntry? { log.current(now) }
    /// Newest first.
    var today: [StateEntry] { log.on(now).reversed() }

    func set(_ level: Int) {
        now = Date()
        log.set(level, at: now, asked: StateAskService.shared.openSince)
        save()
        StateAskService.shared.marked(level)
    }

    func remove(_ id: UUID) {
        now = Date()
        log.remove(id)
        save()
    }

    func clearAll() {
        log = StateLog()
        save()
    }

    /// Called by the clock: a new day, or a mark grown old, redraws.
    func refresh() {
        let date = Date()
        if !Calendar.current.isDate(date, inSameDayAs: now) || log.current(date) != current { now = date }
    }
}

// MARK: - Asking

/// Asks how one is, as often and between the hours set: one card at the top
/// right, answered on itself. Never two at once; a new question takes the
/// unanswered one's place.
final class StateAskService {
    static let shared = StateAskService()

    private var timer: Timer?
    /// What the questions ran by at the last look: any change starts afresh.
    private var known: (on: Bool, schedule: StateSchedule)?
    private var card: StateAskModel?
    private var closeCard: (() -> Void)?
    private var closing: DispatchWorkItem?

    static let soundFallback = "own:Zen"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.stateAsk) }

    static var schedule: StateSchedule {
        let defaults = UserDefaults.standard, standard = StateSchedule.standard
        return StateSchedule(every: defaults.object(forKey: DefaultsKey.stateAskEvery) as? Int ?? standard.every,
                             from: defaults.object(forKey: DefaultsKey.stateAskFrom) as? Int ?? standard.from,
                             to: defaults.object(forKey: DefaultsKey.stateAskTo) as? Int ?? standard.to)
    }

    private static func date(_ key: String) -> Date? {
        let value = UserDefaults.standard.double(forKey: key)
        return value > 0 ? Date(timeIntervalSince1970: value) : nil
    }

    private static func set(_ key: String, _ date: Date?) {
        UserDefaults.standard.set(date?.timeIntervalSince1970 ?? 0, forKey: key)
    }

    private static var ask: StateAsk {
        StateAsk(since: date(DefaultsKey.stateAskSince), lastAsked: date(DefaultsKey.stateAskedLast),
                 snoozed: date(DefaultsKey.stateAskSnoozed))
    }

    /// When the next question comes; nil when they are off.
    static func next(_ now: Date = Date()) -> Date? {
        guard isOn else { return nil }
        return ask.next(now, schedule: schedule, lastMark: StateStore.shared.log.last(now)?.date)
    }

    func start() {
        guard timer == nil else { return }
        known = (Self.isOn, Self.schedule)
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Looks at the clock; called too as soon as the settings change.
    func check() {
        StateStore.shared.refresh()
        let now = Date(), on = Self.isOn, schedule = Self.schedule
        if let known, known.on != on || known.schedule != schedule {
            Self.set(DefaultsKey.stateAskSince, now)
            Self.set(DefaultsKey.stateAskSnoozed, nil)
            if !on, card?.sample == false { close() }
        }
        known = (on, schedule)
        guard on else { return }
        switch Self.ask.verdict(now, schedule: schedule, lastMark: StateStore.shared.log.last(now)?.date) {
        case .wait: break
        case .dropSnooze: Self.set(DefaultsKey.stateAskSnoozed, nil)
        case .skip(let moment): Self.set(DefaultsKey.stateAskedLast, moment)
        case .ask:
            // Nobody to answer behind the lock: it waits, still only one.
            guard !Self.locked, show(sample: false) else { return }
            asked(now)
        }
    }

    /// The question is on screen: noted, and heard.
    private func asked(_ now: Date) {
        Self.set(DefaultsKey.stateAskedLast, now)
        Self.set(DefaultsKey.stateAskSnoozed, nil)
        if UserDefaults.standard.object(forKey: DefaultsKey.stateAskSound) as? Bool ?? true, !EventAlertSounds.isPlaying {
            // A meeting's own melody, just begun, is never cut off.
            playSound()
        }
    }

    /// Locked, or another user's session is on screen.
    private static var locked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
            || !(session[kCGSessionOnConsoleKey as String] as? Bool ?? true)
    }

    /// When the question now open was shown.
    var openSince: Date? { card.flatMap { $0.sample ? nil : $0.asked } }

    /// The same, while it has no answer yet.
    var waitingSince: Date? { card?.picked == nil ? openSince : nil }

    func playSound() {
        EventAlertSounds.play(UserDefaults.standard.string(forKey: DefaultsKey.stateAskSoundName) ?? Self.soundFallback)
    }

    /// A sample card from Settings: tapping it marks nothing.
    func preview() {
        // A real question still open is its own sample, and is not taken away.
        if let card, !card.sample, card.picked == nil { return playSound() }
        if show(sample: true) { playSound() }
    }

    @discardableResult
    private func show(sample: Bool) -> Bool {
        close()
        let model = StateAskModel(sample: sample)
        var shown = false
        EventAlertService.shared.present(stay: 0, width: StateAskCard.width, group: EventAlertService.stateGroup) { [weak self] close in
            shown = true
            self?.closeCard = close
            return StateAskCard(model: model, pick: { self?.pick($0, on: model) },
                                later: { self?.later(model) },
                                hold: { self?.hold($0, model) },
                                close: { if self?.card === model { self?.close() } })
        }
        if shown { card = model }
        return shown
    }

    private func close() {
        closing?.cancel()
        closing = nil
        let close = closeCard
        closeCard = nil
        card = nil
        close?()
    }

    /// A card fading out still takes clicks for a moment; they count no more.
    private func pick(_ level: Int, on model: StateAskModel) {
        guard card === model else { return }
        if model.sample { marked(level) } else { StateStore.shared.set(level) }
    }

    /// While the sun is dragged the answered card does not go away.
    private func hold(_ on: Bool, _ model: StateAskModel) {
        guard card === model, let picked = model.picked else { return }
        if on { closing?.cancel() } else { marked(picked) }
    }

    private func later(_ model: StateAskModel) {
        guard card === model else { return }
        if !model.sample { Self.set(DefaultsKey.stateAskSnoozed, Date().addingTimeInterval(StateAsk.snooze)) }
        close()
    }

    /// Asked for by voice: the question at once, whatever the clock says.
    /// One still open stays; behind the lock there is none.
    func askNow() -> Bool {
        if let card, !card.sample, card.picked == nil { return true }
        guard !Self.locked, show(sample: false) else { return false }
        asked(Date())
        return true
    }

    /// The open question again in ten minutes, as its own button does.
    func putOff() -> Bool {
        guard let card, !card.sample, card.picked == nil else { return false }
        later(card)
        return true
    }

    /// Marked on the card or on the page: an open question shows the answer
    /// for a moment, still to be corrected, and goes.
    func marked(_ level: Int) {
        guard let card else { return }
        withAnimation(.easeOut(duration: 0.18)) { card.picked = level }
        closing?.cancel()
        let work = DispatchWorkItem { [weak self, weak card] in
            if let card, self?.card === card { self?.close() }
        }
        closing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }
}

final class StateAskModel: ObservableObject {
    @Published var picked: Int?
    let sample: Bool
    let asked = Date()
    init(sample: Bool, picked: Int? = nil) {
        self.sample = sample
        self.picked = picked
    }
}

/// «Как ваше состояние?»: the same scene, small; the sun or the fire dragged
/// to its place, or one tap on a number, is the answer.
struct StateAskCard: View {
    static let width: CGFloat = 248
    @ObservedObject var model: StateAskModel
    let pick: (Int) -> Void
    let later: () -> Void
    var hold: (Bool) -> Void = { _ in }
    let close: () -> Void
    var animate = true
    @State private var hovered: Int?
    @State private var drag: Double?
    @AppStorage(DefaultsKey.eventAlertRim) private var rim = 100.0
    @AppStorage(DefaultsKey.stateLook) private var look = StateLook.standard.rawValue

    private var ru: Bool { L10n.shared.language == .ru }
    private var shown: Int? { drag.map { Int($0.rounded()) } ?? hovered ?? model.picked }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(spacing: 11) {
            HStack(spacing: 4) {
                Text(ru ? "Как ваше состояние?" : "How is your state?").font(.system(size: 14, weight: .bold)).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(ru ? "Закрыть без ответа" : "Close without an answer")
            }
            StateScene(look: StateLook(rawValue: look) ?? .standard, level: model.picked, small: true, animate: animate, hovered: $hovered, drag: $drag,
                       selected: .constant(nil), pick: pick)
                .frame(height: 430)
            // One line always, so nothing jumps.
            Group {
                if let shown {
                    Text(StateScale.name(shown, ru)).font(.system(size: 17, weight: .semibold)).foregroundStyle(StateStyle.color(shown))
                } else {
                    Text(model.sample ? (ru ? "Пример: ничего не запишется" : "A sample: nothing is kept")
                                      : (ru ? "Потяните или нажмите цифру" : "Drag it or click a number"))
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .lineLimit(1).frame(height: 22)
            Button(action: later) {
                Text(ru ? "Через 10 минут" : "In 10 minutes").font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity).frame(height: 28)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .onChange(of: drag == nil) { _, free in hold(!free) }
        .padding(14)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.white)
        .background { AlertCardBackground(shape: shape) }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1).allowsHitTesting(false))
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
    }
}
