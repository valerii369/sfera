// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AVFoundation
import Foundation

/// The side panel's pages for Jarvis: water, Keep awake with the closed-lid
/// mode, the shelf's projects, the scratchpad and self-work. Each command
/// goes through the same store the page uses, so the panel follows at once.
extension JarvisBridge {
    // MARK: Water

    /// The glass the water page adds with its button: one's own size when
    /// chosen, else the chosen chip, else the middle one.
    private static var waterGlass: Int {
        let defaults = UserDefaults.standard
        let custom = defaults.integer(forKey: DefaultsKey.waterCustom)
        if defaults.bool(forKey: DefaultsKey.waterCustomChosen), custom > 0 { return custom }
        let sizes = Array(WaterStore.shared.sizes.prefix(3))
        let chosen = defaults.object(forKey: DefaultsKey.waterSize) as? Int ?? 250
        return sizes.contains(chosen) ? chosen : sizes[min(1, sizes.count - 1)]
    }

    static func waterStatus() -> Outcome {
        let store = WaterStore.shared
        let entries = store.todayEntries.map { entry -> [String: Any] in
            ["id": entry.id.uuidString, "ml": entry.ml, "at": timeFormat.string(from: entry.date)]
        }
        return .success(["ml": store.todayTotal, "goal": store.goal,
                         "percent": Int((store.share * 100).rounded()),
                         "left": max(0, store.goal - store.todayTotal),
                         "glass": waterGlass, "sizes": Array(store.sizes.prefix(3)),
                         "entries": entries])
    }

    /// A glass, as the page's button adds it: `ml=` or the page's own glass.
    static func waterAdd(_ query: [String: String]) -> Outcome {
        var ml = waterGlass
        if let raw = query["ml"], !raw.isEmpty {
            guard let value = Int(raw), (10...3000).contains(value) else { return .failure("ml= must be 10…3000") }
            ml = value
        }
        WaterStore.shared.add(ml)
        guard case .success(var status as [String: Any]) = waterStatus() else { return .failure("not added") }
        status["added"] = ml
        return .success(status)
    }

    /// Takes back one of today's glasses, as its row's delete does: `id=`
    /// from water/status (safe to repeat), or else the last one.
    static func waterUndo(_ query: [String: String]) -> Outcome {
        let today = WaterStore.shared.todayEntries
        let found: WaterEntry?
        if let raw = query["id"], !raw.isEmpty {
            guard let id = UUID(uuidString: raw) else { return .failure("id= must be an entry id from water/status") }
            found = today.first { $0.id == id }
            guard found != nil else { return .failure("no glass \(raw) today (already removed?)") }
        } else {
            found = today.first
        }
        guard let last = found else { return .failure("no water today") }
        WaterStore.shared.remove(last.id)
        guard case .success(var status as [String: Any]) = waterStatus() else { return .failure("not removed") }
        status["removed"] = last.ml
        return .success(status)
    }

    // MARK: Keep awake

    static func awakeStatus() -> Outcome {
        let awake = KeepAwakeManager.shared
        var reply: [String: Any] = [
            "available": AppFeature.keepAwake.isAvailable,
            "active": awake.isActive,
            "automatic": awake.sessionTrigger == .automation,
            "lid": ["on": awake.clamshellPreferred,
                    "inEffect": awake.clamshellActive,
                    "ready": awake.passwordlessClamshell,
                    "settingUp": awake.clamshellSetupInProgress,
                    "setupFailed": awake.clamshellSetupFailed]
        ]
        if awake.isActive {
            if let end = awake.endDate {
                reply["until"] = timeFormat.string(from: end)
                reply["minutesLeft"] = max(0, Int((end.timeIntervalSinceNow / 60).rounded(.up)))
            } else {
                reply["indefinite"] = true
            }
        }
        return .success(reply)
    }

