// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// The island's timer for Jarvis: a countdown, the stopwatch, Pomodoro and
/// the two breathing practices (triangle, practice with breaks), started,
/// paused and stopped as with the island's own buttons, and their settings
/// read and set where the island keeps them.
extension JarvisBridge {
    private static func timerReady() -> String? {
        NotchTimerSupport.isEnabled() ? nil : "the timer is off in Sfera Guro"
    }

    /// The island's saved breathing practice of this kind.
    private static func savedBreath(_ kind: TaskKind) -> TaskBreath {
        let key = kind == .triangle ? DefaultsKey.notchBreathTriangle : DefaultsKey.notchBreathInterval
        if let data = UserDefaults.standard.string(forKey: key)?.data(using: .utf8),
           let saved = try? JSONDecoder().decode(TaskBreath.self, from: data), saved.kind == kind { return saved }
        return TaskBreath(kind: kind)
    }

    private static func saveBreath(_ value: TaskBreath) {
        let key = value.kind == .triangle ? DefaultsKey.notchBreathTriangle : DefaultsKey.notchBreathInterval
        guard let data = try? JSONEncoder().encode(value), let raw = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(raw, forKey: key)
    }

    private static var savedTimerMinutes: Int {
        NotchTimerSupport.timerMinutes(UserDefaults.standard.object(forKey: DefaultsKey.notchTimerMinutes) as? Int ?? 15)
    }

    private static var savedBreathMinutes: Int {
        NotchTimerSupport.timerMinutes(UserDefaults.standard.object(forKey: DefaultsKey.notchBreathMinutes) as? Int ?? 5)
    }

    // MARK: Status

