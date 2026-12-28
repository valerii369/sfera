import SwiftUI
import AppKit

// MARK: - Model

/// One step of an idea: what has to be done, in order.
struct IdeaStep: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
}

/// An idea before it is work: a name, a few words about it and its steps.
/// Sent to the tasks, it becomes a task with the steps as subtasks.
struct Idea: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String = ""
    var note: String = ""
    var steps: [IdeaStep] = []
    var created = Date()
    /// The task it became, once sent.
    var taskID: UUID?
    /// The part of the tasks it is meant for; chosen any time, or on sending.
    var area: TaskArea?
    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && steps.allSatisfy { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

// MARK: - Store

/// Every idea, kept in Application Support as ideas.json.
final class IdeaStore: ObservableObject {
    static let shared = IdeaStore()

    @Published private(set) var ideas: [Idea] = []
    /// The idea open on the page; none, the list.
    @Published private(set) var openID: UUID?
    private var loaded = false

    private let file = RecordFile<[Idea]>("ideas.json")

    private init() { load() }

    private func load() {
        guard !loaded else { return }
        loaded = true
        // The open one's page writes its words back as they are typed.
        if let saved = file.open(now: { [unowned self] in ideas }, busy: { [unowned self] in openID != nil },
                                 replace: { [unowned self] in ideas = $0 }) { ideas = saved }
        tidySent()
    }

    /// An idea once sent lives on as its task: its words go with it, a
    /// nameless one is named from them, and it leaves the ideas.
    private func tidySent() {
        Records.shared.together {
            TaskStore.shared.start()
            let sent = ideas.filter { idea in idea.taskID.map { id in TaskStore.shared.tasks.contains { $0.id == id } } ?? false }
            guard !sent.isEmpty else { return }
            for idea in sent { carry(idea) }
            ideas.removeAll { idea in sent.contains { $0.id == idea.id } }
            save()
        }
    }

    private func carry(_ idea: Idea) {
        guard let task = idea.taskID else { return }
        let note = idea.note.trimmingCharacters(in: .whitespacesAndNewlines)
        TaskStore.shared.amend(task) { t in
            if !note.isEmpty, (t.note ?? "").isEmpty { t.note = note }
            if idea.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, t.title == "Идея" {
                t.title = Self.name(from: note) ?? t.title
            }
        }
    }

    /// A name from the words: up to the first comma or full stop, kept short.
    static func name(from note: String) -> String? {
        let first = note.split(whereSeparator: { ".,;!?\n".contains($0) }).first
            .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        guard !first.isEmpty else { return nil }
        return first.count > 40 ? String(first.prefix(39)).trimmingCharacters(in: .whitespaces) + "…" : first
    }

    private func save() { file.save() }

    /// New ones on top; sent ones below the rest.
    var ordered: [Idea] {
        ideas.filter { !isSent($0) }.sorted { $0.created > $1.created }
            + ideas.filter { isSent($0) }.sorted { $0.created > $1.created }
    }

    /// Sent and its task still there.
    func isSent(_ idea: Idea) -> Bool {
        guard let id = idea.taskID else { return false }
        return TaskStore.shared.tasks.contains { $0.id == id }
    }

    func task(of idea: Idea) -> DayTask? {
        guard let id = idea.taskID else { return nil }
        return TaskStore.shared.tasks.first { $0.id == id }
    }

    func summary(_ ru: Bool) -> String {
        let sent = ideas.filter(isSent).count
        let n = ideas.count
        if ru {
            let word = Self.ruPlural(n, "идея", "идеи", "идей")
            return sent > 0 ? "\(n) \(word) · \(sent) в работе" : "\(n) \(word)"
        }
        return sent > 0 ? "\(n) ideas · \(sent) in work" : "\(n) ideas"
    }

    static func ruPlural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let a = n % 100, b = n % 10
        if (11...14).contains(a) { return many }
        if b == 1 { return one }
        if (2...4).contains(b) { return few }
        return many
    }

    func idea(_ id: UUID) -> Idea? { ideas.first { $0.id == id } }

    func create() {
        let idea = Idea()
        ideas.append(idea)
        withAnimation(.easeInOut(duration: 0.2)) { openID = idea.id }
        save()
    }

    /// An idea made elsewhere (the Jarvis bridge): kept, not opened.
    @discardableResult
    func add(title: String, note: String, area: TaskArea?) -> UUID {
        var idea = Idea()
        idea.title = title
        idea.note = note
        idea.area = area
        ideas.append(idea)
        save()
        return idea.id
    }

    func open(_ id: UUID) { withAnimation(.easeInOut(duration: 0.2)) { openID = id } }

    /// Back to the list; an idea left blank is not kept.
    func close() {
        if let id = openID, let idea = idea(id), idea.isEmpty { ideas.removeAll { $0.id == id } }
        // Steps left blank go too.
        for i in ideas.indices { ideas[i].steps.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty } }
        withAnimation(.easeInOut(duration: 0.2)) { openID = nil }
        save()
    }

    func update(_ id: UUID, _ change: (inout Idea) -> Void) {
        guard let i = ideas.firstIndex(where: { $0.id == id }) else { return }
        change(&ideas[i])
        save()
    }

    func delete(_ id: UUID) {
        ideas.removeAll { $0.id == id }
        if openID == id { openID = nil }
        save()
    }

    /// The idea becomes a task in `area`, its steps the subtasks.
    @discardableResult
    func send(_ id: UUID, to area: TaskArea) -> UUID? {
        return Records.shared.together { () -> UUID? in
            guard let idea = idea(id) else { return nil }
            let tasks = TaskStore.shared
            let title = idea.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let task = tasks.add(title: title.isEmpty ? (Self.name(from: idea.note) ?? "Идея") : title,
                                 minutes: nil, daily: false, area: area)
            for step in idea.steps {
                let name = step.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                tasks.add(title: name, minutes: nil, daily: false, parent: task, weight: 5)
            }
            update(id) { $0.taskID = task }
            carry(self.idea(id) ?? idea)
            // Sent, it lives on as the task.
            withAnimation(.easeInOut(duration: 0.2)) {
                openID = nil
                ideas.removeAll { $0.id == id }
            }
            save()
            return task
        }
    }
}

