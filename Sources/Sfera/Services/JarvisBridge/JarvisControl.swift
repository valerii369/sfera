// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import Foundation

/// Starts and stops Jarvis itself, the voice assistant that listens all the
/// time, so it can sleep when it is not wanted, by hand or on a schedule.
///
/// Jarvis lives in its own folder and owns its own lifecycle: Sfera only
/// runs its control script, `jarvisctl.py start|stop|status`, which answers
/// with one line of JSON. A schedule acts when its time comes, and catches up
/// on a time it missed while the Mac slept or Sfera was closed; a start
/// or stop by hand holds until the next scheduled time.
final class JarvisControl: ObservableObject {
    static let shared = JarvisControl()

    enum State: Equatable { case unknown, running, stopped }

    @Published private(set) var state: State = .unknown
    @Published private(set) var busy = false
    @Published private(set) var problem: String?

    private var timer: Timer?
    private var started = false
    private let queue = DispatchQueue(label: "sfera.jarvis-control")

    private init() {}

    // MARK: Folder

    static let defaultFolder = (NSHomeDirectory() as NSString).appendingPathComponent("Desktop/Projects/JARVIS 2")

    static var folder: URL {
        let path = UserDefaults.standard.string(forKey: DefaultsKey.jarvisFolder) ?? ""
        return URL(fileURLWithPath: path.isEmpty ? defaultFolder : path, isDirectory: true)
    }

    /// Jarvis is a program of its own that few people have. Without it the
    /// island's page, the settings page and the commands other programs may
    /// send all start switched off; a choice made in Settings still wins.
    static let isHere = FileManager.default.fileExists(atPath: script.path)

    static func registerAbsence() {
        guard !isHere else { return }
        UserDefaults.standard.register(defaults: [
            DefaultsKey.jarvisBridgeEnabled: false,
            DefaultsKey.jarvisGlowOn: false,
        ])
    }

    private static var python: URL { folder.appendingPathComponent(".venv/bin/python") }
    private static var script: URL { folder.appendingPathComponent("jarvisctl.py") }

    /// Why Jarvis cannot be run from here, or nil when it can.
    static var missing: String? {
        let ru = L10n.shared.language == .ru
        let manager = FileManager.default
        guard manager.fileExists(atPath: folder.path) else { return ru ? "Папка Джарвиса не найдена" : "Jarvis's folder is not there" }
        guard manager.isExecutableFile(atPath: python.path) else { return ru ? "В папке нет .venv/bin/python" : "No .venv/bin/python in the folder" }
        guard manager.fileExists(atPath: script.path) else { return ru ? "В папке нет jarvisctl.py" : "No jarvisctl.py in the folder" }
        return nil
    }

    // MARK: Commands

    func start(_ done: ((Bool) -> Void)? = nil) { run("start", done) }
    func stop(_ done: ((Bool) -> Void)? = nil) { run("stop", done) }
    func refresh(_ done: ((Bool) -> Void)? = nil) { run("status", done) }

    private func run(_ command: String, _ done: ((Bool) -> Void)?) {
        if let missing = Self.missing {
            problem = missing
            state = .unknown
            done?(false)
            return
        }
        if command != "status" { busy = true }
        queue.async {
            let result = Self.call(command)
            DispatchQueue.main.async {
                if command != "status" { self.busy = false }
                switch result {
                case .success(let running):
                    self.state = running ? .running : .stopped
                    self.problem = nil
                    done?(true)
                case .failure(let message):
                    if command != "status" || self.state == .unknown { self.problem = message }
                    done?(false)
                }
            }
        }
    }

    private enum CallResult { case success(Bool), failure(String) }

    /// Runs the script and reads `running` from its JSON line. Up to 25
    /// seconds: a stop waits for Jarvis to let go of the microphone.
    private static func call(_ command: String) -> CallResult {
        let process = Process()
        process.executableURL = python
        process.arguments = ["-I", script.path, command]
        process.currentDirectoryURL = folder
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return .failure(error.localizedDescription) }
        let deadline = Date().addingTimeInterval(25)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if process.isRunning {
            process.terminate()
            return .failure(L10n.shared.language == .ru ? "Джарвис не ответил за 25 с" : "Jarvis did not answer in 25 s")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let line = String(decoding: data, as: UTF8.self)
            .split(whereSeparator: \.isNewline).last.map(String.init) ?? ""
        if let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
           let running = json["running"] as? Bool {
            if process.terminationStatus != 0, let error = json["error"] as? String { return .failure(error) }
            return .success(running)
        }
        let said = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return .failure(said.isEmpty ? "jarvisctl.py \(command): code \(process.terminationStatus)" : String(said.suffix(200)))
    }

    // MARK: Schedule

    static var scheduleOn: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.jarvisScheduleOn) }
    /// Minutes after midnight.
    static var wakeMinute: Int { UserDefaults.standard.integer(forKey: DefaultsKey.jarvisWakeMinute) }
    static var sleepMinute: Int { UserDefaults.standard.integer(forKey: DefaultsKey.jarvisSleepMinute) }

    /// Whether the schedule wants Jarvis awake at `date`. A sleep time before
    /// the wake time means the night falls across midnight.
    static func awake(at date: Date, wake: Int, sleep: Int, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if wake == sleep { return true }
        return wake < sleep ? (now >= wake && now < sleep) : (now >= wake || now < sleep)
    }

    func startSchedule() {
        guard !started else { return }
        started = true
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in self?.tick() }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.scheduleChanged() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.tick() }
    }

    private var lastSettings: String?

    /// A schedule changed by hand starts from where it stands: the current
    /// phase is taken as already acted on, so turning it on never jolts Jarvis.
    private func scheduleChanged() {
        let settings = "\(Self.scheduleOn) \(Self.wakeMinute) \(Self.sleepMinute)"
        guard settings != lastSettings else { return }
        let first = lastSettings == nil
        lastSettings = settings
        guard !first, Self.scheduleOn else { return }
        UserDefaults.standard.set(phase(at: Date()), forKey: DefaultsKey.jarvisSchedulePhase)
    }

    private func phase(at date: Date) -> String {
        Self.awake(at: date, wake: Self.wakeMinute, sleep: Self.sleepMinute) ? "awake" : "asleep"
    }

    /// Acts once per change of phase, whenever it is noticed.
    private func tick() {
        if lastSettings == nil { lastSettings = "\(Self.scheduleOn) \(Self.wakeMinute) \(Self.sleepMinute)" }
        guard Self.scheduleOn, !busy else { return }
        let now = phase(at: Date())
        let defaults = UserDefaults.standard
        let last = defaults.string(forKey: DefaultsKey.jarvisSchedulePhase)
        guard last != now else { return }
        defaults.set(now, forKey: DefaultsKey.jarvisSchedulePhase)
        // The first look after the schedule appears only notes the phase.
        guard last != nil else { return }
        if now == "awake" { start() } else { stop() }
    }
}