    static func timerStatus() -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        let service = NotchTimerService.shared
        let session = service.session
        let ru = L10n.shared.language == .ru
        let state = session.isRunning ? "running" : session.isPaused ? "paused" : session.completed ? "finished" : "idle"
        var reply: [String: Any] = ["state": state]
        guard session.hasSession else { return .success(reply) }
        let kind = service.breath?.kind.rawValue ?? session.mode.rawValue
        reply["mode"] = kind
        reply["phase"] = session.phase.rawValue
        reply["seconds"] = Int(session.reading(at: service.now).rounded())
        reply["countsUp"] = session.countsUp
        if !session.countsUp { reply["duration"] = Int(session.duration) }
        if let task = service.task { reply["title"] = task.title }
        if session.mode == .pomodoro {
            reply["session"] = session.sessionNumber
            reply["sessions"] = session.configuration.totalSessions
            reply["canStartNext"] = session.canStartNext
        }
        if let moment = service.breathMoment(ru) { reply["breath"] = ["now": moment.word, "secondsLeft": moment.left] }
        return .success(reply)
    }

    // MARK: Start, pause, stop

    /// `mode=` timer (default), stopwatch, pomodoro, triangle or interval,
    /// with the island's saved settings; `minutes=` for a countdown or a
    /// practice set by minutes. A finished timer is cleared first; one
    /// running or paused is not replaced.
    static func timerStart(_ query: [String: String]) -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        let service = NotchTimerService.shared
        guard let mode = NotchTimerMode(rawValue: (query["mode"] ?? "timer").lowercased()) else {
            return .failure("mode= must be one of \(NotchTimerMode.allCases.map(\.rawValue).joined(separator: ", "))")
        }
        var minutes: Int?
        if let raw = query["minutes"], !raw.isEmpty {
            guard let value = Int(raw), (1...180).contains(value) else { return .failure("minutes= must be 1…180") }
            minutes = value
        }
        if service.session.isRunning || service.session.isPaused {
            return .failure("a timer is already on: stop it first (timer/stop)")
        }
        if service.session.completed { service.cancel() }
        UserDefaults.standard.set(mode.rawValue, forKey: DefaultsKey.notchTimerMode)
        if let kind = mode.breathKind {
            let value = savedBreath(kind)
            let title = kind.title(L10n.shared.language == .ru)
            if minutes == nil, let seconds = value.cycleSeconds {
                service.startTask(id: UUID(), title: title, seconds: seconds, breath: value)
            } else {
                service.startTask(id: UUID(), title: title, minutes: minutes ?? savedBreathMinutes, breath: value)
            }
        } else {
            service.start(mode: mode, minutes: minutes ?? savedTimerMinutes)
        }
        guard service.session.hasSession else { return .failure("the timer did not start") }
        return timerStatus()
    }

    static func timerPause(resume: Bool) -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        let service = NotchTimerService.shared
        if resume {
            guard service.session.isPaused else { return .failure("the timer is not paused") }
        } else {
            guard service.session.isRunning else { return .failure("the timer is not running") }
        }
        service.pauseOrResume()
        return timerStatus()
    }

    /// Ends the timer as its ✕ does; a stopwatch answers its last reading.
    static func timerStop() -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        let service = NotchTimerService.shared
        guard service.session.hasSession else { return .failure("no timer is on") }
        let last = Int(service.session.reading(at: service.now).rounded())
        let mode = service.breath?.kind.rawValue ?? service.session.mode.rawValue
        service.cancel()
        return .success(["stopped": true, "mode": mode, "seconds": last])
    }

    /// Pomodoro: the next phase, as the button after a phase ends.
    static func timerNext() -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        let service = NotchTimerService.shared
        guard service.session.canStartNext else { return .failure("no next Pomodoro phase to start now") }
        service.startNext()
        return timerStatus()
    }

    // MARK: Settings

    private static func timerSettingsJSON() -> [String: Any] {
        let pomodoro = NotchPomodoroConfiguration.load()
        let triangle = savedBreath(.triangle)
        let interval = savedBreath(.interval)
        var triangleJSON: [String: Any] = ["inhale": triangle.inhale, "hold": triangle.hold, "exhale": triangle.exhale]
        if triangle.cycleSeconds != nil, let cycles = triangle.cycles { triangleJSON["cycles"] = cycles }
        var intervalJSON: [String: Any] = ["work": interval.work, "rest": interval.rest]
        if interval.cycleSeconds != nil, let cycles = interval.cycles { intervalJSON["cycles"] = cycles }
        return [
            "timerMinutes": savedTimerMinutes,
            "breathMinutes": savedBreathMinutes,
            "pomodoro": ["focus": pomodoro.focusMinutes, "shortBreak": pomodoro.shortBreakMinutes,
                         "longBreak": pomodoro.longBreakMinutes, "longBreakEvery": pomodoro.longBreakInterval,
                         "sessions": pomodoro.totalSessions],
            "triangle": triangleJSON,
            "interval": intervalJSON
        ]
    }

    static func timerSettings() -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        return .success(timerSettingsJSON())
    }

    /// Sets any of the island's timer settings, all checked before any is
    /// written: timerMinutes, breathMinutes (1…180); focus (1…180),
    /// shortBreak, longBreak (1…60), longBreakEvery, sessions (1…24);
    /// inhale, exhale (1…60), hold (0…180), triangleCycles; work (15…1800 s),
    /// rest (5…600 s), intervalCycles (cycles 1…50, 0 to go by minutes).
    static func timerConfigure(_ query: [String: String]) -> Outcome {
        if let problem = timerReady() { return .failure(problem) }
        let ranges: [String: ClosedRange<Int>] = [
            "timerminutes": 1...180, "breathminutes": 1...180,
            "focus": NotchPomodoroConfiguration.focusRange, "shortbreak": NotchPomodoroConfiguration.breakRange,
            "longbreak": NotchPomodoroConfiguration.breakRange, "longbreakevery": NotchPomodoroConfiguration.sessionRange,
            "sessions": NotchPomodoroConfiguration.sessionRange,
            "inhale": 1...60, "hold": 0...180, "exhale": 1...60, "trianglecycles": 0...50,
            "work": 15...1800, "rest": 5...600, "intervalcycles": 0...50
        ]
        var values: [String: Int] = [:]
        for (key, range) in ranges {
            guard let raw = query[key], !raw.isEmpty else { continue }
            guard let value = Int(raw), range.contains(value) else {
                return .failure("\(key)= must be \(range.lowerBound)…\(range.upperBound)")
            }
            values[key] = value
        }
        guard !values.isEmpty else { return .failure("nothing to set: give one of \(ranges.keys.sorted().joined(separator: ", "))") }
        let defaults = UserDefaults.standard
        let keys: [String: String] = [
            "timerminutes": DefaultsKey.notchTimerMinutes, "breathminutes": DefaultsKey.notchBreathMinutes,
            "focus": DefaultsKey.notchPomodoroFocusMinutes, "shortbreak": DefaultsKey.notchPomodoroShortBreakMinutes,
            "longbreak": DefaultsKey.notchPomodoroLongBreakMinutes,
            "longbreakevery": DefaultsKey.notchPomodoroLongBreakInterval, "sessions": DefaultsKey.notchPomodoroTotalSessions
        ]
        for (key, value) in values { if let name = keys[key] { defaults.set(value, forKey: name) } }
        if values.keys.contains(where: { ["inhale", "hold", "exhale", "trianglecycles"].contains($0) }) {
            var triangle = savedBreath(.triangle)
            if let value = values["inhale"] { triangle.inhale = value }
            if let value = values["hold"] { triangle.hold = value }
            if let value = values["exhale"] { triangle.exhale = value }
            if let value = values["trianglecycles"] { triangle.cycles = value == 0 ? nil : min(value, triangle.maxCycles) }
            saveBreath(triangle)
        }
        if values.keys.contains(where: { ["work", "rest", "intervalcycles"].contains($0) }) {
            var interval = savedBreath(.interval)
            if let value = values["work"] { interval.work = value }
            if let value = values["rest"] { interval.rest = value }
            if let value = values["intervalcycles"] { interval.cycles = value == 0 ? nil : min(value, interval.maxCycles) }
            saveBreath(interval)
        }
        return .success(timerSettingsJSON())
    }
}