    /// Starts Keep awake as the panel does: `minutes=` (0 for no end),
    /// `until=` (15:30 today or tomorrow, or a full time), or with neither
    /// the last pick. A running session restarts with the new end.
    static func awakeOn(_ query: [String: String]) -> Outcome {
        guard AppFeature.keepAwake.isAvailable else { return .failure("Keep awake is off in Sfera Guro") }
        let awake = KeepAwakeManager.shared
        if let raw = query["minutes"], !raw.isEmpty {
            guard let minutes = Int(raw), (0...1440).contains(minutes) else { return .failure("minutes= must be 0…1440") }
            awake.activate(minutes: minutes)
        } else if let raw = query["until"], !raw.isEmpty {
            guard let end = untilTime(raw) else { return .failure("until= must be like 15:30 or 2026-12-22T15:30") }
            guard end.timeIntervalSinceNow <= 7 * 86400 else { return .failure("until= at most a week ahead") }
            awake.activate(until: end)
        } else {
            awake.startLastPick()
        }
        guard awake.isActive else { return .failure("Keep awake did not start") }
        return awakeStatus()
    }

    /// `15:30` the next time it comes (today, else tomorrow), or a full time.
    private static func untilTime(_ raw: String) -> Date? {
        let parts = raw.trimmingCharacters(in: .whitespaces).split(separator: ":")
        if parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
           (0...23).contains(hour), (0...59).contains(minute) {
            let calendar = Calendar.current
            guard let today = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) else { return nil }
            return today > Date() ? today : calendar.date(byAdding: .day, value: 1, to: today)
        }
        guard let parsed = parseTime(raw), !parsed.dayOnly, parsed.date > Date() else { return nil }
        return parsed.date
    }

    static func awakeOff() -> Outcome {
        let awake = KeepAwakeManager.shared
        if awake.isActive { awake.toggle() }
        return awakeStatus()
    }

    /// The closed-lid switch: `on=1` or `on=0`. It works with Keep awake: the
    /// lid stays awake while a session runs. The first time on, macOS asks
    /// for the administrator password once (Sfera sets that up itself).
    static func awakeLid(_ query: [String: String]) -> Outcome {
        guard AppFeature.keepAwake.isAvailable else { return .failure("Keep awake is off in Sfera Guro") }
        guard let raw = query["on"]?.lowercased(), ["1", "0", "true", "false", "yes", "no"].contains(raw) else {
            return .failure("on= must be 1 or 0")
        }
        let awake = KeepAwakeManager.shared
        awake.clamshellPreferred = flag(query, "on")
        guard case .success(var status as [String: Any]) = awakeStatus() else { return .failure("unreadable") }
        if awake.clamshellPreferred, !awake.passwordlessClamshell {
            status["note"] = "first use: macOS asks for the administrator password on this Mac"
        }
        return .success(status)
    }

    // MARK: Projects («Полка»)

    private static func percent(_ share: Double) -> Int { Int((min(1, max(0, share)) * 100).rounded()) }

    private static func shelfSummary(_ shelf: ProjectShelf) -> [String: Any] {
        var item: [String: Any] = ["id": shelf.id.uuidString, "name": shelf.name, "kind": shelf.kind.rawValue,
                                   "items": shelf.folders.reduce(0) { $0 + $1.items.count }]
        if shelf.kind == .project {
            let counts = TaskStore.shared.projectCounts(shelf)
            item["done"] = counts.done
            item["total"] = counts.total
            item["percent"] = percent(counts.share)
            item["blocks"] = shelf.blockList.count
            item["pointCount"] = shelf.pointList.count
        }
        if let finished = shelf.finished { item["finished"] = timeFormat.string(from: finished) }
        return item
    }

    /// `kind=` projects (open ones, by default), collections, finished or all.
    static func projectsList(_ query: [String: String]) -> Outcome {
        let store = ProjectShelfStore.shared
        let list: [ProjectShelf]
        switch (query["kind"] ?? "projects").lowercased() {
        case "projects", "project": list = store.projects
        case "collections", "collection": list = store.collections
        case "finished": list = store.finished
        case "all": list = store.projects + store.finished + store.collections
        default: return .failure("kind= must be projects, collections, finished or all")
        }
        return .success(list.map(shelfSummary))
    }

    private static func stepJSON(_ task: DayTask) -> [String: Any] {
        let tasks = TaskStore.shared
        var item: [String: Any] = ["id": task.id.uuidString, "title": task.title,
                                   "done": task.isDone(on: tasks.today), "percent": percent(tasks.stepShare(task))]
        let actions = tasks.children(of: task.id)
        if !actions.isEmpty {
            item["actions"] = actions.map { ["id": $0.id.uuidString, "title": $0.title, "done": $0.isDone(on: tasks.today)] }
        }
        return item
    }

    /// One shelf by `id=` or `name=` (exactly, else the one name containing
    /// it): its blocks with their steps and share done, and what it keeps.
    private static func findShelf(_ query: [String: String]) -> Result<ProjectShelf, BridgeError> {
        let store = ProjectShelfStore.shared
        if let raw = query["id"], !raw.isEmpty {
            guard let id = UUID(uuidString: raw), let found = store.shelf(id) else { return .failure(BridgeError("no shelf \(raw)")) }
            return .success(found)
        }
        guard let name = text(query, "name", limit: 200)?.lowercased() else { return .failure(BridgeError("id= or name= is required")) }
        let exact = store.shelves.filter { $0.name.lowercased() == name }
        let partial = store.shelves.filter { $0.name.lowercased().contains(name) }
        guard let found = exact.first ?? (partial.count == 1 ? partial.first : nil) else {
            return .failure(BridgeError(partial.count > 1
                ? "several shelves match: \(partial.map(\.name).joined(separator: ", "))"
                : "no shelf named \(name); now: \(store.shelves.map(\.name).joined(separator: ", "))"))
        }
        return .success(found)
    }

    static func projectsGet(_ query: [String: String]) -> Outcome {
        let store = ProjectShelfStore.shared
        let shelf: ProjectShelf
        switch findShelf(query) { case .success(let found): shelf = found; case .failure(let error): return .failure(error.message) }
        var reply = shelfSummary(shelf)
        if shelf.kind == .project {
            let tasks = TaskStore.shared
            var blocks: [[String: Any]] = shelf.blockList.map { block in
                let steps = tasks.steps(of: shelf, block: block.id)
                let counts = tasks.stepCounts(steps)
                return ["id": block.id.uuidString, "name": block.name, "done": counts.done, "total": counts.total,
                        "percent": percent(counts.share), "steps": steps.map(stepJSON)]
            }
            let loose = tasks.steps(of: shelf, block: nil)
            if !loose.isEmpty {
                let counts = tasks.stepCounts(loose)
                blocks.append(["name": "", "done": counts.done, "total": counts.total,
                               "percent": percent(counts.share), "steps": loose.map(stepJSON)])
            }
            reply["blockList"] = blocks
            reply["points"] = shelf.pointList.enumerated().map { index, point in
                ["id": point.id.uuidString, "number": index + 1, "title": point.title, "note": point.body ?? ""] as [String: Any]
            }
        }
        reply["folders"] = shelf.folders.map { folder -> [String: Any] in
            ["name": folder.name,
             "items": store.items(folder, byValue: shelf.kind == .collection).map { item -> [String: Any] in
                 var entry: [String: Any] = ["title": item.title, "kind": "\(item.kind)"]
                 if !item.place.isEmpty { entry["place"] = item.place }
                 if let rating = item.rating { entry["rating"] = rating }
                 if let body = item.body, !body.isEmpty { entry["note"] = String(body.prefix(500)) }
                 return entry
             }]
        }
        return .success(reply)
    }

    /// The side panel on «Полка», this shelf open on its own tab.
    static func projectsOpen(_ query: [String: String]) -> Outcome {
        guard EdgeDockService.shared.isOn else { return .failure("the side panel is off") }
        guard EdgeDockItem.projects.isAvailable else { return .failure("projects is not available") }
        let shelf: ProjectShelf
        switch findShelf(query) { case .success(let found): shelf = found; case .failure(let error): return .failure(error.message) }
        ProjectShelfStore.shared.open(shelf.id)
        EdgeDockService.shared.openPage(.projects)
        return .success(["opened": shelf.name, "id": shelf.id.uuidString])
    }

    // MARK: Scratchpad («Черновик»)

    /// Reads the scratchpad from disk if no page has yet.
    private static func scratchpadReady() -> String? {
        guard AppFeature.scratchpad.isAvailable else { return "the scratchpad is off in Sfera Guro" }
        let pad = ScratchpadService.shared
        // Always, as the island does: after a settings restore the old tabs
        // stay listed while the document itself waits to be read again.
        guard pad.loadForEmbedding() else { return "the scratchpad is unreadable" }
        return nil
    }

    static func scratchpadRead() -> Outcome {
        if let problem = scratchpadReady() { return .failure(problem) }
        let pad = ScratchpadService.shared
        return .success(["pad": pad.selectedPadName,
                         "pads": pad.pads.map(\.name),
                         "text": String(pad.text.prefix(20_000))])
    }

    /// Adds `text=` on a new line at the end of the open pad; nothing in it
    /// is replaced or removed.
    static func scratchpadAdd(_ query: [String: String]) -> Outcome {
        if let problem = scratchpadReady() { return .failure(problem) }
        guard let words = text(query, "text", limit: 5000) else { return .failure("text= is required") }
        let pad = ScratchpadService.shared
        let current = pad.text
        pad.text = current.isEmpty ? words : current + (current.hasSuffix("\n") ? "" : "\n") + words
        pad.commitEdits()
        guard !pad.saveFailed else { return .failure("not saved") }
        return .success(["pad": pad.selectedPadName, "added": words, "length": pad.text.count])
    }

    // MARK: Self-work («Работа с собой»)

    static func selfworkList() -> Outcome {
        let store = SelfStore.shared
        return .success(store.all.map { program -> [String: Any] in
            var item: [String: Any] = ["id": program.id.uuidString, "negative": program.negative,
                                       "inPlus": program.inPlus, "doneToday": program.isDone(),
                                       "streak": program.streak(), "level": program.depth]
            if let positive = program.positive { item["positive"] = positive }
            if let score = program.score() { item["score"] = score }
            if let center = program.center { item["center"] = center }
            if program.choiceID != nil { item["resistance"] = true }
            return item
        })
    }

    /// Ticks a practice for today, or takes the tick back (`done=0`), as its
    /// circle does. One with actions is done by them, in Focus.
    static func selfworkDone(_ query: [String: String]) -> Outcome {
        let store = SelfStore.shared
        guard let raw = query["id"], let id = UUID(uuidString: raw), let program = store.program(id) else {
            return .failure("id= must be a practice id from selfwork/list")
        }
        guard program.inPlus else {
            return .failure("\(program.negative) is not in the plus yet: only a practice in the plus is ticked")
        }
        if let task = program.taskID, TaskStore.shared.hasChildren(task) {
            return .failure("\(program.positive ?? program.negative) is done by its actions: tick them in tasks")
        }
        let doneRaw = query["done"] ?? ""
        let done = doneRaw.isEmpty || flag(query, "done")
        store.setDone(id, done)
        guard let now = store.program(id) else { return .failure("no practice \(raw)") }
        var item: [String: Any] = ["id": raw, "negative": now.negative, "doneToday": now.isDone(), "streak": now.streak()]
        if let positive = now.positive { item["positive"] = positive }
        if let score = now.score() { item["score"] = score }
        return .success(item)
    }

    // MARK: Recorder («Диктофон»)

    static func recorderStatus() -> Outcome {
        let recorder = EdgeDockRecorder.shared
        var reply: [String: Any] = ["state": "\(recorder.state)", "recordings": recorder.recordings.count,
                                    "micDenied": recorder.micDenied, "failed": recorder.failed]
        if recorder.state != .idle { reply["seconds"] = Int(recorder.elapsed(at: Date())) }
        if let last = recorder.recordings.first {
            reply["last"] = ["name": last.url.deletingPathExtension().lastPathComponent,
                             "at": timeFormat.string(from: last.date), "seconds": Int(last.duration.rounded())]
        }
        return .success(reply)
    }

    /// Starts a recording as the page's button does; one already running stays.
    static func recorderStart() -> Outcome {
        guard EdgeDockItem.recorder.isAvailable else { return .failure("the recorder is not available") }
        let recorder = EdgeDockRecorder.shared
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            Permissions.shared.requestMicrophone { _ in }
            return .failure("macOS is asking for microphone access: allow it, then start again")
        }
        if recorder.state == .idle { recorder.toggleRecording() }
        // With the panel away, the island shows the recording, as when the panel leaves.
        if recorder.state != .idle, !EdgeDockService.shared.isShowing(.recorder) { recorder.inIsland = true }
        if recorder.micDenied { return .failure("Sfera Guro has no microphone access") }
        if recorder.failed { return .failure("the recording did not start") }
        return recorderStatus()
    }

    /// Ends the recording and keeps it in the recorder's folder.
    static func recorderStop() -> Outcome {
        let recorder = EdgeDockRecorder.shared
        guard recorder.state != .idle else { return .failure("nothing is recording") }
        recorder.toggleRecording()
        return recorderStatus()
    }

    // MARK: Stickers («Стикеры»)

    static func stickerJSON(_ sticker: Sticker) -> [String: Any] {
        ["id": sticker.id.uuidString, "title": sticker.title, "text": sticker.body,
         "color": sticker.color.rawValue, "place": sticker.place.rawValue,
         "created": timeFormat.string(from: sticker.created)]
    }

    /// A new sticker in the list, as the page's ＋ makes it.
    static func stickersAdd(_ query: [String: String]) -> Outcome {
        let body = text(query, "text", limit: 2000) ?? ""
        let title = text(query, "title", limit: 200) ?? ""
        guard !body.isEmpty || !title.isEmpty else { return .failure("text= or title= is required") }
        var color = StickerColor.yellow
        if let raw = query["color"]?.lowercased(), !raw.isEmpty {
            guard let found = StickerColor(rawValue: raw) else {
                return .failure("color= must be one of \(StickerColor.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            color = found
        }
        return .success(stickerJSON(StickerStore.shared.add(title: title, body: body, color: color)))
    }

    /// A sticker's colour, text or title changed where it is: its place,
    /// position and date stay. What is not given stays as it was.
    static func stickersUpdate(_ query: [String: String]) -> Outcome {
        let store = StickerStore.shared
        guard let raw = query["id"], let id = UUID(uuidString: raw),
              let sticker = store.stickers.first(where: { $0.id == id }) else {
            return .failure("id= must be a sticker id from stickers/list")
        }
        guard query["color"] != nil || query["text"] != nil || query["title"] != nil else {
            return .failure("give at least one of color=, text=, title=")
        }
        if store.editingID == id { return .failure("this sticker is open in the panel's editor: close it first") }
        var color = sticker.color
        if let rawColor = query["color"] {
            guard let found = StickerColor(rawValue: rawColor.lowercased()) else {
                return .failure("color= must be one of \(StickerColor.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            color = found
        }
        let title = query["title"] == nil ? sticker.title : (text(query, "title", limit: 200) ?? "")
        let body = query["text"] == nil ? sticker.body : (text(query, "text", limit: 2000) ?? "")
        guard !(title.isEmpty && body.isEmpty) else { return .failure("a sticker needs text= or title=") }
        store.update(id, title: title, body: body, color: color)
        guard let updated = store.stickers.first(where: { $0.id == id }) else { return .failure("the sticker is gone") }
        return .success(stickerJSON(updated))
    }

    static func stickersDelete(_ query: [String: String]) -> Outcome {
        guard let raw = query["id"], let id = UUID(uuidString: raw),
              let sticker = StickerStore.shared.stickers.first(where: { $0.id == id }) else {
            return .failure("id= must be a sticker id from stickers/list")
        }
        StickerStore.shared.delete(id)
        return .success(["deleted": true, "title": sticker.title])
    }

    // MARK: Settings (a short white list)

    /// The panel pages by one name each, for `panel.<name>`.
    private static let pageKeys: [(key: String, item: EdgeDockItem)] = [
        ("calendar", .calendar), ("tasks", .tasks), ("projects", .projects), ("selfwork", .selfWork), ("avatar", .avatar),
        ("water", .water), ("state", .state), ("recorder", .recorder), ("stickers", .stickers), ("scratchpad", .scratchpad),
        ("dashboard", .dashboard)
    ]
    private static let awakeButtonsKey = "vorssaintPanelKeepAwakeDurations"
    private static var settingKeys: [String] {
        ["waterGoal", "awakeMinutes", "awakeButtons", "jarvis.importantOnly"] + pageKeys.map { "panel." + $0.key }
    }

    /// The panel's Keep awake chips, as the panel reads them.
    private static var awakeButtons: [Int] {
        let raw = UserDefaults.standard.string(forKey: awakeButtonsKey) ?? ""
        if raw.isEmpty { return [15, 30, 60, 120, 240, 480] }
        return raw.split(separator: ",").compactMap { Int($0) }.filter { (1...1440).contains($0) }
    }

    private static func settingValue(_ key: String) -> Any? {
        let defaults = UserDefaults.standard
        switch key {
        case "waterGoal": return WaterStore.shared.goal
        case "awakeMinutes": return Defaults.sanitizedDefaultDuration(defaults.integer(forKey: DefaultsKey.defaultDuration))
        case "awakeButtons": return awakeButtons
        case "jarvis.importantOnly": return JarvisIsland.importantOnly
        default:
            guard key.hasPrefix("panel."), let page = pageKeys.first(where: { "panel." + $0.key == key }) else { return nil }
            return EdgeDockItem.chosen(defaults).contains(page.item)
        }
    }

    /// `key=` one setting, or with none all of them.
    static func settingsGet(_ query: [String: String]) -> Outcome {
        if let key = query["key"], !key.isEmpty {
            guard let value = settingValue(key) else { return .failure("key= must be one of \(settingKeys.joined(separator: ", "))") }
            return .success(["key": key, "value": value])
        }
        var all: [String: Any] = [:]
        for key in settingKeys { all[key] = settingValue(key) }
        return .success(all)
    }

    /// `key=` and `value=`: waterGoal 500…6000 ml by 250; awakeMinutes the
    /// last pick, 0…1440 (0 without end); awakeButtons the panel's chips,
    /// 1–6 times of 1…1440 minutes, comma-separated; jarvis.importantOnly and panel.<page> 1 or 0.
    static func settingsSet(_ query: [String: String]) -> Outcome {
        guard let key = query["key"], settingValue(key) != nil else {
            return .failure("key= must be one of \(settingKeys.joined(separator: ", "))")
        }
        let raw = (query["value"] ?? "").trimmingCharacters(in: .whitespaces)
        let defaults = UserDefaults.standard
        switch key {
        case "waterGoal":
            guard let ml = Int(raw), WaterStore.goalRange.contains(ml), ml % WaterStore.goalStep == 0 else {
                return .failure("value= must be 500…6000 ml, by 250")
            }
            defaults.set(ml, forKey: DefaultsKey.waterGoal)
            WaterStore.shared.objectWillChange.send()
            DispatchQueue.main.async { EdgeDockService.shared.waterChanged() }
        case "awakeMinutes":
            guard let minutes = Int(raw), (0...1440).contains(minutes) else { return .failure("value= must be 0…1440") }
            defaults.set(minutes, forKey: DefaultsKey.defaultDuration)
            defaults.set(false, forKey: DefaultsKey.keepAwakeSwitchUsesUntil)
        case "awakeButtons":
            let parts = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let minutes = parts.compactMap { Int($0) }
            guard !parts.isEmpty, minutes.count == parts.count, (1...6).contains(Set(minutes).count),
                  minutes.allSatisfy({ (1...1440).contains($0) }) else {
                return .failure("value= must be 1–6 times in minutes, 1…1440, like 120,240")
            }
            defaults.set(Array(Set(minutes)).sorted().map(String.init).joined(separator: ","), forKey: awakeButtonsKey)
        case "jarvis.importantOnly":
            guard ["1", "0", "true", "false", "yes", "no"].contains(raw.lowercased()) else { return .failure("value= must be 1 or 0") }
            JarvisIsland.importantOnly = ["1", "true", "yes"].contains(raw.lowercased())
        default:
            guard let page = pageKeys.first(where: { "panel." + $0.key == key }) else { return .failure("unknown key") }
            guard ["1", "0", "true", "false", "yes", "no"].contains(raw.lowercased()) else { return .failure("value= must be 1 or 0") }
            let on = ["1", "true", "yes"].contains(raw.lowercased())
            var items = EdgeDockItem.chosen(defaults).filter { $0 != page.item }
            if on { items.append(page.item) }
            guard !items.isEmpty else { return .failure("the last page stays: the panel needs one") }
            EdgeDockItem.setChosen(items, defaults)
        }
        return .success(["key": key, "value": settingValue(key) ?? NSNull()])
    }
}
