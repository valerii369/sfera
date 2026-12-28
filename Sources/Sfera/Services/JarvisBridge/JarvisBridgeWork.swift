// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// Editing Focus for Jarvis: a task's fields and time, a subtask, a step of
/// a project, and an idea sent to the tasks or reworded. Each goes through
/// the store the panel uses, so the panel and the calendar follow.
extension JarvisBridge {
    // MARK: Tasks

    /// Changes only what is given: `title`, `minutes` (0 clears), `note`
    /// (empty clears), `later` 1/0, `area`.
    static func tasksUpdate(_ query: [String: String]) -> Outcome {
        let store = TaskStore.shared
        let found: DayTask
        switch task(query) { case .success(let value): found = value; case .failure(let error): return .failure(error.message) }
        if store.editingID == found.id { return .failure("\(found.title) is open in the panel's editor: close it first") }
        if found.programID != nil, query["title"] != nil { return .failure("a self-work practice is renamed in its program") }
        if found.breath != nil, query["minutes"] != nil { return .failure("its minutes follow its practice: change them in the panel") }
        if found.parentID != nil, query["note"] != nil { return .failure("a subtask has no note") }
        var title = found.title
        if query["title"] != nil {
            guard let value = text(query, "title", limit: 200) else { return .failure("title= cannot be empty") }
            title = value
        }
        var minutes = found.minutes
        if let raw = query["minutes"], !raw.isEmpty {
            guard let value = Int(raw), (0...600).contains(value) else { return .failure("minutes= must be 0…600 (0 clears)") }
            minutes = value == 0 ? nil : value
        }
        let newArea: TaskArea?
        switch area(query) { case .success(let value): newArea = value; case .failure(let error): return .failure(error.message) }
        if flag(query, "later"), found.parentID != nil || found.daily {
            return .failure("only a one-off task can go to later")
        }
        let later: Bool? = query["later"].map { _ in flag(query, "later") }
        store.update(found.id, title: title, minutes: minutes, daily: found.daily, weight: found.weight,
                     breath: found.breath, area: newArea, later: later)
        if query["note"] != nil {
            let note = text(query, "note", limit: 2000)
            store.amend(found.id) { $0.note = note }
        }
        guard let now = store.tasks.first(where: { $0.id == found.id }) else { return .failure("not saved") }
        return .success(taskJSON(now, store: store))
    }

    /// A task's time in the calendar «Я», as its calendar menu sets it:
    /// `time=HH:MM`, `date=YYYY-MM-DD` (a one-off task; today by default),
    /// `alert=` none, 0, 5 or 15 minutes before. `time=none` takes it out.
    static func tasksSchedule(_ query: [String: String]) -> Outcome {
        let store = TaskStore.shared
        let found: DayTask
        switch task(query) { case .success(let value): found = value; case .failure(let error): return .failure(error.message) }
        guard found.parentID == nil else { return .failure("a subtask has no time of its own") }
        if store.editingID == found.id { return .failure("\(found.title) is open in the panel's editor: close it first") }
        guard let raw = query["time"]?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty else {
            return .failure("time= is required (HH:MM, or none)")
        }
        if raw == "none" || raw == "0" {
            store.amend(found.id) { $0.schedule = nil }
        } else {
            let parts = raw.split(separator: ":")
            guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
                  (0...23).contains(hour), (0...59).contains(minute) else { return .failure("time= must be like 15:30") }
            var schedule = found.schedule ?? TaskSchedule()
            schedule.time = hour * 60 + minute
            // A repeat already chosen in the panel stays; a new time repeats
            // daily for a daily task and comes once for a one-off.
            if found.schedule == nil { schedule.repeats = found.daily ? .daily : .once }
            if let day = query["date"], !day.isEmpty {
                guard schedule.repeats == .once else { return .failure("date= is for a one-time task; this one repeats") }
                guard let parsed = parseTime(day), parsed.dayOnly else { return .failure("date= must be YYYY-MM-DD") }
                guard parsed.date >= Calendar.current.startOfDay(for: Date()) else { return .failure("date= is in the past") }
                schedule.date = parsed.date
            } else if schedule.repeats == .once,
                      found.schedule == nil || schedule.date < Calendar.current.startOfDay(for: Date()) {
                schedule.date = Date()
            }
            if let alert = query["alert"]?.lowercased(), !alert.isEmpty {
                switch alert {
                case "none": schedule.alert = nil
                case "0", "5", "15": schedule.alert = Int(alert)
                default: return .failure("alert= must be none, 0, 5 or 15")
                }
            }
            let chosen = schedule
            store.amend(found.id) { $0.schedule = chosen }
        }
        guard let now = store.tasks.first(where: { $0.id == found.id }) else { return .failure("not saved") }
        return .success(taskJSON(now, store: store))
    }