// MARK: - Views

/// Tasks | Ideas, at the top of the page.
struct TasksTabSwitch: View {
    @Binding var ideas: Bool
    let ru: Bool

    var body: some View {
        HStack(spacing: 0) {
            tab(ru ? "Фокус" : "Focus", on: !ideas) { ideas = false }
            tab(ru ? "Идеи" : "Ideas", on: ideas) { ideas = true }
        }
        .padding(2)
        .background(Capsule().fill(.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }

    private func tab(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { action() } } label: {
            Text(title)
                .font(.system(size: 11, weight: on ? .semibold : .medium))
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.5))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(on ? Color.white.opacity(0.16) : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The ideas tab: the list of ideas, or the one open.
struct IdeasContent: View {
    let ru: Bool
    /// Called when an idea has gone to the tasks: its task and part.
    let sent: (UUID, TaskArea) -> Void
    @ObservedObject private var store = IdeaStore.shared
    @ObservedObject private var tasks = TaskStore.shared

    var body: some View {
        if let id = store.openID, let idea = store.idea(id) {
            IdeaEditor(idea: idea, ru: ru, sent: sent)
                .id(id)
        } else if store.ideas.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "lightbulb").font(.system(size: 22, weight: .light)).foregroundStyle(.yellow.opacity(0.8))
                Text(ru ? "Идей пока нет. Нажмите +" : "No ideas yet. Press +")
                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                Text(ru ? "Опишите идею и пункты, потом отправьте её в фокус"
                        : "Describe the idea and its points, then send it to Focus")
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.35))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 26)
        } else {
            ForEach(store.ordered) { idea in card(idea) }
        }
    }

    private func card(_ idea: Idea) -> some View {
        let sentTask = store.task(of: idea)
        let steps = idea.steps.filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }.count
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: sentTask == nil ? "lightbulb" : "lightbulb.slash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(sentTask == nil ? Color.yellow.opacity(0.9) : Color.white.opacity(0.35))
                Text(idea.title.isEmpty ? (ru ? "Без названия" : "Untitled") : idea.title)
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    .foregroundStyle(.white.opacity(sentTask == nil ? 1 : 0.6))
                Spacer(minLength: 4)
                NotchMenuButton(title: ru ? "Ещё" : "More", items: menu(idea), cornerRadius: 12) {
                    Image(systemName: "ellipsis").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 26, height: 22).contentShape(Rectangle())
                }
            }
            if !idea.note.isEmpty {
                Text(idea.note).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
            }
            HStack(spacing: 6) {
                Label(ru ? "\(steps) \(IdeaStore.ruPlural(steps, "пункт", "пункта", "пунктов"))" : "\(steps) points",
                      systemImage: "list.bullet")
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                if let area = idea.area {
                    Label(area.title(ru), systemImage: area.symbol)
                        .font(.system(size: 10.5)).foregroundStyle(.orange.opacity(0.85))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let task = sentTask {
                    Label((ru ? "в работе · " : "in work · ") + task.effectiveArea.title(ru),
                          systemImage: "arrow.right.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.orange)
                        .lineLimit(1)
                } else {
                    sendMenu(idea, steps: steps)
                }
            }
        }
        .padding(11)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { store.open(idea.id) }
    }

    /// «In tasks ✓»: straight to the idea's part, or a choice of part when
    /// it has none yet.
    @ViewBuilder private func sendMenu(_ idea: Idea, steps: Int) -> some View {
        let label = HStack(spacing: 4) {
            Text(ru ? "В фокус" : "To Focus").font(.system(size: 10.5, weight: .semibold))
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 9).frame(height: 20)
        .background(Capsule().fill(Color.orange))
        .contentShape(Capsule())
        if let area = idea.area {
            Button { if let task = store.send(idea.id, to: area) { sent(task, area) } } label: { label }
                .buttonStyle(.plain)
                .fixedSize()
                .help((ru ? "В раздел «" : "To ") + area.title(ru) + (ru ? "»: идея станет шагом, пункты — действиями" : ": the idea becomes a step, its points actions"))
        } else {
            NotchMenuButton(title: ru ? "В фокус" : "To Focus", items: TaskArea.allCases.map { area in
                NotchMenuItem(title: (ru ? "В раздел «" : "To ") + area.title(ru) + (ru ? "»" : ""), symbol: area.symbol) {
                    if let task = store.send(idea.id, to: area) { sent(task, area) }
                }
            }, cornerRadius: 10) { label }
                .fixedSize()
                .help(ru ? "Выберите раздел: идея станет шагом, пункты — действиями" : "Pick a part: the idea becomes a step, its points actions")
        }
    }

    private func menu(_ idea: Idea) -> [NotchMenuItem] {
        [
            NotchMenuItem(title: ru ? "Открыть" : "Open", symbol: "square.and.pencil") { store.open(idea.id) },
            .separator,
        ] + TaskArea.allCases.map { area in
            NotchMenuItem(title: (ru ? "Раздел: " : "Part: ") + area.title(ru), checked: idea.area == area, symbol: area.symbol) {
                store.update(idea.id) { $0.area = $0.area == area ? nil : area }
            }
        } + [
            .separator,
            NotchMenuItem(title: ru ? "Удалить идею" : "Delete idea", symbol: "trash") { confirmDelete(idea) },
        ]
    }

    private func confirmDelete(_ idea: Idea) {
        let alert = NSAlert()
        alert.messageText = ru ? "Удалить идею?" : "Delete the idea?"
        alert.informativeText = ru ? "«\(idea.title.isEmpty ? "Без названия" : idea.title)» и её пункты будут удалены. Шаг, если идея уже в фокусе, останется."
                                   : "The idea and its points are removed. A step made from it stays."
        alert.addButton(withTitle: ru ? "Удалить" : "Delete")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { store.delete(idea.id) }
    }
}

