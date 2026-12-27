import AppKit
import SwiftUI

/// Where a step can live: on its own in «Фокус», inside another step as its
/// action, or in a project of «Полка», in one of its blocks or outside them.
enum StepPlace: Equatable {
    case own
    case inside(UUID)
    case project(UUID, block: UUID?)
}

// MARK: - Menu entries

/// The entries that move a step or an action, the same on both pages. Two
/// levels stay two: a step with actions goes to a project with them, never
/// inside another step.
enum StepMoves {
    /// What moves `task`: out on its own, into a step, into a project.
    /// `onShelf` words them for the project page, which has its blocks beside.
    static func items(for task: DayTask, onShelf: Bool = false, moved: @escaping () -> Void) -> [NotchMenuItem] {
        // A self-work practice belongs to its program.
        guard task.programID == nil else { return [] }
        let store = TaskStore.shared, ru = L10n.shared.language == .ru
        let root = task.parentID.flatMap { id in store.tasks.first { $0.id == id } }
        var items: [NotchMenuItem] = []
        func go(_ place: StepPlace) {
            guard confirmed(task, place, ru) else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                store.move(task.id, to: place)
                if case .project(let shelf, let block) = place {
                    ProjectShelfStore.shared.setOpen(shelf, block.map { .block($0) } ?? .loose, true)
                }
            }
            moved()
        }

        if let root {
            // Out of a project's step it stays in that project, beside it.
            if let shelf = root.shelfID.flatMap(ProjectShelfStore.shared.shelf) {
                items.append(NotchMenuItem(title: ru ? "Вынести отдельным шагом" : "Take out as a step", symbol: "arrow.up.left") {
                    go(.project(shelf.id, block: root.blockID))
                })
                items.append(NotchMenuItem(title: ru ? "Вынести из проекта в «Фокус»" : "Take out of the project", symbol: "tray.and.arrow.up") {
                    go(.own)
                })
            } else {
                items.append(NotchMenuItem(title: ru ? "Вынести отдельным шагом" : "Take out as a step", symbol: "arrow.up.left") {
                    go(.own)
                })
            }
        }

        // Into a step.
        let into = root == nil ? (ru ? "Вложить в шаг" : "Put inside a step") : (ru ? "В другой шаг" : "To another step")
        if store.hasChildren(task.id) {
            items.append(NotchMenuItem(title: ru ? "Вложить в шаг — внутри есть действия" : "Put inside a step: it has actions",
                                       symbol: "arrow.right.to.line", enabled: false))
        } else {
            let targets = steps(for: task, home: task.shelfID ?? root?.shelfID, ru) { go(.inside($0)) }
            if !targets.isEmpty {
                items.append(NotchMenuItem(title: into, symbol: "arrow.right.to.line", children: targets))
            }
        }

        // Into a project, only while «Полка» is among the panel's buttons.
        guard onShelf || EdgeDockItem.chosen().contains(.projects) else { return items }
        let projects = ProjectShelfStore.shared.projects.filter { !onShelf || $0.id != task.shelfID }
        var places = projects.map { shelf -> NotchMenuItem in
            let here = task.parentID == nil && task.shelfID == shelf.id
            let blocks = shelf.blockList
            guard !blocks.isEmpty else {
                return NotchMenuItem(title: short(shelf.name), checked: here, symbol: "square.stack") {
                    if !here { go(.project(shelf.id, block: nil)) }
                }
            }
            let inBlock = here ? blocks.first { $0.id == task.blockID }?.id : nil
            let inside = blocks.map { block in
                NotchMenuItem(title: short(block.name), checked: inBlock == block.id) {
                    if inBlock != block.id { go(.project(shelf.id, block: block.id)) }
                }
            } + [.separator, NotchMenuItem(title: ru ? "Без блока" : "No block", checked: here && inBlock == nil) {
                if !here || inBlock != nil { go(.project(shelf.id, block: nil)) }
            }]
            return NotchMenuItem(title: short(shelf.name), checked: here, symbol: "square.stack", children: inside)
        }
        if !onShelf, task.parentID == nil, task.shelfID != nil {
            places += [.separator, NotchMenuItem(title: ru ? "Убрать из проекта" : "Take out of the project",
                                                 symbol: "tray.and.arrow.up") { go(.own) }]
        }
        if !places.isEmpty {
            items.append(NotchMenuItem(title: onShelf ? (ru ? "В другой проект" : "To another project") : (ru ? "В проект" : "To a project"),
                                       symbol: "square.stack.3d.up", children: places))
        }
        if onShelf {
            items.append(NotchMenuItem(title: ru ? "Убрать из проекта в «Фокус»" : "Take out of the project",
                                       symbol: "tray.and.arrow.up") { go(.own) })
        }
        return items
    }

    /// The steps it can go into: its own project's first, then the near
    /// ones, those that can wait, and the daily ones, whose actions repeat.
    private static func steps(for task: DayTask, home: UUID?, _ ru: Bool, choose: @escaping (UUID) -> Void) -> [NotchMenuItem] {
        let store = TaskStore.shared
        func fits(_ step: DayTask) -> Bool {
            step.id != task.id && step.id != task.parentID && step.programID == nil && (step.daily || !step.isDone(on: store.today))
        }
        let mine = home == nil ? [] : (store.near + store.later).filter { $0.shelfID == home && fits($0) }
        let taken = Set(mine.map(\.id))
        let groups: [(String, [DayTask])] = [
            (ru ? "В этом проекте" : "In this project", mine),
            (ru ? "Ближайшие" : "Near", store.near.filter { fits($0) && !taken.contains($0.id) }),
            (ru ? "Несрочные" : "Can wait", store.later.filter { fits($0) && !taken.contains($0.id) }),
            (ru ? "Каждый день" : "Every day", store.daily.filter(fits)),
        ]
        var items: [NotchMenuItem] = []
        for (title, list) in groups where !list.isEmpty {
            if !items.isEmpty { items.append(.separator) }
            items.append(NotchMenuItem(title: title, enabled: false))
            items += list.map { step in NotchMenuItem(title: short(step.title)) { choose(step.id) } }
        }
        return items
    }

    /// An action has no time of its own: a step with one in the «Я» calendar
    /// is asked about before its event goes.
    private static func confirmed(_ task: DayTask, _ place: StepPlace, _ ru: Bool) -> Bool {
        guard case .inside = place, let schedule = task.schedule else { return true }
        let alert = NSAlert()
        alert.messageText = ru ? "Убрать «\(task.title)» из календаря?" : "Take «\(task.title)» off the calendar?"
        alert.informativeText = ru
            ? "У действия внутри шага нет своего времени. Событие на \(schedule.clock) уйдёт из календаря «Я», остальное сохранится."
            : "An action inside a step has no time of its own. Its event at \(schedule.clock) leaves the «Я» calendar; the rest stays."
        alert.addButton(withTitle: ru ? "Перенести" : "Move")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// A name that keeps the menu narrow.
    private static func short(_ name: String) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "—" }
        return name.count > 36 ? name.prefix(35).trimmingCharacters(in: .whitespaces) + "…" : name
    }
}
