// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// What Claude, ChatGPT and other neural networks may do here. They come
/// through the same links as Jarvis, by way of the `sfera-mcp` program inside
/// the app, but with a secret of their own: with it only the commands listed
/// here run, and only in the sections the person left open. Nothing here
/// deletes. Off until turned on; turning it off takes the secret away.
enum AIAccess {
    static let secretFile = "ai.txt"

    enum Section: String, CaseIterable, Identifiable {
        case tasks, ideas, projects, calendar, spheres, scratchpad, money, state

        var id: String { rawValue }

        var commands: [String] {
            switch self {
            case .tasks: return ["tasks/list", "tasks/add", "tasks/update", "tasks/schedule", "tasks/done", "tasks/undone", "tasks/subtask"]
            case .ideas: return ["ideas/list", "ideas/add", "ideas/update", "ideas/send"]
            case .projects: return ["projects/list", "projects/get", "projects/step"]
            case .calendar: return ["calendar/events", "calendar/add", "calendar/calendars"]
            case .spheres: return ["spheres/read", "spheres/points", "spheres/add", "spheres/sort", "spheres/gather"]
            case .scratchpad: return ["scratchpad/read", "scratchpad/add"]
            case .money: return ["finance/status", "finance/list", "finance/spend"]
            case .state: return ["state/history", "selfwork/list"]
            }
        }

        func title(_ ru: Bool) -> String {
            switch self {
            case .tasks: return ru ? "Задачи" : "Tasks"
            case .ideas: return ru ? "Идеи" : "Ideas"
            case .projects: return ru ? "Проекты" : "Projects"
            case .calendar: return ru ? "Календарь" : "Calendar"
            case .spheres: return ru ? "Сферы «Кто я есть»" : "The spheres of “Who I am”"
            case .scratchpad: return ru ? "Черновик" : "Scratchpad"
            case .money: return ru ? "Деньги" : "Money"
            case .state: return ru ? "Состояние и работа с собой" : "State and self-work"
            }
        }
    }

    /// Money, state and the scratchpad are opened by hand.
    static let openAtFirst: [Section] = [.tasks, .ideas, .projects, .calendar, .spheres]
    /// Says what is open; asked in any section.
    static let about = "ai/access"

    static func isOn(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: DefaultsKey.aiAccessOn) }

    static func open(_ defaults: UserDefaults = .standard) -> Set<Section> {
        guard let saved = defaults.stringArray(forKey: DefaultsKey.aiAccessSections) else { return Set(openAtFirst) }
        return Set(saved.compactMap(Section.init))
    }

    static func set(_ section: Section, open now: Bool, _ defaults: UserDefaults = .standard) {
        var all = open(defaults)
        if now { all.insert(section) } else { all.remove(section) }
        defaults.set(Section.allCases.filter(all.contains).map(\.rawValue), forKey: DefaultsKey.aiAccessSections)
    }

    /// Why a command is not let in; nil lets it.
    static func refusal(_ command: String, open: Set<Section>) -> String? {
        if command == about { return nil }
        guard let section = Section.allCases.first(where: { $0.commands.contains(command) }) else {
            return "not available to neural networks"
        }
        return open.contains(section) ? nil
            : "the section “\(section.title(false))” is closed: the person opens it in Sfera Guro → Settings → Neural networks"
    }

    static func accepts(_ given: String?, in folder: URL?, _ defaults: UserDefaults = .standard) -> Bool {
        isOn(defaults) && JarvisBridgeSecret.accepts(given, in: folder, name: secretFile)
    }

    /// The secret is there while it is on, and only then.
    static func settle(in folder: URL?, _ defaults: UserDefaults = .standard) {
        guard let folder else { return }
        if isOn(defaults) { _ = JarvisBridgeSecret.current(in: folder, name: secretFile) }
        else { try? FileManager.default.removeItem(at: folder.appendingPathComponent(secretFile)) }
    }
}