    /// A subtask under `parent=`, as the task's ＋ adds one.
    static func tasksSubtask(_ query: [String: String]) -> Outcome {
        let store = TaskStore.shared
        guard let raw = query["parent"], let id = UUID(uuidString: raw),
              let parent = store.tasks.first(where: { $0.id == id }) else { return .failure("parent= must be a task id") }
        guard parent.parentID == nil else { return .failure("a subtask cannot have subtasks") }
        guard let title = text(query, "title", limit: 200) else { return .failure("title= is required") }
        var minutes: Int?
        if let value = query["minutes"], !value.isEmpty {
            guard let number = Int(value), (1...600).contains(number) else { return .failure("minutes= must be 1…600") }
            minutes = number
        }
        let child = store.add(title: title, minutes: minutes, daily: parent.daily, parent: parent.id, weight: 5)
        guard let task = store.tasks.first(where: { $0.id == child }) else { return .failure("not added") }
        return .success(taskJSON(task, store: store))
    }

    // MARK: Projects

    /// The open project `id=` or `name=` names: exactly, else the one name containing it.
    private static func openProject(_ query: [String: String], holds what: String) -> Result<ProjectShelf, BridgeError> {
        let shelves = ProjectShelfStore.shared
        let shelf: ProjectShelf
        if let raw = query["id"], !raw.isEmpty {
            guard let id = UUID(uuidString: raw), let found = shelves.shelf(id) else { return .failure(BridgeError("no project \(raw)")) }
            guard found.finished == nil else { return .failure(BridgeError("\(found.name) is finished")) }
            shelf = found
        } else if let name = text(query, "name", limit: 200)?.lowercased() {
            let open = shelves.projects
            let exact = open.filter { $0.name.lowercased() == name }
            let partial = open.filter { $0.name.lowercased().contains(name) }
            guard let found = exact.first ?? (partial.count == 1 ? partial.first : nil) else {
                return .failure(BridgeError(partial.count > 1 ? "several projects match: \(partial.map(\.name).joined(separator: ", "))"
                                                              : "no open project named \(name)"))
            }
            shelf = found
        } else {
            return .failure(BridgeError("id= or name= is required"))
        }
        guard shelf.kind == .project else { return .failure(BridgeError("\(shelf.name) is a collection: it has no \(what)")) }
        return .success(shelf)
    }

    /// A new project, or the open one already named so: a second is not made.
    /// `note=` becomes a note «Описание» in a new project's first folder.
    static func projectsCreate(_ query: [String: String]) -> Outcome {
        let store = ProjectShelfStore.shared
        guard let name = text(query, "name", limit: 200) else { return .failure("name= is required") }
        let note = text(query, "note", limit: pointNoteLimit)
        if let found = store.projects.first(where: { $0.name.lowercased() == name.lowercased() }) {
            var reply: [String: Any] = ["id": found.id.uuidString, "name": found.name, "created": false]
            if note != nil { reply["noteSaved"] = false }
            return .success(reply)
        }
        let id = store.create(name: name, kind: .project, color: 0)
        var reply: [String: Any] = ["id": id.uuidString, "name": name, "created": true]
        if let note, let folder = store.shelf(id)?.folders.first {
            let item = store.addNote(id, folder.id)
            store.amendItem(id, item) { $0.title = L10n.shared.language == .ru ? "Описание" : "About"; $0.body = note }
            reply["noteSaved"] = true
        }
        return .success(reply)
    }

    private static let pointNoteLimit = 4000

