// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine

/// Session state is intentionally memory-only: a settings restore or relaunch
/// must never resurrect a timer from a different day or another Mac.
final class NotchTimerService: ObservableObject {
    static let shared = NotchTimerService()
    @Published private(set) var session = NotchTimerSession()
    /// A task from the side panel this countdown runs for: its name shows
    /// in place of the timer's, and it is ticked off when the time is up.
    @Published private(set) var task: (id: UUID, title: String)?
    /// The breathing practice the task's countdown paces, shown in a ring.
    @Published private(set) var breath: TaskBreath?
    private let origin = ContinuousClock.now
    private var completionTask: Task<Void, Never>?
    /// Wakes for the last seconds of a countdown, which the companion watches.
    private var suspended = true
    private let alert = NotchTimerAlert()
    private init() {}

    var now: TimeInterval {
        let parts = origin.duration(to: .now).components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    func syncWithPreferences() {
        guard NotchTimerSupport.isEnabled() else { stop(); return }
        suspended = false
        finishIfDue()
        if session.completed { alert.start(enabled: NotchTimerSupport.isSoundEnabled()) }
        scheduleCompletion()
    }

    /// The timer's name, or the task's it runs for, kept short for the capsule.
    func label(_ language: AppLanguage) -> String {
        guard let task else { return FeatureStrings.notchActivities(language).phase(session.phase) }
        // A task's Pomodoro names its breaks; its focus carries the task's name.
        if session.mode == .pomodoro, session.phase != .focus {
            return FeatureStrings.notchActivities(language).phase(session.phase)
        }
        return task.title.count > 18 ? String(task.title.prefix(17)) + "…" : task.title
    }

    /// The phase a finished Pomodoro starts next, short beside its button;
    /// nil when there is nothing to start.
    func nextLabel(_ language: AppLanguage) -> String? {
        guard session.canStartNext else { return nil }
        if language == .ru, session.nextPhase != .focus { return "Перерыв" }
        return FeatureStrings.notchActivities(language).phase(session.nextPhase)
    }

    /// Starts a countdown for a task, in place of any timer running.
    /// A paced practice by rounds: its exact length in seconds.
    @discardableResult
    func startTask(id: UUID, title: String, seconds: Int, breath: TaskBreath) -> Bool {
        startTask(id: id, title: title, minutes: max(1, (seconds + 59) / 60), breath: breath, seconds: seconds)
    }

    @discardableResult
    func startTask(id: UUID, title: String, minutes: Int, breath: TaskBreath? = nil, seconds: Int? = nil) -> Bool {
        guard !suspended, NotchTimerSupport.isEnabled(), minutes > 0 else { return false }
        if session.hasSession { cancel() }
        task = (id, title)
        if let breath, breath.kind == .pomodoro {
            // The island's own Pomodoro, with the task's focus, break and rounds.
            self.breath = nil
            let base = NotchPomodoroConfiguration.load()
            start(mode: .pomodoro, minutes: breath.focus,
                  configuration: NotchPomodoroConfiguration(focusMinutes: breath.focus, shortBreakMinutes: breath.pause,
                                                            longBreakMinutes: base.longBreakMinutes,
                                                            longBreakInterval: base.longBreakInterval,
                                                            totalSessions: breath.rounds))
        } else {
            self.breath = breath?.kind == .timer ? nil : breath
            start(mode: .timer, minutes: minutes, seconds: seconds)
        }
        guard session.hasSession else { task = nil; self.breath = nil; return false }
        return true
    }

    /// Where the breathing round stands now, while a practice runs or rests paused.
    func breathMoment(_ ru: Bool) -> TaskBreathMoment? {
        guard let breath, session.isRunning || session.isPaused else { return nil }
        return breath.moment(elapsed: session.duration - session.reading(at: now), ru)
    }

    func start(mode: NotchTimerMode, minutes: Int, configuration: NotchPomodoroConfiguration? = nil, seconds: Int? = nil) {
        guard !suspended, NotchTimerSupport.isEnabled() else { return }
        guard !session.hasSession else { return }
        alert.stop()
        session.start(mode: mode, minutes: minutes, now: now, configuration: configuration ?? .load(), seconds: seconds)
        scheduleCompletion()
        NotchService.shared.preferTimerActivity()
    }

    func pauseOrResume() {
        guard !suspended, NotchTimerSupport.isEnabled() else { return }
        finishIfDue()
        if session.isRunning { session.pause(at: now) }
        else if session.isPaused { session.resume(at: now) }
        scheduleCompletion()
    }

    func startNext() {
        guard !suspended, NotchTimerSupport.isEnabled() else { return }
        guard session.canStartNext else { return }
        alert.stop()
        session.startNext(at: now)
        scheduleCompletion()
    }

    /// A finished timer, its alarm and its strip, put away from its notice.
    func dismissFinished() {
        guard session.completed else { return }
        cancel()
    }

    func cancel() {
        alert.stop()
        completionTask?.cancel(); completionTask = nil
        session.cancel()
        task = nil
        breath = nil
    }

    func suspend() {
        suspended = true
        alert.suspend()
        completionTask?.cancel(); completionTask = nil
    }

    func stop() { suspend(); cancel() }

    private func finishIfDue() {
        guard session.finishIfDue(at: now) else { return }
        alert.stop()
        // The large timer tells it where it stands, in the size it ran in: no
        // banner takes its place. Asked first, before the banner could cover it.
        let staysInPlace = NotchService.shared.showsLargeTimerNow
        let text = FeatureStrings.notchActivities(L10n.shared.language)
        // A Pomodoro task is done after its last focus, not each phase.
        if let task, session.mode != .pomodoro || session.cycleFinished { TaskStore.shared.finished(task.id) }
        if !staysInPlace {
            NotchService.shared.show(NotchNotice(event: .timer,
                title: session.cycleFinished ? text.pomodoroFinished : text.finished,
                detail: task?.title ?? text.phase(session.phase), symbol: "timer"))
        }
        alert.start(enabled: NotchTimerSupport.isSoundEnabled())
    }

    private func scheduleCompletion() {
        completionTask?.cancel(); completionTask = nil
        guard !suspended, let deadline = session.deadline else { return }
        let remaining = max(0, deadline - now)
        completionTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(remaining), clock: .continuous) }
            catch { return }
            guard let self, !Task.isCancelled, !self.suspended, NotchTimerSupport.isEnabled() else { return }
            self.completionTask = nil
            self.finishIfDue()
        }
    }

}
