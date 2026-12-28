// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// What a neural network is offered. Lists of new things go in one call and
/// come back with what became of each, so half a failure is seen as half.
enum SferaTools {
    private static let area = Schema.string("Part of life: general, state (one's own state) or money", oneOf: ["general", "state", "money"])
    private static let minutes = Schema.integer("How long it takes, in minutes", 1...600)
    private static func id(_ what: String) -> JSON { Schema.string("Id of the \(what), from its list", max: 60) }
    private static let period = Schema.string("Which time; this month when left out",
                                              oneOf: ["today", "yesterday", "week", "days30", "month", "lastmonth", "quarter", "year", "all"])

    static let all: [Tool] = [
        Tool(name: "sfera_status", title: "Что открыто в Sfera Guro",
             about: "Today's date and time on this Mac, and which sections of Sfera Guro are open to you. Call it first when unsure.",
             input: Schema.object([:]), readOnly: true) { _, call in try call("ai/access", [:]).get() },

        // Tasks
        Tool(name: "sfera_tasks_list", title: "Посмотреть задачи",
             about: "The person's tasks with ids, minutes, times and subtasks.",
             input: Schema.object(["when": Schema.string("today (default), near, later, daily or all", oneOf: ["today", "near", "later", "daily", "all"])]),
             readOnly: true) { try $1("tasks/list", words($0)).get() },
        Tool(name: "sfera_tasks_add", title: "Добавить задачи",
             about: "Adds tasks, several in one call, each with its subtasks if any. Look at sfera_tasks_list first so nothing is doubled.",
             input: Schema.object(["tasks": Schema.list("New tasks, in order", Schema.object([
                "title": Schema.string("Short and to the point"), "minutes": minutes, "area": area,
                "daily": Schema.flag("Comes back every day"), "later": Schema.flag("Not for now: goes to “later”"),
                "subtasks": Schema.list("Steps inside it", Schema.object(["title": Schema.string("The step"), "minutes": minutes], required: ["title"]), 1...20)
             ], required: ["title"]), 1...40)], required: ["tasks"])) { given, call in
                try each(given["tasks"]) { item in
                    var task = item
                    let steps = task.removeValue(forKey: "subtasks")
                    let made = try call("tasks/add", words(task)).get()
                    guard let steps, let parent = (made as? JSON)?["id"] as? String else { return made }
                    return ["task": made, "subtasks": try each(steps) { try call("tasks/subtask", words($0).merging(["parent": parent]) { $1 }).get() }]
                }
             },
        Tool(name: "sfera_task_update", title: "Изменить задачу",
             about: "Changes only what is given.",
             input: Schema.object(["id": id("task"), "title": Schema.string("New title"), "minutes": Schema.integer("Minutes; 0 clears", 0...600),
                                   "note": Schema.string("Note; empty clears", max: 2000), "later": Schema.flag("Puts a one-off task to “later” or back"), "area": area],
                                  required: ["id"]), idempotent: true) { try $1("tasks/update", words($0)).get() },
        Tool(name: "sfera_task_schedule", title: "Поставить задаче время",
             about: "Gives a task a time in the person's calendar, or takes it out with time none. Look at sfera_calendar_events first for free time.",
             input: Schema.object(["id": id("task"), "time": Schema.string("HH:MM, or none", max: 5), "date": Schema.string("YYYY-MM-DD; today when left out", max: 10),
                                   "alert": Schema.string("Reminder, minutes before", oneOf: ["none", "0", "5", "15"])], required: ["id", "time"]),
             idempotent: true) { try $1("tasks/schedule", words($0)).get() },
        Tool(name: "sfera_task_done", title: "Отметить задачу",
             about: "Ticks a task off, or takes the tick back. Only when the person says it is done.",
             input: Schema.object(["id": id("task"), "done": Schema.flag("true ticks it, false takes the tick back")], required: ["id", "done"]),
             idempotent: true) { given, call in
                try call((given["done"] as? Bool) == true ? "tasks/done" : "tasks/undone", words(given.filter { $0.key != "done" })).get()
             },

        // Ideas
        Tool(name: "sfera_ideas_list", title: "Посмотреть идеи", about: "The person's ideas with ids, notes and steps, newest first.",
             input: Schema.object([:]), readOnly: true) { _, call in ["ideas": try call("ideas/list", [:]).get()] },
        Tool(name: "sfera_ideas_add", title: "Добавить идеи", about: "Adds ideas, several in one call.",
             input: Schema.object(["ideas": Schema.list("New ideas", Schema.object([
                "title": Schema.string("A few words"), "text": Schema.string("The idea in full", max: 2000), "area": area
             ], required: ["text"]), 1...40)], required: ["ideas"])) { given, call in try each(given["ideas"]) { try call("ideas/add", words($0)).get() } },
        Tool(name: "sfera_idea_update", title: "Изменить идею", about: "Changes only what is given.",
             input: Schema.object(["id": id("idea"), "title": Schema.string("New title"), "note": Schema.string("Note; empty clears", max: 2000), "area": area],
                                  required: ["id"]), idempotent: true) { try $1("ideas/update", words($0)).get() },
        Tool(name: "sfera_idea_to_task", title: "Сделать из идеи задачу",
             about: "The idea becomes a task, its steps subtasks, and leaves the list of ideas.",
             input: Schema.object(["id": id("idea"), "area": area], required: ["id"])) { try $1("ideas/send", words($0)).get() },

        // Projects
        Tool(name: "sfera_projects_list", title: "Посмотреть проекты", about: "Projects and collections with ids and how far they are.",
             input: Schema.object(["kind": Schema.string("projects (default), collections, finished or all", oneOf: ["projects", "collections", "finished", "all"])]),
             readOnly: true) { ["projects": try $1("projects/list", words($0)).get()] },
        Tool(name: "sfera_project_get", title: "Открыть проект", about: "One project or collection: its blocks, steps and folders.",
             input: Schema.object(["id": id("project")], required: ["id"]), readOnly: true) { try $1("projects/get", words($0)).get() },
        Tool(name: "sfera_project_add_steps", title: "Добавить шаги в проект",
             about: "Adds steps to an open project, in order. A block has to be there already.",
             input: Schema.object(["id": id("project"), "steps": Schema.list("New steps", Schema.object([
                "title": Schema.string("The step"), "minutes": minutes, "block": Schema.string("Name or id of the project's block; none, outside blocks")
             ], required: ["title"]), 1...40)], required: ["id", "steps"])) { given, call in
                try each(given["steps"]) { try call("projects/step", words($0).merging(["id": given["id"] as? String ?? ""]) { $1 }).get() }
             },

        // Calendar
        Tool(name: "sfera_calendar_events", title: "Посмотреть календарь", about: "Events of up to 31 days, with ids and times.",
             input: Schema.object(["date": Schema.string("First day, YYYY-MM-DD; today when left out", max: 10), "days": Schema.integer("How many days; 1 when left out", 1...31)]),
             readOnly: true) { try $1("calendar/events", words($0)).get() },
        Tool(name: "sfera_calendar_calendars", title: "Посмотреть календари", about: "The calendars an event can be written to; default is the one used when none is named.",
             input: Schema.object([:]), readOnly: true) { _, call in ["calendars": try call("calendar/calendars", [:]).get()] },
        Tool(name: "sfera_calendar_add", title: "Добавить события",
             about: "Writes events into the person's real calendar. Agree on the times with the person first, and look at sfera_calendar_events for what is there.",
             input: Schema.object(["events": Schema.list("New events", Schema.object([
                "title": Schema.string("Title", max: 300), "start": Schema.string("YYYY-MM-DDTHH:MM local time, or YYYY-MM-DD for a whole day", max: 40),
                "end": Schema.string("Same form as start", max: 40), "minutes": Schema.integer("Instead of end; 60 when both are left out", 1...1440),
                "allday": Schema.flag("Whole day"), "calendar": Schema.string("Calendar title"), "note": Schema.string("Note", max: 2000), "location": Schema.string("Place"),
                "repeat": Schema.string("How it repeats", oneOf: ["none", "daily", "weekdays", "weekly", "monthly", "yearly"]),
                "days": Schema.string("For weekly: mon,wed,fri", max: 40), "alerts": Schema.string("Minutes before, like 10,60", max: 40)
             ], required: ["title", "start"]), 1...20)], required: ["events"])) { given, call in try each(given["events"]) { try call("calendar/add", words($0)).get() } },

        // Spheres
        Tool(name: "sfera_spheres_read", title: "Посмотреть сферы",
             about: "“Who I am”: the person's points about themselves, sorted into spheres and not yet sorted, with ids. `best` is both how many spheres there are at most and how many points suit a sphere; `missing` names spheres the whole is built on that are not there yet.",
             input: Schema.object([:]), readOnly: true) { _, call in try call("spheres/read", [:]).get() },
        Tool(name: "sfera_spheres_add_points", title: "Добавить пункты о себе",
             about: "Adds points to “Who I am”, unsorted, in the person's own words. Those already there are skipped.",
             input: Schema.object(["points": Schema.list("One thought each", Schema.string("The point", max: 300), 1...60)], required: ["points"]), idempotent: true) { given, call in
                try call("spheres/points", ["text": lines(given["points"])]).get()
             },
        Tool(name: "sfera_spheres_add", title: "Добавить сферы",
             about: "Adds empty spheres by name, up to 8 in all: what the whole cannot happen without. One to three words each.",
             input: Schema.object(["names": Schema.list("Names", Schema.string("The name", max: 60), 1...8)], required: ["names"]), idempotent: true) { given, call in
                try call("spheres/add", ["text": lines(given["names"])]).get()
             },
        Tool(name: "sfera_spheres_sort", title: "Разложить пункты по сферам",
             about: "Puts points into spheres by meaning, their words unchanged. New spheres are made by name, up to 8 in all; use the names already there. Points sorted before stay where they are unless everything is true, which only the person can ask for. A copy of the sorting before is kept.",
             input: Schema.object(["spheres": Schema.list("Where the points go", Schema.object([
                "name": Schema.string("The sphere", max: 60), "points": Schema.list("Ids of points", Schema.string("Id", max: 60), 1...300)
             ], required: ["name", "points"]), 1...8), "everything": Schema.flag("Also move points sorted before")], required: ["spheres"]), idempotent: true) { given, call in
                try call("spheres/sort", ["plan": try plan(given["spheres"]), "all": given["everything"] as? Bool == true ? "1" : "0"]).get()
             },
        Tool(name: "sfera_spheres_gather", title: "Собрать главные пункты",
             about: "Gathers points into main ones: ideally 8 spheres with 8 main points each. A main point is a short strong phrase in the person's words; `from` holds the ids of the points it stands for, which stay inside it, and is empty for one you wrote yourself. Every point of the person's belongs under exactly one. Show the person the plan and get their yes first. When points are sorted already, again must be true. A copy of the sorting before is kept.",
             input: Schema.object(["spheres": Schema.list("The spheres", Schema.object([
                "name": Schema.string("The sphere", max: 60), "main": Schema.list("Main points", Schema.object([
                    "text": Schema.string("The main point, up to 60 characters is best", max: 300), "from": Schema.list("Ids of the points inside", Schema.string("Id", max: 60), 0...300)
                ], required: ["text", "from"]), 1...30)
             ], required: ["name", "main"]), 1...8), "again": Schema.flag("Gather anew over a sorting that is there")], required: ["spheres"])) { given, call in
                try call("spheres/gather", ["plan": try plan(given["spheres"]), "again": given["again"] as? Bool == true ? "1" : "0"]).get()
             },

        // Closed until the person opens them
        Tool(name: "sfera_scratchpad_read", title: "Прочитать черновик", about: "The text of the open scratchpad tab: often a raw list to be put in order.",
             input: Schema.object([:]), readOnly: true) { _, call in try call("scratchpad/read", [:]).get() },
        Tool(name: "sfera_scratchpad_add", title: "Дописать в черновик", about: "Adds text at the end of the open scratchpad tab; nothing is erased.",
             input: Schema.object(["text": Schema.string("What to add", max: 5000)], required: ["text"])) { try $1("scratchpad/add", words($0)).get() },
        Tool(name: "sfera_money_status", title: "Посмотреть деньги", about: "Wallets, goals, income and spending by category, and limits.",
             input: Schema.object(["period": period]), readOnly: true) { try $1("finance/status", words($0)).get() },
        Tool(name: "sfera_money_list", title: "Посмотреть траты", about: "Single operations, newest first.",
             input: Schema.object(["period": period, "category": Schema.string("Category id or name"), "limit": Schema.integer("How many; 50 when left out", 1...200)]),
             readOnly: true) { try $1("finance/list", words($0)).get() },
        Tool(name: "sfera_money_spend", title: "Записать траты", about: "Writes down money already spent; pays nothing. Several in one call.",
             input: Schema.object(["spendings": Schema.list("What was spent", Schema.object([
                "amount": Schema.number("How much, above zero"), "note": Schema.string("On what"), "currency": Schema.string("Code like USD; the main one when left out", max: 10),
                "category": Schema.string("Category id or name"), "date": Schema.string("YYYY-MM-DD; today when left out", max: 10)
             ], required: ["amount", "note"]), 1...40)], required: ["spendings"])) { given, call in try each(given["spendings"]) { try call("finance/spend", words($0)).get() } },
        Tool(name: "sfera_state_history", title: "Посмотреть состояние", about: "How the person felt, 0 to 10, day by day.",
             input: Schema.object(["days": Schema.integer("Last days; 7 when left out", 1...31), "month": Schema.string("Or a month, YYYY-MM", max: 7)]),
             readOnly: true) { try $1("state/history", words($0)).get() },
        Tool(name: "sfera_selfwork_list", title: "Посмотреть работу с собой", about: "Beliefs the person works on, and how it goes.",
             input: Schema.object([:]), readOnly: true) { _, call in ["selfwork": try call("selfwork/list", [:]).get()] },
    ]