    /// A point of an open project: `title=` short, `note=` its words. With
    /// `point=` (its id or number), or a title already there, that point is
    /// changed instead of a second one being added. It is never a step.
    static func projectsPoint(_ query: [String: String]) -> Outcome {
        let store = ProjectShelfStore.shared
        let shelf: ProjectShelf
        switch openProject(query, holds: "points") { case .success(let found): shelf = found; case .failure(let error): return .failure(error.message) }
        let title = text(query, "title", limit: 200), note = text(query, "note", limit: pointNoteLimit)
        let list = shelf.pointList
        var known: UUID?
        var newTitle: String?
        if let raw = query["point"]?.trimmingCharacters(in: .whitespaces), !raw.isEmpty {
            let found = Int(raw).map { list.indices.contains($0 - 1) ? list[$0 - 1] : nil } ?? list.first { $0.id == UUID(uuidString: raw) }
            guard let found else { return .failure("no point \(raw) in \(shelf.name); it has \(list.count)") }
            guard title != nil || note != nil else { return .failure("title= or note= is required") }
            known = found.id
            newTitle = title
        } else {
            guard let title else { return .failure("title= is required") }
            known = list.first { $0.title.lowercased() == title.lowercased() }?.id
        }
        let id: UUID
        if let known {
            id = known
            store.amendItem(shelf.id, known) { point in
                if let newTitle { point.title = newTitle }
                if let note { point.body = note }
            }
        } else {
            id = store.addPoint(shelf.id, title: title ?? "", body: note ?? "")
        }
        guard let now = store.shelf(shelf.id)?.pointList, let index = now.firstIndex(where: { $0.id == id }) else { return .failure("not added") }
        var reply: [String: Any] = ["id": id.uuidString, "number": index + 1, "title": now[index].title,
                                    "project": shelf.name, "created": known == nil]
        if let given = query["note"]?.trimmingCharacters(in: .whitespacesAndNewlines), given.count > pointNoteLimit { reply["cut"] = true }
        return .success(reply)
    }

    /// A new step of a project: `id=` or `name=` names the project, `block=`
    /// (a block's name or id) the card, none the steps in no block.
    static func projectsStep(_ query: [String: String]) -> Outcome {
        let shelf: ProjectShelf
        switch openProject(query, holds: "steps") { case .success(let found): shelf = found; case .failure(let error): return .failure(error.message) }
        guard let title = text(query, "title", limit: 200) else { return .failure("title= is required") }
        var block: UUID?
        if let raw = query["block"]?.trimmingCharacters(in: .whitespaces), !raw.isEmpty {
            let blocks = shelf.blockList
            if let id = UUID(uuidString: raw), blocks.contains(where: { $0.id == id }) {
                block = id
            } else {
                let lower = raw.lowercased()
                let exact = blocks.filter { $0.name.lowercased() == lower }
                let partial = blocks.filter { $0.name.lowercased().contains(lower) }
                guard let found = exact.first ?? (partial.count == 1 ? partial.first : nil) else {
                    return .failure("no block \(raw) in \(shelf.name); blocks: \(blocks.map(\.name).joined(separator: ", "))")
                }
                block = found.id
            }
        }
        var minutes: Int?
        if let value = query["minutes"], !value.isEmpty {
            guard let number = Int(value), (1...600).contains(number) else { return .failure("minutes= must be 1…600") }
            minutes = number
        }
        let tasks = TaskStore.shared
        let id = tasks.addStep(shelf.id, block: block, title: title, minutes: minutes)
        guard let step = tasks.tasks.first(where: { $0.id == id }) else { return .failure("not added") }
        var reply = taskJSON(step, store: tasks)
        reply["project"] = shelf.name
        if let block, let name = shelf.blockList.first(where: { $0.id == block })?.name { reply["block"] = name }
        return .success(reply)
    }

    // MARK: Ideas

    /// The idea becomes a task, its steps the subtasks, as its «В задачи»
    /// does: `area=` general, state or money; without it, the idea's own
    /// area, else general.
    static func ideasSend(_ query: [String: String]) -> Outcome {
        guard let raw = query["id"], let id = UUID(uuidString: raw), IdeaStore.shared.idea(id) != nil else {
            return .failure("id= must be an idea id")
        }
        let chosen: TaskArea?
        switch area(query) { case .success(let value): chosen = value; case .failure(let error): return .failure(error.message) }
        if IdeaStore.shared.openID == id { return .failure("the idea is open in the panel: close it first") }
        guard let taskID = IdeaStore.shared.send(id, to: chosen ?? IdeaStore.shared.idea(id)?.area ?? .general),
              let task = TaskStore.shared.tasks.first(where: { $0.id == taskID }) else { return .failure("not sent") }
        return .success(taskJSON(task, store: TaskStore.shared))
    }

