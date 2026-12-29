// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import EventKit
import os

/// The way in for the Jarvis voice assistant: `sfera://jarvis/<group>/<action>?…`.
///
/// Only the commands listed in `Command` exist; anything else is refused and
/// logged. No command takes a path, a script or code: an app is named by its
/// name or bundle id and matched against the mixer's own list, a page by one
/// of a fixed set of names. Every command but `ping` has to bring the secret
/// from the bridge's folder (`JarvisBridgeSecret`), which a web page that
/// opens such a link cannot know.
///
/// A command with `reply=<id>` writes its answer, one JSON object, to
/// `~/Library/Application Support/Sfera/bridge/replies/<id>.json`, owner
/// only. Every command, accepted or refused, is one line in
/// `~/Library/Application Support/Sfera/bridge/log.txt`. Settings →
/// Advanced turns the bridge off; while off nothing runs: the log line and,
/// when asked for, an answer saying so are all that is written.
enum JarvisBridge {
    static let host = "jarvis"
    private static let log = Logger(subsystem: "local.valerii.sfera", category: "JarvisBridge")
    private static let work = DispatchQueue(label: "local.valerii.sfera.jarvis-bridge", qos: .userInitiated)

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.jarvisBridgeEnabled) as? Bool ?? true
    }

    static var folder: URL? { DataFiles.folder?.appendingPathComponent("bridge", isDirectory: true) }
    static var repliesFolder: URL? { folder?.appendingPathComponent("replies", isDirectory: true) }
    static var logFile: URL? { folder?.appendingPathComponent("log.txt") }

    /// At launch, so the secret is there before the first command.
    static func prepare() {
        AIAccess.settle(in: folder)
        guard isEnabled, let folder else { return }
        _ = JarvisBridgeSecret.current(in: folder)
    }

    // MARK: Entry

    /// Whether the URL is the bridge's at all; others are left to their owners.
    static func handles(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "sfera" && url.host?.lowercased() == host
    }

    /// Main thread: the app's own surfaces are touched from here.
    static func handle(_ url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        let name = parts.joined(separator: "/")
        let query = parseQuery(URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
        let reply = query["reply"].flatMap(validReplyID)
        if query["reply"] != nil, reply == nil {
            record(name, query, outcome: "refused: bad reply id")
            return
        }
        // A neural network has a secret and a list of its own, and a line in
        // the log that says so.
        if AIAccess.accepts(query[JarvisBridgeSecret.parameter], in: folder) {
            let line = "ai:" + name
            guard let command = Command(rawValue: name), command != .ping else {
                record(line, query, outcome: "refused: unknown command")
                answer(reply, command: name, .failure("unknown command"))
                return
            }
            if let refusal = AIAccess.refusal(name, open: AIAccess.open()) {
                record(line, query, outcome: "refused: \(refusal)")
                answer(reply, command: name, .failure(refusal))
                return
            }
            perform(command, query, as: line, reply: reply)
            return
        }
        guard isEnabled else {
            record(name, query, outcome: "refused: bridge off")
            answer(reply, command: name, .failure("the bridge is off in Sfera Guro settings"))
            return
        }
        guard let command = Command(rawValue: name) else {
            record(name, query, outcome: "refused: unknown command")
            answer(reply, command: name, .failure("unknown command"))
            return
        }
        // `ping` says only that the app is here, and only into the reply file.
        guard command == .ping || JarvisBridgeSecret.accepts(query[JarvisBridgeSecret.parameter], in: folder) else {
            record(name, query, outcome: "refused: \(JarvisBridgeSecret.refusal)")
            answer(reply, command: name, .failure(JarvisBridgeSecret.refusal))
            return
        }
        perform(command, query, as: name, reply: reply)
    }

    private static func perform(_ command: Command, _ query: [String: String], as line: String, reply: String?) {
        run(command, query) { result in
            switch result {
            case .success: record(line, query, outcome: "ok")
            case .failure(let message): record(line, query, outcome: "error: \(message)")
            }
            answer(reply, command: command.rawValue, result)
        }
    }

    /// Form encoding, as Python's `urlencode` and browsers write it: `+` is
    /// a space, `%2B` a plus. The last of a repeated name wins.
    static func parseQuery(_ raw: String?) -> [String: String] {
        var query: [String: String] = [:]
        for pair in (raw ?? "").split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            func decode(_ text: Substring) -> String {
                let spaced = text.replacingOccurrences(of: "+", with: " ")
                return spaced.removingPercentEncoding ?? spaced
            }
            let name = decode(parts[0]).lowercased()
            guard !name.isEmpty else { continue }
            query[name] = parts.count > 1 ? decode(parts[1]) : ""
        }
        return query
    }

    // MARK: Commands

    enum Command: String, CaseIterable {
        case ping = "ping"
        case volumeList = "volume/list"
        case volumeGet = "volume/get"
        case volumeSet = "volume/set"
        case volumeMute = "volume/mute"
        case volumeUnmute = "volume/unmute"
        case playerStatus = "player/status"
        case playerPlay = "player/play"
        case playerPause = "player/pause"
        case playerToggle = "player/toggle"
        case playerNext = "player/next"
        case playerPrevious = "player/previous"
        case playerRestart = "player/restart"
        case tasksList = "tasks/list"
        case tasksAdd = "tasks/add"
        case tasksDone = "tasks/done"
        case tasksUndone = "tasks/undone"
        case tasksDelete = "tasks/delete"
        case tasksUpdate = "tasks/update"
        case tasksSchedule = "tasks/schedule"
        case tasksSubtask = "tasks/subtask"
        case ideasList = "ideas/list"
        case ideasAdd = "ideas/add"
        case ideasDelete = "ideas/delete"
        case ideasSend = "ideas/send"
        case ideasUpdate = "ideas/update"
        case calendarEvents = "calendar/events"
        case calendarAdd = "calendar/add"
        case calendarUpdate = "calendar/update"
        case calendarDelete = "calendar/delete"
        case calendarCalendars = "calendar/calendars"
        case waterStatus = "water/status"
        case waterAdd = "water/add"
        case waterUndo = "water/undo"
        case awakeStatus = "awake/status"
        case awakeOn = "awake/on"
        case awakeOff = "awake/off"
        case awakeLid = "awake/lid"
        case projectsList = "projects/list"
        case projectsGet = "projects/get"
        case scratchpadRead = "scratchpad/read"
        case scratchpadAdd = "scratchpad/add"
        case projectsOpen = "projects/open"
        case projectsStep = "projects/step"
        case projectsCreate = "projects/create"
        case projectsPoint = "projects/point"
        case paymentsAdd = "payments/add"
        case paymentsToday = "payments/today"
        case paymentsDelete = "payments/delete"
        case paymentsSummary = "payments/summary"
        case financeStatus = "finance/status"
        case financeList = "finance/list"
        case financeSpend = "finance/spend"
        case financeMove = "finance/move"
        case financeDelete = "finance/delete"
        case selfworkList = "selfwork/list"
        case selfworkDone = "selfwork/done"
        case avatarStatus = "avatar/status"
        case avatarPoints = "avatar/points"
        case avatarShow = "avatar/show"
        case avatarClose = "avatar/close"
        case dashboardStatus = "dashboard/status"
        case dashboardBack = "dashboard/back"
        case dashboardClose = "dashboard/close"
        case stateStatus = "state/status"
        case stateSet = "state/set"
        case stateHistory = "state/history"
        case stateDelete = "state/delete"
        case stateAsk = "state/ask"
        case stateOpen = "state/open"
        case recorderStatus = "recorder/status"
        case recorderStart = "recorder/start"
        case recorderStop = "recorder/stop"
        case stickersList = "stickers/list"
        case stickersAdd = "stickers/add"
        case stickersDelete = "stickers/delete"
        case stickersUpdate = "stickers/update"
        case islandSay = "island/say"
        case islandAsk = "island/ask"
        case islandInbox = "island/inbox"
        case islandCancel = "island/cancel"
        case islandOpen = "island/open"
        case panelOpen = "panel/open"
        case settingsOpen = "settings/open"
        case timerStatus = "timer/status"
        case timerStart = "timer/start"
        case timerPause = "timer/pause"
        case timerResume = "timer/resume"
        case timerStop = "timer/stop"
        case timerNext = "timer/next"
        case timerSettings = "timer/settings"
        case timerConfigure = "timer/configure"
        case settingsGet = "settings/get"
        case settingsSet = "settings/set"
        case spheresRead = "spheres/read"
        case spheresPoints = "spheres/points"
        case spheresAdd = "spheres/add"
        case spheresSort = "spheres/sort"
        case spheresGather = "spheres/gather"
        case aiAccess = "ai/access"
    }

    struct BridgeError: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    enum Outcome {
        case success(Any)
        case failure(String)
    }

    private static func run(_ command: Command, _ query: [String: String], done: @escaping (Outcome) -> Void) {
        switch command {
        case .ping:
            done(.success(["app": "Sfera Guro",
                           "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                           "commands": Command.allCases.map(\.rawValue)]))
        case .volumeList: done(volumeList())
        case .volumeGet: done(withApp(query) { .success(describe($0)) })
        case .volumeSet: done(volumeSet(query))
        case .volumeMute: done(withApp(query) { app in
            if app.volume > 0.001 { AppVolumeMixer.shared.toggleMute(app) }
            return .success(describeLater(app))
        })
        case .volumeUnmute: done(withApp(query) { app in
            if app.volume <= 0.001 { AppVolumeMixer.shared.toggleMute(app) }
            return .success(describeLater(app))
        })
        case .playerStatus:
            work.async { let result = playerStatus(); DispatchQueue.main.async { done(result) } }
        case .playerPlay, .playerPause, .playerToggle, .playerNext, .playerPrevious, .playerRestart:
            let mode = String(command.rawValue.dropFirst("player/".count))
            work.async { let result = playerCommand(mode); DispatchQueue.main.async { done(result) } }
        case .tasksList: done(tasksList(query))
        case .tasksAdd: done(tasksAdd(query))
        case .tasksDone: done(tasksMark(query, done: true))
        case .tasksUndone: done(tasksMark(query, done: false))
        case .tasksDelete: done(tasksDelete(query))
        case .tasksUpdate: done(tasksUpdate(query))
        case .tasksSchedule: done(tasksSchedule(query))
        case .tasksSubtask: done(tasksSubtask(query))
        case .ideasSend: done(ideasSend(query))
        case .ideasUpdate: done(ideasUpdate(query))
        case .projectsStep: done(projectsStep(query))
        case .projectsCreate: done(projectsCreate(query))
        case .projectsPoint: done(projectsPoint(query))
        case .paymentsAdd: done(paymentsAdd(query))
        case .paymentsToday: done(paymentsDay(query))
        case .paymentsDelete: done(paymentsDelete(query))
        case .paymentsSummary: done(paymentsSummary(query))
        case .financeStatus: done(financeStatus(query))
        case .financeList: done(financeList(query))
        case .financeSpend: done(financeSpend(query))
        case .financeMove: done(financeMove(query))
        case .financeDelete: done(financeDelete(query))
        case .ideasList: done(.success(IdeaStore.shared.ordered.map(ideaJSON)))
        case .ideasAdd: done(ideasAdd(query))
        case .ideasDelete: done(ideasDelete(query))
        // Written on the main queue, beside the event page that writes the same events.
        case .calendarAdd: done(calendarAdd(query))
        case .calendarUpdate: done(calendarUpdate(query))
        case .calendarDelete: done(calendarDelete(query))
        case .calendarCalendars: done(calendarList())
        // On the main queue too: the event page writes and resets the same store there.
        case .calendarEvents: done(calendarEvents(query))
        case .waterStatus: done(waterStatus())
        case .waterAdd: done(waterAdd(query))
        case .waterUndo: done(waterUndo(query))
        case .awakeStatus: done(awakeStatus())
        case .awakeOn: done(awakeOn(query))
        case .awakeOff: done(awakeOff())
        case .awakeLid: done(awakeLid(query))
        case .projectsList: done(projectsList(query))
        case .projectsGet: done(projectsGet(query))
        case .scratchpadRead: done(scratchpadRead())
        case .scratchpadAdd: done(scratchpadAdd(query))
        case .projectsOpen: done(projectsOpen(query))
        case .selfworkList: done(selfworkList())
        case .selfworkDone: done(selfworkDone(query))
        case .avatarStatus: done(avatarStatus())
        case .avatarPoints: done(avatarPoints(query))
        case .avatarShow: avatarShow(query, done: done)
        case .avatarClose: done(avatarClose())
        case .dashboardStatus: done(dashboardStatus())
        case .dashboardBack: done(dashboardBack())
        case .dashboardClose: done(dashboardClose())
        case .stateStatus: done(stateStatus())
        case .stateSet: done(stateSet(query))
        case .stateHistory: done(stateHistory(query))
        case .stateDelete: done(stateDelete(query))
        case .stateAsk: done(stateAsk(query))
        case .stateOpen: done(stateOpen(query))
        case .recorderStatus: done(recorderStatus())
        case .recorderStart: done(recorderStart())
        case .recorderStop: done(recorderStop())
        case .stickersList: done(.success(StickerStore.shared.stickers.map(stickerJSON)))
        case .stickersAdd: done(stickersAdd(query))
        case .stickersDelete: done(stickersDelete(query))
        case .stickersUpdate: done(stickersUpdate(query))
        case .islandSay: done(islandSay(query))
        case .islandAsk: done(islandAsk(query))
        case .islandInbox: done(.success(["items": JarvisIsland.shared.take()]))
        case .islandCancel:
            JarvisIsland.shared.dismissQuestion()
            done(.success(["cancelled": true]))
        case .islandOpen: done(islandOpen())
        case .panelOpen where query["page"]?.lowercased() == "dashboard": dashboardOpen(query, done: done)
        case .panelOpen: done(panelOpen(query))
        case .settingsOpen: done(settingsOpen(query))
        case .timerStatus: done(timerStatus())
        case .timerStart: done(timerStart(query))
        case .timerPause: done(timerPause(resume: false))
        case .timerResume: done(timerPause(resume: true))
        case .timerStop: done(timerStop())
        case .timerNext: done(timerNext())
        case .timerSettings: done(timerSettings())
        case .timerConfigure: done(timerConfigure(query))
        case .settingsGet: done(settingsGet(query))
        case .settingsSet: done(settingsSet(query))
        case .spheresRead: done(spheresRead())
        case .spheresPoints: done(spheresPoints(query))
        case .spheresAdd: done(spheresAdd(query))
        case .spheresSort: done(spheresSort(query))
        case .spheresGather: done(spheresGather(query))
        case .aiAccess:
            let open = AIAccess.open()
            done(.success(["app": "Sfera Guro", "on": AIAccess.isOn(), "today": dayFormat.string(from: Date()), "now": timeFormat.string(from: Date()),
                           "open": AIAccess.Section.allCases.filter(open.contains).map(\.rawValue),
                           "closed": AIAccess.Section.allCases.filter { !open.contains($0) }.map(\.rawValue)] as [String: Any]))
        }
    }

    // MARK: Volume

    private static func mixerReady() -> String? {
        guard AppVolumeMixer.isSupported else { return "mixer needs macOS 14.4" }
        guard AppFeature.mixer.isAvailable else { return "mixer is off in Sfera Guro" }
        return nil
    }

    private static func describe(_ app: MixerApp) -> [String: Any] {
        ["name": app.name,
         "bundleID": app.persistenceID ?? "",
         "percent": Int((app.volume * 100).rounded()),
         "muted": app.volume <= 0.001,
         "playing": app.isPlaying,
         "adjustable": !app.isBypassed]
    }

    /// The row as the mixer has it after a change, read back from its list.
    private static func describeLater(_ app: MixerApp) -> [String: Any] {
        describe(AppVolumeMixer.shared.apps.first { $0.id == app.id } ?? app)
    }

    private static func volumeList() -> Outcome {
        if let problem = mixerReady() { return .failure(problem) }
        return .success(AppVolumeMixer.shared.apps.map(describe))
    }

    /// The app named in `app=`: its bundle id exactly, its name exactly, or
    /// the one name that contains it — case ignored.
    private static func withApp(_ query: [String: String], _ body: (MixerApp) -> Outcome) -> Outcome {
        if let problem = mixerReady() { return .failure(problem) }
        guard let wanted = query["app"]?.trimmingCharacters(in: .whitespaces).lowercased(), !wanted.isEmpty,
              wanted.count <= 200 else { return .failure("app= is required") }
        let apps = AppVolumeMixer.shared.apps
        let aliases = Dictionary(apps.map { ($0.id, names(of: $0)) }, uniquingKeysWith: { first, _ in first })
        let exact = apps.filter { aliases[$0.id]?.contains(wanted) == true }
        let partial = apps.filter { aliases[$0.id]?.contains { $0.contains(wanted) } == true }
        guard let app = exact.first ?? (partial.count == 1 ? partial.first : nil) else {
            let listed = apps.map(\.name).joined(separator: ", ")
            return .failure(partial.count > 1
                ? "several apps match: \(partial.map(\.name).joined(separator: ", "))"
                : "no app with sound named \(wanted); now: \(listed.isEmpty ? "none" : listed)")
        }
        guard !app.isBypassed else { return .failure("\(app.name) manages its own volume") }
        return body(app)
    }

    /// What an app answers to, lowercased: the name the mixer shows (in the
    /// system's language, «Музыка»), its bundle id, the bundle's file name
    /// («Music») and the bundle id's last part («music»).
    private static func names(of app: MixerApp) -> [String] {
        var names = [app.name]
        if let bundle = app.persistenceID, bundle.contains(".") {
            names.append(bundle)
            if let last = bundle.split(separator: ".").last { names.append(String(last)) }
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                names.append(url.deletingPathExtension().lastPathComponent)
            }
        }
        return names.map { $0.lowercased() }
    }

    private static func volumeSet(_ query: [String: String]) -> Outcome {
        guard let raw = query["percent"], let percent = Int(raw), (0...200).contains(percent) else {
            return .failure("percent= must be 0…200")
        }
        return withApp(query) { app in
            AppVolumeMixer.shared.setVolume(Double(percent) / 100, for: app)
            return .success(describeLater(app))
        }
    }

    // MARK: Player

    private static var adapter: [String]? {
        guard let script = Bundle.main.url(forResource: "now-playing", withExtension: "pl"),
              let library = Bundle.main.privateFrameworksURL?.appendingPathComponent("libSferaNowPlaying.dylib"),
              FileManager.default.fileExists(atPath: library.path) else { return nil }
        return [script.path, library.path]
    }

    /// One JSON line from the adapter in `mode`.
    private static func adapterReply(_ mode: String) -> [String: Any]? {
        guard let arguments = adapter else { return nil }
        let result = BoundedProcessRunner.run("/usr/bin/perl", arguments + [mode], timeout: 5,
                                              maxOutputBytes: 20 * 1_024 * 1_024)
        guard !result.timedOut, result.status == 0,
              let line = result.output.split(separator: UInt8(ascii: "\n")).first,
              let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { return nil }
        return object
    }

    private static func playerStatus() -> Outcome {
        guard let info = adapterReply("get") else { return .failure("now playing unreadable") }
        if let error = info["error"] as? String { return .failure(error) }
        func value(_ key: String) -> Any? { info["kMRMediaRemoteNowPlayingInfo" + key] }
        let title = value("Title") as? String ?? ""
        guard !title.isEmpty || info["displayID"] != nil else { return .success(["playing": false, "hasTrack": false]) }
        let rate = (value("PlaybackRate") as? NSNumber)?.doubleValue ?? 0
        var reply: [String: Any] = [
            "hasTrack": !title.isEmpty,
            "playing": (info["isPlaying"] as? Bool) ?? (rate > 0),
            "title": title,
            "artist": value("Artist") as? String ?? "",
            "album": value("Album") as? String ?? "",
            "app": info["displayID"] as? String ?? ""
        ]
        if let duration = (value("Duration") as? NSNumber)?.doubleValue { reply["duration"] = duration }
        if let elapsed = (value("ElapsedTime") as? NSNumber)?.doubleValue { reply["elapsed"] = elapsed }
        if let bundle = info["displayID"] as? String,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            reply["appName"] = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return .success(reply)
    }

    private static func playerCommand(_ mode: String) -> Outcome {
        guard let reply = adapterReply(mode) else { return .failure("player unreachable") }
        guard reply["sent"] as? Bool == true else {
            return .failure(reply["error"] as? String ?? "the player did not take the command")
        }
        return .success(["sent": true])
    }

    // MARK: Tasks

    static func taskJSON(_ task: DayTask, store: TaskStore) -> [String: Any] {
        var item: [String: Any] = [
            "id": task.id.uuidString,
            "title": task.title,
            "done": task.isDone(on: store.today),
            "daily": task.daily,
            "area": task.programID != nil ? "selfWork" : task.effectiveArea.rawValue,
            "later": task.later == true
        ]
        if let minutes = task.minutes { item["minutes"] = minutes }
        if let schedule = task.schedule {
            item["time"] = schedule.clock
            item["today"] = schedule.comes(on: store.today)
            item["repeats"] = schedule.repeats.rawValue
            if schedule.repeats == .once { item["date"] = dayFormat.string(from: schedule.date) }
        }
        if let note = task.note, !note.isEmpty { item["note"] = note }
        let children = store.children(of: task.id)
        if !children.isEmpty { item["subtasks"] = children.map { taskJSON($0, store: store) } }
        return item
    }

    private static func tasksList(_ query: [String: String]) -> Outcome {
        let store = TaskStore.shared
        let when = (query["when"] ?? "today").lowercased()
        let list: [DayTask]
        switch when {
        case "today": list = store.todayTasks
        case "near": list = store.near
        case "later": list = store.later
        case "daily": list = store.daily
        case "all": list = store.tasks.filter { $0.parentID == nil }
        default: return .failure("when= must be today, near, later, daily or all")
        }
        let summary = store.summary(of: list)
        return .success(["when": when,
                         "done": summary.done, "total": summary.total,
                         "tasks": list.map { taskJSON($0, store: store) }])
    }

    /// The one task with this id, a subtask included.
    static func task(_ query: [String: String]) -> Result<DayTask, BridgeError> {
        guard let raw = query["id"], let id = UUID(uuidString: raw) else { return .failure(BridgeError("id= must be a task id")) }
        guard let task = TaskStore.shared.tasks.first(where: { $0.id == id }) else { return .failure(BridgeError("no task \(raw)")) }
        return .success(task)
    }

    static func text(_ query: [String: String], _ key: String, limit: Int = 500) -> String? {
        guard let value = query[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return String(value.prefix(limit))
    }

    static func area(_ query: [String: String]) -> Result<TaskArea?, BridgeError> {
        guard let raw = query["area"]?.lowercased(), !raw.isEmpty else { return .success(nil) }
        guard let area = TaskArea(rawValue: raw) else { return .failure(BridgeError("area= must be general, state or money")) }
        return .success(area)
    }

    static func flag(_ query: [String: String], _ key: String) -> Bool {
        ["1", "true", "yes"].contains(query[key]?.lowercased() ?? "")
    }

    /// A new task in Focus, as the page's ＋ makes it: one-off unless daily.
    private static func tasksAdd(_ query: [String: String]) -> Outcome {
        guard let title = text(query, "title", limit: 200) else { return .failure("title= is required") }
        var minutes: Int?
        if let raw = query["minutes"], !raw.isEmpty {
            guard let value = Int(raw), (1...600).contains(value) else { return .failure("minutes= must be 1…600") }
            minutes = value
        }
        let area: TaskArea?
        switch Self.area(query) { case .success(let value): area = value; case .failure(let error): return .failure(error.message) }
        let store = TaskStore.shared
        let id = store.add(title: title, minutes: minutes, daily: flag(query, "daily"), area: area,
                           later: flag(query, "later"))
        guard let task = store.tasks.first(where: { $0.id == id }) else { return .failure("not added") }
        return .success(taskJSON(task, store: store))
    }

    /// Ticks a task off or back, as its circle does. A task with subtasks is
    /// done by them, so it is not ticked here.
    private static func tasksMark(_ query: [String: String], done: Bool) -> Outcome {
        let store = TaskStore.shared
        switch task(query) {
        case .failure(let error): return .failure(error.message)
        case .success(let task):
            guard !store.hasChildren(task.id) else { return .failure("\(task.title) is done by its subtasks") }
            if task.isDone(on: store.today) != done { store.toggle(task.id) }
            let now = store.tasks.first { $0.id == task.id } ?? task
            return .success(taskJSON(now, store: store))
        }
    }

    /// One task by its id, with its subtasks, as its menu's Delete does.
    /// Self-work practices belong to their programs and stay.
    private static func tasksDelete(_ query: [String: String]) -> Outcome {
        switch task(query) {
        case .failure(let error): return .failure(error.message)
        case .success(let task):
            guard task.programID == nil else { return .failure("\(task.title) is a self-work practice: remove it there") }
            let subtasks = TaskStore.shared.children(of: task.id).count
            TaskStore.shared.delete(task.id)
            return .success(["deleted": true, "title": task.title, "subtasks": subtasks])
        }
    }

    // MARK: Ideas

    static func ideaJSON(_ idea: Idea) -> [String: Any] {
        var item: [String: Any] = ["id": idea.id.uuidString, "title": idea.title, "note": idea.note,
                                   "created": timeFormat.string(from: idea.created)]
        if let area = idea.area { item["area"] = area.rawValue }
        let steps = idea.steps.map(\.title).filter { !$0.isEmpty }
        if !steps.isEmpty { item["steps"] = steps }
        return item
    }

    /// A new idea in Focus → Ideas: named from its first words (as an idea
    /// sent to the tasks is), the words kept as its note.
    private static func ideasAdd(_ query: [String: String]) -> Outcome {
        guard let words = text(query, "text", limit: 2000) ?? text(query, "title", limit: 200) else {
            return .failure("text= is required")
        }
        let area: TaskArea?
        switch Self.area(query) { case .success(let value): area = value; case .failure(let error): return .failure(error.message) }
        let title = text(query, "title", limit: 200) ?? IdeaStore.name(from: words) ?? String(words.prefix(40))
        let note = words == title ? "" : words
        let id = IdeaStore.shared.add(title: title, note: note, area: area)
        guard let idea = IdeaStore.shared.idea(id) else { return .failure("not added") }
        return .success(ideaJSON(idea))
    }

    private static func ideasDelete(_ query: [String: String]) -> Outcome {
        guard let raw = query["id"], let id = UUID(uuidString: raw) else { return .failure("id= must be an idea id") }
        guard let idea = IdeaStore.shared.idea(id) else { return .failure("no idea \(raw)") }
        IdeaStore.shared.delete(id)
        return .success(["deleted": true, "title": idea.title])
    }

    // MARK: Calendar

    /// The event page's own store, so a change from here and one made on
    /// the page read the same events at once.
    private static var eventStore: EKEventStore { EventBook.shared.store }
    static let dayFormat: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()
    static let timeFormat: ISO8601DateFormatter = {
        let format = ISO8601DateFormatter()
        format.timeZone = .current
        format.formatOptions = [.withInternetDateTime]
        return format
    }()

    /// The calendars the island and the panel show: all but the excluded.
    private static func calendarEvents(_ query: [String: String]) -> Outcome {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            return .failure("Sfera Guro has no calendar access")
        }
        let days = query["days"].flatMap(Int.init) ?? 1
        guard (1...31).contains(days) else { return .failure("days= must be 1…31") }
        let calendar = Calendar.current
        var start = calendar.startOfDay(for: Date())
        if let date = query["date"] {
            guard let day = dayFormat.date(from: date) else { return .failure("date= must be YYYY-MM-DD") }
            start = calendar.startOfDay(for: day)
        }
        guard let end = calendar.date(byAdding: .day, value: days, to: start) else { return .failure("bad range") }
        let excluded = NotchCalendarSupport.excludedCalendars()
        let calendars = eventStore.calendars(for: .event).filter { !excluded.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else { return .success(["from": dayFormat.string(from: start), "days": days, "events": []]) }
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let events = eventStore.events(matching: predicate)
            .filter { $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .map(eventJSON)
        return .success(["from": dayFormat.string(from: start), "days": days, "events": events])
    }

    /// An event's id for the bridge: EventKit's own, and for one day of a
    /// repeating event that day's start, so only that day is ever touched.
    private static func bridgeID(_ event: EKEvent) -> String {
        let base = event.eventIdentifier ?? event.calendarItemIdentifier
        guard event.hasRecurrenceRules || event.isDetached else { return base }
        let day = event.occurrenceDate ?? event.startDate ?? Date()
        return base + "@" + String(Int(day.timeIntervalSince1970))
    }

    private static func taskID(of event: EKEvent) -> String? {
        TaskLinkURL.id(in: event.url)
    }

    /// Why this event may not be changed from outside, if it may not.
    private static func refusal(_ event: EKEvent) -> String? {
        if let task = taskID(of: event) { return "this event is a Focus task (\(task)): change the task instead" }
        guard let calendar = event.calendar else { return "the event has no calendar" }
        if !calendar.allowsContentModifications || calendar.isSubscribed || calendar.isImmutable {
            return "calendar \(calendar.title) is read-only"
        }
        if event.hasAttendees, event.organizer?.isCurrentUser != true {
            return "an invitation from someone else: answer it in Calendar"
        }
        return nil
    }

    private static func eventJSON(_ event: EKEvent) -> [String: Any] {
        var item: [String: Any] = [
            "id": bridgeID(event),
            "title": event.title ?? "",
            "calendar": event.calendar?.title ?? "",
            "start": timeFormat.string(from: event.startDate),
            "end": timeFormat.string(from: event.endDate),
            "allDay": event.isAllDay,
            "recurring": event.hasRecurrenceRules || event.isDetached,
            "editable": refusal(event) == nil
        ]
        if let location = event.location, !location.isEmpty { item["location"] = location }
        if let notes = event.notes, !notes.isEmpty, taskID(of: event) == nil { item["note"] = String(notes.prefix(500)) }
        if let task = taskID(of: event) { item["taskID"] = task }
        let repeats = repeatOf(event)
        item["repeat"] = repeatKey(repeats, apart: event.isDetached)
        if case .weekly(let days) = repeats, !event.isDetached { item["days"] = EventRepeat.weekOrder.filter(days.contains).compactMap { weekdayNames[$0] } }
        let alerts = Array(Set((event.alarms ?? []).filter { $0.absoluteDate == nil && $0.structuredLocation == nil }
            .map { Int((-$0.relativeOffset / 60).rounded()) })).sorted(by: >)
        if !alerts.isEmpty { item["alerts"] = alerts }
        return item
    }

    private static func repeatOf(_ event: EKEvent) -> EventRepeat {
        EventRepeat(event.recurrenceRules ?? [], start: event.startDate, zone: event.isAllDay ? nil : event.timeZone,
                    ru: L10n.shared.language == .ru)
    }

    /// `none`, `daily`, `weekly`, `weekdays`, `monthly`, `yearly`; `apart`
    /// for a day of a row changed on its own, `other` for a rule made
    /// elsewhere, which is only kept.
    private static func repeatKey(_ repeats: EventRepeat, apart: Bool) -> String {
        if apart { return "apart" }
        switch repeats {
        case .none: return "none"
        case .daily: return "daily"
        case .weekly(let days) where days == EventRepeat.workdays: return "weekdays"
        case .weekly: return "weekly"
        case .monthly: return "monthly"
        case .yearly: return "yearly"
        case .other: return "other"
        }
    }

    /// `Calendar` weekdays by their short English names.
    private static let weekdayNames: [Int: String] = [1: "sun", 2: "mon", 3: "tue", 4: "wed", 5: "thu", 6: "fri", 7: "sat"]
    private static let weekdayWords: [String: Int] = [
        "sun": 1, "mon": 2, "tue": 3, "wed": 4, "thu": 5, "fri": 6, "sat": 7,
        "вс": 1, "пн": 2, "вт": 3, "ср": 4, "чт": 5, "пт": 6, "сб": 7,
        "вос": 1, "пон": 2, "вто": 3, "сре": 4, "чет": 5, "пят": 6, "суб": 7,
    ]

    /// The one event (or one day of a repeating one) a bridge id names.
    private static func event(_ raw: String?) -> Result<EKEvent, BridgeError> {
        guard let raw, !raw.isEmpty, raw.count <= 300 else { return .failure(BridgeError("id= is required")) }
        let parts = raw.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return .failure(BridgeError("bad id \(raw)")) }
        let base = String(parts[0])
        guard let found = eventStore.event(withIdentifier: base) else { return .failure(BridgeError("no event \(raw)")) }
        guard parts.count == 2 else {
            guard !(found.hasRecurrenceRules || found.isDetached) else {
                return .failure(BridgeError("a repeating event: use the id of one day from calendar/events"))
            }
            return .success(found)
        }
        guard let stamp = Double(parts[1]) else { return .failure(BridgeError("bad id \(raw)")) }
        let day = Date(timeIntervalSince1970: stamp)
        let predicate = eventStore.predicateForEvents(withStart: day.addingTimeInterval(-86400),
                                                      end: day.addingTimeInterval(2 * 86400), calendars: [found.calendar])
        guard let one = eventStore.events(matching: predicate).first(where: {
            ($0.eventIdentifier ?? $0.calendarItemIdentifier) == base
                && abs((($0.occurrenceDate ?? $0.startDate) ?? .distantPast).timeIntervalSince(day)) < 1
        }) else { return .failure(BridgeError("no event \(raw) on that day")) }
        return .success(one)
    }

    /// `2026-12-22T15:00`, with seconds or a zone if given; a bare
    /// `2026-12-22` is the start of that day. Local time unless a zone is named.
    static func parseTime(_ raw: String) -> (date: Date, dayOnly: Bool)? {
        let value = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "T")
        let zoned = ISO8601DateFormatter()
        zoned.formatOptions = [.withInternetDateTime]
        if let date = zoned.date(from: value) { return (date, false) }
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.timeZone = .current
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm"] {
            local.dateFormat = format
            if let date = local.date(from: value) { return (date, false) }
        }
        local.dateFormat = "yyyy-MM-dd"
        if let date = local.date(from: value) { return (Calendar.current.startOfDay(for: date), true) }
        return nil
    }

    /// The calendar named in `calendar=`, or «Я» (or where new events go).
    private static func writableCalendar(_ name: String?) -> Result<EKCalendar, BridgeError> {
        let calendars = eventStore.calendars(for: .event).filter { $0.allowsContentModifications && !$0.isSubscribed }
        if let name = name?.trimmingCharacters(in: .whitespaces).lowercased(), !name.isEmpty {
            let matches = calendars.filter { $0.title.lowercased() == name }
            let partial = calendars.filter { $0.title.lowercased().contains(name) }
            if let found = matches.first ?? (partial.count == 1 ? partial.first : nil) { return .success(found) }
            return .failure(BridgeError("no writable calendar \(name); writable: \(calendars.map(\.title).joined(separator: ", "))"))
        }
        if let id = UserDefaults.standard.string(forKey: DefaultsKey.taskCalendarID),
           let own = calendars.first(where: { $0.calendarIdentifier == id }) { return .success(own) }
        if let own = calendars.first(where: { $0.title == TaskCalendar.title }) { return .success(own) }
        if let fallback = eventStore.defaultCalendarForNewEvents { return .success(fallback) }
        return .failure(BridgeError("no calendar to write to"))
    }

    private static func calendarAccess() -> String? {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess ? nil : "Sfera Guro has no calendar access"
    }

    /// The calendars an event can be written to, by the names `calendar=` takes.
    private static func calendarList() -> Outcome {
        if let problem = calendarAccess() { return .failure(problem) }
        let excluded = NotchCalendarSupport.excludedCalendars()
        let own: String? = { if case .success(let found) = writableCalendar(nil) { return found.calendarIdentifier }; return nil }()
        let list = eventStore.calendars(for: .event)
            .filter { $0.allowsContentModifications && !$0.isSubscribed && !$0.isImmutable }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            .map { calendar -> [String: Any] in
                ["title": calendar.title, "shown": !excluded.contains(calendar.calendarIdentifier),
                 "default": calendar.calendarIdentifier == own]
            }
        return .success(list)
    }

    /// A new event, written as the event page writes one: its repeat, its
    /// alerts and a weekly repeat's first day included.
    private static func calendarAdd(_ query: [String: String]) -> Outcome {
        if let problem = calendarAccess() { return .failure(problem) }
        guard let title = text(query, "title", limit: 300) else { return .failure("title= is required") }
        let calendar: EKCalendar
        switch writableCalendar(query["calendar"]) { case .success(let found): calendar = found; case .failure(let error): return .failure(error.message) }
        var draft = EventDraft(title: title, calendarID: calendar.calendarIdentifier)
        if let problem = draftTimes(query, &draft, isNew: true) ?? draftExtras(query, &draft) { return .failure(problem) }
        let sphere = EventBook.Sphere(id: calendar.calendarIdentifier, title: calendar.title, color: .fallback)
        let blank = EventBook.Loaded(eventID: nil, start: draft.start, draft: EventDraft(), recurring: false, apart: false, until: nil,
                                     closed: nil, guests: false, sphere: sphere, calendarItem: "")
        return calendarSave { try EventBook.shared.save(blank, draft, scope: .thisDay) }
    }

    /// One event, or one day of a repeating one, through the event page's
    /// own rules; `scope=onward` takes this day and every one after it.
    private static func calendarUpdate(_ query: [String: String]) -> Outcome {
        let loaded: EventBook.Loaded, scope: EventScope
        switch calendarTarget(query) { case .success(let found): (loaded, scope) = found; case .failure(let error): return .failure(error.message) }
        var draft = loaded.draft
        if let problem = draftTimes(query, &draft, isNew: false) ?? draftExtras(query, &draft) { return .failure(problem) }
        if text(query, "calendar") != nil {
            switch writableCalendar(query["calendar"]) {
            case .success(let found): draft.calendarID = found.calendarIdentifier
            case .failure(let error): return .failure(error.message)
            }
        }
        guard draft != loaded.draft else {
            guard let id = loaded.eventID, let event = EventBook.shared.find(id, start: loaded.start) else { return .failure("no event") }
            return .success(eventJSON(event))
        }
        if loaded.apart, draft.repeats != loaded.draft.repeats {
            return .failure("this day was changed apart from its row: change the repeat on another day of it")
        }
        if loaded.recurring, scope == .thisDay, !EventBook.allowsThisDay(loaded.draft, draft) {
            return .failure("a new repeat is for the whole row: give scope=onward")
        }
        if loaded.recurring, scope == .onward, !EventBook.allowsOnward(loaded.draft, draft) {
            return .failure("an event on several days of the week moves to another day only for this day: give scope=this")
        }
        return calendarSave { try EventBook.shared.save(loaded, draft, scope: scope) }
    }

    private static func calendarDelete(_ query: [String: String]) -> Outcome {
        let loaded: EventBook.Loaded, scope: EventScope
        switch calendarTarget(query) { case .success(let found): (loaded, scope) = found; case .failure(let error): return .failure(error.message) }
        let onward = loaded.recurring && scope == .onward
        let summary: [String: Any] = ["deleted": true, "title": loaded.draft.title, "start": timeFormat.string(from: loaded.start),
                                      "scope": onward ? "onward" : "this"]
        do { try EventBook.shared.delete(loaded, scope: scope) } catch {
            return .failure((error as? EventBook.Problem)?.text ?? error.localizedDescription)
        }
        return .success(summary)
    }

    /// The event an `id=` names, read as the event page reads it, and the
    /// days a change is for (`scope=this`, the default, or `onward`).
    private static func calendarTarget(_ query: [String: String]) -> Result<(EventBook.Loaded, EventScope), BridgeError> {
        if let problem = calendarAccess() { return .failure(BridgeError(problem)) }
        let event: EKEvent
        switch Self.event(query["id"]) { case .success(let found): event = found; case .failure(let error): return .failure(error) }
        if let problem = refusal(event) { return .failure(BridgeError(problem)) }
        guard let id = event.eventIdentifier, let loaded = EventBook.shared.load(id, start: event.startDate) else {
            return .failure(BridgeError("no event \(query["id"] ?? "")"))
        }
        if let open = EventEditor.shared.event, open.eventID == id {
            return .failure(BridgeError("this event is open on the panel's event page: close it first"))
        }
        switch query["scope"]?.lowercased() ?? "" {
        case "", "this", "day": return .success((loaded, .thisDay))
        case "onward", "future": return .success((loaded, .onward))
        default: return .failure(BridgeError("scope= must be this or onward"))
        }
    }

    /// Saves, and gives the event as it is now. The calendar the event page
    /// offers for its next new event stays the user's own choice.
    private static func calendarSave(_ write: () throws -> EventBook.Saved) -> Outcome {
        let defaults = UserDefaults.standard, key = DefaultsKey.eventEditorCalendar
        let last = defaults.string(forKey: key)
        defer { if let last { defaults.set(last, forKey: key) } else { defaults.removeObject(forKey: key) } }
        let saved: EventBook.Saved
        do { saved = try write() } catch {
            return .failure((error as? EventBook.Problem)?.text ?? error.localizedDescription)
        }
        guard let event = EventBook.shared.find(saved.id, start: saved.start) else {
            return .success(["id": saved.id, "start": timeFormat.string(from: saved.start)])
        }
        var item = eventJSON(event)
        if saved.daysReturned { item["warning"] = "saved, but days deleted from the row before may have come back" }
        return .success(item)
    }

    /// Start, end and all-day from the query, over the draft. Moved, an
    /// event keeps its length, and a weekly repeat on its one day goes with it.
    private static func draftTimes(_ query: [String: String], _ draft: inout EventDraft, isNew: Bool) -> String? {
        let calendar = Calendar.current
        var start = draft.start, allDay = isNew ? false : draft.allDay
        let given = query["start"].map { !$0.isEmpty } ?? false
        if given, let raw = query["start"] {
            guard let parsed = parseTime(raw) else { return "start= must be like 2026-12-22T15:00" }
            start = parsed.date
            if parsed.dayOnly { allDay = true }
        } else if isNew { return "start= is required" }
        if query["allday"] != nil { allDay = flag(query, "allday") }
        let minutes: Int?
        if let raw = query["minutes"], !raw.isEmpty {
            guard let value = Int(raw), (1...(14 * 24 * 60)).contains(value) else { return "minutes= must be 1…20160" }
            minutes = value
        } else { minutes = nil }
        var end: (date: Date, dayOnly: Bool)?
        if let raw = query["end"], !raw.isEmpty {
            guard let parsed = parseTime(raw) else { return "end= must be like 2026-12-22T16:00" }
            end = parsed
        }
        let switched = !isNew && allDay != draft.allDay
        if allDay {
            let first = calendar.startOfDay(for: start)
            // Its own days, as the page keeps them when whole days are switched on.
            var days = isNew ? 1 : draft.days(calendar)
            if let end {
                // The day it ends on is its last.
                days = (calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: end.date)).day ?? 0) + 1
            } else if let minutes {
                days = Int((Double(minutes) / 1440).rounded(.up))
            }
            guard days >= 1 else { return "the end must come after the start" }
            guard days <= 31 else { return "an event of at most 31 days" }
            if !isNew, draft.allDay, given { draft.move(to: first, calendar: calendar) }
            draft.allDay = true
            draft.start = first
            draft.end = EventDraft.lastMoment(from: first, days: days, calendar: calendar)
        } else {
            if isNew || switched {
                if switched, !given {
                    // As on the page: the next whole hour of that day.
                    let hour = min(22, calendar.component(.hour, from: Date()) + 1)
                    start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: draft.start) ?? start
                }
                draft.allDay = false
                draft.start = start
                draft.end = start.addingTimeInterval(3600)
            } else if given {
                draft.move(to: start, calendar: calendar)
            }
            if let minutes { draft.end = draft.start.addingTimeInterval(TimeInterval(minutes * 60)) }
            if let end {
                draft.end = end.dayOnly ? calendar.date(byAdding: .day, value: 1, to: end.date) ?? end.date : end.date
            }
            guard draft.end > draft.start else { return "the end must come after the start" }
            guard draft.end.timeIntervalSince(draft.start) <= 31 * 86400 else { return "an event of at most 31 days" }
        }
        // A switch between a time and whole days drops the alerts, as on the page.
        if switched { draft.alerts = [] }
        return nil
    }

    /// Title, note, place, repeat and alerts from the query, over the draft.
    private static func draftExtras(_ query: [String: String], _ draft: inout EventDraft) -> String? {
        if query["title"] != nil {
            guard let title = text(query, "title", limit: 300) else { return "title= cannot be empty" }
            draft.title = title
        }
        if query["note"] != nil { draft.note = text(query, "note", limit: 2000) ?? "" }
        if query["location"] != nil { draft.location = text(query, "location", limit: 300) ?? "" }
        if let raw = text(query, "repeat")?.lowercased() {
            switch raw {
            case "none", "no", "never": draft.repeats = .none
            case "daily": draft.repeats = .daily
            case "weekdays", "workdays": draft.repeats = .weekly(EventRepeat.workdays)
            case "weekly":
                var days: Set<Int> = []
                for word in (query["days"] ?? "").lowercased().split(whereSeparator: { $0 == "," || $0 == " " }) {
                    let word = String(word)
                    guard let day = weekdayWords[word] ?? weekdayWords[String(word.prefix(3))] ?? weekdayWords[String(word.prefix(2))] else {
                        return "days= takes mon, tue, wed, thu, fri, sat, sun"
                    }
                    days.insert(day)
                }
                draft.repeats = .weekly(days.isEmpty ? [Calendar.current.component(.weekday, from: draft.start)] : days)
            case "monthly": draft.repeats = .monthly
            case "yearly": draft.repeats = .yearly
            default: return "repeat= must be none, daily, weekdays, weekly, monthly or yearly"
            }
        } else if text(query, "days") != nil {
            return "days= goes with repeat=weekly"
        }
        if let raw = query["alerts"] {
            let words = raw.lowercased().split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
            if words.isEmpty || words == ["none"] {
                draft.alerts = []
            } else {
                var minutes: Set<Int> = []
                for word in words {
                    guard let value = Int(word), (-1440...40320).contains(value) else {
                        return "alerts= takes minutes before the start, like 10,60 (none clears them)"
                    }
                    minutes.insert(value)
                }
                guard minutes.count <= 5 else { return "at most 5 alerts" }
                draft.alerts = minutes.sorted(by: >)
            }
        }
        return nil
    }

    // MARK: Panel and Settings

    /// The side panel's pages by the names Jarvis uses.
    static let panelPages: [String: EdgeDockItem] = [
        "calendar": .calendar, "tasks": .tasks, "focus": .tasks, "projects": .projects, "shelf": .projects,
        "selfwork": .selfWork, "avatar": .avatar, "state": .state, "water": .water, "recorder": .recorder, "stickers": .stickers,
        "scratchpad": .scratchpad, "finance": .income, "income": .income, "dashboard": .dashboard
    ]

    private static func panelOpen(_ query: [String: String]) -> Outcome {
        guard EdgeDockService.shared.isOn else { return .failure("the side panel is off") }
        guard let raw = query["page"]?.lowercased(), !raw.isEmpty else {
            EdgeDockService.shared.openPanel()
            return .success(["opened": "panel"])
        }
        guard let item = panelPages[raw] else {
            return .failure("page= must be one of \(panelPages.keys.sorted().joined(separator: ", "))")
        }
        guard item.isAvailable else { return .failure("\(item.rawValue) is not available") }
        switch raw {
        case "selfwork": EdgeDockService.shared.openSelfWork()
        case "avatar": EdgeDockService.shared.openSelfWork(avatar: true)
        case "finance": EdgeDockService.shared.openFinance(.overview)
        case "income": EdgeDockService.shared.openFinance(.income)
        default: EdgeDockService.shared.openPage(item)
        }
        return .success(["opened": item.rawValue])
    }

    /// Settings pages by stable names.
    private static let settingsPages: [String: SettingsPage] = [
        "general": .general, "features": .features, "energy": .energy, "monitor": .monitor,
        "switcher": .switcher, "dock": .dock,
        "autoquit": .autoQuit, "cleaner": .cleaner,
        "uninstaller": .uninstaller, "icons": .icons, "ai": .ai,
        "clipboard": .clipboard, "windowlayout": .windowLayout, "shelf": .shelf,
        "quicktools": .quickTools, "screenshot": .screenshot,
        "radialmenu": .radialMenu,
        "notch": .notch, "island": .notch,
        "shortcuts": .shortcuts, "advanced": .advanced, "about": .about, "releasenotes": .about,
        "support": .about, "jarvis": .jarvis, "sidepanel": .sidePanel
    ]

    private static func settingsOpen(_ query: [String: String]) -> Outcome {
        let pageName = query["page"]?.lowercased() ?? ""
        let sectionName = query["section"] ?? ""
        var anchor: SettingsSectionAnchor?
        if !sectionName.isEmpty {
            guard let found = SettingsSectionAnchor.allCases.first(where: { $0.rawValue.lowercased() == sectionName.lowercased() }) else {
                return .failure("section= must be one of \(SettingsSectionAnchor.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            anchor = found
        }
        let router = SettingsRouter.shared
        let page: SettingsPage
        if pageName.isEmpty {
            guard let anchor else { return .failure("page= or section= is required") }
            page = anchor.page
        } else {
            guard let found = settingsPages[pageName] else {
                return .failure("page= must be one of \(settingsPages.keys.sorted().joined(separator: ", "))")
            }
            page = found
        }
        if let anchor, anchor.page != page { return .failure("section \(anchor.rawValue) is not on page \(pageName)") }
        router.request(FeatureSettingsDestination(page, sectionAnchor: anchor))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
        return .success(["opened": pageName.isEmpty ? (anchor?.rawValue ?? "") : pageName])
    }

    // MARK: Replies and log

    private static func validReplyID(_ raw: String) -> String? {
        guard (1...64).contains(raw.count),
              raw.unicodeScalars.allSatisfy({ ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || $0 == "-" || $0 == "_" })
        else { return nil }
        return raw
    }

    private static func answer(_ reply: String?, command: String, _ outcome: Outcome) {
        guard let reply, let folder, let replies = repliesFolder else { return }
        var object: [String: Any] = ["command": command, "at": timeFormat.string(from: Date())]
        switch outcome {
        case .success(let result): object["ok"] = true; object["result"] = result
        case .failure(let message): object["ok"] = false; object["error"] = message
        }
        work.async {
            guard PrivateFileStore.createDirectory(at: replies, container: folder),
                  JSONSerialization.isValidJSONObject(object),
                  let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
            PrivateFileStore.write(data, to: replies.appendingPathComponent("\(reply).json"))
            sweepReplies(in: replies)
        }
    }

    /// Answers nobody picked up go after ten minutes.
    private static func sweepReplies(in folder: URL) {
        let manager = FileManager.default
        let limit = Date().addingTimeInterval(-600)
        for file in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        where file.pathExtension == "json" {
            if let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               date < limit { try? manager.removeItem(at: file) }
        }
    }

    /// One line a command: when, what, with which arguments, how it went.
    /// Kept under 512 KB: past that, the older half goes.
    private static func record(_ name: String, _ query: [String: String], outcome: String) {
        let arguments = query.filter { $0.key != "reply" && $0.key != JarvisBridgeSecret.parameter }.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.prefix(80))" }.joined(separator: " ")
        let line = "\(timeFormat.string(from: Date())) \(name.isEmpty ? "-" : name.prefix(80)) \(arguments) → \(outcome)\n"
        log.log("\(line, privacy: .public)")
        guard let folder, let file = logFile else { return }
        work.async {
            guard PrivateFileStore.createDirectory(at: folder, container: folder) else { return }
            var data = (try? Data(contentsOf: file)) ?? Data()
            if data.count > 512 * 1_024 { data = Data(data.suffix(256 * 1_024)) }
            data.append(Data(line.utf8))
            PrivateFileStore.write(data, to: file)
        }
    }
}