    // MARK: Arguments

    /// JSON values as the app's commands take them: text, `1`/`0`, numbers.
    static func words(_ given: JSON) -> [String: String] {
        given.compactMapValues { value in
            if value is NSNull { return nil }
            if let text = value as? String { return text }
            guard let number = value as? NSNumber else { return nil }
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "1" : "0" }
            return number.stringValue
        }
    }

    private static func lines(_ given: Any?) -> String {
        (given as? [String] ?? []).map { $0.components(separatedBy: .newlines).joined(separator: " ") }.joined(separator: "\n")
    }

    private static func plan(_ given: Any?) throws -> String {
        guard let given, let data = try? JSONSerialization.data(withJSONObject: given, options: [.withoutEscapingSlashes]) else { throw ToolError("the plan could not be read") }
        return String(decoding: data, as: UTF8.self)
    }

    /// Every item on its own; the call fails only when nothing went through.
    private static func each(_ given: Any?, _ body: (JSON) throws -> Any) throws -> JSON {
        var done: [Any] = [], failed: [JSON] = []
        for (index, item) in (given as? [JSON] ?? []).enumerated() {
            do { done.append(try body(item)) }
            catch let error as ToolError { failed.append(["item": index + 1, "title": item["title"] ?? item["text"] ?? item["note"] ?? "", "error": error.message]) }
        }
        if done.isEmpty, let first = failed.first?["error"] as? String { throw ToolError(first) }
        return failed.isEmpty ? ["done": done] : ["done": done, "failed": failed]
    }
}