/// One idea open: its name, a few words, the steps and where it goes.
private struct IdeaEditor: View {
    let ru: Bool
    let sent: (UUID, TaskArea) -> Void
    private let id: UUID
    @ObservedObject private var store = IdeaStore.shared
    @State private var title: String
    @State private var note: String
    @State private var steps: [IdeaStep]
    @State private var area: TaskArea?
    /// Opened blank: saving puts it into the ideas.
    private let isNew: Bool
    @FocusState private var focus: Field?

    private enum Field: Hashable { case title, note, step(UUID) }

    init(idea: Idea, ru: Bool, sent: @escaping (UUID, TaskArea) -> Void) {
        self.ru = ru
        self.sent = sent
        id = idea.id
        _title = State(initialValue: idea.title)
        _note = State(initialValue: idea.note)
        _steps = State(initialValue: idea.steps)
        _area = State(initialValue: idea.area)
        isNew = idea.isEmpty
    }

    private var filled: [IdeaStep] { steps.filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ru ? "НАЗВАНИЕ" : "NAME")
                .font(.system(size: 10, weight: .bold)).tracking(0.6)
                .foregroundStyle(.white.opacity(0.45))
            TextField(ru ? "Например: 3000 роликов" : "E.g. 3000 reels", text: $title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .bold))
                .lineLimit(1...3)
                .focused($focus, equals: .title)
                .onSubmit { focus = .note }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(.white.opacity(focus == .title ? 0.35 : 0.12), lineWidth: 1))
            Text(ru ? "ОПИСАНИЕ" : "ABOUT")
                .font(.system(size: 10, weight: .bold)).tracking(0.6)
                .foregroundStyle(.white.opacity(0.45))
                .padding(.top, 2)
            TextField(ru ? "Пара слов: в чём идея, зачем" : "A few words: what and why", text: $note, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2...6)
                .focused($focus, equals: .note)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(ru ? "ЧТО СДЕЛАТЬ" : "WHAT TO DO")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 4).padding(.top, 2)
            VStack(spacing: 4) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    stepRow(index, step)
                }
                Button(action: addStep) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                        Text(ru ? "Пункт" : "Point").font(.system(size: 11.5))
                    }
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 10).frame(height: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(ru ? "Раздел — можно выбрать сейчас или потом" : "Part: now or later")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).padding(.horizontal, 4)
                HStack(spacing: 4) {
                    ForEach(TaskArea.allCases) { item in
                        let on = area == item
                        // A second click leaves it without a part.
                        Button { area = on ? nil : item } label: {
                            Text(item.title(ru))
                                .font(.system(size: 11, weight: on ? .semibold : .medium))
                                .lineLimit(1).fixedSize()
                                .foregroundStyle(.white.opacity(on ? 1 : 0.75))
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity).frame(height: 24)
                                .choice(on)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button(action: saveIt) {
                    HStack(spacing: 7) {
                        Text(isNew ? (ru ? "В идеи" : "To ideas") : (ru ? "Сохранить" : "Save"))
                            .font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        Image(systemName: "chevron.right").font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: 34)
                    .background(LinearGradient(colors: [.orange, Color(red: 1, green: 0.72, blue: 0.35)],
                                               startPoint: .leading, endPoint: .trailing), in: Capsule())
                    .shadow(color: .orange.opacity(0.35), radius: 6)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
                .help(ru ? "Сохранить идею в список; в фокус — оттуда" : "Keep it in the ideas; send it to Focus from there")
            }
        }
        .padding(.horizontal, 2)
        .onAppear { if title.isEmpty { focus = .title } }
        .onChange(of: title) { _, new in store.update(id) { $0.title = new } }
        .onChange(of: note) { _, new in store.update(id) { $0.note = new } }
        .onChange(of: steps) { _, new in store.update(id) { $0.steps = new } }
        .onChange(of: area) { _, new in store.update(id) { $0.area = new } }
    }

    private func stepRow(_ index: Int, _ step: IdeaStep) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1)").font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.45)).frame(width: 16)
            TextField(ru ? "Пункт" : "Point", text: Binding(
                get: { steps.first { $0.id == step.id }?.title ?? "" },
                set: { value in if let i = steps.firstIndex(where: { $0.id == step.id }) { steps[i].title = value } }))
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($focus, equals: .step(step.id))
                .onSubmit(addStep)
            NotchMenuButton(title: ru ? "Пункт" : "Point", items: [
                NotchMenuItem(title: ru ? "Выше" : "Move up", symbol: "arrow.up", enabled: index > 0) { move(step.id, by: -1) },
                NotchMenuItem(title: ru ? "Ниже" : "Move down", symbol: "arrow.down", enabled: index < steps.count - 1) { move(step.id, by: 1) },
                .separator,
                NotchMenuItem(title: ru ? "Удалить пункт" : "Delete point", symbol: "trash") {
                    withAnimation(.easeInOut(duration: 0.15)) { steps.removeAll { $0.id == step.id } }
                },
            ], cornerRadius: 8) {
                Image(systemName: "ellipsis").font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(width: 24, height: 22).contentShape(Rectangle())
            }
        }
        .padding(.leading, 10).padding(.trailing, 4)
        .frame(height: 32)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func addStep() {
        let step = IdeaStep(title: "")
        withAnimation(.easeInOut(duration: 0.15)) { steps.append(step) }
        DispatchQueue.main.async { focus = .step(step.id) }
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard steps.indices.contains(j) else { return }
        withAnimation(.easeInOut(duration: 0.15)) { steps.swapAt(i, j) }
    }

    private func saveIt() {
        store.update(id) { $0.title = title; $0.note = note; $0.steps = steps; $0.area = area }
        store.close()
    }
}