    /// Rewords an idea: `title=`, `note=` (empty clears), `area=`.
    static func ideasUpdate(_ query: [String: String]) -> Outcome {
        let store = IdeaStore.shared
        guard let raw = query["id"], let id = UUID(uuidString: raw), store.idea(id) != nil else {
            return .failure("id= must be an idea id")
        }
        if store.openID == id { return .failure("the idea is open in the panel: close it first") }
        var title: String?
        if query["title"] != nil {
            guard let value = text(query, "title", limit: 200) else { return .failure("title= cannot be empty") }
            title = value
        }
        let newArea: TaskArea?
        switch area(query) { case .success(let value): newArea = value; case .failure(let error): return .failure(error.message) }
        let note = query["note"] != nil ? (text(query, "note", limit: 4000) ?? "") : nil
        guard title != nil || note != nil || newArea != nil else { return .failure("nothing to change: title=, note= or area=") }
        store.update(id) { idea in
            if let title { idea.title = title }
            if let note { idea.note = note }
            if let newArea { idea.area = newArea }
        }
        guard let idea = store.idea(id) else { return .failure("not saved") }
        return .success(ideaJSON(idea))
    }

    // MARK: Payments

    private static func paymentJSON(_ record: PaymentRecord) -> [String: Any] {
        ["id": record.id.uuidString, "amount": record.amount, "currency": record.currency,
         "product": record.product, "source": record.source, "at": timeFormat.string(from: record.date)]
    }

    /// One day's payments and their sum per currency, with the sum as said.
    private static func paymentDay(_ date: Date) -> [String: Any] {
        let list = PaymentLedger.shared.day(date)
        var totals: [String: Double] = [:]
        for record in list { totals[record.currency, default: 0] += record.amount }
        let said = totals.keys.sorted().map { code -> String in
            let amount = ((totals[code] ?? 0) * 100).rounded() / 100
            return PaymentCurrency(rawValue: code)?.total(amount) ?? "\(amount) \(code)"
        }
        return ["date": dayFormat.string(from: date), "count": list.count, "totals": totals,
                "said": said.joined(separator: " + "), "payments": list.map(paymentJSON)]
    }

    /// A payment that came in, kept for the day's sum and shown as the
    /// payment card (`show=0` keeps it quiet): `amount`, `currency`? (USD,
    /// EUR, GBP, RUB, UAH, KZT; else the one chosen in Settings), `product`?,
    /// `source`?.
    static func paymentsAdd(_ query: [String: String]) -> Outcome {
        let amount: Double, currency: String?
        switch Self.amount(query["amount"]) { case .success(let value): amount = value; case .failure(let error): return .failure(error.message) }
        switch currencyCode(query["currency"]) { case .success(let code): currency = code; case .failure(let error): return .failure(error.message) }
        let ru = L10n.shared.language == .ru
        let payment = Payment(amount: amount, currency: currency, product: text(query, "product", limit: 200) ?? "",
                              source: text(query, "source", limit: 100) ?? (ru ? "Джарвис" : "Jarvis"))
        let record = PaymentLedger.shared.add(payment)
        if query["show"] == nil || flag(query, "show") { PaymentAlertService.shared.announce(payment) }
        var reply = paymentDay(Date())
        reply["added"] = paymentJSON(record)
        return .success(reply)
    }

    /// `date=YYYY-MM-DD`, today by default.
    static func paymentsDay(_ query: [String: String]) -> Outcome {
        var date = Date()
        if let raw = query["date"], !raw.isEmpty {
            guard let parsed = parseTime(raw), parsed.dayOnly else { return .failure("date= must be YYYY-MM-DD") }
            date = parsed.date
        }
        return .success(paymentDay(date))
    }

    static func paymentsDelete(_ query: [String: String]) -> Outcome {
        guard let raw = query["id"], let id = UUID(uuidString: raw) else { return .failure("id= must be a payment id") }
        guard let record = PaymentLedger.shared.delete(id) else { return .failure("no payment \(raw)") }
        return .success(["deleted": true, "amount": record.amount, "currency": record.currency])
    }
}
